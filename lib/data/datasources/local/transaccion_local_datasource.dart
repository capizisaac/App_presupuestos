import 'package:sqflite/sqflite.dart';

import '../../../domain/entities/transaccion.dart';
import '../../../domain/value_objects/filtro_transacciones.dart';
import 'esquema_bd.dart';

/// Acceso SQL a la tabla `transacciones` (filas crudas).
class TransaccionLocalDataSource {
  const TransaccionLocalDataSource(this._db);

  final DatabaseExecutor _db;

  static const _tabla = EsquemaBD.tablaTransacciones;

  /// Ejecuta [accion] dentro de una transacción de SQLite: o se aplica todo
  /// o nada. Si ya se está dentro de una, la reutiliza.
  Future<T> enTransaccion<T>(
    Future<T> Function(TransaccionLocalDataSource fuente) accion,
  ) {
    final db = _db;
    return db is Database
        ? db.transaction((txn) => accion(TransaccionLocalDataSource(txn)))
        : accion(this);
  }

  /// Consulta filtrada; orden: más reciente primero.
  Future<List<Map<String, Object?>>> consultar(FiltroTransacciones filtro) {
    final condiciones = <String>[];
    final argumentos = <Object?>[];

    final tipo = filtro.tipo;
    if (tipo != null) {
      condiciones.add('${EsquemaBD.trxTipo} = ?');
      argumentos.add(tipo.name);
    }
    final categoriaId = filtro.categoriaId;
    if (categoriaId != null) {
      condiciones.add('${EsquemaBD.trxCategoriaId} = ?');
      argumentos.add(categoriaId);
    }
    switch (filtro.metodo) {
      case null:
        break;
      case FiltroMetodoPago.efectivo:
        condiciones.add(
          '${EsquemaBD.trxMetodoPago} = ? AND ${EsquemaBD.trxTipo} IN (?, ?)',
        );
        argumentos.addAll([
          MetodoPago.efectivo.name,
          TipoTransaccion.ingreso.name,
          TipoTransaccion.gasto.name,
        ]);
      case FiltroMetodoPago.tarjetaCredito:
        condiciones.add('${EsquemaBD.trxMetodoPago} = ?');
        argumentos.add(MetodoPago.tarjetaCredito.name);
      case FiltroMetodoPago.pagosTarjeta:
        condiciones.add('${EsquemaBD.trxTipo} = ?');
        argumentos.add(TipoTransaccion.pagoTarjeta.name);
      case FiltroMetodoPago.deudas:
        condiciones.add('${EsquemaBD.trxDeudaId} IS NOT NULL');
    }
    final tarjetaId = filtro.tarjetaId;
    if (tarjetaId != null) {
      condiciones.add('${EsquemaBD.trxTarjetaId} = ?');
      argumentos.add(tarjetaId);
    }
    final deudaId = filtro.deudaId;
    if (deudaId != null) {
      condiciones.add('${EsquemaBD.trxDeudaId} = ?');
      argumentos.add(deudaId);
    }
    final desde = filtro.desde;
    if (desde != null) {
      condiciones.add('${EsquemaBD.trxFecha} >= ?');
      argumentos.add(desde.microsecondsSinceEpoch);
    }
    final hasta = filtro.hasta;
    if (hasta != null) {
      condiciones.add('${EsquemaBD.trxFecha} < ?');
      argumentos.add(hasta.microsecondsSinceEpoch);
    }

    return _db.query(
      _tabla,
      where: condiciones.isEmpty ? null : condiciones.join(' AND '),
      whereArgs: argumentos.isEmpty ? null : argumentos,
      orderBy: '${EsquemaBD.trxFecha} DESC, ${EsquemaBD.trxId} DESC',
      limit: filtro.limite,
    );
  }

  Future<Map<String, Object?>?> obtenerPorId(int id) async {
    final filas = await _db.query(
      _tabla,
      where: '${EsquemaBD.trxId} = ?',
      whereArgs: [id],
      limit: 1,
    );
    return filas.isEmpty ? null : filas.first;
  }

  Future<int> insertar(Map<String, Object?> fila) => _db.insert(_tabla, fila);

  Future<int> actualizar(int id, Map<String, Object?> fila) => _db.update(
    _tabla,
    fila,
    where: '${EsquemaBD.trxId} = ?',
    whereArgs: [id],
  );

  Future<int> eliminar(int id) =>
      _db.delete(_tabla, where: '${EsquemaBD.trxId} = ?', whereArgs: [id]);

  /// Cuotas de un grupo, de la 1 a la última.
  Future<List<Map<String, Object?>>> consultarGrupo(String grupo) => _db.query(
    _tabla,
    where: '${EsquemaBD.trxGrupoDiferidoId} = ?',
    whereArgs: [grupo],
    orderBy: '${EsquemaBD.trxCuotaActual} ASC',
  );

  Future<int> eliminarGrupo(String grupo) => _db.delete(
    _tabla,
    where: '${EsquemaBD.trxGrupoDiferidoId} = ?',
    whereArgs: [grupo],
  );

  Future<int> eliminarDeTarjeta(int tarjetaId) => _db.delete(
    _tabla,
    where: '${EsquemaBD.trxTarjetaId} = ?',
    whereArgs: [tarjetaId],
  );

  Future<int> contarDeTarjeta(int tarjetaId) async {
    final filas = await _db.query(
      _tabla,
      columns: ['COUNT(*) AS cantidad'],
      where: '${EsquemaBD.trxTarjetaId} = ?',
      whereArgs: [tarjetaId],
    );
    return (filas.first['cantidad'] as num).toInt();
  }

  Future<int> eliminarDeDeuda(int deudaId) => _db.delete(
    _tabla,
    where: '${EsquemaBD.trxDeudaId} = ?',
    whereArgs: [deudaId],
  );

  Future<int> contarDeDeuda(int deudaId) async {
    final filas = await _db.query(
      _tabla,
      columns: ['COUNT(*) AS cantidad'],
      where: '${EsquemaBD.trxDeudaId} = ?',
      whereArgs: [deudaId],
    );
    return (filas.first['cantidad'] as num).toInt();
  }

  /// Suma de montos (centavos, columna `total`) agrupada por tipo, método,
  /// tarjeta y deuda, sobre todo el historial.
  Future<List<Map<String, Object?>>> totales() => _db.query(
    _tabla,
    columns: [
      EsquemaBD.trxTipo,
      EsquemaBD.trxMetodoPago,
      EsquemaBD.trxTarjetaId,
      EsquemaBD.trxDeudaId,
      'SUM(${EsquemaBD.trxMontoCentavos}) AS total',
    ],
    groupBy:
        '${EsquemaBD.trxTipo}, ${EsquemaBD.trxMetodoPago}, '
        '${EsquemaBD.trxTarjetaId}, ${EsquemaBD.trxDeudaId}',
  );
}
