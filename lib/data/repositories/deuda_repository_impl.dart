import 'package:sqflite/sqflite.dart';

import '../../domain/domain.dart';
import '../datasources/local/deuda_local_datasource.dart';
import '../datasources/local/esquema_bd.dart';
import '../datasources/local/notificador_cambios.dart';
import '../datasources/local/transaccion_local_datasource.dart';
import '../mappers/mappers.dart';

/// Repositorio SQLite de deudas con streams reactivos.
class DeudaRepositoryImpl implements DeudaRepository {
  DeudaRepositoryImpl(this._db, this._notificador);

  final Database _db;
  final NotificadorCambios _notificador;

  static const _tablas = {EsquemaBD.tablaDeudas};

  DeudaLocalDataSource get _fuente => DeudaLocalDataSource(_db);

  @override
  Stream<List<Deuda>> observarTodas() =>
      _notificador.observar(tablas: _tablas, consulta: obtenerTodas);

  @override
  Future<List<Deuda>> obtenerTodas() async =>
      (await _fuente.obtenerTodas()).map(DeudaMapper.desdeFila).toList();

  @override
  Future<Deuda?> obtenerPorId(int id) async {
    final fila = await _fuente.obtenerPorId(id);
    return fila == null ? null : DeudaMapper.desdeFila(fila);
  }

  @override
  Future<Deuda> crear(
    Deuda deuda, {
    required double monto,
    required bool recibidoEnEfectivo,
    required DateTime fecha,
  }) async {
    if (deuda.id != null) {
      throw ArgumentError.value(deuda, 'deuda', 'Ya está guardada');
    }
    final creada = await _db.transaction((txn) async {
      final id = await DeudaLocalDataSource(txn)
          .insertar(DeudaMapper.aFila(deuda));
      // Valida el monto antes de confirmar: si falla, no queda la deuda sola.
      final inicial = Transaccion.deDeuda(
        tipo: recibidoEnEfectivo
            ? TipoTransaccion.prestamoRecibido
            : TipoTransaccion.cargoDeuda,
        monto: monto,
        fecha: fecha,
        deudaId: id,
      );
      await TransaccionLocalDataSource(txn)
          .insertar(TransaccionMapper.aFila(inicial));
      return deuda.copyWith(id: id);
    });
    _notificador.notificar({
      EsquemaBD.tablaDeudas,
      EsquemaBD.tablaTransacciones,
    });
    return creada;
  }

  @override
  Future<Deuda> guardar(Deuda deuda) async {
    final id = deuda.id;
    if (id == null) {
      throw ArgumentError.value(deuda, 'deuda', 'Usa crear() para una nueva');
    }
    if (await _fuente.actualizar(id, DeudaMapper.aFila(deuda)) == 0) {
      throw EntidadNoEncontradaException('Deuda', id);
    }
    _notificador.notificar(_tablas);
    return deuda;
  }

  @override
  Future<int> contarMovimientos(int id) =>
      TransaccionLocalDataSource(_db).contarDeDeuda(id);

  @override
  Future<void> eliminar(int id, {bool conMovimientos = false}) async {
    final (deudas, movimientos) = await _db.transaction((txn) async {
      final transacciones = TransaccionLocalDataSource(txn);
      final cantidad = await transacciones.contarDeDeuda(id);
      if (cantidad > 0 && !conMovimientos) {
        throw ValidacionException(
          'La deuda tiene $cantidad movimientos. Elimínalos junto con ella '
          'o consérvala.',
        );
      }
      final borrados = cantidad > 0
          ? await transacciones.eliminarDeDeuda(id)
          : 0;
      return (await DeudaLocalDataSource(txn).eliminar(id), borrados);
    });
    _notificador.notificar({
      if (deudas > 0) EsquemaBD.tablaDeudas,
      if (movimientos > 0) EsquemaBD.tablaTransacciones,
    });
  }
}
