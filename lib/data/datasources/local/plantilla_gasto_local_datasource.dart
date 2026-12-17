import 'package:sqflite/sqflite.dart';

import 'esquema_bd.dart';

/// Acceso SQL a la tabla `plantillas_gasto` (filas crudas, sin montos).
class PlantillaGastoLocalDataSource {
  const PlantillaGastoLocalDataSource(this._db);

  final DatabaseExecutor _db;

  static const _tabla = EsquemaBD.tablaPlantillas;

  Future<List<Map<String, Object?>>> obtenerTodas() =>
      _db.query(_tabla, orderBy: '${EsquemaBD.plaNombre} COLLATE NOCASE ASC');

  Future<Map<String, Object?>?> obtenerPorId(int id) async {
    final filas = await _db.query(
      _tabla,
      where: '${EsquemaBD.plaId} = ?',
      whereArgs: [id],
      limit: 1,
    );
    return filas.isEmpty ? null : filas.first;
  }

  Future<int> insertar(Map<String, Object?> fila) => _db.insert(_tabla, fila);

  Future<int> actualizar(int id, Map<String, Object?> fila) => _db.update(
    _tabla,
    fila,
    where: '${EsquemaBD.plaId} = ?',
    whereArgs: [id],
  );

  Future<int> eliminar(int id) =>
      _db.delete(_tabla, where: '${EsquemaBD.plaId} = ?', whereArgs: [id]);
}
