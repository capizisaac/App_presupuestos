import 'package:finanzas_offline/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final fecha = DateTime(2026, 12, 10, 9);

  Transaccion mov(TipoTransaccion tipo, double monto, {int deuda = 1}) =>
      Transaccion.deDeuda(
        tipo: tipo,
        monto: monto,
        fecha: fecha,
        deudaId: deuda,
      );

  group('Deuda', () {
    test('valida nombre, día de pago y cuota', () {
      expect(() => Deuda(nombre: '  '), throwsA(isA<ValidacionException>()));
      expect(
        () => Deuda(nombre: 'Banco', diaPago: 0),
        throwsA(isA<ValidacionException>()),
      );
      expect(
        () => Deuda(nombre: 'Banco', diaPago: 32),
        throwsA(isA<ValidacionException>()),
      );
      expect(
        () => Deuda(nombre: 'Banco', cuotaMensual: 0),
        throwsA(isA<ValidacionException>()),
      );
      final d = Deuda(
        nombre: '  Tío Juan ',
        cuotaMensual: 33.333,
        fechaLimite: DateTime(2027, 3, 1, 18, 30),
      );
      expect(d.nombre, 'Tío Juan');
      expect(d.acreedor, TipoAcreedor.persona);
      expect(d.cuotaMensual, 33.33);
      expect(d.fechaLimite, DateTime(2027, 3, 1), reason: 'solo el día');
    });

    test('el saldo sale de sus movimientos: préstamos + aumentos − abonos', () {
      final d = Deuda(id: 1, nombre: 'Banco');
      final movimientos = [
        mov(TipoTransaccion.prestamoRecibido, 500),
        mov(TipoTransaccion.cargoDeuda, 50),
        mov(TipoTransaccion.abonoDeuda, 120.5),
        mov(TipoTransaccion.abonoDeuda, 99, deuda: 2), // otra deuda
        Transaccion.gasto(monto: 30, fecha: fecha),
      ];
      expect(d.calcularSaldo(movimientos), 429.5);
      expect(Deuda(nombre: 'Sin guardar').calcularSaldo(movimientos), 0);
    });

    test('próxima fecha de pago, también en meses cortos', () {
      final d = Deuda(nombre: 'Banco', diaPago: 31);
      expect(d.proximaFechaPago(DateTime(2027, 2, 10)), DateTime(2027, 2, 28));
      expect(
        d.proximaFechaPago(DateTime(2027, 3, 31, 23)),
        DateTime(2027, 3, 31),
      );
      expect(
        Deuda(
          nombre: 'Banco',
          diaPago: 5,
        ).proximaFechaPago(DateTime(2026, 12, 6)),
        DateTime(2027, 1, 5),
      );
      expect(Deuda(nombre: 'Tío').proximaFechaPago(fecha), isNull);
    });

    test('días hasta la fecha máxima (0 = hoy, negativo = vencida)', () {
      final d = Deuda(nombre: 'Tío', fechaLimite: DateTime(2026, 12, 20));
      expect(d.diasHastaLimite(DateTime(2026, 12, 10, 23)), 10);
      expect(d.diasHastaLimite(DateTime(2026, 12, 20, 8)), 0);
      expect(d.diasHastaLimite(DateTime(2026, 12, 22)), -2);
      expect(Deuda(nombre: 'Tío').diasHastaLimite(fecha), isNull);
    });

    test('copyWith puede quitar los datos opcionales', () {
      final d = Deuda(
        id: 3,
        nombre: 'Banco',
        acreedor: TipoAcreedor.banco,
        diaPago: 10,
        cuotaMensual: 80,
        fechaLimite: DateTime(2027, 6, 1),
      );
      final sinNada = d.copyWith(
        limpiarDiaPago: true,
        limpiarCuota: true,
        limpiarFechaLimite: true,
      );
      expect(
        sinNada,
        Deuda(id: 3, nombre: 'Banco', acreedor: TipoAcreedor.banco),
      );
      expect(d.copyWith(nombre: 'Otro').diaPago, 10);
    });
  });

  group('Movimientos de deuda', () {
    test('llevan deuda y nunca categoría, tarjeta ni cuotas', () {
      expect(
        () => Transaccion(
          tipo: TipoTransaccion.abonoDeuda,
          monto: 10,
          fecha: fecha,
        ),
        throwsA(isA<ValidacionException>()),
      );
      expect(
        () => Transaccion(
          tipo: TipoTransaccion.abonoDeuda,
          monto: 10,
          fecha: fecha,
          deudaId: 1,
          categoriaId: 2,
        ),
        throwsA(isA<ValidacionException>()),
      );
      expect(
        () => Transaccion(
          tipo: TipoTransaccion.cargoDeuda,
          monto: 10,
          fecha: fecha,
          deudaId: 1,
          tarjetaId: 2,
        ),
        throwsA(isA<ValidacionException>()),
      );
      expect(
        () => Transaccion(
          tipo: TipoTransaccion.gasto,
          monto: 10,
          fecha: fecha,
          deudaId: 1,
        ),
        throwsA(isA<ValidacionException>()),
        reason: 'un gasto no lleva deuda',
      );
      expect(
        () => Transaccion.deDeuda(
          tipo: TipoTransaccion.ingreso,
          monto: 10,
          fecha: fecha,
          deudaId: 1,
        ),
        throwsArgumentError,
      );
    });

    test('copyWith: cambiar a otro tipo suelta la deuda', () {
      final abono = mov(TipoTransaccion.abonoDeuda, 40);
      expect(abono.copyWith(tipo: TipoTransaccion.gasto).deudaId, isNull);
      expect(abono.copyWith(tipo: TipoTransaccion.cargoDeuda).deudaId, 1);
      expect(abono.copyWith(monto: 50), mov(TipoTransaccion.abonoDeuda, 50));
    });

    test('reglas contables: ni ingreso ni gasto, solo efectivo y deuda', () {
      final prestamo = mov(TipoTransaccion.prestamoRecibido, 500);
      final cargo = mov(TipoTransaccion.cargoDeuda, 50);
      final abono = mov(TipoTransaccion.abonoDeuda, 100);
      expect([prestamo, cargo, abono].map((m) => m.impactoEfectivo), [
        500,
        0,
        -100,
      ]);
      expect([prestamo, cargo, abono].map((m) => m.impactoDeudaPersonal), [
        500,
        50,
        -100,
      ]);
      expect([prestamo, cargo, abono].map((m) => m.impactoDeuda), [0, 0, 0]);
      expect([prestamo, cargo, abono].map((m) => m.impactoPresupuesto), [
        0,
        0,
        0,
      ]);
      expect(prestamo.montoConSigno, 500);
      expect(abono.montoConSigno, -100);
    });

    test('no suman al presupuesto del mes', () {
      final resumen = const CalculadoraPresupuesto().calcular(
        categorias: [Categoria(id: 1, nombre: 'Comida', porcentaje: 30)],
        transacciones: [
          Transaccion.ingreso(monto: 1000, fecha: fecha),
          Transaccion.gasto(monto: 40, fecha: fecha, categoriaId: 1),
          mov(TipoTransaccion.prestamoRecibido, 500),
          mov(TipoTransaccion.abonoDeuda, 200),
          mov(TipoTransaccion.cargoDeuda, 30),
        ],
        configuracion: ConfiguracionPresupuesto(),
        periodo: PeriodoPresupuesto.mesDe(fecha),
      );
      expect(resumen.ingresosTotales, 1000);
      expect(resumen.gastosTotales, 40);
    });

    test('filtro "Deudas" y por deuda; "Efectivo" ya no los incluye', () {
      final todos = [
        Transaccion.ingreso(id: 1, monto: 100, fecha: fecha),
        Transaccion.gasto(id: 2, monto: 10, fecha: fecha),
        mov(TipoTransaccion.prestamoRecibido, 500).copyWith(id: 3),
        mov(TipoTransaccion.abonoDeuda, 50, deuda: 2).copyWith(id: 4),
      ];
      List<int?> ids(FiltroTransacciones f) =>
          f.aplicar(todos).map((t) => t.id).toList();
      expect(ids(const FiltroTransacciones(metodo: FiltroMetodoPago.deudas)), [
        4,
        3,
      ]);
      expect(
        ids(const FiltroTransacciones(metodo: FiltroMetodoPago.efectivo)),
        [2, 1],
      );
      expect(ids(const FiltroTransacciones(deudaId: 2)), [4]);
    });
  });

  group('Saldos con deudas', () {
    test('un préstamo sube el efectivo y la deuda: el balance no cambia', () {
      const calc = CalculadoraSaldos();
      final antes = calc.calcular([
        Transaccion.ingreso(monto: 1000, fecha: fecha),
      ]);
      final despues = calc.calcular([
        Transaccion.ingreso(monto: 1000, fecha: fecha),
        mov(TipoTransaccion.prestamoRecibido, 500),
      ]);
      expect(despues.efectivoDisponible, 1500);
      expect(despues.saldoDeDeuda(1), 500);
      expect(despues.totalDeudas, 500);
      expect(despues.balanceNetoReal, antes.balanceNetoReal);
    });

    test('abonar baja efectivo y deuda: el balance no cambia', () {
      const calc = CalculadoraSaldos();
      final base = [
        Transaccion.ingreso(monto: 1000, fecha: fecha),
        mov(TipoTransaccion.cargoDeuda, 300),
      ];
      final antes = calc.calcular(base);
      final despues = calc.calcular([
        ...base,
        mov(TipoTransaccion.abonoDeuda, 100),
      ]);
      expect(antes.balanceNetoReal, 700, reason: 'la deuda previa resta');
      expect(despues.efectivoDisponible, 900);
      expect(despues.saldoDeDeuda(1), 200);
      expect(despues.balanceNetoReal, 700);
    });

    test('con tarjetas y deudas a la vez, cada una por su lado', () {
      final s = const CalculadoraSaldos().calcular([
        Transaccion.ingreso(monto: 1000, fecha: fecha),
        Transaccion.gasto(
          monto: 200,
          fecha: fecha,
          metodoPago: MetodoPago.tarjetaCredito,
          tarjetaId: 1,
        ),
        mov(TipoTransaccion.cargoDeuda, 300, deuda: 1),
        mov(TipoTransaccion.cargoDeuda, 80, deuda: 2),
        mov(TipoTransaccion.abonoDeuda, 100, deuda: 2), // 20 de más
      ]);
      expect(s.deudaDe(1), 200);
      expect(s.saldoDeDeuda(1), 300);
      expect(s.saldoDeDeuda(2), -20);
      expect(s.totalDeudas, 300, reason: 'lo abonado de más no resta');
      expect(s.efectivoDisponible, 900);
      expect(s.balanceNetoReal, 900 - 200 - 300 + 20);
    });

    test('los totales agrupados dan lo mismo que el detalle', () {
      final detalle = [
        mov(TipoTransaccion.prestamoRecibido, 500),
        mov(TipoTransaccion.abonoDeuda, 100),
        mov(TipoTransaccion.abonoDeuda, 50),
        mov(TipoTransaccion.cargoDeuda, 70, deuda: 2),
      ];
      final totales = [
        TotalMovimientos(
          tipo: TipoTransaccion.prestamoRecibido,
          metodoPago: MetodoPago.efectivo,
          tarjetaId: null,
          deudaId: 1,
          monto: 500,
        ),
        TotalMovimientos(
          tipo: TipoTransaccion.abonoDeuda,
          metodoPago: MetodoPago.efectivo,
          tarjetaId: null,
          deudaId: 1,
          monto: 150,
        ),
        TotalMovimientos(
          tipo: TipoTransaccion.cargoDeuda,
          metodoPago: MetodoPago.efectivo,
          tarjetaId: null,
          deudaId: 2,
          monto: 70,
        ),
      ];
      const calc = CalculadoraSaldos();
      final a = calc.calcular(detalle);
      final b = calc.calcular(totales);
      expect(b.saldoPorDeuda, a.saldoPorDeuda);
      expect(b.efectivoDisponible, a.efectivoDisponible);
      expect(a.saldoPorDeuda, {1: 350, 2: 70});
    });
  });

  group('Avisos de deudas', () {
    const plan = PlanificadorAvisosDeuda();

    test('sin saldo no hay aviso ni recordatorio', () {
      final d = Deuda(
        id: 1,
        nombre: 'Banco',
        diaPago: 12,
        fechaLimite: DateTime(2026, 12, 11),
      );
      expect(plan.avisoVigente(d, 0, fecha), isNull);
      expect(plan.proximoRecordatorio(d, 0, fecha), isNull);
    });

    test('pago mensual: 3 días antes', () {
      final d = Deuda(id: 1, nombre: 'Banco', diaPago: 15);
      expect(plan.avisoVigente(d, 100, DateTime(2026, 12, 11)), isNull);
      final aviso = plan.avisoVigente(d, 100, DateTime(2026, 12, 12, 20))!;
      expect(aviso.motivo, MotivoAvisoDeuda.pagoMensual);
      expect(aviso.diasRestantes, 3);
      expect(aviso.saldo, 100);
      final r = plan.proximoRecordatorio(d, 100, DateTime(2026, 12, 1))!;
      expect(r.cuando, DateTime(2026, 12, 12, 9));
      expect(r.fecha, DateTime(2026, 12, 15));
      // Pasada la hora del aviso, el siguiente mes.
      expect(
        plan.proximoRecordatorio(d, 100, DateTime(2026, 12, 12, 10))!.cuando,
        DateTime(2027, 1, 12, 9),
      );
    });

    test('fecha máxima: una semana antes y sigue avisando vencida', () {
      final d = Deuda(
        id: 1,
        nombre: 'Tío',
        fechaLimite: DateTime(2026, 12, 20),
      );
      expect(plan.avisoVigente(d, 50, DateTime(2026, 12, 12)), isNull);
      final cerca = plan.avisoVigente(d, 50, DateTime(2026, 12, 13))!;
      expect(cerca.motivo, MotivoAvisoDeuda.fechaLimite);
      expect(cerca.diasRestantes, 7);
      final vencida = plan.avisoVigente(d, 50, DateTime(2027, 1, 5))!;
      expect(vencida.vencida, isTrue);
      expect(vencida.diasRestantes, -16);

      expect(
        plan.proximoRecordatorio(d, 50, DateTime(2026, 12, 1))!.cuando,
        DateTime(2026, 12, 13, 9),
      );
      expect(
        plan.proximoRecordatorio(d, 50, DateTime(2026, 12, 14))!.cuando,
        DateTime(2026, 12, 20, 9),
        reason: 'el mismo día de la fecha máxima',
      );
      expect(plan.proximoRecordatorio(d, 50, DateTime(2026, 12, 21)), isNull);
    });

    test('con los dos motivos gana el más cercano', () {
      final d = Deuda(
        id: 1,
        nombre: 'Banco',
        diaPago: 15,
        fechaLimite: DateTime(2026, 12, 18),
      );
      final aviso = plan.avisoVigente(d, 10, DateTime(2026, 12, 13))!;
      expect(aviso.motivo, MotivoAvisoDeuda.pagoMensual);
      expect(aviso.diasRestantes, 2);
      final r = plan.proximoRecordatorio(d, 10, DateTime(2026, 12, 1))!;
      expect(r.motivo, MotivoAvisoDeuda.fechaLimite);
      expect(r.cuando, DateTime(2026, 12, 11, 9));
    });

    test('los ids de notificación no chocan con los de tarjetas', () {
      expect(AvisoDeuda.idNotificacion(1), isNot(AvisoPago.idNotificacion(1)));
    });
  });
}
