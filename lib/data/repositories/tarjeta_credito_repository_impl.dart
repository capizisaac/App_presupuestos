import 'package:sqflite/sqflite.dart';

import '../../domain/domain.dart';
import '../datasources/local/esquema_bd.dart';
import '../datasources/local/notificador_cambios.dart';
import '../datasources/local/tarjeta_credito_local_datasource.dart';
import '../datasources/local/transaccion_local_datasource.dart';
import '../mappers/mappers.dart';

/// Repositorio SQLite de tarjetas de crédito con streams reactivos.
class TarjetaCreditoRepositoryImpl implements TarjetaCreditoRepository {
  TarjetaCreditoRepositoryImpl(this._db, this._notificador);

  final Database _db;
  final NotificadorCambios _notificador;

  static const _tablas = {EsquemaBD.tablaTarjetas};

  TarjetaCreditoLocalDataSource get _fuente =>
      TarjetaCreditoLocalDataSource(_db);

  @override
  Stream<List<TarjetaCredito>> observarTodas() =>
      _notificador.observar(tablas: _tablas, consulta: obtenerTodas);

  @override
  Future<List<TarjetaCredito>> obtenerTodas() async =>
      (await _fuente.obtenerTodas())
          .map(TarjetaCreditoMapper.desdeFila)
          .toList();

  @override
  Future<TarjetaCredito?> obtenerPorId(int id) async {
    final fila = await _fuente.obtenerPorId(id);
    return fila == null ? null : TarjetaCreditoMapper.desdeFila(fila);
  }

  @override
  Future<TarjetaCredito> guardar(TarjetaCredito tarjeta) async {
    final fila = TarjetaCreditoMapper.aFila(tarjeta);
    final id = tarjeta.id;
    final TarjetaCredito guardada;
    if (id == null) {
      guardada = tarjeta.copyWith(id: await _fuente.insertar(fila));
    } else {
      if (await _fuente.actualizar(id, fila) == 0) {
        throw EntidadNoEncontradaException('TarjetaCredito', id);
      }
      guardada = tarjeta;
    }
    _notificador.notificar(_tablas);
    return guardada;
  }

  @override
  Future<int> contarMovimientos(int id) =>
      TransaccionLocalDataSource(_db).contarDeTarjeta(id);

  @override
  Future<void> eliminar(int id, {bool conMovimientos = false}) async {
    final (tarjetas, movimientos) = await _db.transaction((txn) async {
      final transacciones = TransaccionLocalDataSource(txn);
      final cantidad = await transacciones.contarDeTarjeta(id);
      if (cantidad > 0 && !conMovimientos) {
        throw ValidacionException(
          'La tarjeta tiene $cantidad movimientos. Elimínalos junto con ella '
          'o consérvala.',
        );
      }
      final borrados = cantidad > 0
          ? await transacciones.eliminarDeTarjeta(id)
          : 0;
      return (await TarjetaCreditoLocalDataSource(txn).eliminar(id), borrados);
    });
    _notificador.notificar({
      if (tarjetas > 0) EsquemaBD.tablaTarjetas,
      if (movimientos > 0) EsquemaBD.tablaTransacciones,
    });
  }
}
