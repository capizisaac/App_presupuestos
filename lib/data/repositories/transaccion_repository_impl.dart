import '../../domain/domain.dart';
import '../datasources/local/esquema_bd.dart';
import '../datasources/local/notificador_cambios.dart';
import '../datasources/local/transaccion_local_datasource.dart';
import '../mappers/mappers.dart';

/// Repositorio SQLite de transacciones con streams reactivos.
///
/// Cualquier inserción, edición o eliminación re-emite en todos los streams
/// abiertos (Balance Neto, barras del Inicio, filtros del Historial).
class TransaccionRepositoryImpl implements TransaccionRepository {
  TransaccionRepositoryImpl(this._fuente, this._notificador);

  final TransaccionLocalDataSource _fuente;
  final NotificadorCambios _notificador;

  static const _tablas = {EsquemaBD.tablaTransacciones};

  @override
  Stream<List<Transaccion>> observar([
    FiltroTransacciones filtro = const FiltroTransacciones(),
  ]) => _notificador.observar(tablas: _tablas, consulta: () => obtener(filtro));

  @override
  Future<List<Transaccion>> obtener([
    FiltroTransacciones filtro = const FiltroTransacciones(),
  ]) async =>
      (await _fuente.consultar(filtro))
          .map(TransaccionMapper.desdeFila)
          .toList();

  @override
  Future<Transaccion?> obtenerPorId(int id) async {
    final fila = await _fuente.obtenerPorId(id);
    return fila == null ? null : TransaccionMapper.desdeFila(fila);
  }

  @override
  Future<Transaccion> guardar(Transaccion transaccion) async {
    final fila = TransaccionMapper.aFila(transaccion);
    final id = transaccion.id;
    final Transaccion guardada;
    if (id == null) {
      guardada = transaccion.copyWith(id: await _fuente.insertar(fila));
    } else {
      if (await _fuente.actualizar(id, fila) == 0) {
        throw EntidadNoEncontradaException('Transaccion', id);
      }
      guardada = transaccion;
    }
    _notificador.notificar(_tablas);
    return guardada;
  }

  @override
  Future<void> eliminar(int id) async {
    final borradas = await _fuente.enTransaccion((fuente) async {
      final fila = await fuente.obtenerPorId(id);
      if (fila == null) return 0;
      final grupo = fila[EsquemaBD.trxGrupoDiferidoId] as String?;
      return grupo == null ? fuente.eliminar(id) : fuente.eliminarGrupo(grupo);
    });
    if (borradas > 0) _notificador.notificar(_tablas);
  }

  @override
  Future<List<Transaccion>> reemplazar({
    Transaccion? anterior,
    required List<Transaccion> nuevas,
  }) async {
    final guardadas = await _fuente.enTransaccion((fuente) async {
      final previo = anterior;
      if (previo != null) {
        final grupo = previo.grupoDiferidoId;
        final borradas = grupo != null
            ? await fuente.eliminarGrupo(grupo)
            : previo.id == null
            ? 0
            : await fuente.eliminar(previo.id!);
        if (borradas == 0) {
          throw EntidadNoEncontradaException('Transaccion', previo.id ?? 0);
        }
      }
      return [
        for (final t in nuevas)
          t.copyWith(id: await fuente.insertar(TransaccionMapper.aFila(t))),
      ];
    });
    _notificador.notificar(_tablas);
    return guardadas;
  }

  @override
  Future<List<Transaccion>> obtenerGrupo(String grupoDiferidoId) async =>
      (await _fuente.consultarGrupo(grupoDiferidoId))
          .map(TransaccionMapper.desdeFila)
          .toList();

  @override
  Stream<List<TotalMovimientos>> observarTotales() =>
      _notificador.observar(tablas: _tablas, consulta: obtenerTotales);

  @override
  Future<List<TotalMovimientos>> obtenerTotales() async =>
      (await _fuente.totales()).map(TransaccionMapper.totalDesdeFila).toList();
}
