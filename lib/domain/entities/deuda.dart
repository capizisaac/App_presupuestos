import '../exceptions/validacion_exception.dart';
import '../utils/fechas.dart';
import '../utils/montos.dart';
import '../value_objects/movimiento_contable.dart';

/// A quién se le debe.
enum TipoAcreedor { banco, persona }

/// Dinero que el usuario le debe a un banco o a una persona (un préstamo),
/// distinto de una tarjeta de crédito.
///
/// Igual que una tarjeta, **no guarda su saldo**: se calcula siempre a partir
/// de sus movimientos ([calcularSaldo]): préstamos recibidos y aumentos la
/// suben, los abonos la bajan.
class Deuda {
  Deuda({
    this.id,
    required String nombre,
    this.acreedor = TipoAcreedor.persona,
    this.diaPago,
    double? cuotaMensual,
    DateTime? fechaLimite,
  }) : nombre = nombre.trim(),
       cuotaMensual = cuotaMensual != null && cuotaMensual.isFinite
           ? redondearACentavos(cuotaMensual)
           : cuotaMensual,
       fechaLimite = fechaLimite == null ? null : inicioDelDia(fechaLimite) {
    if (this.nombre.isEmpty) {
      throw const ValidacionException('Indica a quién le debes.');
    }
    final dia = diaPago;
    if (dia != null && (dia < 1 || dia > 31)) {
      throw ValidacionException(
        'El día de pago debe estar entre 1 y 31 (recibido: $dia).',
      );
    }
    final cuota = this.cuotaMensual;
    if (cuota != null && (!cuota.isFinite || cuota <= 0)) {
      throw ValidacionException(
        'La cuota debe ser mayor a \$0.00 (recibido: $cuotaMensual).',
      );
    }
  }

  final int? id;

  /// Ej.: "Préstamo Banco Pichincha", "Tío Juan".
  final String nombre;
  final TipoAcreedor acreedor;

  /// Día del mes en que se suele abonar (1-31), para el recordatorio.
  /// `null` = sin pagos mensuales (típico con personas).
  final int? diaPago;

  /// Valor que se abona cada mes, si es fijo. Solo sirve de sugerencia al
  /// abonar: la app no lo descuenta por su cuenta.
  final double? cuotaMensual;

  /// Fecha máxima para terminar de pagar (medianoche), si se acordó una.
  final DateTime? fechaLimite;

  bool get esDeBanco => acreedor == TipoAcreedor.banco;

  /// Lo que falta por pagar: préstamos y aumentos menos abonos. Negativo si
  /// se abonó de más.
  double calcularSaldo(Iterable<MovimientoContable> movimientos) {
    final propio = id;
    if (propio == null) return 0;
    return redondearACentavos(
      movimientos
          .where((m) => m.deudaId == propio)
          .fold(0.0, (suma, m) => suma + m.impactoDeudaPersonal),
    );
  }

  /// Próxima fecha de pago mensual (medianoche) desde el día de [desde],
  /// incluido; `null` si la deuda no tiene día de pago. En meses más cortos
  /// se toma el último día.
  DateTime? proximaFechaPago(DateTime desde) {
    final dia = diaPago;
    if (dia == null) return null;
    final hoy = inicioDelDia(desde);
    final esteMes = fechaConDia(hoy.year, hoy.month, dia);
    return esteMes.isBefore(hoy)
        ? fechaConDia(hoy.year, hoy.month + 1, dia)
        : esteMes;
  }

  /// Días que faltan para [fechaLimite] (0 = hoy, negativo = ya pasó), o
  /// `null` si no tiene.
  int? diasHastaLimite(DateTime ahora) {
    final limite = fechaLimite;
    return limite == null ? null : diasEntre(ahora, limite);
  }

  Deuda copyWith({
    int? id,
    String? nombre,
    TipoAcreedor? acreedor,
    int? diaPago,
    bool limpiarDiaPago = false,
    double? cuotaMensual,
    bool limpiarCuota = false,
    DateTime? fechaLimite,
    bool limpiarFechaLimite = false,
  }) => Deuda(
    id: id ?? this.id,
    nombre: nombre ?? this.nombre,
    acreedor: acreedor ?? this.acreedor,
    diaPago: limpiarDiaPago ? null : diaPago ?? this.diaPago,
    cuotaMensual: limpiarCuota ? null : cuotaMensual ?? this.cuotaMensual,
    fechaLimite: limpiarFechaLimite ? null : fechaLimite ?? this.fechaLimite,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Deuda &&
          other.id == id &&
          other.nombre == nombre &&
          other.acreedor == acreedor &&
          other.diaPago == diaPago &&
          other.cuotaMensual == cuotaMensual &&
          other.fechaLimite == fechaLimite;

  @override
  int get hashCode =>
      Object.hash(id, nombre, acreedor, diaPago, cuotaMensual, fechaLimite);

  @override
  String toString() =>
      'Deuda(id: $id, $nombre, ${acreedor.name}'
      '${diaPago == null ? '' : ', pago: $diaPago'}'
      '${fechaLimite == null ? '' : ', límite: $fechaLimite'})';
}
