import '../entities/tarjeta_credito.dart';

/// Contrato de persistencia de tarjetas de crédito.
abstract interface class TarjetaCreditoRepository {
  /// Emite al suscribirse y tras cada cambio.
  Stream<List<TarjetaCredito>> observarTodas();

  Future<List<TarjetaCredito>> obtenerTodas();

  Future<TarjetaCredito?> obtenerPorId(int id);

  /// Inserta (si `id == null`) o actualiza. Devuelve la entidad con su id.
  Future<TarjetaCredito> guardar(TarjetaCredito tarjeta);

  /// Compras, cuotas y pagos registrados con la tarjeta.
  Future<int> contarMovimientos(int id);

  /// Elimina la tarjeta. Si tiene movimientos lanza `ValidacionException`,
  /// salvo con [conMovimientos]: entonces borra también sus compras, cuotas
  /// y pagos (las barras y el efectivo se recalculan sin ellos).
  Future<void> eliminar(int id, {bool conMovimientos = false});
}
