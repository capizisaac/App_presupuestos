import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'esquema_bd.dart';
import 'notificador_cambios.dart';

/// Punto de acceso a la base SQLite local (100 % offline).
///
/// Abre/crea/migra la base, activa las claves foráneas y comparte un único
/// [NotificadorCambios] entre todos los repositorios.
class AppDatabase {
  AppDatabase._(this.db, this.notificador);

  final Database db;
  final NotificadorCambios notificador;

  /// Abre la base de datos.
  ///
  /// * [factory]: permite inyectar otra implementación (p. ej.
  ///   `databaseFactoryFfi` en pruebas). Por defecto, el plugin de sqflite.
  /// * [ruta]: ruta del archivo; usar `inMemoryDatabasePath` en pruebas.
  static Future<AppDatabase> abrir({
    DatabaseFactory? factory,
    String? ruta,
  }) async {
    final fabrica = factory ?? databaseFactory;
    final rutaFinal =
        ruta ??
        p.join(await fabrica.getDatabasesPath(), EsquemaBD.nombreArchivo);

    final db = await fabrica.openDatabase(
      rutaFinal,
      options: OpenDatabaseOptions(
        version: EsquemaBD.version,
        onConfigure: _configurar,
        onCreate: _crear,
        onUpgrade: _migrar,
      ),
    );
    return AppDatabase._(db, NotificadorCambios());
  }

  static Future<void> _configurar(Database db) async {
    // Necesario para ON DELETE SET NULL en categorías y plantillas.
    await db.execute('PRAGMA foreign_keys = ON');
  }

  static Future<void> _crear(Database db, int version) async {
    final batch = db.batch();
    for (final sentencia in EsquemaBD.crearV1) {
      batch.execute(sentencia);
    }
    await batch.commit(noResult: true);
    // Si se crea directamente en una versión > 1, aplica las migraciones.
    await _migrar(db, 1, version);
  }

  static Future<void> _migrar(Database db, int desde, int hasta) async {
    for (var v = desde + 1; v <= hasta; v++) {
      final sentencias = EsquemaBD.migraciones[v];
      if (sentencias == null) continue;
      final batch = db.batch();
      for (final sentencia in sentencias) {
        batch.execute(sentencia);
      }
      await batch.commit(noResult: true);
    }
  }

  Future<void> cerrar() async {
    await notificador.cerrar();
    await db.close();
  }
}
