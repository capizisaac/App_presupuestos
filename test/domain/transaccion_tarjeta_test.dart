import 'package:finanzas_offline/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final fecha = DateTime(2026, 12, 14, 10, 30);

  final invalida = throwsA(isA<ValidacionException>());

  Transaccion gastoTc({
    double monto = 50,
    int tarjetaId = 1,
    int? categoriaId = 2,
  }) => Transaccion.gasto(
    id: 9,
    monto: monto,
    fecha: fecha,
    categoriaId: categoriaId,
    descripcion: 'Compra',
    plantillaId: 3,
    metodoPago: MetodoPago.tarjetaCredito,
    tarjetaId: tarjetaId,
  );

  Transaccion cuota({int n = 1, int total = 3}) => Transaccion(
    id: 9,
    tipo: TipoTransaccion.gasto,
    monto: 33.33,
    fecha: fecha,
    categoriaId: 2,
    descripcion: 'Laptop',
    plantillaId: 3,
    metodoPago: MetodoPago.tarjetaCredito,
    tarjetaId: 1,
    totalCuotas: total,
    cuotaActual: n,
    grupoDiferidoId: 'g1',
  );

  group('Validación con tarjetas', () {
    test('un ingreso no puede llevar tarjeta ni pagarse con tarjeta', () {
      expect(
        () => Transaccion(
          tipo: TipoTransaccion.ingreso,
          monto: 10,
          fecha: fecha,
          tarjetaId: 1,
        ),
        invalida,
      );
      expect(
        () => Transaccion(
          tipo: TipoTransaccion.ingreso,
          monto: 10,
          fecha: fecha,
          metodoPago: MetodoPago.tarjetaCredito,
          tarjetaId: 1,
        ),
        invalida,
      );
    });

    test('un pago de tarjeta exige tarjeta y no admite categoría', () {
      expect(
        () => Transaccion(
          tipo: TipoTransaccion.pagoTarjeta,
          monto: 10,
          fecha: fecha,
        ),
        invalida,
      );
      expect(
        () => Transaccion(
          tipo: TipoTransaccion.pagoTarjeta,
          monto: 10,
          fecha: fecha,
          tarjetaId: 1,
          categoriaId: 2,
        ),
        invalida,
      );
    });

    test(
      'un pago de tarjeta no puede ser él mismo "con tarjeta" ni diferido',
      () {
        expect(
          () => Transaccion(
            tipo: TipoTransaccion.pagoTarjeta,
            monto: 10,
            fecha: fecha,
            tarjetaId: 1,
            metodoPago: MetodoPago.tarjetaCredito,
          ),
          invalida,
        );
        expect(
          () => Transaccion(
            tipo: TipoTransaccion.pagoTarjeta,
            monto: 10,
            fecha: fecha,
            tarjetaId: 1,
            totalCuotas: 3,
            grupoDiferidoId: 'g',
          ),
          invalida,
        );
      },
    );

    test('un pago de tarjeta válido', () {
      final p = Transaccion.pagoTarjeta(monto: 10, fecha: fecha, tarjetaId: 4);
      expect(p.esPagoTarjeta, isTrue);
      expect(p.esGasto, isFalse);
      expect(p.esConTarjeta, isFalse);
      expect(p.tarjetaId, 4);
      expect(p.metodoPago, MetodoPago.efectivo);
      expect(p.montoConSigno, -10);
    });

    test('un gasto en efectivo no puede llevar tarjeta', () {
      expect(
        () => Transaccion.gasto(monto: 10, fecha: fecha, tarjetaId: 1),
        invalida,
      );
    });

    test('un gasto con tarjeta exige tarjetaId', () {
      expect(
        () => Transaccion.gasto(
          monto: 10,
          fecha: fecha,
          metodoPago: MetodoPago.tarjetaCredito,
        ),
        invalida,
      );
    });

    for (final total in [0, -1, 61, 100]) {
      test('rechaza $total cuotas', () {
        expect(
          () => Transaccion(
            tipo: TipoTransaccion.gasto,
            monto: 10,
            fecha: fecha,
            metodoPago: MetodoPago.tarjetaCredito,
            tarjetaId: 1,
            totalCuotas: total,
            grupoDiferidoId: 'g',
          ),
          invalida,
        );
      });
    }

    test('la cuota actual debe estar entre 1 y el total', () {
      for (final n in [0, 4, -2]) {
        expect(() => cuota(n: n), invalida, reason: 'cuota $n de 3');
      }
      expect(cuota(n: 3).cuotaActual, 3);
      expect(cuota(n: 1, total: 60).totalCuotas, 60);
    });

    test('más de una cuota exige grupo; una cuota no puede tenerlo', () {
      expect(
        () => Transaccion(
          tipo: TipoTransaccion.gasto,
          monto: 10,
          fecha: fecha,
          metodoPago: MetodoPago.tarjetaCredito,
          tarjetaId: 1,
          totalCuotas: 3,
        ),
        invalida,
        reason: 'diferido sin grupo',
      );
      expect(
        () => Transaccion(
          tipo: TipoTransaccion.gasto,
          monto: 10,
          fecha: fecha,
          metodoPago: MetodoPago.tarjetaCredito,
          tarjetaId: 1,
          grupoDiferidoId: 'g',
        ),
        invalida,
        reason: 'grupo sin cuotas',
      );
      expect(
        () => Transaccion(
          tipo: TipoTransaccion.gasto,
          monto: 10,
          fecha: fecha,
          metodoPago: MetodoPago.tarjetaCredito,
          tarjetaId: 1,
          totalCuotas: 3,
          grupoDiferidoId: '  ',
        ),
        invalida,
        reason: 'grupo en blanco',
      );
    });

    test('solo se difiere con tarjeta de crédito', () {
      expect(
        () => Transaccion(
          tipo: TipoTransaccion.gasto,
          monto: 10,
          fecha: fecha,
          totalCuotas: 3,
          grupoDiferidoId: 'g',
        ),
        invalida,
      );
    });

    test('un ingreso no se difiere', () {
      expect(
        () => Transaccion(
          tipo: TipoTransaccion.ingreso,
          monto: 10,
          fecha: fecha,
          totalCuotas: 2,
          grupoDiferidoId: 'g',
        ),
        invalida,
      );
    });

    test('banderas de una cuota y de un gasto corriente con tarjeta', () {
      final c = cuota();
      expect(c.esDiferido, isTrue);
      expect(c.esConTarjeta, isTrue);
      expect(c.esGasto, isTrue);
      final corriente = gastoTc();
      expect(corriente.esDiferido, isFalse);
      expect(corriente.esConTarjeta, isTrue);
      expect(corriente.totalCuotas, 1);
      expect(corriente.grupoDiferidoId, isNull);
    });
  });

  group('Reglas contables sobre Transaccion', () {
    test('un gasto con tarjeta no toca el efectivo', () {
      expect(gastoTc(monto: 80).impactoEfectivo, 0);
      expect(gastoTc(monto: 80).impactoDeuda, 80);
    });

    test('cada cuota de un diferido suma su monto a la deuda', () {
      expect(cuota().impactoDeuda, 33.33);
      expect(cuota().impactoEfectivo, 0);
      expect(cuota().impactoPresupuesto, 33.33);
    });
  });

  group('copyWith normaliza al cambiar de tipo o método', () {
    test(
      'gasto con tarjeta → ingreso: pierde categoría, plantilla y tarjeta',
      () {
        final i = gastoTc().copyWith(tipo: TipoTransaccion.ingreso);
        expect(i.tipo, TipoTransaccion.ingreso);
        expect(i.metodoPago, MetodoPago.efectivo);
        expect(i.tarjetaId, isNull);
        expect(i.categoriaId, isNull);
        expect(i.plantillaId, isNull);
        expect(i.totalCuotas, 1);
        expect(i.grupoDiferidoId, isNull);
        expect(i.monto, 50);
        expect(i.id, 9);
        expect(i.descripcion, 'Compra');
        expect(i.fecha, fecha);
      },
    );

    test('cuota de un diferido → ingreso: pierde todo el plan', () {
      final i = cuota().copyWith(tipo: TipoTransaccion.ingreso);
      expect(i.esDiferido, isFalse);
      expect(i.grupoDiferidoId, isNull);
      expect(i.cuotaActual, 1);
      expect(i.tarjetaId, isNull);
    });

    test('gasto con tarjeta → efectivo: pierde tarjeta, cuotas y grupo', () {
      final e = cuota().copyWith(metodoPago: MetodoPago.efectivo);
      expect(e.metodoPago, MetodoPago.efectivo);
      expect(e.tarjetaId, isNull);
      expect(e.totalCuotas, 1);
      expect(e.cuotaActual, 1);
      expect(e.grupoDiferidoId, isNull);
      expect(e.categoriaId, 2, reason: 'sigue siendo gasto con categoría');
      expect(e.plantillaId, 3);
    });

    test('gasto en efectivo → tarjeta: exige tarjetaId', () {
      final efectivo = Transaccion.gasto(
        monto: 10,
        fecha: fecha,
        categoriaId: 2,
      );
      expect(
        () => efectivo.copyWith(metodoPago: MetodoPago.tarjetaCredito),
        invalida,
      );
      final tc = efectivo.copyWith(
        metodoPago: MetodoPago.tarjetaCredito,
        tarjetaId: 5,
      );
      expect(tc.esConTarjeta, isTrue);
      expect(tc.tarjetaId, 5);
      expect(tc.categoriaId, 2);
    });

    test(
      'gasto con tarjeta → pago de tarjeta: conserva tarjeta, pierde el resto',
      () {
        final p = gastoTc(tarjetaId: 6)
            .copyWith(tipo: TipoTransaccion.pagoTarjeta);
        expect(p.esPagoTarjeta, isTrue);
        expect(p.tarjetaId, 6);
        expect(p.metodoPago, MetodoPago.efectivo);
        expect(p.categoriaId, isNull);
        expect(p.plantillaId, isNull);
        expect(p.totalCuotas, 1);
        expect(p.grupoDiferidoId, isNull);
      },
    );

    test('pago de tarjeta → gasto en efectivo: suelta la tarjeta', () {
      final pago = Transaccion.pagoTarjeta(
        monto: 20,
        fecha: fecha,
        tarjetaId: 3,
      );
      final g = pago.copyWith(tipo: TipoTransaccion.gasto, categoriaId: 2);
      expect(g.esGasto, isTrue);
      expect(g.metodoPago, MetodoPago.efectivo);
      expect(g.tarjetaId, isNull);
      expect(g.categoriaId, 2);
    });

    test(
      'pago de tarjeta → gasto con tarjeta conserva la tarjeta indicada',
      () {
        final pago = Transaccion.pagoTarjeta(
          monto: 20,
          fecha: fecha,
          tarjetaId: 3,
        );
        final g = pago.copyWith(
          tipo: TipoTransaccion.gasto,
          metodoPago: MetodoPago.tarjetaCredito,
        );
        expect(g.esConTarjeta, isTrue);
        expect(g.tarjetaId, 3);
      },
    );

    test('ingreso → pago de tarjeta exige tarjeta', () {
      final i = Transaccion.ingreso(monto: 10, fecha: fecha);
      expect(() => i.copyWith(tipo: TipoTransaccion.pagoTarjeta), invalida);
      expect(
        i
            .copyWith(tipo: TipoTransaccion.pagoTarjeta, tarjetaId: 1)
            .esPagoTarjeta,
        isTrue,
      );
    });

    test(
      'cuota → gasto corriente (totalCuotas: 1) pierde grupo y numeración',
      () {
        final c = cuota(n: 2).copyWith(totalCuotas: 1);
        expect(c.esDiferido, isFalse);
        expect(c.cuotaActual, 1);
        expect(c.grupoDiferidoId, isNull);
        expect(c.esConTarjeta, isTrue);
      },
    );

    test('corriente → diferido exige grupo, y arranca en la cuota 1', () {
      expect(() => gastoTc().copyWith(totalCuotas: 3), invalida);
      final d = gastoTc().copyWith(totalCuotas: 3, grupoDiferidoId: 'g9');
      expect(d.totalCuotas, 3);
      expect(d.cuotaActual, 1);
      expect(d.grupoDiferidoId, 'g9');
    });

    test('editar monto o fecha de una cuota conserva su plan', () {
      final c = cuota(n: 2).copyWith(monto: 40, fecha: DateTime(2027, 1, 14));
      expect(c.monto, 40);
      expect(c.cuotaActual, 2);
      expect(c.totalCuotas, 3);
      expect(c.grupoDiferidoId, 'g1');
      expect(c.tarjetaId, 1);
    });

    test('cambiar la cuota actual fuera de rango se rechaza', () {
      expect(() => cuota().copyWith(cuotaActual: 4), invalida);
      expect(cuota().copyWith(cuotaActual: 3).cuotaActual, 3);
    });

    test('copyWith no puede dejar una transacción inválida', () {
      expect(() => gastoTc().copyWith(monto: 0), invalida);
      expect(
        () => gastoTc().copyWith(totalCuotas: 61, grupoDiferidoId: 'g'),
        invalida,
      );
    });
  });

  group('Igualdad con los campos de tarjeta', () {
    test('difieren por método, tarjeta, cuotas o grupo', () {
      expect(gastoTc(), gastoTc());
      expect(gastoTc().hashCode, gastoTc().hashCode);
      expect(gastoTc(), isNot(gastoTc(tarjetaId: 2)));
      expect(
        gastoTc(),
        isNot(
          Transaccion.gasto(
            id: 9,
            monto: 50,
            fecha: fecha,
            categoriaId: 2,
            descripcion: 'Compra',
            plantillaId: 3,
          ),
        ),
      );
      expect(cuota(), cuota());
      expect(cuota(), isNot(cuota(n: 2)));
      expect(cuota(), isNot(cuota().copyWith(grupoDiferidoId: 'g2')));
    });

    test('toString menciona tarjeta y cuota', () {
      expect(cuota(n: 2).toString(), contains('cuota 2/3'));
      expect(gastoTc().toString(), contains('tarjeta: 1'));
    });
  });
}
