import '../../domain/domain.dart';
import '../datasources/local/configuracion_local_datasource.dart';
import '../datasources/local/esquema_bd.dart';
import '../datasources/local/notificador_cambios.dart';
import '../mappers/mappers.dart';

/// Repositorio SQLite de la configuración del presupuesto (registro único).
class ConfiguracionRepositoryImpl implements ConfiguracionRepository {
  ConfiguracionRepositoryImpl(this._fuente, this._notificador);

  final ConfiguracionLocalDataSource _fuente;
  final NotificadorCambios _notificador;

  static const _tablas = {EsquemaBD.tablaConfiguracion};

  @override
  Stream<ConfiguracionPresupuesto> observar() =>
      _notificador.observar(tablas: _tablas, consulta: obtener);

  @override
  Future<ConfiguracionPresupuesto> obtener() async {
    final fila = await _fuente.obtener();
    return fila == null
        ? ConfiguracionPresupuesto.porDefecto()
        : ConfiguracionMapper.desdeFila(fila);
  }

  @override
  Future<void> guardar(ConfiguracionPresupuesto configuracion) async {
    await _fuente.guardar(ConfiguracionMapper.aFila(configuracion));
    _notificador.notificar(_tablas);
  }
}
