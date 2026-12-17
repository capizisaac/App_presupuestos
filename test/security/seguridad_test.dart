/// Pruebas de seguridad: entradas maliciosas y "puertas" hacia el teléfono.
///
/// Revisan el código y el manifiesto del proyecto. El APK publicado se
/// comprueba aparte, en un dispositivo.
library;

import 'dart:io';

import 'package:finanzas_offline/data/repositorios_locales.dart';
import 'package:finanzas_offline/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _manifiesto = 'android/app/src/main/AndroidManifest.xml';

Iterable<File> _codigoDart() =>
    Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'));

void main() {
  group('Inyección SQL', () {
    const ataques = [
      "'; DROP TABLE transacciones; --",
      '" OR "1"="1',
      "1); DELETE FROM categorias; --",
      "Robert'); ATTACH DATABASE '/sdcard/x.db' AS x; --",
      '%_\\\u0000emoji 💸',
    ];

    setUpAll(sqfliteFfiInit);

    test(
      'los textos maliciosos se guardan como texto, sin ejecutarse',
      () async {
        final repos = await RepositoriosLocales.abrir(
          factory: databaseFactoryFfi,
          ruta: inMemoryDatabasePath,
        );
        addTearDown(repos.cerrar);

        for (final ataque in ataques) {
          final c = await repos.categorias.guardar(
            Categoria(nombre: ataque, porcentaje: 1),
          );
          final p = await repos.plantillas.guardar(
            PlantillaGasto(nombre: ataque, categoriaId: c.id, nota: ataque),
          );
          final t = await repos.transacciones.guardar(
            p.generarGasto(monto: 1, descripcion: ataque),
          );
          await repos.transacciones.guardar(t.copyWith(monto: 2));

          expect(
            (await repos.categorias.obtenerPorId(c.id!))!.nombre,
            ataque.trim(),
          );
          expect(
            (await repos.transacciones.obtenerPorId(t.id!))!.descripcion,
            ataque.trim(),
          );
        }
        expect(
          await repos.categorias.obtenerTodas(),
          hasLength(ataques.length),
        );
        expect(await repos.transacciones.obtener(), hasLength(ataques.length));
      },
    );
  });

  group('Sin red ni acceso al teléfono', () {
    final manifiesto = File(_manifiesto).readAsStringSync();

    test('el manifiesto de publicación solo pide notificaciones', () {
      final permisos = RegExp(r'<uses-permission\s+android:name="([^"]+)"')
          .allMatches(manifiesto)
          .map((m) => m.group(1));
      expect(permisos, ['android.permission.POST_NOTIFICATIONS']);
    });

    test('sin copias de seguridad, tráfico en claro ni enlaces externos', () {
      expect(manifiesto, contains('android:allowBackup="false"'));
      expect(manifiesto, contains('android:dataExtractionRules='));
      expect(manifiesto, contains('android:usesCleartextTraffic="false"'));
      expect(
        manifiesto,
        matches(
          RegExp(r'flutter_deeplinking_enabled"\s+android:value="false"'),
        ),
      );
      expect(manifiesto, isNot(contains('android.intent.action.VIEW')));
      expect(manifiesto, isNot(contains('android:debuggable')));
    });

    test('el único componente expuesto es la pantalla de inicio', () {
      expect('android:exported="true"'.allMatches(manifiesto), hasLength(1));
      for (final componente in ['<service', '<provider']) {
        expect(manifiesto, isNot(contains(componente)));
      }
      // Solo el receptor de recordatorios programados, y cerrado a otras apps.
      final receptores = RegExp(r'<receiver\b[^>]*>').allMatches(manifiesto);
      expect(receptores, hasLength(1));
      expect(
        receptores.single.group(0),
        allOf(
          contains('ScheduledNotificationReceiver'),
          contains('android:exported="false"'),
        ),
      );
    });

    test('el código no usa red, archivos sueltos ni canales nativos', () {
      final prohibido = RegExp(
        "dart:io|dart:ffi|package:http|HttpClient|Socket|MethodChannel|"
        r'rawQuery|rawInsert|rawUpdate|rawDelete',
      );
      for (final archivo in _codigoDart()) {
        expect(
          prohibido.firstMatch(archivo.readAsStringSync())?.group(0),
          isNull,
          reason: archivo.path,
        );
      }
    });

    test('nada se registra fuera de depuración', () {
      for (final archivo in _codigoDart()) {
        if (archivo.path.endsWith('registro.dart')) continue;
        expect(
          archivo.readAsStringSync(),
          isNot(matches(RegExp(r'\b(debugPrint|print)\('))),
          reason: archivo.path,
        );
      }
    });

    test('las llaves de firma no pueden subirse al repositorio', () {
      final ignorados = File('android/.gitignore').readAsLinesSync();
      expect(
        ignorados,
        containsAll(['key.properties', '**/*.jks', '**/*.keystore']),
      );
    });
  });
}
