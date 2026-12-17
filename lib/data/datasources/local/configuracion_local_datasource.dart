import 'package:sqflite/sqflite.dart';

import 'esquema_bd.dart';

/// Acceso SQL al registro único de `configuracion`.
class ConfiguracionLocalDataSource {
  const ConfiguracionLocalDataSource(this._db);

  final DatabaseExecutor _db;

  static const _tabla = EsquemaBD.tablaConfiguracion;

  /// Fila de configuración, o `null` si no existe (no debería ocurrir: se
  /// inserta al crear la base).
  Future<Map<String, Object?>?> obtener() async {
    final filas = await _db.query(
      _tabla,
      where: '${EsquemaBD.cfgId} = ?',
      whereArgs: [EsquemaBD.cfgIdUnico],
      limit: 1,
    );
    return filas.isEmpty ? null : filas.first;
  }

  /// Inserta o reemplaza el registro único.
  Future<void> guardar(Map<String, Object?> fila) async {
    await _db.insert(_tabla, {
      ...fila,
      EsquemaBD.cfgId: EsquemaBD.cfgIdUnico,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}
