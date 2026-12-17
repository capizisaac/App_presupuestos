import '../entities/categoria.dart';
import '../value_objects/estado_alerta.dart';

/// Estado calculado de una categoría dentro de un periodo.
class EstadoCategoria {
  const EstadoCategoria({
    required this.categoria,
    required this.limite,
    required this.gastado,
    required this.estado,
  });

  final Categoria categoria;

  /// Tope en dólares calculado para el periodo.
  final double limite;

  /// Total gastado en el periodo.
  final double gastado;
  final EstadoAlerta estado;

  /// Proporción consumida (1.0 = 100 %; puede superar 1.0 o ser infinita
  /// si el límite es `$0.00` y hay gasto).
  double get proporcionConsumida =>
      EstadoAlerta.proporcionConsumida(gasto: gastado, limite: limite);

  /// Valor 0.0–1.0 listo para pintar una barra de progreso.
  double get progresoBarra => proporcionConsumida.clamp(0.0, 1.0);

  /// Dinero restante (negativo si se excedió).
  double get restante => limite - gastado;

  double get excedente => gastado > limite ? gastado - limite : 0;
}

/// Fotografía completa del presupuesto de un periodo: alimenta el Inicio
/// (balance neto, barra de gasto total y barras por categoría).
class ResumenPresupuesto {
  const ResumenPresupuesto({
    required this.ingresosTotales,
    required this.gastosTotales,
    this.gastosConTarjeta = 0,
    required this.baseCalculo,
    required this.usaProyeccion,
    required this.categorias,
    required this.gastoSinCategoria,
    required this.estadoTotal,
  });

  final double ingresosTotales;

  /// Consumo del periodo: gastos en efectivo + con tarjeta (corrientes y la
  /// cuota del mes de cada diferido). No incluye pagos de tarjeta.
  final double gastosTotales;

  /// Parte de [gastosTotales] hecha con tarjeta de crédito.
  final double gastosConTarjeta;

  /// Parte de [gastosTotales] pagada en efectivo.
  double get gastosEnEfectivo => gastosTotales - gastosConTarjeta;

  /// Base en dólares usada para calcular los topes (ingreso real o proyección).
  final double baseCalculo;

  /// `true` si [baseCalculo] proviene de la proyección.
  final bool usaProyeccion;
  final List<EstadoCategoria> categorias;

  /// Gastos sin categoría o cuya categoría ya no existe.
  final double gastoSinCategoria;

  /// Estado de la barra de gasto total frente a [baseCalculo].
  final EstadoAlerta estadoTotal;

  /// Resultado del periodo: `ingresos - consumo`. Es un flujo del mes; la
  /// posición actual (efectivo, deuda de tarjetas y balance neto real) está
  /// en `SaldosActuales`.
  double get balanceNeto => ingresosTotales - gastosTotales;

  /// `true` cuando el resultado del periodo es negativo.
  bool get enDeficit => balanceNeto < 0;

  double get proporcionGastoTotal => EstadoAlerta.proporcionConsumida(
    gasto: gastosTotales,
    limite: baseCalculo,
  );

  double get progresoGastoTotal => proporcionGastoTotal.clamp(0.0, 1.0);

  /// Suma de porcentajes asignados a las categorías.
  double get porcentajeAsignadoTotal =>
      categorias.fold(0, (suma, e) => suma + e.categoria.porcentaje);

  /// Categorías en estado de exceso (disparan el triple sistema de alerta).
  List<EstadoCategoria> get categoriasEnExceso =>
      categorias.where((e) => e.estado.esExceso).toList();

  List<EstadoCategoria> get categoriasEnAdvertencia =>
      categorias.where((e) => e.estado.esAdvertencia).toList();
}
