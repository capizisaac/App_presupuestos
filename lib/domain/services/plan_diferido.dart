import 'dart:math' as math;

import '../entities/transaccion.dart';
import '../exceptions/validacion_exception.dart';
import '../utils/fechas.dart';
import '../utils/montos.dart';

/// Reparto de una compra diferida en cuotas mensuales.
///
/// **No calcula intereses ni tasas.** El usuario indica el monto total final
/// que acordó con su banco ([PlanDiferido.desdeTotal]) o el valor exacto de
/// cada cuota ([PlanDiferido.desdeCuota]); las cuotas suman exactamente eso.
class PlanDiferido {
  PlanDiferido._(this.montosCentavos);

  /// `cuota = total / cuotas`. Si no divide exacto, los centavos sobrantes
  /// van uno a uno en las primeras cuotas ($100 en 3 → 33.34, 33.33, 33.33).
  factory PlanDiferido.desdeTotal({
    required double montoTotal,
    required int cuotas,
  }) {
    _validarCuotas(cuotas);
    if (!montoTotal.isFinite || montoTotal <= 0) {
      throw ValidacionException(
        'El monto total debe ser mayor a \$0.00 (recibido: $montoTotal).',
      );
    }
    final total = dolaresACentavos(montoTotal);
    if (total < cuotas) {
      throw ValidacionException(
        'El monto no alcanza para $cuotas cuotas de al menos \$0.01.',
      );
    }
    final base = total ~/ cuotas;
    final sobrante = total - base * cuotas;
    return PlanDiferido._(
      List.unmodifiable([
        for (var i = 0; i < cuotas; i++) base + (i < sobrante ? 1 : 0),
      ]),
    );
  }

  /// Todas las cuotas valen [cuotaMensual]; el total es `cuota × cuotas`.
  factory PlanDiferido.desdeCuota({
    required double cuotaMensual,
    required int cuotas,
  }) {
    _validarCuotas(cuotas);
    if (!cuotaMensual.isFinite || dolaresACentavos(cuotaMensual) <= 0) {
      throw ValidacionException(
        'La cuota debe ser mayor a \$0.00 (recibido: $cuotaMensual).',
      );
    }
    return PlanDiferido._(
      List.unmodifiable(List.filled(cuotas, dolaresACentavos(cuotaMensual))),
    );
  }

  /// Reconstruye el plan de una compra ya guardada a partir de sus cuotas
  /// (en cualquier orden).
  factory PlanDiferido.desdeGrupo(Iterable<Transaccion> cuotas) {
    final ordenadas = ordenarGrupo(cuotas);
    return PlanDiferido._(
      List.unmodifiable([for (final c in ordenadas) dolaresACentavos(c.monto)]),
    );
  }

  static const int minimoCuotas = 2;

  /// Centavos de cada cuota, de la primera a la última.
  final List<int> montosCentavos;

  int get cuotas => montosCentavos.length;

  /// Montos de cada cuota en dólares.
  List<double> get montosCuotas => [
    for (final c in montosCentavos) centavosADolares(c),
  ];

  /// Valor de la cuota mensual (la primera, si hubo centavos sobrantes).
  double get cuotaMensual => centavosADolares(montosCentavos.first);

  /// Total comprometido con la tarjeta.
  double get montoTotal =>
      centavosADolares(montosCentavos.fold(0, (suma, c) => suma + c));

  /// Crea las cuotas, sin guardar. La cuota 1 cae en [fecha] y cada una de
  /// las siguientes un mes después (ajustada a fin de mes).
  List<Transaccion> generar({
    required DateTime fecha,
    required int tarjetaId,
    int? categoriaId,
    String descripcion = '',
    int? plantillaId,
    String? grupoDiferidoId,
  }) {
    final grupo = grupoDiferidoId ?? nuevoGrupoId();
    return [
      for (var i = 0; i < cuotas; i++)
        Transaccion(
          tipo: TipoTransaccion.gasto,
          monto: centavosADolares(montosCentavos[i]),
          fecha: sumarMeses(fecha, i),
          categoriaId: categoriaId,
          descripcion: descripcion,
          plantillaId: plantillaId,
          metodoPago: MetodoPago.tarjetaCredito,
          tarjetaId: tarjetaId,
          totalCuotas: cuotas,
          cuotaActual: i + 1,
          grupoDiferidoId: grupo,
        ),
    ];
  }

  /// Cuotas de un mismo grupo ordenadas de la 1 a la última. Falla si no
  /// forman un plan completo.
  static List<Transaccion> ordenarGrupo(Iterable<Transaccion> cuotas) {
    final ordenadas = cuotas.toList()
      ..sort((a, b) => a.cuotaActual.compareTo(b.cuotaActual));
    if (ordenadas.isEmpty) {
      throw const ValidacionException('La compra diferida no tiene cuotas.');
    }
    final grupo = ordenadas.first.grupoDiferidoId;
    final total = ordenadas.first.totalCuotas;
    final completo =
        grupo != null &&
        ordenadas.length == total &&
        ordenadas.indexed.every(
          (e) =>
              e.$2.grupoDiferidoId == grupo &&
              e.$2.totalCuotas == total &&
              e.$2.cuotaActual == e.$1 + 1,
        );
    if (!completo) {
      throw const ValidacionException(
        'Las cuotas no forman una compra diferida completa.',
      );
    }
    return ordenadas;
  }

  /// Identificador aleatorio para vincular las cuotas de una compra.
  static String nuevoGrupoId() {
    final azar = math.Random.secure();
    return [
      for (var i = 0; i < 16; i++)
        azar.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
  }

  static void _validarCuotas(int cuotas) {
    if (cuotas < minimoCuotas || cuotas > Transaccion.maximoCuotas) {
      throw ValidacionException(
        'Un diferido va de $minimoCuotas a ${Transaccion.maximoCuotas} '
        'cuotas (recibido: $cuotas).',
      );
    }
  }
}
