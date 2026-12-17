import '../entities/transaccion.dart';
import '../value_objects/filtro_transacciones.dart';
import '../value_objects/movimiento_contable.dart';

/// Contrato de persistencia de transacciones (ingresos, gastos y pagos de
/// tarjeta).
///
/// Los resultados se ordenan del más reciente al más antiguo.
abstract interface class TransaccionRepository {
  /// Stream reactivo de transacciones que cumplen [filtro]. Emite al
  /// suscribirse y tras cada cambio en transacciones o categorías.
  Stream<List<Transaccion>> observar([
    FiltroTransacciones filtro = const FiltroTransacciones(),
  ]);

  Future<List<Transaccion>> obtener([
    FiltroTransacciones filtro = const FiltroTransacciones(),
  ]);

  Future<Transaccion?> obtenerPorId(int id);

  /// Inserta (si `id == null`) o actualiza. Devuelve la entidad con su id.
  /// Para crear o cambiar una compra diferida usa [reemplazar].
  Future<Transaccion> guardar(Transaccion transaccion);

  /// Elimina el movimiento. Si es una cuota, elimina **la compra completa**
  /// (todas sus cuotas), para no dejar planes a medias.
  Future<void> eliminar(int id);

  /// En una sola operación atómica, borra [anterior] (con todo su grupo si es
  /// una cuota) e inserta [nuevas]. Sirve para registrar un diferido, editarlo
  /// o convertir un gasto corriente en diferido y viceversa.
  Future<List<Transaccion>> reemplazar({
    Transaccion? anterior,
    required List<Transaccion> nuevas,
  });

  /// Cuotas de una compra diferida, de la 1 a la última.
  Future<List<Transaccion>> obtenerGrupo(String grupoDiferidoId);

  /// Totales de todo el historial agrupados por tipo, método y tarjeta, para
  /// calcular efectivo y deudas sin leer cada movimiento. Emite al
  /// suscribirse y tras cada cambio.
  Stream<List<TotalMovimientos>> observarTotales();

  Future<List<TotalMovimientos>> obtenerTotales();
}
