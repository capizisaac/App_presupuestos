import 'package:finanzas_offline/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const calculadora = CalculadoraSaldos();
  final fecha = DateTime(2026, 12, 10, 9);

  Transaccion ingreso(double m) => Transaccion.ingreso(monto: m, fecha: fecha);
  Transaccion efectivo(double m) => Transaccion.gasto(monto: m, fecha: fecha);
  Transaccion tc(double m, [int tarjeta = 1]) => Transaccion.gasto(
    monto: m,
    fecha: fecha,
    metodoPago: MetodoPago.tarjetaCredito,
    tarjetaId: tarjeta,
  );
  Transaccion pago(double m, [int tarjeta = 1]) =>
      Transaccion.pagoTarjeta(monto: m, fecha: fecha, tarjetaId: tarjeta);

  group('ReglasContables (tabla de impactos)', () {
    test('ingreso: suma efectivo, nada más', () {
      final t = ingreso(100);
      expect(t.impactoEfectivo, 100);
      expect(t.impactoDeuda, 0);
      expect(t.impactoPresupuesto, 0);
    });

    test('gasto en efectivo: resta efectivo y suma al presupuesto', () {
      final t = efectivo(40);
      expect(t.impactoEfectivo, -40);
      expect(t.impactoDeuda, 0);
      expect(t.impactoPresupuesto, 40);
    });

    test('gasto con tarjeta: suma deuda y presupuesto, sin tocar efectivo', () {
      final t = tc(60);
      expect(t.impactoEfectivo, 0);
      expect(t.impactoDeuda, 60);
      expect(t.impactoPresupuesto, 60);
    });

    test('pago de tarjeta: resta efectivo y deuda, sin tocar presupuesto', () {
      final t = pago(25);
      expect(t.impactoEfectivo, -25);
      expect(t.impactoDeuda, -25);
      expect(t.impactoPresupuesto, 0);
    });
  });

  group('CalculadoraSaldos', () {
    test('sin movimientos: todo en cero', () {
      final s = calculadora.calcular(const []);
      expect(s.efectivoDisponible, 0);
      expect(s.deudaTotal, 0);
      expect(s.saldoAFavorTotal, 0);
      expect(s.balanceNetoReal, 0);
      expect(s.enDeficit, isFalse);
      expect(s.deudaDe(1), 0);
      expect(s.deudaDe(null), 0);
      expect(SaldosActuales.vacio.balanceNetoReal, 0);
    });

    test('solo efectivo: balance = ingresos − gastos', () {
      final s = calculadora.calcular([ingreso(1000), efectivo(250.50)]);
      expect(s.efectivoDisponible, 749.50);
      expect(s.deudaTotal, 0);
      expect(s.balanceNetoReal, 749.50);
    });

    test(
      'un gasto con tarjeta no baja el efectivo pero sí el balance real',
      () {
        final s = calculadora.calcular([ingreso(1000), tc(300)]);
        expect(s.efectivoDisponible, 1000);
        expect(s.deudaDe(1), 300);
        expect(s.deudaTotal, 300);
        expect(s.balanceNetoReal, 700);
      },
    );

    test('pagar la tarjeta mueve efectivo a deuda y NO cambia el balance', () {
      final antes = calculadora.calcular([
        ingreso(1000),
        efectivo(100),
        tc(200),
      ]);
      final despues = calculadora.calcular([
        ingreso(1000),
        efectivo(100),
        tc(200),
        pago(50),
      ]);
      expect(antes.efectivoDisponible, 900);
      expect(antes.deudaTotal, 200);
      expect(antes.balanceNetoReal, 700);

      expect(despues.efectivoDisponible, 850);
      expect(despues.deudaTotal, 150);
      expect(despues.balanceNetoReal, 700);
    });

    test('saldar la deuda deja balance = efectivo', () {
      final s = calculadora.calcular([ingreso(500), tc(120), pago(120)]);
      expect(s.deudaDe(1), 0);
      expect(s.deudaTotal, 0);
      expect(s.efectivoDisponible, 380);
      expect(s.balanceNetoReal, 380);
    });

    test('saldo a favor: pagar de más suma al balance en vez de restar', () {
      final s = calculadora.calcular([ingreso(1000), tc(100), pago(130)]);
      expect(s.deudaDe(1), -30);
      expect(s.deudaTotal, 0, reason: 'el saldo a favor no es deuda');
      expect(s.saldoAFavorTotal, 30);
      expect(s.efectivoDisponible, 870);
      expect(s.balanceNetoReal, 900);
    });

    test('saldo a favor de una tarjeta no compensa la deuda de otra', () {
      final s = calculadora.calcular([
        ingreso(1000),
        tc(100, 1),
        pago(130, 1), // tarjeta 1: −30
        tc(200, 2), // tarjeta 2: +200
      ]);
      expect(s.deudaDe(1), -30);
      expect(s.deudaDe(2), 200);
      expect(s.deudaTotal, 200);
      expect(s.saldoAFavorTotal, 30);
      expect(s.efectivoDisponible, 870);
      expect(s.balanceNetoReal, 870 - 200 + 30);
    });

    test('déficit cuando la deuda supera el efectivo', () {
      final s = calculadora.calcular([ingreso(100), tc(250)]);
      expect(s.balanceNetoReal, -150);
      expect(s.enDeficit, isTrue);
    });

    test('un diferido cuenta todas sus cuotas como deuda desde el inicio', () {
      final cuotas = PlanDiferido.desdeTotal(
        montoTotal: 100,
        cuotas: 3,
      ).generar(fecha: fecha, tarjetaId: 1);
      final s = calculadora.calcular([ingreso(500), ...cuotas]);
      expect(s.deudaDe(1), 100);
      expect(s.efectivoDisponible, 500);
      expect(s.balanceNetoReal, 400);
    });

    test('deuda por tarjeta separada y deudaDe de una tarjeta ajena es 0', () {
      final s = calculadora.calcular([tc(10, 1), tc(20, 2), tc(5, 1)]);
      expect(s.deudaPorTarjeta, {1: 15.0, 2: 20.0});
      expect(s.deudaDe(3), 0);
    });

    test('redondea a centavos (0.1 + 0.2)', () {
      final s = calculadora.calcular([
        ingreso(0.1),
        ingreso(0.2),
        tc(0.1),
        tc(0.2),
      ]);
      expect(s.efectivoDisponible, 0.3);
      expect(s.deudaDe(1), 0.3);
      expect(s.balanceNetoReal, 0);
    });

    test('el mapa de deudas no se puede modificar', () {
      final s = calculadora.calcular([tc(10)]);
      expect(() => s.deudaPorTarjeta[9] = 1, throwsUnsupportedError);
    });

    test(
      'totales agrupados (SQL) dan lo mismo que movimiento a movimiento',
      () {
        final movs = [
          ingreso(1000),
          ingreso(250.25),
          efectivo(80),
          efectivo(19.99),
          tc(300, 1),
          tc(45.45, 2),
          pago(100, 1),
          pago(5, 2),
          ...PlanDiferido.desdeTotal(
            montoTotal: 100,
            cuotas: 3,
          ).generar(fecha: fecha, tarjetaId: 2),
        ];
        final agrupados = <(TipoTransaccion, MetodoPago, int?), int>{};
        for (final m in movs) {
          final k = (m.tipo, m.metodoPago, m.tarjetaId);
          agrupados[k] = (agrupados[k] ?? 0) + dolaresACentavos(m.monto);
        }
        final totales = [
          for (final e in agrupados.entries)
            TotalMovimientos(
              tipo: e.key.$1,
              metodoPago: e.key.$2,
              tarjetaId: e.key.$3,
              monto: centavosADolares(e.value),
            ),
        ];
        final a = calculadora.calcular(movs);
        final b = calculadora.calcular(totales);
        expect(b.efectivoDisponible, a.efectivoDisponible);
        expect(b.deudaPorTarjeta, a.deudaPorTarjeta);
        expect(b.balanceNetoReal, a.balanceNetoReal);
      },
    );

    test('TotalMovimientos redondea y compara por valor', () {
      TotalMovimientos t(double m) => TotalMovimientos(
        tipo: TipoTransaccion.gasto,
        metodoPago: MetodoPago.efectivo,
        tarjetaId: null,
        monto: m,
      );
      expect(t(10.004).monto, 10);
      expect(t(5), t(5));
      expect(t(5).hashCode, t(5).hashCode);
      expect(t(5), isNot(t(6)));
    });
  });

  group('AvisoPago y avisoVigente', () {
    const planificador = PlanificadorAvisosPago();
    TarjetaCredito tarjeta({int pago = 15}) =>
        TarjetaCredito(id: 4, nombre: 'Visa', diaCorte: 1, diaPago: pago);

    test('id de notificación propio por tarjeta', () {
      expect(AvisoPago.idNotificacion(4), 1000004);
      expect(AvisoPago.idNotificacion(1), isNot(AvisoPago.idNotificacion(2)));
    });

    test('0 a 3 días antes del pago hay aviso, con sus días restantes', () {
      for (final (dia, dias) in [(12, 3), (13, 2), (14, 1), (15, 0)]) {
        final aviso = planificador.avisoVigente(
          tarjeta(),
          80,
          DateTime(2026, 12, dia, 18, 45),
        );
        expect(aviso, isNotNull, reason: 'día $dia');
        expect(aviso!.diasRestantes, dias, reason: 'día $dia');
        expect(aviso.fechaPago, DateTime(2026, 12, 15));
        expect(aviso.deuda, 80);
        expect(aviso.tarjeta.id, 4);
      }
    });

    test('4 o más días antes no hay aviso', () {
      expect(
        planificador.avisoVigente(
          tarjeta(),
          80,
          DateTime(2026, 12, 11, 23, 59),
        ),
        isNull,
      );
      expect(
        planificador.avisoVigente(tarjeta(), 80, DateTime(2026, 12, 1)),
        isNull,
      );
    });

    test('un día después del pago el siguiente vence en un mes: sin aviso', () {
      expect(
        planificador.avisoVigente(tarjeta(), 80, DateTime(2026, 12, 16)),
        isNull,
      );
    });

    test('sin deuda (o con saldo a favor) no hay aviso', () {
      for (final deuda in [0.0, -30.0]) {
        expect(
          planificador.avisoVigente(tarjeta(), deuda, DateTime(2026, 12, 14)),
          isNull,
        );
      }
    });

    test(
      'cruza el cambio de año: pago el 2 de enero visto el 30 de diciembre',
      () {
        final aviso = planificador.avisoVigente(
          tarjeta(pago: 2),
          10,
          DateTime(2026, 12, 30),
        )!;
        expect(aviso.fechaPago, DateTime(2027, 1, 2));
        expect(aviso.diasRestantes, 3);
      },
    );

    test('pago el día 31 en febrero se avisa 3 días antes del 28', () {
      final aviso = planificador.avisoVigente(
        tarjeta(pago: 31),
        10,
        DateTime(2027, 2, 25),
      )!;
      expect(aviso.fechaPago, DateTime(2027, 2, 28));
      expect(aviso.diasRestantes, 3);
      expect(
        planificador.avisoVigente(tarjeta(pago: 31), 10, DateTime(2027, 2, 24)),
        isNull,
      );
    });
  });

  group('proximoRecordatorio', () {
    const planificador = PlanificadorAvisosPago();
    TarjetaCredito tarjeta({int pago = 15}) =>
        TarjetaCredito(id: 4, nombre: 'Visa', diaCorte: 1, diaPago: pago);

    test('es 3 días antes del pago a las 9:00', () {
      expect(
        planificador.proximoRecordatorio(tarjeta(), 80, DateTime(2026, 12, 1)),
        DateTime(2026, 12, 12, 9),
      );
    });

    test('el mismo día, antes de las 9:00, todavía se programa para hoy', () {
      expect(
        planificador.proximoRecordatorio(
          tarjeta(),
          80,
          DateTime(2026, 12, 12, 8, 59),
        ),
        DateTime(2026, 12, 12, 9),
      );
    });

    test(
      'a las 9:00 en punto o después ya no es "posterior": va al mes siguiente',
      () {
        for (final ahora in [
          DateTime(2026, 12, 12, 9),
          DateTime(2026, 12, 12, 9, 1),
          DateTime(2026, 12, 14),
          DateTime(2026, 12, 15, 8),
        ]) {
          expect(
            planificador.proximoRecordatorio(tarjeta(), 80, ahora),
            DateTime(2027, 1, 12, 9),
            reason: '$ahora',
          );
        }
      },
    );

    test('sin deuda o con saldo a favor no hay recordatorio', () {
      expect(
        planificador.proximoRecordatorio(tarjeta(), 0, DateTime(2026, 12, 1)),
        isNull,
      );
      expect(
        planificador.proximoRecordatorio(tarjeta(), -5, DateTime(2026, 12, 1)),
        isNull,
      );
    });

    test('pago a inicios de mes: el aviso cae en el mes anterior', () {
      expect(
        planificador.proximoRecordatorio(
          tarjeta(pago: 2),
          10,
          DateTime(2026, 12, 20),
        ),
        DateTime(2026, 12, 30, 9),
      );
      expect(
        planificador.proximoRecordatorio(
          tarjeta(pago: 1),
          10,
          DateTime(2026, 12, 29),
        ),
        DateTime(2026, 12, 29, 9),
      );
    });

    test('pago el 31 en meses cortos', () {
      expect(
        planificador.proximoRecordatorio(
          tarjeta(pago: 31),
          10,
          DateTime(2027, 2, 1),
        ),
        DateTime(2027, 2, 25, 9),
      );
    });

    test(
      'siempre es posterior a ahora, a las 9:00 y 3 días antes de un pago',
      () {
        for (final dia in [1, 2, 3, 15, 28, 29, 30, 31]) {
          final t = tarjeta(pago: dia);
          var ahora = DateTime(2027, 12, 1);
          for (
            var i = 0;
            i < 400;
            i += 3, ahora = ahora.add(const Duration(days: 3, hours: 5))
          ) {
            final r = planificador.proximoRecordatorio(t, 1, ahora);
            expect(r, isNotNull, reason: 'pago $dia, $ahora');
            expect(r!.isAfter(ahora), isTrue, reason: 'pago $dia, $ahora → $r');
            expect(r.hour, 9);
            expect(r.minute, 0);
            expect(r.difference(ahora).inDays, lessThan(65));
            final pago = DateTime(r.year, r.month, r.day + 3);
            expect(
              t.proximaFechaPago(pago),
              pago,
              reason: 'pago $dia: $pago debe ser un día de pago real',
            );
          }
        }
      },
    );
  });
}
