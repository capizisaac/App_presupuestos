import '../exceptions/validacion_exception.dart';
import '../utils/montos.dart';
import '../value_objects/movimiento_contable.dart';

enum TipoTransaccion {
  ingreso,
  gasto,

  /// Abono a una tarjeta de crédito: pasa dinero del efectivo a la deuda.
  /// **No es un gasto**: el consumo ya se contó al comprar con la tarjeta.
  pagoTarjeta,

  /// Dinero prestado que se recibe en efectivo: sube el efectivo y la deuda.
  /// **No es un ingreso**: hay que devolverlo.
  prestamoRecibido,

  /// Aumento de una deuda sin recibir dinero (una deuda que ya se tenía,
  /// intereses, multas). Solo sube la deuda.
  cargoDeuda,

  /// Abono a una deuda, pagado con efectivo: baja el efectivo y la deuda.
  /// **No es un gasto**, igual que el pago de una tarjeta.
  abonoDeuda;

  /// Movimientos de una deuda (préstamo, aumento o abono): llevan deuda.
  bool get esDeDeuda => switch (this) {
    TipoTransaccion.prestamoRecibido ||
    TipoTransaccion.cargoDeuda ||
    TipoTransaccion.abonoDeuda => true,
    _ => false,
  };

  /// Préstamos y aumentos: lo que hace crecer una deuda.
  bool get aumentaDeuda =>
      this == TipoTransaccion.prestamoRecibido ||
      this == TipoTransaccion.cargoDeuda;
}

/// Con qué se pagó un gasto.
enum MetodoPago {
  /// Efectivo o débito: sale del efectivo disponible en el momento.
  efectivo,

  /// Tarjeta de crédito: se vuelve deuda hasta que se paga la tarjeta.
  tarjetaCredito,
}

/// Movimiento de dinero: ingreso, gasto, pago de tarjeta o movimiento de una
/// deuda (préstamo recibido, aumento o abono).
///
/// Reglas:
/// * [monto] siempre positivo, normalizado a centavos; el signo lo da [tipo].
/// * Solo los gastos pueden pertenecer a una categoría de presupuesto. Un
///   gasto con [categoriaId] `null` se considera "Sin categoría".
/// * Solo los gastos pueden pagarse con tarjeta ([metodoPago]); entonces
///   [tarjetaId] es obligatorio. Un pago de tarjeta también lleva [tarjetaId].
/// * Los movimientos de deuda llevan [deudaId] (y solo ellos), en efectivo,
///   sin categoría ni cuotas.
/// * Una compra diferida son [totalCuotas] movimientos (uno por mes) que
///   comparten [grupoDiferidoId]; cada uno vale una cuota. La app no calcula
///   intereses: las cuotas suman exactamente lo que el usuario indicó.
class Transaccion implements MovimientoContable {
  Transaccion({
    this.id,
    required this.tipo,
    required double monto,
    required this.fecha,
    this.categoriaId,
    String descripcion = '',
    this.plantillaId,
    this.metodoPago = MetodoPago.efectivo,
    this.tarjetaId,
    this.totalCuotas = 1,
    this.cuotaActual = 1,
    this.grupoDiferidoId,
    this.deudaId,
  }) : monto = monto.isFinite ? redondearACentavos(monto) : monto,
       descripcion = descripcion.trim() {
    if (!this.monto.isFinite || this.monto <= 0) {
      throw ValidacionException(
        'El monto debe ser mayor a \$0.00 (recibido: $monto).',
      );
    }
    switch (tipo) {
      case TipoTransaccion.ingreso:
        if (categoriaId != null) {
          throw const ValidacionException(
            'Un ingreso no puede asignarse a una categoría de gasto.',
          );
        }
      case TipoTransaccion.pagoTarjeta:
        if (categoriaId != null) {
          throw const ValidacionException(
            'Un pago de tarjeta no es un gasto: no lleva categoría.',
          );
        }
        if (tarjetaId == null) {
          throw const ValidacionException('Indica qué tarjeta estás pagando.');
        }
      case TipoTransaccion.prestamoRecibido ||
          TipoTransaccion.cargoDeuda ||
          TipoTransaccion.abonoDeuda:
        if (categoriaId != null) {
          throw const ValidacionException(
            'Un movimiento de deuda no es un gasto: no lleva categoría.',
          );
        }
        if (deudaId == null) {
          throw const ValidacionException('Indica a qué deuda corresponde.');
        }
      case TipoTransaccion.gasto:
        break;
    }
    if (!tipo.esDeDeuda && deudaId != null) {
      throw const ValidacionException(
        'Solo los movimientos de una deuda pueden llevar deuda.',
      );
    }
    if (metodoPago == MetodoPago.tarjetaCredito) {
      if (tipo != TipoTransaccion.gasto) {
        throw const ValidacionException(
          'Solo los gastos pueden pagarse con tarjeta de crédito.',
        );
      }
      if (tarjetaId == null) {
        throw const ValidacionException(
          'Indica con qué tarjeta de crédito se pagó.',
        );
      }
    } else if (tipo != TipoTransaccion.pagoTarjeta && tarjetaId != null) {
      throw const ValidacionException(
        'Un movimiento en efectivo no puede llevar tarjeta.',
      );
    }
    if (totalCuotas < 1 || totalCuotas > maximoCuotas) {
      throw ValidacionException(
        'Las cuotas deben estar entre 1 y $maximoCuotas '
        '(recibido: $totalCuotas).',
      );
    }
    if (cuotaActual < 1 || cuotaActual > totalCuotas) {
      throw ValidacionException(
        'La cuota $cuotaActual no existe en un plan de $totalCuotas.',
      );
    }
    if (totalCuotas > 1 && metodoPago != MetodoPago.tarjetaCredito) {
      throw const ValidacionException(
        'Solo las compras con tarjeta de crédito pueden diferirse.',
      );
    }
    final grupo = grupoDiferidoId;
    if ((totalCuotas > 1) != (grupo != null) ||
        (grupo != null && grupo.trim().isEmpty)) {
      throw const ValidacionException(
        'Las cuotas de una compra diferida deben compartir un grupo.',
      );
    }
  }

  factory Transaccion.gasto({
    int? id,
    required double monto,
    required DateTime fecha,
    int? categoriaId,
    String descripcion = '',
    int? plantillaId,
    MetodoPago metodoPago = MetodoPago.efectivo,
    int? tarjetaId,
  }) => Transaccion(
    id: id,
    tipo: TipoTransaccion.gasto,
    monto: monto,
    fecha: fecha,
    categoriaId: categoriaId,
    descripcion: descripcion,
    plantillaId: plantillaId,
    metodoPago: metodoPago,
    tarjetaId: tarjetaId,
  );

  factory Transaccion.ingreso({
    int? id,
    required double monto,
    required DateTime fecha,
    String descripcion = '',
  }) => Transaccion(
    id: id,
    tipo: TipoTransaccion.ingreso,
    monto: monto,
    fecha: fecha,
    descripcion: descripcion,
  );

  /// Préstamo, aumento o abono de la deuda [deudaId] (según [tipo]).
  factory Transaccion.deDeuda({
    int? id,
    required TipoTransaccion tipo,
    required double monto,
    required DateTime fecha,
    required int deudaId,
    String descripcion = '',
  }) {
    if (!tipo.esDeDeuda) {
      throw ArgumentError.value(tipo, 'tipo', 'No es un movimiento de deuda');
    }
    return Transaccion(
      id: id,
      tipo: tipo,
      monto: monto,
      fecha: fecha,
      descripcion: descripcion,
      deudaId: deudaId,
    );
  }

  /// Abono total o parcial a la tarjeta [tarjetaId], pagado con efectivo.
  factory Transaccion.pagoTarjeta({
    int? id,
    required double monto,
    required DateTime fecha,
    required int tarjetaId,
    String descripcion = '',
  }) => Transaccion(
    id: id,
    tipo: TipoTransaccion.pagoTarjeta,
    monto: monto,
    fecha: fecha,
    descripcion: descripcion,
    tarjetaId: tarjetaId,
  );

  /// Máximo de cuotas de un diferido (5 años).
  static const int maximoCuotas = 60;

  final int? id;
  @override
  final TipoTransaccion tipo;

  /// Monto positivo en dólares (2 decimales). En un diferido, el de la cuota.
  @override
  final double monto;
  final DateTime fecha;
  final int? categoriaId;
  final String descripcion;

  /// Plantilla de gasto recurrente de la que proviene (si aplica).
  final int? plantillaId;

  @override
  final MetodoPago metodoPago;

  /// Tarjeta usada en el gasto, o tarjeta que se paga en un pago de tarjeta.
  @override
  final int? tarjetaId;

  /// 1 = pago corriente; 2 o más = compra diferida.
  final int totalCuotas;

  /// Número de esta cuota (1..[totalCuotas]).
  final int cuotaActual;

  /// Vincula las cuotas de una misma compra diferida.
  final String? grupoDiferidoId;

  /// Deuda a la que corresponde un préstamo, aumento o abono.
  @override
  final int? deudaId;

  bool get esGasto => tipo == TipoTransaccion.gasto;
  bool get esIngreso => tipo == TipoTransaccion.ingreso;
  bool get esPagoTarjeta => tipo == TipoTransaccion.pagoTarjeta;
  bool get esDeDeuda => tipo.esDeDeuda;
  bool get esAbonoDeuda => tipo == TipoTransaccion.abonoDeuda;

  /// Gasto hecho con tarjeta de crédito (corriente o diferido).
  bool get esConTarjeta => metodoPago == MetodoPago.tarjetaCredito;

  /// Cuota de una compra diferida.
  bool get esDiferido => totalCuotas > 1;

  /// Monto con signo según el tipo: positivo para ingresos y préstamos
  /// recibidos, negativo para lo demás. Para el efecto real sobre el efectivo
  /// usa [ReglasContables.impactoEfectivo] (un gasto con tarjeta o un aumento
  /// de deuda no lo tocan).
  double get montoConSigno =>
      esIngreso || tipo == TipoTransaccion.prestamoRecibido ? monto : -monto;

  /// Copia modificada que se mantiene válida:
  /// * Un ingreso pierde categoría, plantilla, tarjeta y cuotas.
  /// * Un pago de tarjeta pierde categoría, plantilla y cuotas.
  /// * Un gasto en efectivo pierde tarjeta y cuotas.
  /// * Solo un movimiento de deuda conserva su deuda.
  ///
  /// [limpiarCategoria] deja un gasto como "Sin categoría",
  /// [limpiarPlantilla] lo desvincula de su plantilla.
  Transaccion copyWith({
    int? id,
    TipoTransaccion? tipo,
    double? monto,
    DateTime? fecha,
    int? categoriaId,
    bool limpiarCategoria = false,
    String? descripcion,
    int? plantillaId,
    bool limpiarPlantilla = false,
    MetodoPago? metodoPago,
    int? tarjetaId,
    int? totalCuotas,
    int? cuotaActual,
    String? grupoDiferidoId,
    int? deudaId,
  }) {
    final tipoFinal = tipo ?? this.tipo;
    final esGastoFinal = tipoFinal == TipoTransaccion.gasto;
    final metodoFinal = esGastoFinal
        ? metodoPago ?? this.metodoPago
        : MetodoPago.efectivo;
    final conTarjeta = metodoFinal == MetodoPago.tarjetaCredito;
    final usaTarjeta = conTarjeta || tipoFinal == TipoTransaccion.pagoTarjeta;
    final cuotasFinal = conTarjeta ? totalCuotas ?? this.totalCuotas : 1;
    return Transaccion(
      id: id ?? this.id,
      tipo: tipoFinal,
      monto: monto ?? this.monto,
      fecha: fecha ?? this.fecha,
      categoriaId: !esGastoFinal || limpiarCategoria
          ? null
          : categoriaId ?? this.categoriaId,
      descripcion: descripcion ?? this.descripcion,
      plantillaId: !esGastoFinal || limpiarPlantilla
          ? null
          : plantillaId ?? this.plantillaId,
      metodoPago: metodoFinal,
      tarjetaId: usaTarjeta ? tarjetaId ?? this.tarjetaId : null,
      totalCuotas: cuotasFinal,
      cuotaActual: cuotasFinal > 1 ? cuotaActual ?? this.cuotaActual : 1,
      grupoDiferidoId: cuotasFinal > 1
          ? grupoDiferidoId ?? this.grupoDiferidoId
          : null,
      deudaId: tipoFinal.esDeDeuda ? deudaId ?? this.deudaId : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Transaccion &&
          other.id == id &&
          other.tipo == tipo &&
          other.monto == monto &&
          other.fecha == fecha &&
          other.categoriaId == categoriaId &&
          other.descripcion == descripcion &&
          other.plantillaId == plantillaId &&
          other.metodoPago == metodoPago &&
          other.tarjetaId == tarjetaId &&
          other.totalCuotas == totalCuotas &&
          other.cuotaActual == cuotaActual &&
          other.grupoDiferidoId == grupoDiferidoId &&
          other.deudaId == deudaId;

  @override
  int get hashCode => Object.hash(
    id,
    tipo,
    monto,
    fecha,
    categoriaId,
    descripcion,
    plantillaId,
    metodoPago,
    tarjetaId,
    totalCuotas,
    cuotaActual,
    grupoDiferidoId,
    deudaId,
  );

  @override
  String toString() =>
      'Transaccion(id: $id, ${tipo.name}, \$$monto, $fecha, '
      'categoriaId: $categoriaId, "$descripcion", ${metodoPago.name}'
      '${tarjetaId == null ? '' : ', tarjeta: $tarjetaId'}'
      '${deudaId == null ? '' : ', deuda: $deudaId'}'
      '${esDiferido ? ', cuota $cuotaActual/$totalCuotas' : ''})';
}
