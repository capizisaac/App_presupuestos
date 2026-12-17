/// Versión web (para iPhone): la herramienta que la construye, el service
/// worker que la deja funcionando sin internet y la página de entrada.
library;

import 'dart:convert';
import 'dart:io';

import 'package:finanzas_offline/data/datasources/local/fabrica_bd.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/construir_web.dart';

Map<String, dynamic> _manifiesto(List<String> urls) => {
  'version': 1,
  'entries': [
    for (final url in urls) {'url': url, 'hash': '0', 'size': 1},
  ],
};

const _esenciales = [
  'index.html',
  'flutter_bootstrap.js',
  'flutter.js',
  'main.dart.9db5d03e.js',
  'canvaskit/canvaskit.js',
  'canvaskit/canvaskit.wasm',
  'sqlite3.wasm',
  'manifest.json',
];

void main() {
  group('Archivos que se guardan al instalar', () {
    test('la app completa, con el motor de dibujo de Safari', () {
      final archivos = archivosPrecarga(
        _manifiesto([
          ..._esenciales,
          'assets/assets/fonts/Roboto-Regular.79e85140.ttf',
          'assets/fonts/MaterialIcons-Regular.cd172e13.otf',
          'icons/apple-touch-icon.png',
        ]),
      );
      expect(archivos, containsAll(_esenciales));
      expect(
        archivos,
        contains('assets/assets/fonts/Roboto-Regular.79e85140.ttf'),
      );
      expect(archivos, contains('icons/apple-touch-icon.png'));
    });

    test('sin variantes de otros navegadores ni archivos de depuración', () {
      final archivos = archivosPrecarga(
        _manifiesto([
          ..._esenciales,
          'canvaskit/chromium/canvaskit.wasm',
          'canvaskit/webparagraph/canvaskit.wasm',
          'canvaskit/skwasm.wasm',
          'canvaskit/skwasm_heavy.wasm',
          'canvaskit/wimp.wasm',
          'canvaskit/canvaskit.js.symbols',
          'flutter.js.map',
          'version.json',
          'assets/packages/flutter_local_notifications_web/web/'
              'notifications_service_worker.566f47dc.js',
        ]),
      );
      expect(archivos, unorderedEquals(_esenciales));
    });

    test('falla si falta algo sin lo que la app no abre', () {
      for (final falta in [
        'sqlite3.wasm',
        'canvaskit/canvaskit.wasm',
        'main.dart.9db5d03e.js',
      ]) {
        expect(
          () => archivosPrecarga(
            _manifiesto(_esenciales.where((u) => u != falta).toList()),
          ),
          throwsStateError,
          reason: falta,
        );
      }
    });
  });

  group('Service worker', () {
    final plantilla = File('tool/plantilla_sw.js').readAsStringSync();

    test('lleva su versión y la lista de archivos', () {
      final sw = generarServiceWorker(plantilla, 'abc12345', _esenciales);
      expect(sw, contains("const VERSION = 'abc12345';"));
      expect(sw, isNot(contains('__')));
      final lista = RegExp(r'const ARCHIVOS = (\[[\s\S]*?\]);')
          .firstMatch(sw)!
          .group(1)!;
      expect(jsonDecode(lista), _esenciales);
    });

    test('sirve la app desde el teléfono y borra versiones viejas', () {
      for (final parte in [
        "addEventListener('install'",
        'cache.addAll',
        "addEventListener('activate'",
        'caches.delete',
        'clients.claim',
        "addEventListener('fetch'",
        "peticion.mode === 'navigate'",
      ]) {
        expect(plantilla, contains(parte), reason: parte);
      }
    });

    test('solo guarda archivos del propio sitio', () {
      expect(plantilla, contains('url.origin !== self.location.origin'));
      expect(plantilla, contains("respuesta.type === 'basic'"));
    });

    test('una plantilla sin marcadores es un error', () {
      expect(
        () => generarServiceWorker('nada', 'v', _esenciales),
        throwsStateError,
      );
    });
  });

  test('la huella cambia con cualquier byte', () {
    final base = huella([utf8.encode('hola'), utf8.encode('mundo')]);
    expect(base, hasLength(8));
    expect(huella([utf8.encode('hola'), utf8.encode('mundo')]), base);
    expect(huella([utf8.encode('hola'), utf8.encode('mundO')]), isNot(base));
  });

  group('Página de entrada', () {
    final indice = File('web/index.html').readAsStringSync();
    final arranque = File('web/flutter_bootstrap.js').readAsStringSync();
    final manifiesto = jsonDecode(
      File('web/manifest.json').readAsStringSync(),
    ) as Map<String, dynamic>;

    test('nada se descarga de otros sitios', () {
      for (final archivo in [indice, arranque]) {
        expect(archivo, isNot(contains('http://')));
        expect(archivo, isNot(contains('https://')));
      }
    });

    test('se instala en el iPhone como app, con su nombre e ícono', () {
      expect(indice, contains('lang="es"'));
      expect(indice, contains('apple-mobile-web-app-capable'));
      expect(
        indice,
        contains('apple-mobile-web-app-title" content="Finanzas"'),
      );
      expect(indice, contains('icons/apple-touch-icon.png'));
      expect(File('web/icons/apple-touch-icon.png').existsSync(), isTrue);
      expect(manifiesto['name'], 'Finanzas');
      expect(manifiesto['display'], 'standalone');
      expect(manifiesto['lang'], 'es');
    });

    test('registra el service worker propio, no el de Flutter', () {
      expect(arranque, contains("register('sw.js')"));
      expect(arranque, isNot(contains('serviceWorkerSettings')));
      expect(arranque, contains('{{flutter_js}}'));
      expect(arranque, contains('{{flutter_build_config}}'));
    });

    test('incluye SQLite para el navegador', () {
      final wasm = File('web/sqlite3.wasm');
      expect(wasm.existsSync(), isTrue);
      // Firma de WebAssembly: \0asm
      expect(wasm.readAsBytesSync().take(4), [0x00, 0x61, 0x73, 0x6d]);
    });
  });

  test('en el teléfono se usa la base de datos del plugin nativo', () {
    expect(fabricaBaseDatosPlataforma(), isNull);
  });
}
