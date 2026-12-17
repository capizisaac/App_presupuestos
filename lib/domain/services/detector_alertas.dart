import '../utils/formato_moneda.dart';
import 'resumen_presupuesto.dart';

/// Exceso (100 %+) recién ocurrido en una categoría o en el gasto total.
class AlertaExceso {
  const AlertaExceso({
    required this.categoriaId,
    required this.titulo,
    required this.mensaje,
  });

  /// `null` = gasto total frente a la base de cálculo.
  final int? categoriaId;
  final String titulo;
  final String mensaje;

  /// Id estable para la notificación del sistema (las categorías empiezan en 1).
  int get idNotificacion => categoriaId ?? 0;
}

/// Detecta **transiciones** a exceso: cada categoría alerta una sola vez al
/// cruzar su límite y vuelve a alertar solo si bajó y lo cruza de nuevo.
///
/// La primera evaluación fija la línea base sin alertar, para no repetir
/// notificaciones cada vez que se abre la app.
class DetectorAlertas {
  Set<int>? _enExceso;
  List<AlertaExceso> _vigentes = const [];

  static const _total = 0;

  /// Todos los excesos de la última evaluación, con sus cifras actuales.
  List<AlertaExceso> get vigentes => _vigentes;

  /// Devuelve solo los excesos que no existían en la evaluación anterior.
  List<AlertaExceso> evaluar(ResumenPresupuesto resumen) {
    final actuales = <int, AlertaExceso>{};
    // Sin base de cálculo (ni ingreso ni proyección) no hay límite que exceder.
    if (resumen.baseCalculo > 0) {
      for (final e in resumen.categorias.where((e) => e.estado.esExceso)) {
        final id = e.categoria.id!;
        actuales[id] = AlertaExceso(
          categoriaId: id,
          titulo: 'Presupuesto excedido: ${e.categoria.nombre}',
          mensaje:
              'Llevas ${formatoMoneda(e.gastado)} de '
              '${formatoMoneda(e.limite)} '
              '(${formatoMoneda(e.excedente)} de más).',
        );
      }
      if (resumen.estadoTotal.esExceso) {
        actuales[_total] = AlertaExceso(
          categoriaId: null,
          titulo: 'Gasto total excedido',
          mensaje:
              'Has gastado ${formatoMoneda(resumen.gastosTotales)} de '
              '${formatoMoneda(resumen.baseCalculo)} este mes.',
        );
      }
    }

    _vigentes = List.unmodifiable(actuales.values);
    final previas = _enExceso;
    _enExceso = actuales.keys.toSet();
    if (previas == null) return const [];
    return [
      for (final entrada in actuales.entries)
        if (!previas.contains(entrada.key)) entrada.value,
    ];
  }

  /// Olvida la línea base (p. ej. al cambiar de mes, donde todo parte de cero).
  void reiniciar() {
    _enExceso = <int>{};
    _vigentes = const [];
  }
}
