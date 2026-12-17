import 'package:finanzas_offline/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final compra = DateTime(2026, 12, 10, 14, 30);

  int centavos(Iterable<Transaccion> cuotas) =>
      cuotas.fold(0, (s, c) => s + dolaresACentavos(c.monto));

  group('desdeTotal: reparto de centavos', () {
    test('\$100 en 3 cuotas → 33.34, 33.33, 33.33', () {
      final plan = PlanDiferido.desdeTotal(montoTotal: 100, cuotas: 3);
      expect(plan.montosCentavos, [3334, 3333, 3333]);
      expect(plan.montosCuotas, [33.34, 33.33, 33.33]);
      expect(plan.cuotas, 3);
      expect(plan.cuotaMensual, 33.34, reason: 'la primera, con el sobrante');
      expect(plan.montoTotal, 100);
    });

    test('división exacta: todas iguales', () {
      final plan = PlanDiferido.desdeTotal(montoTotal: 120, cuotas: 12);
      expect(plan.montosCuotas, everyElement(10.0));
      expect(plan.montoTotal, 120);
    });

    test('los centavos sobrantes van uno a uno en las primeras cuotas', () {
      // 1.00 en 6 cuotas: 100 = 6 × 16 + 4 → cuatro cuotas de 0.17.
      final plan = PlanDiferido.desdeTotal(montoTotal: 1, cuotas: 6);
      expect(plan.montosCentavos, [17, 17, 17, 17, 16, 16]);
      expect(plan.montoTotal, 1);
    });

    test(
      'la suma de las cuotas es exactamente lo digitado (sin intereses)',
      () {
        for (final total in [
          0.07,
          1.0,
          9.99,
          100.0,
          333.33,
          1234.56,
          99999.99,
        ]) {
          for (var n = 2; n <= Transaccion.maximoCuotas; n++) {
            final totalCent = dolaresACentavos(total);
            if (totalCent < n) continue;
            final plan = PlanDiferido.desdeTotal(montoTotal: total, cuotas: n);
            expect(
              plan.montosCentavos.fold<int>(0, (s, c) => s + c),
              totalCent,
              reason: '\$$total en $n',
            );
            expect(plan.montosCentavos, hasLength(n));
            final max = plan.montosCentavos.reduce((a, b) => a > b ? a : b);
            final min = plan.montosCentavos.reduce((a, b) => a < b ? a : b);
            expect(max - min, lessThanOrEqualTo(1), reason: '\$$total en $n');
            expect(
              plan.montosCentavos,
              orderedEquals([...plan.montosCentavos]..sort((a, b) => b - a)),
              reason: 'las cuotas grandes van primero',
            );
          }
        }
      },
    );

    test('con el mínimo de \$0.01 por cuota alcanza justo', () {
      final plan = PlanDiferido.desdeTotal(montoTotal: 0.03, cuotas: 3);
      expect(plan.montosCentavos, [1, 1, 1]);
      expect(
        () => PlanDiferido.desdeTotal(montoTotal: 0.02, cuotas: 3),
        throwsA(isA<ValidacionException>()),
      );
    });

    test('el monto se redondea a centavos antes de repartir', () {
      final plan = PlanDiferido.desdeTotal(montoTotal: 99.999, cuotas: 4);
      expect(plan.montoTotal, 100);
      expect(plan.montosCuotas, everyElement(25.0));
    });

    for (final cuotas in [-1, 0, 1, 61, 1000]) {
      test('rechaza $cuotas cuotas', () {
        expect(
          () => PlanDiferido.desdeTotal(montoTotal: 100, cuotas: cuotas),
          throwsA(isA<ValidacionException>()),
        );
        expect(
          () => PlanDiferido.desdeCuota(cuotaMensual: 10, cuotas: cuotas),
          throwsA(isA<ValidacionException>()),
        );
      });
    }

    test('acepta los extremos de 2 y 60 cuotas', () {
      expect(PlanDiferido.desdeTotal(montoTotal: 100, cuotas: 2).cuotas, 2);
      expect(PlanDiferido.desdeTotal(montoTotal: 100, cuotas: 60).cuotas, 60);
    });

    for (final monto in [0.0, -10.0, double.nan, double.infinity]) {
      test('rechaza monto total $monto', () {
        expect(
          () => PlanDiferido.desdeTotal(montoTotal: monto, cuotas: 3),
          throwsA(isA<ValidacionException>()),
        );
      });
    }

    test('la lista de montos no se puede modificar', () {
      final plan = PlanDiferido.desdeTotal(montoTotal: 100, cuotas: 3);
      expect(() => plan.montosCentavos.add(1), throwsUnsupportedError);
    });
  });

  group('desdeCuota', () {
    test('todas las cuotas valen lo digitado y el total es cuota × cuotas', () {
      final plan = PlanDiferido.desdeCuota(cuotaMensual: 33.33, cuotas: 3);
      expect(plan.montosCuotas, [33.33, 33.33, 33.33]);
      expect(plan.cuotaMensual, 33.33);
      expect(plan.montoTotal, 99.99);
    });

    test('cuota de 12 meses a \$45.50', () {
      final plan = PlanDiferido.desdeCuota(cuotaMensual: 45.5, cuotas: 12);
      expect(plan.montoTotal, 546);
    });

    for (final cuota in [0.0, -1.0, 0.004, double.nan, double.infinity]) {
      test('rechaza cuota $cuota', () {
        expect(
          () => PlanDiferido.desdeCuota(cuotaMensual: cuota, cuotas: 3),
          throwsA(isA<ValidacionException>()),
        );
      });
    }
  });

  group('generar', () {
    final plan = PlanDiferido.desdeTotal(montoTotal: 100, cuotas: 3);

    test('crea N gastos TC que comparten grupo y suman el total', () {
      final cuotas = plan.generar(
        fecha: compra,
        tarjetaId: 7,
        categoriaId: 2,
        descripcion: 'Televisor',
        plantillaId: 4,
      );
      expect(cuotas, hasLength(3));
      expect(cuotas.map((c) => c.monto), [33.34, 33.33, 33.33]);
      expect(centavos(cuotas), 10000);
      expect(cuotas.map((c) => c.cuotaActual), [1, 2, 3]);
      for (final c in cuotas) {
        expect(c.tipo, TipoTransaccion.gasto);
        expect(c.metodoPago, MetodoPago.tarjetaCredito);
        expect(c.tarjetaId, 7);
        expect(c.categoriaId, 2);
        expect(c.plantillaId, 4);
        expect(c.descripcion, 'Televisor');
        expect(c.totalCuotas, 3);
        expect(c.esDiferido, isTrue);
        expect(c.id, isNull);
      }
      expect(cuotas.map((c) => c.grupoDiferidoId).toSet(), hasLength(1));
      expect(cuotas.first.grupoDiferidoId, isNotEmpty);
    });

    test('usa el grupo indicado o genera uno nuevo cada vez', () {
      expect(
        plan
            .generar(fecha: compra, tarjetaId: 1, grupoDiferidoId: 'abc')
            .map((c) => c.grupoDiferidoId),
        everyElement('abc'),
      );
      final a = plan.generar(fecha: compra, tarjetaId: 1).first.grupoDiferidoId;
      final b = plan.generar(fecha: compra, tarjetaId: 1).first.grupoDiferidoId;
      expect(a, isNot(b));
      expect(PlanDiferido.nuevoGrupoId(), matches(RegExp(r'^[0-9a-f]{32}$')));
    });

    test('una cuota por mes, conservando el día y la hora', () {
      final cuotas = plan.generar(fecha: compra, tarjetaId: 1);
      expect(cuotas.map((c) => c.fecha), [
        DateTime(2026, 12, 10, 14, 30),
        DateTime(2027, 1, 10, 14, 30),
        DateTime(2027, 2, 10, 14, 30),
      ]);
    });

    test('cambio de año: noviembre con 4 cuotas', () {
      final cuotas = PlanDiferido.desdeTotal(
        montoTotal: 400,
        cuotas: 4,
      ).generar(fecha: DateTime(2026, 11, 15), tarjetaId: 1);
      expect(cuotas.map((c) => (c.fecha.year, c.fecha.month)), [
        (2026, 11),
        (2026, 12),
        (2027, 1),
        (2027, 2),
      ]);
    });

    test('31 de enero: febrero cae el 28 y marzo vuelve al 31', () {
      final cuotas = PlanDiferido.desdeTotal(
        montoTotal: 400,
        cuotas: 5,
      ).generar(fecha: DateTime(2026, 1, 31, 8), tarjetaId: 1);
      expect(cuotas.map((c) => c.fecha), [
        DateTime(2026, 1, 31, 8),
        DateTime(2026, 2, 28, 8),
        DateTime(2026, 3, 31, 8),
        DateTime(2026, 4, 30, 8),
        DateTime(2026, 5, 31, 8),
      ]);
    });

    test('31 de enero en año bisiesto: febrero cae el 29', () {
      final cuotas = plan.generar(fecha: DateTime(2028, 1, 31), tarjetaId: 1);
      expect(cuotas[1].fecha, DateTime(2028, 2, 29));
      expect(cuotas[2].fecha, DateTime(2028, 3, 31));
    });

    test('31 de diciembre cruza el año y febrero', () {
      final cuotas = plan.generar(fecha: DateTime(2026, 12, 31), tarjetaId: 1);
      expect(cuotas.map((c) => c.fecha), [
        DateTime(2026, 12, 31),
        DateTime(2027, 1, 31),
        DateTime(2027, 2, 28),
      ]);
    });

    test('un plan de 60 cuotas llega hasta 5 años después', () {
      final cuotas = PlanDiferido.desdeTotal(
        montoTotal: 6000,
        cuotas: 60,
      ).generar(fecha: DateTime(2026, 12, 14), tarjetaId: 1);
      expect(cuotas.last.cuotaActual, 60);
      expect(cuotas.last.fecha, DateTime(2031, 11, 14));
      expect(centavos(cuotas), 600000);
    });
  });

  group('desdeGrupo y ordenarGrupo', () {
    List<Transaccion> grupo() => PlanDiferido.desdeTotal(
      montoTotal: 100,
      cuotas: 3,
    ).generar(fecha: compra, tarjetaId: 1, grupoDiferidoId: 'g1');

    test('reconstruye el plan sin importar el orden recibido', () {
      final cuotas = grupo();
      final desordenadas = [cuotas[2], cuotas[0], cuotas[1]];
      final plan = PlanDiferido.desdeGrupo(desordenadas);
      expect(plan.montosCentavos, [3334, 3333, 3333]);
      expect(plan.montoTotal, 100);
      expect(
        PlanDiferido.ordenarGrupo(desordenadas).map((c) => c.cuotaActual),
        [1, 2, 3],
      );
    });

    test('ida y vuelta: desdeGrupo(generar(plan)) conserva el plan', () {
      for (final n in [2, 7, 12, 60]) {
        final plan = PlanDiferido.desdeTotal(montoTotal: 1234.57, cuotas: n);
        final de = PlanDiferido.desdeGrupo(
          plan.generar(fecha: compra, tarjetaId: 1),
        );
        expect(de.montosCentavos, plan.montosCentavos, reason: '$n cuotas');
      }
    });

    test('sin cuotas lanza ValidacionException', () {
      expect(
        () => PlanDiferido.desdeGrupo(const []),
        throwsA(isA<ValidacionException>()),
      );
    });

    test('grupo incompleto (falta una cuota) lanza ValidacionException', () {
      final cuotas = grupo();
      expect(
        () => PlanDiferido.desdeGrupo([cuotas[0], cuotas[1]]),
        throwsA(isA<ValidacionException>()),
      );
      expect(
        () => PlanDiferido.ordenarGrupo([cuotas[0], cuotas[2]]),
        throwsA(isA<ValidacionException>()),
        reason: 'faltaba la 2',
      );
      expect(
        () => PlanDiferido.ordenarGrupo([cuotas[1], cuotas[2]]),
        throwsA(isA<ValidacionException>()),
        reason: 'faltaba la 1',
      );
    });

    test('cuota duplicada o de otro grupo lanza ValidacionException', () {
      final cuotas = grupo();
      expect(
        () => PlanDiferido.ordenarGrupo([...cuotas, cuotas[0]]),
        throwsA(isA<ValidacionException>()),
      );
      final ajena = PlanDiferido.desdeTotal(
        montoTotal: 100,
        cuotas: 3,
      ).generar(fecha: compra, tarjetaId: 1, grupoDiferidoId: 'otro');
      expect(
        () => PlanDiferido.ordenarGrupo([cuotas[0], ajena[1], cuotas[2]]),
        throwsA(isA<ValidacionException>()),
      );
    });

    test('un gasto corriente no es un grupo', () {
      expect(
        () => PlanDiferido.ordenarGrupo([
          Transaccion.gasto(
            monto: 10,
            fecha: compra,
            metodoPago: MetodoPago.tarjetaCredito,
            tarjetaId: 1,
          ),
        ]),
        throwsA(isA<ValidacionException>()),
      );
    });

    test('cuotas de planes con distinto total no se mezclan', () {
      final tres = grupo();
      final dos = PlanDiferido.desdeTotal(
        montoTotal: 100,
        cuotas: 2,
      ).generar(fecha: compra, tarjetaId: 1, grupoDiferidoId: 'g1');
      expect(
        () => PlanDiferido.ordenarGrupo([tres[0], dos[1]]),
        throwsA(isA<ValidacionException>()),
      );
    });
  });
}
