/// Criterios contables de tarjetas de crédito a nivel de dominio:
/// (a) gasto TC corriente, (b) diferido en cuotas, (c) pago de tarjeta.
library;

import 'package:finanzas_offline/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const calculadora = CalculadoraPresupuesto();
  const saldos = CalculadoraSaldos();
  final diciembre = PeriodoPresupuesto.mesDe(DateTime(2026, 12));
  final dia = DateTime(2026, 12, 10, 12);

  final comida = Categoria(id: 1, nombre: 'Comida', porcentaje: 40);
  final ocio = Categoria(id: 2, nombre: 'Ocio', porcentaje: 10);
  final categorias = [comida, ocio];
  final configuracion = ConfiguracionPresupuesto(ingresoProyectado: 1000);

  ResumenPresupuesto resumen(
    Iterable<Transaccion> movs, [
    PeriodoPresupuesto? periodo,
  ]) => calculadora.calcular(
    categorias: categorias,
    transacciones: movs,
    configuracion: configuracion,
    periodo: periodo ?? diciembre,
  );

  double gastado(ResumenPresupuesto r, Categoria c) =>
      r.categorias.firstWhere((e) => e.categoria.id == c.id).gastado;

  Transaccion ingreso(double m) => Transaccion.ingreso(monto: m, fecha: dia);

  Transaccion gastoTc(double m, {Categoria? cat, int tarjeta = 1}) =>
      Transaccion.gasto(
        monto: m,
        fecha: dia,
        categoriaId: (cat ?? comida).id,
        metodoPago: MetodoPago.tarjetaCredito,
        tarjetaId: tarjeta,
      );

  group('Criterio (a): gasto TC corriente suma a la categoría y a la deuda, '
      'sin restar efectivo', () {
    test('(a) la barra de la categoría sube y el efectivo no se mueve', () {
      final movs = [ingreso(1000), gastoTc(120)];
      final r = resumen(movs);
      final s = saldos.calcular(movs);

      expect(gastado(r, comida), 120, reason: 'suma a la barra de Comida');
      expect(r.gastosTotales, 120, reason: 'suma al gasto total');
      expect(r.gastosConTarjeta, 120);
      expect(r.gastosEnEfectivo, 0);
      expect(s.deudaDe(1), 120, reason: 'suma a la deuda de la TC');
      expect(s.efectivoDisponible, 1000, reason: 'no resta efectivo');
    });

    test('(a) mezclado con efectivo: cada gasto va a su sitio', () {
      final movs = [
        ingreso(1000),
        Transaccion.gasto(monto: 30, fecha: dia, categoriaId: comida.id),
        gastoTc(70),
      ];
      final r = resumen(movs);
      final s = saldos.calcular(movs);
      expect(gastado(r, comida), 100);
      expect(r.gastosEnEfectivo, 30);
      expect(r.gastosConTarjeta, 70);
      expect(s.efectivoDisponible, 970);
      expect(s.deudaTotal, 70);
      expect(s.balanceNetoReal, 900);
    });

    test(
      '(a) el gasto con TC también dispara estado de exceso en la barra',
      () {
        final r = resumen([gastoTc(450)]); // tope Comida = 400
        expect(
          r.categorias.firstWhere((e) => e.categoria.id == 1).estado,
          EstadoAlerta.exceso,
        );
        expect(r.categoriasEnExceso.map((e) => e.categoria.id), [1]);
      },
    );
  });

  group('Criterio (b): diferido en N cuotas, una cuota por periodo, sin '
      'intereses', () {
    final cuotas = PlanDiferido.desdeTotal(
      montoTotal: 100,
      cuotas: 3,
    ).generar(fecha: dia, tarjetaId: 1, categoriaId: comida.id);
    final enero = PeriodoPresupuesto.mesDe(DateTime(2027, 1));
    final febrero = PeriodoPresupuesto.mesDe(DateTime(2027, 2));
    final marzo = PeriodoPresupuesto.mesDe(DateTime(2027, 3));

    test('(b) el periodo actual suma solo la cuota 1 a la categoría', () {
      final r = resumen(cuotas);
      expect(gastado(r, comida), 33.34);
      expect(r.gastosTotales, 33.34);
      expect(r.gastosConTarjeta, 33.34);
    });

    test('(b) el mes siguiente suma la cuota siguiente', () {
      expect(gastado(resumen(cuotas, enero), comida), 33.33);
      expect(gastado(resumen(cuotas, febrero), comida), 33.33);
      expect(
        gastado(resumen(cuotas, marzo), comida),
        0,
        reason: 'el plan ya terminó',
      );
    });

    test(
      '(b) sin intereses: las cuotas de cada mes suman exactamente el total',
      () {
        final porMes = [
          for (final p in [diciembre, enero, febrero, marzo])
            gastado(resumen(cuotas, p), comida),
        ];
        final centavos = porMes.fold<int>(0, (s, m) => s + dolaresACentavos(m));
        expect(centavos, 10000, reason: 'suma de cuotas = total digitado');
      },
    );

    test(
      '(b) la deuda de la TC suma el total completo desde el primer día',
      () {
        expect(saldos.calcular(cuotas).deudaDe(1), 100);
        // Aun mirando solo diciembre, la deuda ya es la del plan completo.
        final soloDic = cuotas.where((c) => diciembre.contiene(c.fecha));
        expect(soloDic, hasLength(1));
        expect(saldos.calcular(cuotas).deudaTotal, 100);
      },
    );

    test('(b) no toca el efectivo ni cuando llega la cuota', () {
      final movs = [ingreso(500), ...cuotas];
      expect(saldos.calcular(movs).efectivoDisponible, 500);
    });

    test(
      '(b) 12 cuotas de un total que no divide: ningún mes pasa de +1 centavo',
      () {
        final plan = PlanDiferido.desdeTotal(montoTotal: 1000.01, cuotas: 12);
        final gen = plan.generar(
          fecha: DateTime(2026, 12, 20),
          tarjetaId: 1,
          categoriaId: comida.id,
        );
        var total = 0;
        for (var m = 0; m < 12; m++) {
          final p = PeriodoPresupuesto.mesDe(DateTime(2026, 12 + m));
          final g = gastado(resumen(gen, p), comida);
          expect(g, greaterThan(83.3));
          expect(g, lessThan(83.4));
          total += dolaresACentavos(g);
        }
        expect(total, 100001);
      },
    );

    test(
      '(b) compra el 31 de enero: cada mes recibe exactamente una cuota',
      () {
        final gen = PlanDiferido.desdeTotal(montoTotal: 90, cuotas: 3).generar(
          fecha: DateTime(2026, 1, 31),
          tarjetaId: 1,
          categoriaId: comida.id,
        );
        for (final mes in [1, 2, 3]) {
          final p = PeriodoPresupuesto.mesDe(DateTime(2026, mes));
          expect(gastado(resumen(gen, p), comida), 30, reason: 'mes $mes');
        }
        expect(
          gastado(
            resumen(gen, PeriodoPresupuesto.mesDe(DateTime(2026, 4))),
            comida,
          ),
          0,
        );
      },
    );

    test('(b) valor de cuota digitado: total = cuota × cuotas', () {
      final plan = PlanDiferido.desdeCuota(cuotaMensual: 45, cuotas: 4);
      expect(plan.montoTotal, 180);
      final gen = plan.generar(fecha: dia, tarjetaId: 1, categoriaId: ocio.id);
      expect(gastado(resumen(gen), ocio), 45);
      expect(saldos.calcular(gen).deudaDe(1), 180);
    });
  });

  group('Criterio (c): pago de tarjeta resta efectivo y deuda, sin tocar '
      'barras ni gasto total', () {
    final compras = [ingreso(1000), gastoTc(200)];
    final pago = Transaccion.pagoTarjeta(monto: 150, fecha: dia, tarjetaId: 1);

    test('(c) las barras y el gasto total no cambian', () {
      final antes = resumen(compras);
      final despues = resumen([...compras, pago]);

      expect(despues.gastosTotales, antes.gastosTotales);
      expect(despues.gastosTotales, 200);
      expect(despues.gastosConTarjeta, antes.gastosConTarjeta);
      for (final c in categorias) {
        expect(gastado(despues, c), gastado(antes, c), reason: c.nombre);
      }
      expect(despues.gastoSinCategoria, antes.gastoSinCategoria);
      expect(despues.estadoTotal, antes.estadoTotal);
      expect(despues.ingresosTotales, antes.ingresosTotales);
    });

    test('(c) resta efectivo y reduce la deuda', () {
      final antes = saldos.calcular(compras);
      final despues = saldos.calcular([...compras, pago]);
      expect(despues.efectivoDisponible, antes.efectivoDisponible - 150);
      expect(despues.deudaDe(1), antes.deudaDe(1) - 150);
      expect(despues.deudaDe(1), 50);
      expect(despues.efectivoDisponible, 850);
    });

    test('(c) el balance neto real no cambia al pagar', () {
      expect(
        saldos.calcular([...compras, pago]).balanceNetoReal,
        saldos.calcular(compras).balanceNetoReal,
      );
    });

    test('(c) un pago grande tampoco provoca exceso en ninguna barra', () {
      final r = resumen([
        ingreso(100),
        gastoTc(10),
        Transaccion.pagoTarjeta(monto: 10, fecha: dia, tarjetaId: 1),
      ]);
      expect(r.gastosTotales, 10);
      expect(r.categoriasEnExceso, isEmpty);
      expect(r.estadoTotal, isNot(EstadoAlerta.exceso));
    });

    test('(c) un pago sin ningún gasto no mueve barras ni gasto total', () {
      final r = resumen([
        Transaccion.pagoTarjeta(monto: 500, fecha: dia, tarjetaId: 1),
      ]);
      expect(r.gastosTotales, 0);
      expect(r.gastoSinCategoria, 0);
      for (final c in categorias) {
        expect(gastado(r, c), 0);
      }
    });

    test('(c) el pago de otro mes no altera el mes visto', () {
      final enero = PeriodoPresupuesto.mesDe(DateTime(2027, 1));
      final pagoEnero = Transaccion.pagoTarjeta(
        monto: 50,
        fecha: DateTime(2027, 1, 5),
        tarjetaId: 1,
      );
      expect(resumen([...compras, pagoEnero]).gastosTotales, 200);
      expect(resumen([...compras, pagoEnero], enero).gastosTotales, 0);
    });
  });

  group('Resumen mensual vs saldos acumulados', () {
    test('ingresos y gastos son del mes; efectivo y deuda son acumulados', () {
      final noviembre = DateTime(2026, 11, 20);
      final movs = [
        Transaccion.ingreso(monto: 800, fecha: noviembre),
        Transaccion.gasto(
          monto: 100,
          fecha: noviembre,
          metodoPago: MetodoPago.tarjetaCredito,
          tarjetaId: 1,
          categoriaId: comida.id,
        ),
        ingreso(500),
        gastoTc(60),
      ];
      final r = resumen(movs);
      final s = saldos.calcular(movs);
      expect(r.ingresosTotales, 500, reason: 'solo diciembre');
      expect(r.gastosTotales, 60, reason: 'solo diciembre');
      expect(s.efectivoDisponible, 1300, reason: 'acumulado');
      expect(s.deudaDe(1), 160, reason: 'acumulado');
      expect(s.balanceNetoReal, 1140);
    });
  });
}
