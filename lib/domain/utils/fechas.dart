/// Utilidades puras de calendario.
library;

int diasDelMes(int anio, int mes) => DateTime(anio, mes + 1, 0).day;

/// El día [dia] del mes indicado; si el mes es más corto, su último día
/// (día 31 en febrero → 28 o 29).
DateTime fechaConDia(int anio, int mes, int dia) {
  final normalizado = DateTime(anio, mes);
  final ultimo = diasDelMes(normalizado.year, normalizado.month);
  return DateTime(
    normalizado.year,
    normalizado.month,
    dia > ultimo ? ultimo : dia,
  );
}

/// [fecha] + [meses], conservando la hora y ajustando el día a fin de mes
/// (31 de enero + 1 mes → 28/29 de febrero).
DateTime sumarMeses(DateTime fecha, int meses) {
  final dia = fechaConDia(fecha.year, fecha.month + meses, fecha.day);
  return DateTime(
    dia.year,
    dia.month,
    dia.day,
    fecha.hour,
    fecha.minute,
    fecha.second,
    fecha.millisecond,
    fecha.microsecond,
  );
}

/// Medianoche del día de [fecha].
DateTime inicioDelDia(DateTime fecha) =>
    DateTime(fecha.year, fecha.month, fecha.day);

/// Medianoche del día siguiente a [fecha] (límite exclusivo de "hoy").
DateTime inicioDelDiaSiguiente(DateTime fecha) =>
    DateTime(fecha.year, fecha.month, fecha.day + 1);

/// Días de calendario entre las fechas de [desde] y [hasta] (negativo si
/// [hasta] es anterior). Ignora la hora y el horario de verano.
int diasEntre(DateTime desde, DateTime hasta) => DateTime.utc(
  hasta.year,
  hasta.month,
  hasta.day,
).difference(DateTime.utc(desde.year, desde.month, desde.day)).inDays;
