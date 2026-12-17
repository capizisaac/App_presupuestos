import 'package:sqflite/sqflite.dart';

import 'esquema_bd.dart';

/// Acceso SQL a la tabla `categorias` (filas crudas).
class CategoriaLocalDataSource {
  const CategoriaLocalDataSource(this._db);

  final DatabaseExecutor _db;

  static const _tabla = EsquemaBD.tablaCategorias;

  Future<List<Map<String, Object?>>> obtenerTodas() =>
      _db.query(_tabla, orderBy: '${EsquemaBD.catNombre} COLLATE NOCASE ASC');

  Future<Map<String, Object?>?> obtenerPorId(int id) async {
    final filas = await _db.query(
      _tabla,
      where: '${EsquemaBD.catId} = ?',
      whereArgs: [id],
      limit: 1,
    );
    return filas.isEmpty ? null : filas.first;
  }

  /// Devuelve el id generado.
  Future<int> insertar(Map<String, Object?> fila) => _db.insert(_tabla, fila);

  /// Devuelve la cantidad de filas actualizadas (0 si no existe).
  Future<int> actualizar(int id, Map<String, Object?> fila) => _db.update(
    _tabla,
    fila,
    where: '${EsquemaBD.catId} = ?',
    whereArgs: [id],
  );

  Future<int> eliminar(int id) =>
      _db.delete(_tabla, where: '${EsquemaBD.catId} = ?', whereArgs: [id]);
}
