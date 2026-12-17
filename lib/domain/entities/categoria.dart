import 'dart:math' as math;

import '../exceptions/validacion_exception.dart';
import '../utils/montos.dart';
import '../value_objects/estado_alerta.dart';
import 'configuracion_presupuesto.dart';

/// Rubro de gasto definido por el usuario.
///
/// **No almacena límites en dinero**: solo su [porcentaje] asignado
/// (0–100). El límite en dólares se calcula dinámicamente a partir de una
/// base de cálculo (ingreso real o proyección), ver [calcularLimite].
class Categoria {
  Categoria({this.id, required String nombre, required this.porcentaje})
    : nombre = nombre.trim() {
    if (this.nombre.isEmpty) {
      throw const ValidacionException(
        'El nombre de la categoría no puede estar vacío.',
      );
    }
    if (!porcentaje.isFinite || porcentaje < 0 || porcentaje > 100) {
      throw ValidacionException(
        'El porcentaje debe estar entre 0 y 100 (recibido: $porcentaje).',
      );
    }
  }

  /// Identificador persistido; `null` si aún no se ha guardado.
  final int? id;
  final String nombre;

  /// Porcentaje del ingreso asignado a esta categoría (0–100).
  final double porcentaje;

  /// Porcentaje expresado como fracción (0.0–1.0).
  double get fraccion => porcentaje / 100;

  /// Límite en dólares para una [baseCalculo] dada, redondeado a centavos para
  /// que se evalúe exactamente la misma cifra que ve el usuario.
  ///
  /// Una base negativa o cero produce un límite de `$0.00`.
  double calcularLimite(double baseCalculo) =>
      redondearACentavos(math.max(0.0, baseCalculo) * fraccion);

  /// Límite en dólares según el modo de cálculo configurado.
  ///
  /// * Modo dinámico: `ingresoReal * %`, o `proyección * %` si el ingreso
  ///   real todavía es `$0.00` (inicio de mes).
  /// * Modo proyección: siempre `proyección * %`.
  double calcularLimiteSegunModo(
    ConfiguracionPresupuesto configuracion,
    double ingresoReal,
  ) => calcularLimite(configuracion.obtenerBaseCalculo(ingresoReal));

  /// Proporción del límite consumida por [gastoActual] (1.0 = 100 %).
  double calcularProporcionConsumida(double gastoActual, double baseCalculo) =>
      EstadoAlerta.proporcionConsumida(
        gasto: gastoActual,
        limite: calcularLimite(baseCalculo),
      );

  /// Dinero restante antes de alcanzar el límite (negativo si se excedió).
  double calcularRestante(double gastoActual, double baseCalculo) =>
      calcularLimite(baseCalculo) - gastoActual;

  /// Estado de alerta (normal / advertencia 80 % / exceso 100 %+).
  EstadoAlerta obtenerEstadoAlerta(double gastoActual, double baseCalculo) =>
      EstadoAlerta.evaluar(
        gasto: gastoActual,
        limite: calcularLimite(baseCalculo),
      );

  /// Estado de alerta según el modo de cálculo configurado.
  EstadoAlerta obtenerEstadoAlertaSegunModo(
    double gastoActual,
    ConfiguracionPresupuesto configuracion,
    double ingresoReal,
  ) => obtenerEstadoAlerta(
    gastoActual,
    configuracion.obtenerBaseCalculo(ingresoReal),
  );

  Categoria copyWith({int? id, String? nombre, double? porcentaje}) =>
      Categoria(
        id: id ?? this.id,
        nombre: nombre ?? this.nombre,
        porcentaje: porcentaje ?? this.porcentaje,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Categoria &&
          other.id == id &&
          other.nombre == nombre &&
          other.porcentaje == porcentaje;

  @override
  int get hashCode => Object.hash(id, nombre, porcentaje);

  @override
  String toString() =>
      'Categoria(id: $id, nombre: $nombre, porcentaje: $porcentaje%)';
}
