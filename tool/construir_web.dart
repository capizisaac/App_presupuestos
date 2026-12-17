// Construye la versión web (para usarla en iPhone) y, con --publicar, la sube
// a la rama gh-pages de GitHub, que sirve GitHub Pages.
//
//   dart run tool/construir_web.dart             # solo construir (build/web)
//   dart run tool/construir_web.dart --publicar  # construir y publicar
//
// Además de `flutter build web`, genera build/web/sw.js: el service worker que
// guarda la app completa en el teléfono para abrirla sin internet.
import 'dart:convert';
import 'dart:io';

/// Ruta en la que GitHub Pages sirve el repositorio.
const rutaBase = '/App_presupuestos/';
const _salida = 'build/web';

/// Variantes del motor de dibujo que no se guardan al instalar: Safari (y
/// todo navegador de iPhone) usa `canvaskit/canvaskit.*`. Chrome usa otra
/// variante, que la página guarda tras su primera visita.
final _noPrecargar = RegExp(
  r'^canvaskit/(chromium|webparagraph)/|^canvaskit/(skwasm|wimp)|'
  r'\.symbols$|\.map$|^version\.json$|notifications_service_worker',
);

/// Archivos que el service worker guarda al instalarse, a partir del
/// `precache_manifest.json` que genera `flutter build web --web-content-hash`.
List<String> archivosPrecarga(Map<String, dynamic> manifiesto) {
  final entradas = (manifiesto['entries'] as List).cast<Map<String, dynamic>>();
  final urls = [
    for (final entrada in entradas)
      if (!_noPrecargar.hasMatch(entrada['url'] as String))
        entrada['url'] as String,
  ];
  for (final esencial in const [
    'index.html',
    'flutter_bootstrap.js',
    'flutter.js',
    'main.dart.js',
    'canvaskit/canvaskit.wasm',
    'sqlite3.wasm',
    'manifest.json',
  ]) {
    final presente = esencial == 'main.dart.js'
        ? urls.any((u) => RegExp(r'^main\.dart\.[0-9a-f]+\.js$').hasMatch(u))
        : urls.contains(esencial);
    if (!presente) {
      throw StateError('Falta $esencial en precache_manifest.json');
    }
  }
  return urls..sort();
}

/// El service worker con su versión y su lista de archivos.
String generarServiceWorker(
  String plantilla,
  String version,
  List<String> archivos,
) {
  if (!plantilla.contains('__VERSION__') ||
      !plantilla.contains('__ARCHIVOS__')) {
    throw StateError('La plantilla del service worker no tiene marcadores');
  }
  return plantilla
      .replaceAll('__VERSION__', version)
      .replaceAll(
        '__ARCHIVOS__',
        const JsonEncoder.withIndent('  ').convert(archivos),
      );
}

/// Huella (FNV-1a de 32 bits) del contenido: cambia si cambia cualquier
/// archivo guardado, y con ella el service worker.
String huella(Iterable<List<int>> contenidos) {
  var h = 0x811c9dc5;
  for (final bytes in contenidos) {
    for (final b in bytes) {
      h = ((h ^ b) * 0x01000193) & 0xffffffff;
    }
  }
  return h.toRadixString(16).padLeft(8, '0');
}

Future<void> main(List<String> args) async {
  final publicar = args.contains('--publicar');

  final salida = Directory(_salida);
  if (salida.existsSync()) salida.deleteSync(recursive: true);
  await _ejecutar('flutter', [
    'build',
    'web',
    '--release',
    '--no-web-resources-cdn', // todo local: sin servidores de Google
    '--web-content-hash',
    '--no-wasm-dry-run',
    '--base-href',
    rutaBase,
  ]);

  // Archivos de depuración y el service worker obsoleto de Flutter.
  for (final archivo in salida.listSync(recursive: true).whereType<File>()) {
    final ruta = archivo.path.replaceAll(r'\', '/');
    if (ruta.endsWith('.symbols') ||
        ruta.endsWith('.map') ||
        ruta.endsWith('/flutter_service_worker.js')) {
      archivo.deleteSync();
    }
  }

  final manifiesto = jsonDecode(
    File('$_salida/precache_manifest.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final archivos = archivosPrecarga(manifiesto);
  final plantilla = File('tool/plantilla_sw.js').readAsStringSync();
  final version = huella([
    utf8.encode(plantilla),
    for (final archivo in archivos) File('$_salida/$archivo').readAsBytesSync(),
  ]);
  File('$_salida/sw.js')
      .writeAsStringSync(generarServiceWorker(plantilla, version, archivos));
  // GitHub Pages no debe procesar el sitio con Jekyll.
  File('$_salida/.nojekyll').writeAsStringSync('');

  final megas =
      archivos
          .map((a) => File('$_salida/$a').lengthSync())
          .fold<int>(0, (a, b) => a + b) /
      (1024 * 1024);
  stdout.writeln(
    'Versión web $version lista en $_salida '
    '(${archivos.length} archivos, ${megas.toStringAsFixed(1)} MB al instalar).',
  );

  if (publicar) await _publicar(version);
}

/// Sube build/web como único commit de la rama gh-pages (sin historial: la
/// rama no crece con cada publicación).
Future<void> _publicar(String version) async {
  final remoto = (await _ejecutar('git', [
    'remote',
    'get-url',
    'origin',
  ], mostrar: false)).trim();
  final temporal = await Directory.systemTemp.createTemp('finanzas_web_');
  try {
    await _copiar(Directory(_salida), temporal);
    Future<String> git(List<String> args) =>
        _ejecutar('git', args, directorio: temporal.path);
    await git(['init', '--quiet', '--initial-branch=gh-pages']);
    // Byte a byte como se construyó (sin convertir saltos de línea).
    await git(['config', 'core.autocrlf', 'false']);
    await git(['add', '--all']);
    await git(['commit', '--quiet', '-m', 'Versión web $version']);
    await git(['push', '--force', remoto, 'gh-pages']);
    stdout.writeln('Publicada en https://capizisaac.github.io$rutaBase');
  } finally {
    temporal.deleteSync(recursive: true);
  }
}

Future<void> _copiar(Directory origen, Directory destino) async {
  for (final entidad in origen.listSync(recursive: true)) {
    final relativa = entidad.path.substring(origen.path.length + 1);
    if (entidad is Directory) {
      Directory('${destino.path}/$relativa').createSync(recursive: true);
    } else if (entidad is File) {
      File('${destino.path}/$relativa').parent.createSync(recursive: true);
      entidad.copySync('${destino.path}/$relativa');
    }
  }
}

Future<String> _ejecutar(
  String comando,
  List<String> args, {
  String? directorio,
  bool mostrar = true,
}) async {
  final resultado = await Process.run(
    comando,
    args,
    workingDirectory: directorio,
    runInShell: Platform.isWindows,
  );
  if (mostrar) {
    stdout.write(resultado.stdout);
    stderr.write(resultado.stderr);
  }
  if (resultado.exitCode != 0) {
    stderr.writeln('Falló: $comando ${args.join(' ')}');
    exit(resultado.exitCode);
  }
  return resultado.stdout as String;
}
