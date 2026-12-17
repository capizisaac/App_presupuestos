import '../entities/plantilla_gasto.dart';

/// Contrato de persistencia de plantillas de gastos recurrentes.
abstract interface class PlantillaGastoRepository {
  Stream<List<PlantillaGasto>> observarTodas();

  Future<List<PlantillaGasto>> obtenerTodas();

  Future<PlantillaGasto?> obtenerPorId(int id);

  /// Inserta (si `id == null`) o actualiza. Devuelve la entidad con su id.
  Future<PlantillaGasto> guardar(PlantillaGasto plantilla);

  /// Elimina la plantilla. Los gastos ya generados desde ella se conservan.
  Future<void> eliminar(int id);
}
