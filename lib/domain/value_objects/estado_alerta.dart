/// Estado de consumo de un presupuesto (por categoría o total).
///
/// * [normal]: consumo por debajo del 80 % del límite.
/// * [advertencia]: consumo entre el 80 % y el 100 % (inclusive) del límite.
///   La barra se pinta en ámbar.
/// * [exceso]: el consumo **supera** el 100 % del límite. Dispara el triple
///   sistema de alerta (push local, banner interno y barra en rojo).
enum EstadoAlerta {
  normal,
  advertencia,
  exceso;

  /// Fracción del límite a partir de la cual se advierte (80 %).
  static const double umbralAdvertencia = 0.80;

  /// Fracción del límite que, al ser superada, se considera exceso (100 %).
  static const double umbralExceso = 1.0;

  /// Tolerancia para comparaciones en coma flotante.
  static const double _epsilon = 1e-9;

  /// Proporción consumida (`gasto / limite`).
  ///
  /// * Sin gasto → `0`.
  /// * Con gasto y límite `<= 0` → [double.infinity] (todo gasto excede).
  static double proporcionConsumida({
    required double gasto,
    required double limite,
  }) {
    if (gasto <= 0) return 0;
    if (limite <= 0) return double.infinity;
    return gasto / limite;
  }

  /// Evalúa el estado de alerta de un [gasto] frente a un [limite] en dólares.
  static EstadoAlerta evaluar({required double gasto, required double limite}) {
    final proporcion = proporcionConsumida(gasto: gasto, limite: limite);
    if (proporcion > umbralExceso + _epsilon) return EstadoAlerta.exceso;
    if (proporcion >= umbralAdvertencia - _epsilon) {
      return EstadoAlerta.advertencia;
    }
    return EstadoAlerta.normal;
  }

  bool get esNormal => this == EstadoAlerta.normal;
  bool get esAdvertencia => this == EstadoAlerta.advertencia;
  bool get esExceso => this == EstadoAlerta.exceso;
}
