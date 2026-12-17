import '../entities/deuda.dart';

/// Contrato de persistencia de deudas (préstamos con bancos o personas).
abstract interface class DeudaRepository {
  /// Emite al suscribirse y tras cada cambio.
  Stream<List<Deuda>> observarTodas();

  Future<List<Deuda>> obtenerTodas();

  Future<Deuda?> obtenerPorId(int id);

  /// Registra una deuda nueva con lo que se debe ([monto]), en una sola
  /// operación: o se guardan ambos o nada.
  ///
  /// Con [recibidoEnEfectivo] el monto se registra como préstamo recibido (se
  /// suma al efectivo); si no, como una deuda que ya se tenía (solo deuda).
  Future<Deuda> crear(
    Deuda deuda, {
    required double monto,
    required bool recibidoEnEfectivo,
    required DateTime fecha,
  });

  /// Actualiza los datos de una deuda existente (no su saldo).
  Future<Deuda> guardar(Deuda deuda);

  /// Préstamos, aumentos y abonos registrados en la deuda.
  Future<int> contarMovimientos(int id);

  /// Elimina la deuda. Si tiene movimientos lanza `ValidacionException`,
  /// salvo con [conMovimientos]: entonces los borra también (el efectivo se
  /// recalcula sin ellos).
  Future<void> eliminar(int id, {bool conMovimientos = false});
}
