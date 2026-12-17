import '../exceptions/validacion_exception.dart';
import '../utils/montos.dart';

/// Modo con el que se calculan los topes en dólares de cada categoría.
enum ModoCalculo {
  /// `Tope = Ingreso real del periodo * % categoría`.
  /// Si el ingreso real es `$0.00`, se usa la proyección como respaldo.
  dinamico,

  /// `Tope = Ingreso proyectado * % categoría`, sin importar el ingreso real.
  proyeccion,
}

/// Configuración global del presupuesto mensual.
class ConfiguracionPresupuesto {
  ConfiguracionPresupuesto({
    this.modoCalculo = ModoCalculo.dinamico,
    double ingresoProyectado = 0,
  }) : ingresoProyectado = ingresoProyectado.isFinite
           ? redondearACentavos(ingresoProyectado)
           : ingresoProyectado {
    if (!ingresoProyectado.isFinite || ingresoProyectado < 0) {
      throw ValidacionException(
        'El ingreso proyectado debe ser un monto >= 0 '
        '(recibido: $ingresoProyectado).',
      );
    }
  }

  /// Configuración inicial: modo dinámico sin proyección definida.
  factory ConfiguracionPresupuesto.porDefecto() => ConfiguracionPresupuesto();

  final ModoCalculo modoCalculo;

  /// Ingreso estimado del mes. Es la base en modo [ModoCalculo.proyeccion]
  /// y la base de respaldo en modo dinámico cuando el ingreso real es `$0.00`,
  /// para que las barras nunca aparezcan bloqueadas al iniciar el mes.
  final double ingresoProyectado;

  /// Base en dólares sobre la que se aplican los porcentajes de categoría.
  double obtenerBaseCalculo(double ingresoReal) {
    switch (modoCalculo) {
      case ModoCalculo.proyeccion:
        return ingresoProyectado;
      case ModoCalculo.dinamico:
        return ingresoReal > 0 ? ingresoReal : ingresoProyectado;
    }
  }

  /// `true` si la base de cálculo proviene de la proyección y no del ingreso
  /// real (útil para indicarlo visualmente en el Inicio).
  bool usaProyeccion(double ingresoReal) =>
      modoCalculo == ModoCalculo.proyeccion || ingresoReal <= 0;

  ConfiguracionPresupuesto copyWith({
    ModoCalculo? modoCalculo,
    double? ingresoProyectado,
  }) => ConfiguracionPresupuesto(
    modoCalculo: modoCalculo ?? this.modoCalculo,
    ingresoProyectado: ingresoProyectado ?? this.ingresoProyectado,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ConfiguracionPresupuesto &&
          other.modoCalculo == modoCalculo &&
          other.ingresoProyectado == ingresoProyectado;

  @override
  int get hashCode => Object.hash(modoCalculo, ingresoProyectado);

  @override
  String toString() =>
      'ConfiguracionPresupuesto(modo: ${modoCalculo.name}, '
      'ingresoProyectado: $ingresoProyectado)';
}
