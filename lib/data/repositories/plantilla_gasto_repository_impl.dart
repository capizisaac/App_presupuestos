import '../../domain/domain.dart';
import '../datasources/local/esquema_bd.dart';
import '../datasources/local/notificador_cambios.dart';
import '../datasources/local/plantilla_gasto_local_datasource.dart';
import '../mappers/mappers.dart';

/// Repositorio SQLite de plantillas de gasto recurrente con streams reactivos.
class PlantillaGastoRepositoryImpl implements PlantillaGastoRepository {
  PlantillaGastoRepositoryImpl(this._fuente, this._notificador);

  final PlantillaGastoLocalDataSource _fuente;
  final NotificadorCambios _notificador;

  static const _tablas = {EsquemaBD.tablaPlantillas};

  /// Eliminar una plantilla desvincula (SET NULL) los gastos generados.
  static const _tablasAfectadasAlEliminar = {
    EsquemaBD.tablaPlantillas,
    EsquemaBD.tablaTransacciones,
  };

  @override
  Stream<List<PlantillaGasto>> observarTodas() =>
      _notificador.observar(tablas: _tablas, consulta: obtenerTodas);

  @override
  Future<List<PlantillaGasto>> obtenerTodas() async =>
      (await _fuente.obtenerTodas())
          .map(PlantillaGastoMapper.desdeFila)
          .toList();

  @override
  Future<PlantillaGasto?> obtenerPorId(int id) async {
    final fila = await _fuente.obtenerPorId(id);
    return fila == null ? null : PlantillaGastoMapper.desdeFila(fila);
  }

  @override
  Future<PlantillaGasto> guardar(PlantillaGasto plantilla) async {
    final fila = PlantillaGastoMapper.aFila(plantilla);
    final id = plantilla.id;
    final PlantillaGasto guardada;
    if (id == null) {
      guardada = plantilla.copyWith(id: await _fuente.insertar(fila));
    } else {
      if (await _fuente.actualizar(id, fila) == 0) {
        throw EntidadNoEncontradaException('PlantillaGasto', id);
      }
      guardada = plantilla;
    }
    _notificador.notificar(_tablas);
    return guardada;
  }

  @override
  Future<void> eliminar(int id) async {
    if (await _fuente.eliminar(id) > 0) {
      _notificador.notificar(_tablasAfectadasAlEliminar);
    }
  }
}
