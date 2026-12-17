import 'package:finanzas_offline/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TarjetaCredito tarjeta({
    int? id = 1,
    double? cupo = 1000,
    int corte = 20,
    int pago = 5,
  }) => TarjetaCredito(
    id: id,
    nombre: 'Visa',
    cupoTotal: cupo,
    diaCorte: corte,
    diaPago: pago,
  );

  final fecha = DateTime(2026, 12, 10, 9);

  group('Validación', () {
    test('recorta el nombre y rechaza uno vacío', () {
      expect(
        TarjetaCredito(nombre: '  Diners  ', diaCorte: 1, diaPago: 2).nombre,
        'Diners',
      );
      for (final nombre in ['', '   ']) {
        expect(
          () => TarjetaCredito(nombre: nombre, diaCorte: 1, diaPago: 2),
          throwsA(isA<ValidacionException>()),
          reason: 'nombre "$nombre"',
        );
      }
    });

    for (final cupo in [0.0, -1.0, 0.004, double.nan, double.infinity]) {
      test('rechaza cupo $cupo', () {
        expect(() => tarjeta(cupo: cupo), throwsA(isA<ValidacionException>()));
      });
    }

    test('el cupo es opcional y se redondea a centavos', () {
      expect(tarjeta(cupo: null).cupoTotal, isNull);
      expect(tarjeta(cupo: 1000.456).cupoTotal, 1000.46);
    });

    for (final dia in [0, -3, 32, 100]) {
      test('rechaza día de corte o de pago $dia', () {
        expect(() => tarjeta(corte: dia), throwsA(isA<ValidacionException>()));
        expect(() => tarjeta(pago: dia), throwsA(isA<ValidacionException>()));
      });
    }

    test('acepta los días límite 1 y 31', () {
      expect(tarjeta(corte: 1, pago: 31).diaPago, 31);
      expect(tarjeta(corte: 31, pago: 1).diaCorte, 31);
    });

    test('el color debe ser #RRGGBB y se normaliza a mayúsculas', () {
      for (final malo in ['#12', 'rojo', '#GGGGGG', '4F46E5', '#4F46E5FF']) {
        expect(
          () => TarjetaCredito(
            nombre: 'X',
            diaCorte: 1,
            diaPago: 1,
            colorHex: malo,
          ),
          throwsA(isA<ValidacionException>()),
          reason: malo,
        );
      }
      final t = TarjetaCredito(
        nombre: 'X',
        diaCorte: 1,
        diaPago: 1,
        colorHex: ' #4f46e5 ',
      );
      expect(t.colorHex, '#4F46E5');
      expect(t.colorArgb, 0xFF4F46E5);
      expect(
        TarjetaCredito(nombre: 'X', diaCorte: 1, diaPago: 1).colorHex,
        TarjetaCredito.colorPorDefecto,
      );
    });
  });

  group('Deuda actual (calcularDeudaActual)', () {
    test('sin movimientos o sin id es \$0.00', () {
      expect(tarjeta().calcularDeudaActual([]), 0);
      expect(
        tarjeta(id: null).calcularDeudaActual([
          Transaccion.gasto(
            monto: 50,
            fecha: fecha,
            metodoPago: MetodoPago.tarjetaCredito,
            tarjetaId: 1,
          ),
        ]),
        0,
      );
    });

    test('suma compras corrientes y resta pagos', () {
      final movs = [
        Transaccion.gasto(
          monto: 120.50,
          fecha: fecha,
          metodoPago: MetodoPago.tarjetaCredito,
          tarjetaId: 1,
        ),
        Transaccion.gasto(
          monto: 30,
          fecha: fecha,
          metodoPago: MetodoPago.tarjetaCredito,
          tarjetaId: 1,
        ),
        Transaccion.pagoTarjeta(monto: 50.25, fecha: fecha, tarjetaId: 1),
      ];
      expect(tarjeta().calcularDeudaActual(movs), 100.25);
    });

    test('ignora efectivo, ingresos y otras tarjetas', () {
      final movs = [
        Transaccion.ingreso(monto: 1000, fecha: fecha),
        Transaccion.gasto(monto: 40, fecha: fecha),
        Transaccion.gasto(
          monto: 70,
          fecha: fecha,
          metodoPago: MetodoPago.tarjetaCredito,
          tarjetaId: 2,
        ),
        Transaccion.pagoTarjeta(monto: 10, fecha: fecha, tarjetaId: 2),
        Transaccion.gasto(
          monto: 15,
          fecha: fecha,
          metodoPago: MetodoPago.tarjetaCredito,
          tarjetaId: 1,
        ),
      ];
      expect(tarjeta().calcularDeudaActual(movs), 15);
      expect(tarjeta(id: 2).calcularDeudaActual(movs), 60);
    });

    test('un diferido suma TODAS las cuotas desde el día de la compra', () {
      final cuotas = PlanDiferido.desdeTotal(
        montoTotal: 100,
        cuotas: 3,
      ).generar(fecha: fecha, tarjetaId: 1);
      expect(tarjeta().calcularDeudaActual(cuotas), 100);
    });

    test('pagar de más deja saldo a favor (deuda negativa)', () {
      final movs = [
        Transaccion.gasto(
          monto: 100,
          fecha: fecha,
          metodoPago: MetodoPago.tarjetaCredito,
          tarjetaId: 1,
        ),
        Transaccion.pagoTarjeta(monto: 130, fecha: fecha, tarjetaId: 1),
      ];
      expect(tarjeta().calcularDeudaActual(movs), -30);
    });

    test('no arrastra error de coma flotante', () {
      final movs = [
        for (final m in [0.1, 0.2])
          Transaccion.gasto(
            monto: m,
            fecha: fecha,
            metodoPago: MetodoPago.tarjetaCredito,
            tarjetaId: 1,
          ),
      ];
      expect(tarjeta().calcularDeudaActual(movs), 0.3);
    });
  });

  group('Uso de cupo', () {
    test('porcentaje y disponible con cupo', () {
      final t = tarjeta(cupo: 1000);
      expect(t.calcularPorcentajeUsoCupo(250), 25);
      expect(t.calcularCupoDisponible(250), 750);
      expect(t.calcularPorcentajeUsoCupo(1000), 100);
      expect(t.calcularCupoDisponible(1000), 0);
    });

    test('cupo sobrepasado: más de 100 % y disponible negativo', () {
      final t = tarjeta(cupo: 1000);
      expect(t.calcularPorcentajeUsoCupo(1200), closeTo(120, 1e-9));
      expect(t.calcularCupoDisponible(1200), -200);
    });

    test('saldo a favor no cuenta como uso ni amplía el cupo', () {
      final t = tarjeta(cupo: 1000);
      expect(t.calcularPorcentajeUsoCupo(-30), 0);
      expect(t.calcularCupoDisponible(-30), 1000);
    });

    test('sin cupo registrado devuelve null', () {
      final t = tarjeta(cupo: null);
      expect(t.calcularPorcentajeUsoCupo(500), isNull);
      expect(t.calcularCupoDisponible(500), isNull);
    });
  });

  group('proximaFechaPago', () {
    test('el mismo día de pago cuenta como "hoy" (incluso a mediodía)', () {
      expect(
        tarjeta(pago: 5).proximaFechaPago(DateTime(2026, 12, 5, 15, 30)),
        DateTime(2026, 12, 5),
      );
    });

    test('si ya pasó el día, salta al mes siguiente', () {
      expect(
        tarjeta(pago: 5).proximaFechaPago(DateTime(2026, 12, 6)),
        DateTime(2027, 1, 5),
        reason: 'cambio de año',
      );
      expect(
        tarjeta(pago: 5).proximaFechaPago(DateTime(2026, 12, 1)),
        DateTime(2026, 12, 5),
      );
    });

    test('día 31 en meses cortos cae en el último día', () {
      final t = tarjeta(pago: 31);
      expect(t.proximaFechaPago(DateTime(2026, 2, 1)), DateTime(2026, 2, 28));
      expect(t.proximaFechaPago(DateTime(2026, 2, 28)), DateTime(2026, 2, 28));
      expect(t.proximaFechaPago(DateTime(2026, 4, 15)), DateTime(2026, 4, 30));
      expect(t.proximaFechaPago(DateTime(2026, 1, 31)), DateTime(2026, 1, 31));
      expect(
        t.proximaFechaPago(DateTime(2026, 2, 28, 23, 59)),
        DateTime(2026, 2, 28),
      );
    });

    test('día 31 después del último día de un mes corto pasa al siguiente', () {
      final t = tarjeta(pago: 31);
      expect(t.proximaFechaPago(DateTime(2026, 4, 30)), DateTime(2026, 4, 30));
      expect(t.proximaFechaPago(DateTime(2026, 5, 1)), DateTime(2026, 5, 31));
      expect(
        t.proximaFechaPago(DateTime(2026, 12, 31)),
        DateTime(2026, 12, 31),
      );
    });

    test('febrero bisiesto admite 29', () {
      final t = tarjeta(pago: 31);
      expect(t.proximaFechaPago(DateTime(2028, 2, 10)), DateTime(2028, 2, 29));
      expect(
        tarjeta(pago: 30).proximaFechaPago(DateTime(2027, 1, 31)),
        DateTime(2027, 2, 28),
        reason: 'día 30 desde el 31 de enero: ya pasó, febrero tiene 28',
      );
    });

    test('siempre devuelve una medianoche y no es anterior a hoy', () {
      for (final dia in [1, 15, 28, 29, 30, 31]) {
        final t = tarjeta(pago: dia);
        var d = DateTime(2027, 12, 20);
        for (var i = 0; i < 90; i++, d = d.add(const Duration(days: 1))) {
          final p = t.proximaFechaPago(d.add(const Duration(hours: 13)));
          expect(p, inicioDelDia(p));
          expect(p.isBefore(inicioDelDia(d)), isFalse, reason: '$dia $d');
          expect(p.difference(d).inDays, lessThan(32));
        }
      }
    });
  });

  group('copyWith, igualdad y limpiarCupo', () {
    test('copyWith conserva lo no indicado y revalida', () {
      final t = tarjeta();
      final c = t.copyWith(nombre: 'Master', diaPago: 31);
      expect(c.nombre, 'Master');
      expect(c.diaPago, 31);
      expect(c.cupoTotal, 1000);
      expect(c.id, 1);
      expect(
        () => t.copyWith(diaCorte: 40),
        throwsA(isA<ValidacionException>()),
      );
    });

    test('limpiarCupo deja la tarjeta sin cupo', () {
      expect(tarjeta().copyWith(limpiarCupo: true).cupoTotal, isNull);
    });

    test('igualdad por valor', () {
      expect(tarjeta(), tarjeta());
      expect(tarjeta().hashCode, tarjeta().hashCode);
      expect(tarjeta(), isNot(tarjeta(pago: 6)));
      expect(tarjeta(), isNot(tarjeta(cupo: null)));
    });
  });
}
