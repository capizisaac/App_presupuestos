import '../entities/transaccion.dart';
import '../utils/montos.dart';

/// Lo mínimo que necesitan las reglas contables de un movimiento.
///
/// Lo implementan [Transaccion] (un movimiento) y [TotalMovimientos] (la suma
/// de muchos movimientos iguales, calculada por la base de datos). Así la
/// regla de "qué afecta a qué" vive en un solo sitio: [ReglasContables].
abstract interface class MovimientoContable {
  TipoTransaccion get tipo;
  MetodoPago get metodoPago;
  int? get tarjetaId;

  /// Monto positivo en dólares.
  double get monto;
}

/// Reglas contables (cero doble conteo):
///
/// | Movimiento               | Efectivo | Deuda TC | Presupuesto (barras) |
/// |--------------------------|----------|----------|----------------------|
/// | Ingreso                  | +        |          | (es la base)         |
/// | Gasto en efectivo        | −        |          | +                    |
/// | Gasto con tarjeta        |          | +        | + (en su mes)        |
/// | Pago de tarjeta          | −        | −        |                      |
///
/// Una compra diferida se guarda como N cuotas (una por mes): la deuda suma
/// todas desde el día de la compra y cada barra solo la cuota de su mes.
extension ReglasContables on MovimientoContable {
  /// Cambio en el efectivo disponible.
  double get impactoEfectivo => switch (tipo) {
    TipoTransaccion.ingreso => monto,
    TipoTransaccion.gasto => metodoPago == MetodoPago.efectivo ? -monto : 0,
    TipoTransaccion.pagoTarjeta => -monto,
  };

  /// Cambio en la deuda de la tarjeta [tarjetaId].
  double get impactoDeuda => switch (tipo) {
    TipoTransaccion.ingreso => 0,
    TipoTransaccion.gasto =>
      metodoPago == MetodoPago.tarjetaCredito ? monto : 0,
    TipoTransaccion.pagoTarjeta => -monto,
  };

  /// Lo que suma a las barras de presupuesto (categoría y gasto total) del
  /// periodo en que cae el movimiento. Un pago de tarjeta nunca suma: el
  /// gasto ya se contó al comprar.
  double get impactoPresupuesto => tipo == TipoTransaccion.gasto ? monto : 0;
}

/// Suma de los movimientos que comparten tipo, método y tarjeta.
class TotalMovimientos implements MovimientoContable {
  TotalMovimientos({
    required this.tipo,
    required this.metodoPago,
    required this.tarjetaId,
    required double monto,
  }) : monto = redondearACentavos(monto);

  @override
  final TipoTransaccion tipo;
  @override
  final MetodoPago metodoPago;
  @override
  final int? tarjetaId;
  @override
  final double monto;

  @override
  bool operator ==(Object other) =>
      other is TotalMovimientos &&
      other.tipo == tipo &&
      other.metodoPago == metodoPago &&
      other.tarjetaId == tarjetaId &&
      other.monto == monto;

  @override
  int get hashCode => Object.hash(tipo, metodoPago, tarjetaId, monto);

  @override
  String toString() =>
      'TotalMovimientos(${tipo.name}, ${metodoPago.name}, '
      'tarjeta: $tarjetaId, \$$monto)';
}
