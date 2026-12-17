/// Intervalo de tiempo semiabierto `[inicio, fin)` sobre el que se evalúa
/// el presupuesto (por defecto, un mes calendario).
class PeriodoPresupuesto {
  PeriodoPresupuesto({required this.inicio, required this.fin}) {
    if (!fin.isAfter(inicio)) {
      throw ArgumentError('El fin del periodo debe ser posterior al inicio.');
    }
  }

  /// Mes calendario que contiene a [referencia].
  factory PeriodoPresupuesto.mesDe(DateTime referencia) => PeriodoPresupuesto(
    inicio: DateTime(referencia.year, referencia.month),
    fin: DateTime(referencia.year, referencia.month + 1),
  );

  /// Mes calendario actual.
  factory PeriodoPresupuesto.mesActual() =>
      PeriodoPresupuesto.mesDe(DateTime.now());

  /// Inicio inclusivo.
  final DateTime inicio;

  /// Fin exclusivo.
  final DateTime fin;

  bool contiene(DateTime fecha) =>
      !fecha.isBefore(inicio) && fecha.isBefore(fin);

  PeriodoPresupuesto get anterior =>
      PeriodoPresupuesto.mesDe(DateTime(inicio.year, inicio.month - 1));

  PeriodoPresupuesto get siguiente => PeriodoPresupuesto.mesDe(fin);

  @override
  bool operator ==(Object other) =>
      other is PeriodoPresupuesto && other.inicio == inicio && other.fin == fin;

  @override
  int get hashCode => Object.hash(inicio, fin);

  @override
  String toString() => 'PeriodoPresupuesto($inicio → $fin)';
}
