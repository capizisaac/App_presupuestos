import '../entities/categoria.dart';

/// Contrato de persistencia de categorías.
///
/// Los métodos `observar*` devuelven streams reactivos (patrón Observador):
/// emiten el estado actual al suscribirse y vuelven a emitir tras cualquier
/// inserción, edición o eliminación.
abstract interface class CategoriaRepository {
  Stream<List<Categoria>> observarTodas();

  Future<List<Categoria>> obtenerTodas();

  Future<Categoria?> obtenerPorId(int id);

  /// Inserta (si `id == null`) o actualiza. Devuelve la entidad con su id.
  Future<Categoria> guardar(Categoria categoria);

  /// Elimina la categoría. Las transacciones y plantillas asociadas quedan
  /// como "Sin categoría" (no se borran).
  Future<void> eliminar(int id);
}
