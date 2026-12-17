import '../entities/transaccion.dart';
import '../utils/fechas.dart';

/// Filtro del historial por forma de pago.
enum FiltroMetodoPago {
  /// Ingresos y gastos en efectivo (sin pagos de tarjeta ni deudas).
  efectivo,

  /// Gastos con tarjeta de crédito (corrientes y cuotas).
  tarjetaCredito,

  /// Pagos hechos a las tarjetas.
  pagosTarjeta,

  /// Préstamos recibidos, aumentos y abonos de deudas.
  deudas;

  bool cumple(Transaccion t) => switch (this) {
    FiltroMetodoPago.efectivo =>
      (t.esIngreso || t.esGasto) && t.metodoPago == MetodoPago.efectivo,
    FiltroMetodoPago.tarjetaCredito => t.esConTarjeta,
    FiltroMetodoPago.pagosTarjeta => t.esPagoTarjeta,
    FiltroMetodoPago.deudas => t.esDeDeuda,
  };
}

/// Criterios de filtrado del historial de movimientos.
///
/// Todos los campos son opcionales; un campo `null` no filtra. El rango de
/// fechas es semiabierto: `desde` inclusivo, `hasta` exclusivo. Los resultados
/// se ordenan siempre del más reciente al más antiguo.
class FiltroTransacciones {
  const FiltroTransacciones({
    this.tipo,
    this.desde,
    this.hasta,
    this.categoriaId,
    this.limite,
    this.metodo,
    this.tarjetaId,
    this.deudaId,
  });

  /// Movimientos desde la medianoche de hace `dias - 1` días hasta el final
  /// de hoy (las cuotas futuras de un diferido no aparecen antes de su mes).
  /// `ultimosDias(7)` es el filtro por defecto del historial.
  factory FiltroTransacciones.ultimosDias(
    int dias, {
    DateTime? ahora,
    TipoTransaccion? tipo,
    int? categoriaId,
    FiltroMetodoPago? metodo,
    int? tarjetaId,
  }) {
    if (dias < 1) {
      throw ArgumentError.value(dias, 'dias', 'Debe ser al menos 1');
    }
    final referencia = ahora ?? DateTime.now();
    return FiltroTransacciones(
      tipo: tipo,
      categoriaId: categoriaId,
      metodo: metodo,
      tarjetaId: tarjetaId,
      desde: DateTime(
        referencia.year,
        referencia.month,
        referencia.day - (dias - 1),
      ),
      hasta: inicioDelDiaSiguiente(referencia),
    );
  }

  /// Los [cantidad] movimientos más recientes (vista rápida del Inicio).
  /// Con [hasta] se excluyen las cuotas futuras de los diferidos.
  const FiltroTransacciones.recientes(int cantidad, {DateTime? hasta})
    : this(limite: cantidad, hasta: hasta);

  /// Días por defecto del historial.
  static const int diasPorDefecto = 7;

  /// `null` = todos los tipos.
  final TipoTransaccion? tipo;
  final DateTime? desde;
  final DateTime? hasta;
  final int? categoriaId;

  /// Máximo de resultados; `null` = sin límite.
  final int? limite;

  /// `null` = cualquier forma de pago.
  final FiltroMetodoPago? metodo;

  /// Solo movimientos de esta tarjeta (compras, cuotas y pagos).
  final int? tarjetaId;

  /// Solo movimientos de esta deuda (préstamos, aumentos y abonos).
  final int? deudaId;

  /// Evalúa si [t] cumple los criterios (sin considerar [limite]).
  bool cumple(Transaccion t) {
    if (tipo != null && t.tipo != tipo) return false;
    if (categoriaId != null && t.categoriaId != categoriaId) return false;
    if (metodo != null && !metodo!.cumple(t)) return false;
    if (tarjetaId != null && t.tarjetaId != tarjetaId) return false;
    if (deudaId != null && t.deudaId != deudaId) return false;
    if (desde != null && t.fecha.isBefore(desde!)) return false;
    if (hasta != null && !t.fecha.isBefore(hasta!)) return false;
    return true;
  }

  /// Aplica el filtro en memoria: filtra, ordena (más reciente primero) y
  /// recorta a [limite].
  List<Transaccion> aplicar(Iterable<Transaccion> transacciones) {
    final resultado = transacciones.where(cumple).toList()
      ..sort((a, b) {
        final porFecha = b.fecha.compareTo(a.fecha);
        return porFecha != 0 ? porFecha : (b.id ?? 0).compareTo(a.id ?? 0);
      });
    final max = limite;
    return max != null && resultado.length > max
        ? resultado.sublist(0, max)
        : resultado;
  }

  FiltroTransacciones copyWith({
    TipoTransaccion? tipo,
    bool todosLosTipos = false,
    DateTime? desde,
    bool sinDesde = false,
    DateTime? hasta,
    bool sinHasta = false,
    int? categoriaId,
    bool todasLasCategorias = false,
    int? limite,
    bool sinLimite = false,
    FiltroMetodoPago? metodo,
    bool cualquierMetodo = false,
    int? tarjetaId,
    bool todasLasTarjetas = false,
    int? deudaId,
    bool todasLasDeudas = false,
  }) => FiltroTransacciones(
    tipo: todosLosTipos ? null : tipo ?? this.tipo,
    desde: sinDesde ? null : desde ?? this.desde,
    hasta: sinHasta ? null : hasta ?? this.hasta,
    categoriaId: todasLasCategorias ? null : categoriaId ?? this.categoriaId,
    limite: sinLimite ? null : limite ?? this.limite,
    metodo: cualquierMetodo ? null : metodo ?? this.metodo,
    tarjetaId: todasLasTarjetas ? null : tarjetaId ?? this.tarjetaId,
    deudaId: todasLasDeudas ? null : deudaId ?? this.deudaId,
  );

  @override
  bool operator ==(Object other) =>
      other is FiltroTransacciones &&
      other.tipo == tipo &&
      other.desde == desde &&
      other.hasta == hasta &&
      other.categoriaId == categoriaId &&
      other.limite == limite &&
      other.metodo == metodo &&
      other.tarjetaId == tarjetaId &&
      other.deudaId == deudaId;

  @override
  int get hashCode => Object.hash(
    tipo,
    desde,
    hasta,
    categoriaId,
    limite,
    metodo,
    tarjetaId,
    deudaId,
  );

  @override
  String toString() =>
      'FiltroTransacciones(tipo: ${tipo?.name ?? 'todos'}, desde: $desde, '
      'hasta: $hasta, categoriaId: $categoriaId, limite: $limite, '
      'metodo: ${metodo?.name}, tarjetaId: $tarjetaId, deudaId: $deudaId)';
}
