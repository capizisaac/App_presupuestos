import '../entities/categoria.dart';
import '../entities/configuracion_presupuesto.dart';
import '../entities/transaccion.dart';
import '../utils/montos.dart';
import '../value_objects/estado_alerta.dart';
import '../value_objects/movimiento_contable.dart';
import '../value_objects/periodo_presupuesto.dart';
import 'resumen_presupuesto.dart';

/// Servicio de dominio puro (sin estado ni dependencias de infraestructura)
/// que calcula el resumen del presupuesto a partir de categorías,
/// transacciones y configuración.
class CalculadoraPresupuesto {
  const CalculadoraPresupuesto();

  /// Calcula el resumen del [periodo]. Las transacciones fuera del periodo
  /// se ignoran, así que puede recibir el historial completo.
  ///
  /// Suman a las barras los gastos en efectivo, los gastos corrientes con
  /// tarjeta y, de cada compra diferida, solo la cuota que cae en el periodo.
  /// Los pagos de tarjeta no suman.
  ResumenPresupuesto calcular({
    required List<Categoria> categorias,
    required Iterable<Transaccion> transacciones,
    required ConfiguracionPresupuesto configuracion,
    required PeriodoPresupuesto periodo,
  }) {
    var ingresos = 0.0;
    var gastos = 0.0;
    var conTarjeta = 0.0;
    final gastoPorCategoria = <int, double>{};
    final idsCategorias = {for (final c in categorias) c.id};
    var sinCategoria = 0.0;

    for (final t in transacciones) {
      if (!periodo.contiene(t.fecha)) continue;
      if (t.esIngreso) {
        ingresos += t.monto;
        continue;
      }
      // Un pago de tarjeta no es gasto: la compra ya sumó al hacerse.
      if (!t.esGasto) continue;
      gastos += t.impactoPresupuesto;
      if (t.esConTarjeta) conTarjeta += t.monto;
      final catId = t.categoriaId;
      if (catId != null && idsCategorias.contains(catId)) {
        gastoPorCategoria[catId] = (gastoPorCategoria[catId] ?? 0) + t.monto;
      } else {
        sinCategoria += t.monto;
      }
    }

    ingresos = redondearACentavos(ingresos);
    gastos = redondearACentavos(gastos);
    final base = configuracion.obtenerBaseCalculo(ingresos);

    final estados = [
      for (final c in categorias)
        _estadoDe(c, redondearACentavos(gastoPorCategoria[c.id] ?? 0), base),
    ];

    return ResumenPresupuesto(
      ingresosTotales: ingresos,
      gastosTotales: gastos,
      gastosConTarjeta: redondearACentavos(conTarjeta),
      baseCalculo: base,
      usaProyeccion: configuracion.usaProyeccion(ingresos),
      categorias: List.unmodifiable(estados),
      gastoSinCategoria: redondearACentavos(sinCategoria),
      estadoTotal: EstadoAlerta.evaluar(gasto: gastos, limite: base),
    );
  }

  /// Porcentaje aún libre para asignar a categorías (100 − suma asignada).
  /// [excluirId] permite ignorar la categoría que se está editando.
  double porcentajeDisponible(List<Categoria> categorias, {int? excluirId}) {
    final asignado = categorias
        .where((c) => excluirId == null || c.id != excluirId)
        .fold<double>(0, (suma, c) => suma + c.porcentaje);
    return (100 - asignado).clamp(0.0, 100.0);
  }

  EstadoCategoria _estadoDe(Categoria c, double gastado, double base) =>
      EstadoCategoria(
        categoria: c,
        limite: c.calcularLimite(base),
        gastado: gastado,
        estado: c.obtenerEstadoAlerta(gastado, base),
      );
}
