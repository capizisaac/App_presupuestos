import 'dart:math' as math;

import '../entities/tarjeta_credito.dart';
import '../utils/fechas.dart';
import '../utils/montos.dart';
import '../value_objects/movimiento_contable.dart';

/// Posición actual del usuario (acumulada, no del mes).
class SaldosActuales {
  const SaldosActuales({
    required this.efectivoDisponible,
    required this.deudaPorTarjeta,
  });

  static const vacio = SaldosActuales(
    efectivoDisponible: 0,
    deudaPorTarjeta: {},
  );

  /// Todos los ingresos menos los gastos en efectivo y los pagos de tarjeta.
  final double efectivoDisponible;

  /// Deuda de cada tarjeta (`id → deuda`). Negativa = saldo a favor.
  final Map<int, double> deudaPorTarjeta;

  double deudaDe(int? tarjetaId) => deudaPorTarjeta[tarjetaId] ?? 0;

  /// Lo que se debe a las tarjetas (sin restar saldos a favor de otras).
  double get deudaTotal => redondearACentavos(
    deudaPorTarjeta.values.fold(0.0, (s, d) => s + math.max(0.0, d)),
  );

  /// Dinero pagado de más a alguna tarjeta.
  double get saldoAFavorTotal => redondearACentavos(
    deudaPorTarjeta.values.fold(0.0, (s, d) => s + math.max(0.0, -d)),
  );

  /// `efectivo − deuda de tarjetas` (+ saldos a favor). Pagar una tarjeta no
  /// lo cambia: solo mueve dinero del efectivo a la deuda.
  double get balanceNetoReal =>
      redondearACentavos(efectivoDisponible - deudaTotal + saldoAFavorTotal);

  bool get enDeficit => balanceNetoReal < 0;
}

/// Calcula [SaldosActuales] con las reglas de [ReglasContables].
class CalculadoraSaldos {
  const CalculadoraSaldos();

  /// [movimientos] puede ser el historial completo o sus totales agrupados
  /// ([TotalMovimientos]); el resultado es el mismo.
  SaldosActuales calcular(Iterable<MovimientoContable> movimientos) {
    var efectivo = 0.0;
    final deudas = <int, double>{};
    for (final m in movimientos) {
      efectivo += m.impactoEfectivo;
      final tarjeta = m.tarjetaId;
      if (tarjeta != null && m.impactoDeuda != 0) {
        deudas[tarjeta] = (deudas[tarjeta] ?? 0) + m.impactoDeuda;
      }
    }
    return SaldosActuales(
      efectivoDisponible: redondearACentavos(efectivo),
      deudaPorTarjeta: Map.unmodifiable({
        for (final e in deudas.entries) e.key: redondearACentavos(e.value),
      }),
    );
  }
}

/// Recordatorio de pago de una tarjeta con deuda.
class AvisoPago {
  const AvisoPago({
    required this.tarjeta,
    required this.fechaPago,
    required this.diasRestantes,
    required this.deuda,
  });

  final TarjetaCredito tarjeta;

  /// Medianoche del día de pago.
  final DateTime fechaPago;

  /// 0 = vence hoy.
  final int diasRestantes;
  final double deuda;

  /// Id de la notificación del sistema (no choca con los de categorías).
  static int idNotificacion(int tarjetaId) => 1000000 + tarjetaId;
}

/// Reglas del recordatorio de pago: avisar cuando falten
/// [diasAnticipacion] días para el día de pago y la tarjeta tenga deuda.
class PlanificadorAvisosPago {
  const PlanificadorAvisosPago();

  static const int diasAnticipacion = 3;

  /// Hora del día en que sale la notificación del sistema.
  static const int horaAviso = 9;

  /// Aviso para mostrar dentro de la app: deuda > $0.00 y faltan entre 0 y
  /// [diasAnticipacion] días para el pago. `null` si no corresponde.
  AvisoPago? avisoVigente(
    TarjetaCredito tarjeta,
    double deuda,
    DateTime ahora,
  ) {
    if (deuda <= 0) return null;
    final pago = tarjeta.proximaFechaPago(ahora);
    final dias = _diasEntre(inicioDelDia(ahora), pago);
    if (dias > diasAnticipacion) return null;
    return AvisoPago(
      tarjeta: tarjeta,
      fechaPago: pago,
      diasRestantes: dias,
      deuda: deuda,
    );
  }

  /// Próximo instante (posterior a [ahora]) para la notificación del sistema:
  /// [diasAnticipacion] días antes del pago, a las [horaAviso]. `null` si la
  /// tarjeta no tiene deuda.
  DateTime? proximoRecordatorio(
    TarjetaCredito tarjeta,
    double deuda,
    DateTime ahora,
  ) {
    if (deuda <= 0) return null;
    var pago = tarjeta.proximaFechaPago(ahora);
    for (var intento = 0; intento < 3; intento++) {
      final aviso = DateTime(
        pago.year,
        pago.month,
        pago.day - diasAnticipacion,
        horaAviso,
      );
      if (aviso.isAfter(ahora)) return aviso;
      pago = tarjeta.proximaFechaPago(pago.add(const Duration(days: 1)));
    }
    return null;
  }

  /// Días de calendario entre dos medianoches (sin errores por horario de
  /// verano).
  static int _diasEntre(DateTime desde, DateTime hasta) => DateTime.utc(
    hasta.year,
    hasta.month,
    hasta.day,
  ).difference(DateTime.utc(desde.year, desde.month, desde.day)).inDays;
}
