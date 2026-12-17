import 'dart:math' as math;

import '../exceptions/validacion_exception.dart';
import '../utils/fechas.dart';
import '../utils/montos.dart';
import '../value_objects/movimiento_contable.dart';

/// Tarjeta de crédito del usuario.
///
/// No guarda su deuda: se calcula siempre a partir de los movimientos
/// ([calcularDeudaActual]), igual que los topes de las categorías.
class TarjetaCredito {
  TarjetaCredito({
    this.id,
    required String nombre,
    double? cupoTotal,
    required this.diaCorte,
    required this.diaPago,
    String colorHex = colorPorDefecto,
  }) : nombre = nombre.trim(),
       cupoTotal = cupoTotal != null && cupoTotal.isFinite
           ? redondearACentavos(cupoTotal)
           : cupoTotal,
       colorHex = colorHex.trim().toUpperCase() {
    if (this.nombre.isEmpty) {
      throw const ValidacionException(
        'El nombre de la tarjeta no puede estar vacío.',
      );
    }
    final cupo = this.cupoTotal;
    if (cupo != null && (!cupo.isFinite || cupo <= 0)) {
      throw ValidacionException(
        'El cupo debe ser mayor a \$0.00 (recibido: $cupoTotal).',
      );
    }
    for (final (nombreDia, dia) in [('corte', diaCorte), ('pago', diaPago)]) {
      if (dia < 1 || dia > 31) {
        throw ValidacionException(
          'El día de $nombreDia debe estar entre 1 y 31 (recibido: $dia).',
        );
      }
    }
    if (!RegExp(r'^#[0-9A-F]{6}$').hasMatch(this.colorHex)) {
      throw ValidacionException(
        'El color debe tener la forma #RRGGBB (recibido: $colorHex).',
      );
    }
  }

  static const String colorPorDefecto = '#4F46E5';

  final int? id;

  /// Ej.: "Visa Banco Pichincha", "Diners".
  final String nombre;

  /// Cupo aprobado; `null` si el usuario no lo indicó.
  final double? cupoTotal;

  /// Día del mes en que el banco cierra el estado de cuenta (1-31).
  final int diaCorte;

  /// Día del mes en que vence el pago (1-31). En meses más cortos se toma
  /// el último día.
  final int diaPago;

  /// Color de la tarjeta en la app, `#RRGGBB`.
  final String colorHex;

  /// Color como entero ARGB opaco, listo para `Color(...)`.
  int get colorArgb => int.parse('FF${colorHex.substring(1)}', radix: 16);

  /// Deuda pendiente: compras con esta tarjeta (corrientes y **todas** las
  /// cuotas de los diferidos, desde el día de la compra) menos los pagos.
  ///
  /// Negativa si se pagó de más (saldo a favor).
  double calcularDeudaActual(Iterable<MovimientoContable> movimientos) {
    final propio = id;
    if (propio == null) return 0;
    return redondearACentavos(
      movimientos
          .where((m) => m.tarjetaId == propio)
          .fold(0.0, (suma, m) => suma + m.impactoDeuda),
    );
  }

  /// Porcentaje del cupo usado por [deudaActual] (puede pasar de 100), o
  /// `null` si la tarjeta no tiene cupo registrado.
  double? calcularPorcentajeUsoCupo(double deudaActual) {
    final cupo = cupoTotal;
    if (cupo == null) return null;
    return math.max(0.0, deudaActual) / cupo * 100;
  }

  /// Cupo aún disponible (negativo si se sobrepasó), o `null` sin cupo.
  double? calcularCupoDisponible(double deudaActual) {
    final cupo = cupoTotal;
    if (cupo == null) return null;
    return redondearACentavos(cupo - math.max(0.0, deudaActual));
  }

  /// Próxima fecha de pago (medianoche) a partir del día de [desde],
  /// incluido.
  DateTime proximaFechaPago(DateTime desde) {
    final hoy = inicioDelDia(desde);
    final esteMes = fechaConDia(hoy.year, hoy.month, diaPago);
    return esteMes.isBefore(hoy)
        ? fechaConDia(hoy.year, hoy.month + 1, diaPago)
        : esteMes;
  }

  TarjetaCredito copyWith({
    int? id,
    String? nombre,
    double? cupoTotal,
    bool limpiarCupo = false,
    int? diaCorte,
    int? diaPago,
    String? colorHex,
  }) => TarjetaCredito(
    id: id ?? this.id,
    nombre: nombre ?? this.nombre,
    cupoTotal: limpiarCupo ? null : cupoTotal ?? this.cupoTotal,
    diaCorte: diaCorte ?? this.diaCorte,
    diaPago: diaPago ?? this.diaPago,
    colorHex: colorHex ?? this.colorHex,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TarjetaCredito &&
          other.id == id &&
          other.nombre == nombre &&
          other.cupoTotal == cupoTotal &&
          other.diaCorte == diaCorte &&
          other.diaPago == diaPago &&
          other.colorHex == colorHex;

  @override
  int get hashCode =>
      Object.hash(id, nombre, cupoTotal, diaCorte, diaPago, colorHex);

  @override
  String toString() =>
      'TarjetaCredito(id: $id, $nombre, corte: $diaCorte, pago: $diaPago)';
}
