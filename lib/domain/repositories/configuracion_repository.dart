import '../entities/configuracion_presupuesto.dart';

/// Contrato de persistencia de la configuración del presupuesto (registro único).
abstract interface class ConfiguracionRepository {
  /// Emite la configuración actual al suscribirse y tras cada cambio.
  Stream<ConfiguracionPresupuesto> observar();

  Future<ConfiguracionPresupuesto> obtener();

  Future<void> guardar(ConfiguracionPresupuesto configuracion);
}
