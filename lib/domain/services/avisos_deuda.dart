import '../entities/deuda.dart';
import '../utils/fechas.dart';

/// Por qué se avisa de una deuda.
enum MotivoAvisoDeuda {
  /// Se acerca el día de pago mensual.
  pagoMensual,

  /// Se acerca (o ya pasó) la fecha máxima para terminar de pagar.
  fechaLimite,
}

/// Recordatorio de una deuda con saldo pendiente.
class AvisoDeuda {
  const AvisoDeuda({
    required this.deuda,
    required this.motivo,
    required this.fecha,
    required this.diasRestantes,
    required this.saldo,
  });

  final Deuda deuda;
  final MotivoAvisoDeuda motivo;

  /// Medianoche del día de pago o de la fecha máxima.
  final DateTime fecha;

  /// 0 = hoy; negativo = la fecha máxima ya pasó.
  final int diasRestantes;
  final double saldo;

  bool get vencida => diasRestantes < 0;

  /// Id de la notificación del sistema (no choca con categorías ni
  /// tarjetas).
  static int idNotificacion(int deudaId) => 2000000 + deudaId;
}

/// Notificación del sistema que hay que programar para una deuda.
class RecordatorioDeuda {
  const RecordatorioDeuda({
    required this.cuando,
    required this.motivo,
    required this.fecha,
  });

  /// Instante en que sale la notificación.
  final DateTime cuando;
  final MotivoAvisoDeuda motivo;

  /// Día de pago o fecha máxima al que se refiere.
  final DateTime fecha;
}

/// Reglas de los recordatorios de una deuda con saldo:
/// * pago mensual: [diasAnticipacionPago] días antes de su día de pago;
/// * fecha máxima: desde [diasAnticipacionLimite] días antes, y sigue
///   avisando dentro de la app después de vencida.
class PlanificadorAvisosDeuda {
  const PlanificadorAvisosDeuda();

  static const int diasAnticipacionPago = 3;
  static const int diasAnticipacionLimite = 7;

  /// Hora del día en que sale la notificación del sistema.
  static const int horaAviso = 9;

  /// Aviso para mostrar en el Inicio, o `null` si no corresponde. Si hay dos
  /// motivos, gana el más cercano (la fecha máxima en caso de empate).
  AvisoDeuda? avisoVigente(Deuda deuda, double saldo, DateTime ahora) {
    if (saldo <= 0) return null;
    final hoy = inicioDelDia(ahora);
    AvisoDeuda? porLimite;
    final limite = deuda.fechaLimite;
    if (limite != null) {
      final dias = diasEntre(hoy, limite);
      if (dias <= diasAnticipacionLimite) {
        porLimite = AvisoDeuda(
          deuda: deuda,
          motivo: MotivoAvisoDeuda.fechaLimite,
          fecha: limite,
          diasRestantes: dias,
          saldo: saldo,
        );
      }
    }
    AvisoDeuda? porPago;
    final pago = deuda.proximaFechaPago(ahora);
    if (pago != null) {
      final dias = diasEntre(hoy, pago);
      if (dias <= diasAnticipacionPago) {
        porPago = AvisoDeuda(
          deuda: deuda,
          motivo: MotivoAvisoDeuda.pagoMensual,
          fecha: pago,
          diasRestantes: dias,
          saldo: saldo,
        );
      }
    }
    if (porLimite == null) return porPago;
    if (porPago == null) return porLimite;
    return porPago.diasRestantes < porLimite.diasRestantes
        ? porPago
        : porLimite;
  }

  /// Próxima notificación del sistema (posterior a [ahora]), o `null` si la
  /// deuda está pagada o no tiene fechas por recordar.
  RecordatorioDeuda? proximoRecordatorio(
    Deuda deuda,
    double saldo,
    DateTime ahora,
  ) {
    if (saldo <= 0) return null;
    final candidatos = <RecordatorioDeuda>[];

    var pago = deuda.proximaFechaPago(ahora);
    for (var intento = 0; pago != null && intento < 3; intento++) {
      final cuando = _aLaHora(pago, -diasAnticipacionPago);
      if (cuando.isAfter(ahora)) {
        candidatos.add(
          RecordatorioDeuda(
            cuando: cuando,
            motivo: MotivoAvisoDeuda.pagoMensual,
            fecha: pago,
          ),
        );
        break;
      }
      pago = deuda.proximaFechaPago(pago.add(const Duration(days: 1)));
    }

    final limite = deuda.fechaLimite;
    if (limite != null) {
      // Una semana antes y, si ya pasó, el mismo día.
      for (final dias in const [-diasAnticipacionLimite, 0]) {
        final cuando = _aLaHora(limite, dias);
        if (cuando.isAfter(ahora)) {
          candidatos.add(
            RecordatorioDeuda(
              cuando: cuando,
              motivo: MotivoAvisoDeuda.fechaLimite,
              fecha: limite,
            ),
          );
          break;
        }
      }
    }

    if (candidatos.isEmpty) return null;
    candidatos.sort((a, b) => a.cuando.compareTo(b.cuando));
    return candidatos.first;
  }

  static DateTime _aLaHora(DateTime dia, int desplazamiento) =>
      DateTime(dia.year, dia.month, dia.day + desplazamiento, horaAviso);
}
