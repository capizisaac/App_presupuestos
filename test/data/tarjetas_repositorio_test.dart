/// Repositorios SQLite con tarjetas de crédito, diferidos y pagos.
library;

import 'dart:async';

import 'package:finanzas_offline/data/repositorios_locales.dart';
import 'package:finanzas_offline/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<T> esperar<T>(Stream<T> stream, bool Function(T) condicion) =>
    stream.firstWhere(condicion).timeout(const Duration(seconds: 5));

void main() {
  late RepositoriosLocales repos;
  late Categoria comida;
  late Categoria ocio;
  late TarjetaCredito visa;
  late TarjetaCredito diners;

  const calculadora = CalculadoraPresupuesto();
  const saldos = CalculadoraSaldos();
  final dic = PeriodoPresupuesto.mesDe(DateTime(2026, 12));
  final ene = PeriodoPresupuesto.mesDe(DateTime(2027, 1));
  final feb = PeriodoPresupuesto.mesDe(DateTime(2027, 2));
  final dia = DateTime(2026, 12, 10, 12);
  final config = ConfiguracionPresupuesto(ingresoProyectado: 1000);

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    repos = await RepositoriosLocales.abrir(
      factory: databaseFactoryFfi,
      ruta: inMemoryDatabasePath,
    );
    comida = await repos.categorias.guardar(
      Categoria(nombre: 'Comida', porcentaje: 40),
    );
    ocio = await repos.categorias.guardar(
      Categoria(nombre: 'Ocio', porcentaje: 10),
    );
    visa = await repos.tarjetas.guardar(
      TarjetaCredito(nombre: 'Visa', cupoTotal: 2000, diaCorte: 5, diaPago: 20),
    );
    diners = await repos.tarjetas.guardar(
      TarjetaCredito(nombre: 'Diners', diaCorte: 10, diaPago: 31),
    );
  });

  tearDown(() => repos.cerrar());

  Transaccion gastoTc(
    double monto, {
    TarjetaCredito? tarjeta,
    Categoria? categoria,
    DateTime? fecha,
    String descripcion = '',
  }) => Transaccion.gasto(
    monto: monto,
    fecha: fecha ?? dia,
    categoriaId: (categoria ?? comida).id,
    descripcion: descripcion,
    metodoPago: MetodoPago.tarjetaCredito,
    tarjetaId: (tarjeta ?? visa).id,
  );

  Future<List<Transaccion>> diferido(
    double total,
    int cuotas, {
    TarjetaCredito? tarjeta,
    DateTime? fecha,
  }) => repos.transacciones.reemplazar(
    nuevas: PlanDiferido.desdeTotal(montoTotal: total, cuotas: cuotas).generar(
      fecha: fecha ?? dia,
      tarjetaId: (tarjeta ?? visa).id!,
      categoriaId: comida.id,
      descripcion: 'Laptop',
    ),
  );

  Future<ResumenPresupuesto> resumen(PeriodoPresupuesto periodo) async =>
      calculadora.calcular(
        categorias: await repos.categorias.obtenerTodas(),
        transacciones: await repos.transacciones.obtener(),
        configuracion: config,
        periodo: periodo,
      );

  double gastado(ResumenPresupuesto r, Categoria c) =>
      r.categorias.firstWhere((e) => e.categoria.id == c.id).gastado;

  Future<SaldosActuales> saldosBd() async =>
      saldos.calcular(await repos.transacciones.obtenerTotales());

  group('Criterio (a) en SQLite: gasto TC corriente', () {
    test('(a) suma a la barra y a la deuda sin restar efectivo', () async {
      await repos.transacciones.guardar(
        Transaccion.ingreso(monto: 1000, fecha: dia),
      );
      await repos.transacciones.guardar(gastoTc(120, descripcion: 'Cena'));

      final r = await resumen(dic);
      final s = await saldosBd();
      expect(gastado(r, comida), 120, reason: 'suma a la barra');
      expect(r.gastosTotales, 120);
      expect(s.deudaDe(visa.id), 120, reason: 'suma a la deuda TC');
      expect(s.efectivoDisponible, 1000, reason: 'no resta efectivo');
      expect(s.balanceNetoReal, 880);
    });

    test('(a) ida y vuelta conserva método, tarjeta y categoría', () async {
      final guardado = await repos.transacciones.guardar(gastoTc(33.33));
      final leido = await repos.transacciones.obtenerPorId(guardado.id!);
      expect(leido, guardado);
      expect(leido!.metodoPago, MetodoPago.tarjetaCredito);
      expect(leido.tarjetaId, visa.id);
      expect(leido.esDiferido, isFalse);
    });

    test(
      '(a) editar un gasto de efectivo a TC mueve el dinero a la deuda',
      () async {
        await repos.transacciones.guardar(
          Transaccion.ingreso(monto: 500, fecha: dia),
        );
        final g = await repos.transacciones.guardar(
          Transaccion.gasto(monto: 80, fecha: dia, categoriaId: comida.id),
        );
        expect((await saldosBd()).efectivoDisponible, 420);

        await repos.transacciones.guardar(
          g.copyWith(metodoPago: MetodoPago.tarjetaCredito, tarjetaId: visa.id),
        );
        final s = await saldosBd();
        expect(s.efectivoDisponible, 500);
        expect(s.deudaDe(visa.id), 80);
        expect(
          gastado(await resumen(dic), comida),
          80,
          reason: 'sigue en la barra',
        );
      },
    );
  });

  group('Criterio (b) en SQLite: diferido en N cuotas', () {
    test(
      '(b) 100 en 3: el periodo actual suma solo la cuota 1 y sin intereses',
      () async {
        await diferido(100, 3);

        expect(
          gastado(await resumen(dic), comida),
          33.34,
          reason: 'solo la cuota del periodo actual',
        );
        expect(
          gastado(await resumen(ene), comida),
          33.33,
          reason: 'la siguiente cuota va al mes siguiente',
        );
        expect(gastado(await resumen(feb), comida), 33.33);

        final total = [
          for (final p in [dic, ene, feb]) gastado(await resumen(p), comida),
        ].fold<int>(0, (s, m) => s + dolaresACentavos(m));
        expect(total, 10000, reason: 'suma de cuotas = total digitado');
      },
    );

    test(
      '(b) la deuda suma el total completo y el efectivo no se toca',
      () async {
        await repos.transacciones.guardar(
          Transaccion.ingreso(monto: 300, fecha: dia),
        );
        await diferido(100, 3);
        final s = await saldosBd();
        expect(s.deudaDe(visa.id), 100);
        expect(s.efectivoDisponible, 300);
        expect(s.balanceNetoReal, 200);
      },
    );

    test(
      '(b) las cuotas guardadas suman exactamente el total en centavos',
      () async {
        final cuotas = await diferido(1000.01, 12);
        expect(cuotas, hasLength(12));
        final grupo = await repos.transacciones.obtenerGrupo(
          cuotas.first.grupoDiferidoId!,
        );
        expect(
          grupo.fold<int>(0, (s, c) => s + dolaresACentavos(c.monto)),
          100001,
        );
        expect(grupo.map((c) => c.cuotaActual), [
          for (var i = 1; i <= 12; i++) i,
        ]);
      },
    );

    test(
      '(b) las cuotas de fin de mes caen en cada mes (31 de enero)',
      () async {
        await diferido(90, 3, fecha: DateTime(2027, 1, 31, 10));
        final cuotas = (await repos.transacciones.obtener())
          ..sort((a, b) => a.cuotaActual.compareTo(b.cuotaActual));
        expect(cuotas.map((c) => c.fecha), [
          DateTime(2027, 1, 31, 10),
          DateTime(2027, 2, 28, 10),
          DateTime(2027, 3, 31, 10),
        ]);
      },
    );

    test('(b) ida y vuelta de los campos del plan', () async {
      final cuotas = await diferido(100, 3);
      final leida = await repos.transacciones.obtenerPorId(cuotas[1].id!);
      expect(leida!.cuotaActual, 2);
      expect(leida.totalCuotas, 3);
      expect(leida.monto, 33.33);
      expect(leida.grupoDiferidoId, cuotas[1].grupoDiferidoId);
      expect(leida.descripcion, 'Laptop');
    });
  });

  group('Criterio (c) en SQLite: pago de tarjeta', () {
    test(
      '(c) resta efectivo y reduce deuda sin tocar barras ni gasto total',
      () async {
        await repos.transacciones.guardar(
          Transaccion.ingreso(monto: 1000, fecha: dia),
        );
        await repos.transacciones.guardar(gastoTc(200));
        final rAntes = await resumen(dic);
        final sAntes = await saldosBd();

        await repos.transacciones.guardar(
          Transaccion.pagoTarjeta(monto: 150, fecha: dia, tarjetaId: visa.id!),
        );
        final rDespues = await resumen(dic);
        final sDespues = await saldosBd();

        expect(sDespues.efectivoDisponible, sAntes.efectivoDisponible - 150);
        expect(sDespues.deudaDe(visa.id), sAntes.deudaDe(visa.id) - 150);
        expect(rDespues.gastosTotales, rAntes.gastosTotales);
        expect(rDespues.gastosTotales, 200);
        for (final c in [comida, ocio]) {
          expect(gastado(rDespues, c), gastado(rAntes, c), reason: c.nombre);
        }
        expect(sDespues.balanceNetoReal, sAntes.balanceNetoReal);
      },
    );

    test('(c) ida y vuelta de un pago', () async {
      final p = await repos.transacciones.guardar(
        Transaccion.pagoTarjeta(
          monto: 12.5,
          fecha: dia,
          tarjetaId: diners.id!,
          descripcion: 'Abono',
        ),
      );
      final leido = await repos.transacciones.obtenerPorId(p.id!);
      expect(leido, p);
      expect(leido!.esPagoTarjeta, isTrue);
      expect(leido.categoriaId, isNull);
    });
  });

  group('TransaccionRepository.reemplazar', () {
    test('es atómico: si una nueva falla, no se borra la anterior ni se inserta nada', () async {
      final cuotas = await diferido(100, 3);
      final antes = await repos.transacciones.obtener();
      expect(antes, hasLength(3));

      final plan = PlanDiferido.desdeTotal(montoTotal: 60, cuotas: 2);
      final buenas = plan.generar(fecha: dia, tarjetaId: visa.id!);
      // La segunda apunta a una tarjeta que no existe: SQLite la rechaza.
      final mala = buenas[1].copyWith(tarjetaId: 9999);

      await expectLater(
        repos.transacciones.reemplazar(
          anterior: cuotas.first,
          nuevas: [buenas[0], mala],
        ),
        throwsA(isA<DatabaseException>()),
      );

      expect(
        await repos.transacciones.obtener(),
        antes,
        reason: 'la compra anterior sigue intacta y no quedó la 1ª nueva',
      );
      expect(
        (await saldosBd()).deudaDe(visa.id),
        100,
        reason: 'la deuda no cambió',
      );
    });

    test('un fallo no emite cambios en los streams', () async {
      await diferido(100, 3);
      final emisiones = <int>[];
      final sub = repos.transacciones.observar().listen(
        (l) => emisiones.add(l.length),
      );
      await esperar(repos.transacciones.observar(), (_) => true);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final antes = emisiones.length;

      final mala = Transaccion.gasto(
        monto: 5,
        fecha: dia,
        metodoPago: MetodoPago.tarjetaCredito,
        tarjetaId: 9999,
      );
      await expectLater(
        repos.transacciones.reemplazar(nuevas: [mala]),
        throwsA(isA<DatabaseException>()),
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(emisiones.length, antes);
      await sub.cancel();
    });

    test(
      'anterior inexistente: EntidadNoEncontrada y no inserta las nuevas',
      () async {
        final fantasma = Transaccion.gasto(id: 777, monto: 1, fecha: dia);
        await expectLater(
          repos.transacciones.reemplazar(
            anterior: fantasma,
            nuevas: [Transaccion.gasto(monto: 5, fecha: dia)],
          ),
          throwsA(isA<EntidadNoEncontradaException>()),
        );
        expect(await repos.transacciones.obtener(), isEmpty);
      },
    );

    test(
      'convierte un gasto corriente en diferido en una sola operación',
      () async {
        final g = await repos.transacciones.guardar(gastoTc(90));
        final nuevas = PlanDiferido.desdeTotal(
          montoTotal: 90,
          cuotas: 3,
        ).generar(fecha: dia, tarjetaId: visa.id!, categoriaId: comida.id);
        await repos.transacciones.reemplazar(anterior: g, nuevas: nuevas);

        final todas = await repos.transacciones.obtener();
        expect(todas, hasLength(3));
        expect(todas.every((t) => t.esDiferido), isTrue);
        expect(await repos.transacciones.obtenerPorId(g.id!), isNull);
        expect((await saldosBd()).deudaDe(visa.id), 90);
      },
    );

    test(
      'editar un diferido reemplaza todo el grupo (de 3 a 2 cuotas)',
      () async {
        final cuotas = await diferido(100, 3);
        final nuevas = PlanDiferido.desdeTotal(
          montoTotal: 100,
          cuotas: 2,
        ).generar(fecha: dia, tarjetaId: visa.id!, categoriaId: comida.id);
        await repos.transacciones.reemplazar(
          anterior: cuotas[1],
          nuevas: nuevas,
        );
        final todas = await repos.transacciones.obtener();
        expect(todas, hasLength(2));
        expect(todas.map((t) => t.monto).toSet(), {50.0});
        expect(
          await repos.transacciones.obtenerGrupo(cuotas.first.grupoDiferidoId!),
          isEmpty,
        );
      },
    );

    test('sin anterior solo inserta y devuelve los ids', () async {
      final r = await repos.transacciones.reemplazar(
        nuevas: [gastoTc(1), gastoTc(2)],
      );
      expect(r.map((t) => t.id), everyElement(isNotNull));
      expect(r.first.id, isNot(r.last.id));
    });

    test('reemplazar un gasto simple por otro simple', () async {
      final a = await repos.transacciones.guardar(
        Transaccion.gasto(monto: 5, fecha: dia),
      );
      await repos.transacciones.reemplazar(
        anterior: a,
        nuevas: [Transaccion.ingreso(monto: 9, fecha: dia)],
      );
      final todas = await repos.transacciones.obtener();
      expect(todas.single.esIngreso, isTrue);
    });
  });

  group('TransaccionRepository.eliminar', () {
    test('eliminar una cuota borra la compra completa', () async {
      final cuotas = await diferido(100, 3);
      final otra = await repos.transacciones.guardar(gastoTc(7));

      await repos.transacciones.eliminar(cuotas[1].id!);

      expect(await repos.transacciones.obtener(), [otra]);
      expect(
        await repos.transacciones.obtenerGrupo(cuotas.first.grupoDiferidoId!),
        isEmpty,
      );
      expect((await saldosBd()).deudaDe(visa.id), 7);
    });

    test('eliminar un gasto corriente borra solo ese', () async {
      final a = await repos.transacciones.guardar(gastoTc(7));
      final b = await repos.transacciones.guardar(gastoTc(8));
      await repos.transacciones.eliminar(a.id!);
      expect(await repos.transacciones.obtener(), [b]);
    });

    test('eliminar un id inexistente no falla ni notifica', () async {
      final emisiones = <int>[];
      final sub = repos.transacciones.observar().listen(
        (l) => emisiones.add(l.length),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final antes = emisiones.length;
      await repos.transacciones.eliminar(12345);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(emisiones.length, antes);
      await sub.cancel();
    });

    test('eliminar una cuota notifica a los streams y a los totales', () async {
      final cuotas = await diferido(100, 3);
      final lista = repos.transacciones.observar().asBroadcastStream();
      final totales = repos.transacciones.observarTotales().asBroadcastStream();
      await esperar(lista, (l) => l.length == 3);
      await esperar(totales, (_) => true);

      final vacia = esperar(lista, (l) => l.isEmpty);
      final sinDeuda = esperar(
        totales,
        (t) => saldos.calcular(t).deudaTotal == 0,
      );
      await repos.transacciones.eliminar(cuotas.last.id!);
      await vacia;
      await sinDeuda;
    });
  });

  group('obtenerTotales', () {
    test('coincide con calcular sobre la lista completa', () async {
      await repos.transacciones.guardar(
        Transaccion.ingreso(monto: 1500.55, fecha: dia),
      );
      await repos.transacciones.guardar(
        Transaccion.ingreso(monto: 300, fecha: DateTime(2026, 11, 3)),
      );
      await repos.transacciones.guardar(
        Transaccion.gasto(monto: 45.67, fecha: dia, categoriaId: ocio.id),
      );
      await repos.transacciones.guardar(gastoTc(120.10));
      await repos.transacciones.guardar(gastoTc(79.90, tarjeta: diners));
      await diferido(100, 3);
      await diferido(250.01, 7, tarjeta: diners, fecha: DateTime(2026, 10, 31));
      await repos.transacciones.guardar(
        Transaccion.pagoTarjeta(monto: 60, fecha: dia, tarjetaId: visa.id!),
      );
      await repos.transacciones.guardar(
        Transaccion.pagoTarjeta(monto: 400, fecha: dia, tarjetaId: diners.id!),
      );

      final todas = await repos.transacciones.obtener();
      final totales = await repos.transacciones.obtenerTotales();
      final a = saldos.calcular(todas);
      final b = saldos.calcular(totales);

      expect(b.efectivoDisponible, a.efectivoDisponible);
      expect(b.deudaPorTarjeta, a.deudaPorTarjeta);
      expect(b.balanceNetoReal, a.balanceNetoReal);
      // 100 + 120.10 − 60 y 79.90 + 250.01 − 400: la segunda queda a favor.
      expect(a.deudaDe(visa.id), 160.10);
      expect(a.deudaDe(diners.id), -70.09);
      expect(a.saldoAFavorTotal, 70.09);

      // Cada grupo del SQL = suma de sus movimientos en memoria.
      for (final t in totales) {
        final suma = todas
            .where(
              (x) =>
                  x.tipo == t.tipo &&
                  x.metodoPago == t.metodoPago &&
                  x.tarjetaId == t.tarjetaId,
            )
            .fold<int>(0, (s, x) => s + dolaresACentavos(x.monto));
        expect(dolaresACentavos(t.monto), suma, reason: '$t');
      }
      expect(
        totales.length,
        todas.map((t) => (t.tipo, t.metodoPago, t.tarjetaId)).toSet().length,
      );
    });

    test('base vacía: sin totales y saldos en cero', () async {
      expect(await repos.transacciones.obtenerTotales(), isEmpty);
      expect((await saldosBd()).balanceNetoReal, 0);
    });

    test('observarTotales emite al suscribirse y tras cada cambio', () async {
      final totales = repos.transacciones.observarTotales().asBroadcastStream();
      expect(await esperar(totales, (_) => true), isEmpty);

      final conDeuda = esperar(
        totales,
        (t) => saldos.calcular(t).deudaDe(visa.id) == 50,
      );
      final g = await repos.transacciones.guardar(gastoTc(50));
      await conDeuda;

      final saldada = esperar(
        totales,
        (t) => saldos.calcular(t).deudaDe(visa.id) == 0,
      );
      await repos.transacciones.guardar(
        Transaccion.pagoTarjeta(monto: 50, fecha: dia, tarjetaId: visa.id!),
      );
      await saldada;

      final sinNada = esperar(totales, (t) => t.isEmpty);
      await repos.tarjetas.eliminar(visa.id!, conMovimientos: true);
      await sinNada;
      expect(g.id, isNotNull);
    });
  });

  group('Filtros por método y tarjeta (SQL = dominio)', () {
    setUp(() async {
      await repos.transacciones.guardar(
        Transaccion.ingreso(monto: 100, fecha: dia),
      );
      await repos.transacciones.guardar(
        Transaccion.gasto(monto: 10, fecha: dia, categoriaId: comida.id),
      );
      await repos.transacciones.guardar(gastoTc(20));
      await repos.transacciones.guardar(
        gastoTc(30, tarjeta: diners, categoria: ocio),
      );
      await repos.transacciones.guardar(
        Transaccion.pagoTarjeta(monto: 15, fecha: dia, tarjetaId: visa.id!),
      );
      await repos.transacciones.guardar(
        Transaccion.pagoTarjeta(monto: 5, fecha: dia, tarjetaId: diners.id!),
      );
      await diferido(90, 3);
    });

    test('por método', () async {
      final tc = await repos.transacciones.obtener(
        const FiltroTransacciones(metodo: FiltroMetodoPago.tarjetaCredito),
      );
      expect(tc.every((t) => t.esConTarjeta), isTrue);
      expect(tc, hasLength(5));

      final pagos = await repos.transacciones.obtener(
        const FiltroTransacciones(metodo: FiltroMetodoPago.pagosTarjeta),
      );
      expect(pagos.map((t) => t.monto), [5, 15]);

      final efectivo = await repos.transacciones.obtener(
        const FiltroTransacciones(metodo: FiltroMetodoPago.efectivo),
      );
      expect(efectivo.map((t) => t.monto), [10, 100]);
    });

    test('por tarjeta', () async {
      final deVisa = await repos.transacciones.obtener(
        FiltroTransacciones(tarjetaId: visa.id),
      );
      expect(deVisa, hasLength(5), reason: '1 compra + 3 cuotas + 1 pago');
      expect(deVisa.every((t) => t.tarjetaId == visa.id), isTrue);
      expect(
        await repos.transacciones.obtener(
          FiltroTransacciones(tarjetaId: diners.id),
        ),
        hasLength(2),
      );
      expect(
        await repos.transacciones.obtener(
          const FiltroTransacciones(tarjetaId: 999),
        ),
        isEmpty,
      );
    });

    test('todas las combinaciones dan lo mismo en SQL y en memoria', () async {
      final todas = await repos.transacciones.obtener();
      final desde = DateTime(2026, 12, 1);
      final hasta = DateTime(2027, 1, 1);
      var combinaciones = 0;
      for (final tipo in [null, ...TipoTransaccion.values]) {
        for (final metodo in [null, ...FiltroMetodoPago.values]) {
          for (final tarjeta in [null, visa.id, diners.id]) {
            for (final categoria in [null, comida.id, ocio.id]) {
              for (final rango in [false, true]) {
                final f = FiltroTransacciones(
                  tipo: tipo,
                  metodo: metodo,
                  tarjetaId: tarjeta,
                  categoriaId: categoria,
                  desde: rango ? desde : null,
                  hasta: rango ? hasta : null,
                );
                final sql = await repos.transacciones.obtener(f);
                expect(
                  sql.map((t) => t.id).toList(),
                  f.aplicar(todas).map((t) => t.id).toList(),
                  reason: '$f',
                );
                combinaciones++;
              }
            }
          }
        }
      }
      expect(
        combinaciones,
        (TipoTransaccion.values.length + 1) *
            (FiltroMetodoPago.values.length + 1) *
            3 *
            3 *
            2,
      );
    });

    test(
      'ultimosDias deja fuera las cuotas futuras y el límite recorta',
      () async {
        final hoy = DateTime(2026, 12, 14, 9);
        final f = FiltroTransacciones.ultimosDias(7, ahora: hoy);
        final lista = await repos.transacciones.obtener(f);
        expect(lista.where((t) => t.esDiferido).map((t) => t.cuotaActual), [1]);
        expect(
          lista.every((t) => t.fecha.isBefore(DateTime(2026, 12, 15))),
          isTrue,
        );

        final recientes = await repos.transacciones.obtener(
          FiltroTransacciones.recientes(2, hasta: DateTime(2026, 12, 15)),
        );
        expect(recientes, hasLength(2));
      },
    );

    test('observar con filtro por método reacciona a los cambios', () async {
      final stream = repos.transacciones
          .observar(
            const FiltroTransacciones(metodo: FiltroMetodoPago.pagosTarjeta),
          )
          .asBroadcastStream();
      expect((await esperar(stream, (_) => true)).length, 2);
      final tres = esperar(stream, (l) => l.length == 3);
      await repos.transacciones.guardar(
        Transaccion.pagoTarjeta(monto: 1, fecha: dia, tarjetaId: visa.id!),
      );
      await tres;
    });
  });

  group('TarjetaCreditoRepository', () {
    test('CRUD completo y ordenación', () async {
      final todas = await repos.tarjetas.obtenerTodas();
      expect(todas.map((t) => t.nombre).toSet(), {'Visa', 'Diners'});
      expect(await repos.tarjetas.obtenerPorId(visa.id!), visa);
      expect(await repos.tarjetas.obtenerPorId(9999), isNull);

      await repos.tarjetas.guardar(
        visa.copyWith(nombre: 'Visa Oro', diaPago: 8),
      );
      final editada = (await repos.tarjetas.obtenerPorId(visa.id!))!;
      expect(editada.nombre, 'Visa Oro');
      expect(editada.diaPago, 8);
      expect(editada.cupoTotal, 2000);
      expect(editada.colorHex, TarjetaCredito.colorPorDefecto);

      await repos.tarjetas.guardar(editada.copyWith(limpiarCupo: true));
      expect((await repos.tarjetas.obtenerPorId(visa.id!))!.cupoTotal, isNull);
    });

    test('ida y vuelta de color y cupo con centavos', () async {
      final t = await repos.tarjetas.guardar(
        TarjetaCredito(
          nombre: 'Mastercard',
          cupoTotal: 1234.56,
          diaCorte: 31,
          diaPago: 1,
          colorHex: '#0f766e',
        ),
      );
      final leida = (await repos.tarjetas.obtenerPorId(t.id!))!;
      expect(leida, t);
      expect(leida.cupoTotal, 1234.56);
      expect(leida.colorHex, '#0F766E');
    });

    test('actualizar un id inexistente lanza EntidadNoEncontrada', () async {
      await expectLater(
        repos.tarjetas.guardar(
          TarjetaCredito(id: 999, nombre: 'X', diaCorte: 1, diaPago: 1),
        ),
        throwsA(isA<EntidadNoEncontradaException>()),
      );
    });

    test('contarMovimientos cuenta compras, cuotas y pagos', () async {
      expect(await repos.tarjetas.contarMovimientos(visa.id!), 0);
      await repos.transacciones.guardar(gastoTc(10));
      await diferido(90, 3);
      await repos.transacciones.guardar(
        Transaccion.pagoTarjeta(monto: 5, fecha: dia, tarjetaId: visa.id!),
      );
      await repos.transacciones.guardar(gastoTc(1, tarjeta: diners));
      expect(await repos.tarjetas.contarMovimientos(visa.id!), 5);
      expect(await repos.tarjetas.contarMovimientos(diners.id!), 1);
    });

    test(
      'eliminar sin movimientos funciona sin pedir confirmación extra',
      () async {
        await repos.tarjetas.eliminar(diners.id!);
        expect(await repos.tarjetas.obtenerPorId(diners.id!), isNull);
        expect(await repos.tarjetas.obtenerTodas(), [visa]);
      },
    );

    test(
      'eliminar con movimientos exige conMovimientos y no borra nada si falta',
      () async {
        await repos.transacciones.guardar(gastoTc(10));
        await diferido(90, 3);
        await expectLater(
          repos.tarjetas.eliminar(visa.id!),
          throwsA(isA<ValidacionException>()),
        );
        expect(await repos.tarjetas.obtenerPorId(visa.id!), isNotNull);
        expect(await repos.tarjetas.contarMovimientos(visa.id!), 4);
      },
    );

    test(
      'eliminar con conMovimientos borra sus compras, cuotas y pagos',
      () async {
        await repos.transacciones.guardar(
          Transaccion.ingreso(monto: 500, fecha: dia),
        );
        final propia = await repos.transacciones.guardar(
          Transaccion.gasto(monto: 25, fecha: dia, categoriaId: comida.id),
        );
        final deOtra = await repos.transacciones.guardar(
          gastoTc(40, tarjeta: diners),
        );
        await repos.transacciones.guardar(gastoTc(10));
        await diferido(90, 3);
        await repos.transacciones.guardar(
          Transaccion.pagoTarjeta(monto: 5, fecha: dia, tarjetaId: visa.id!),
        );

        await repos.tarjetas.eliminar(visa.id!, conMovimientos: true);

        expect(await repos.tarjetas.obtenerPorId(visa.id!), isNull);
        final restantes = await repos.transacciones.obtener();
        expect(restantes.map((t) => t.id).toSet(), {
          restantes.firstWhere((t) => t.esIngreso).id,
          propia.id,
          deOtra.id,
        });
        final s = await saldosBd();
        expect(
          s.efectivoDisponible,
          475,
          reason: '500 − 25; sin el pago borrado',
        );
        expect(s.deudaDe(visa.id), 0);
        expect(s.deudaDe(diners.id), 40);
        expect(
          gastado(await resumen(dic), comida),
          25 + 40,
          reason: 'las barras se recalculan sin lo borrado',
        );
      },
    );

    test('observarTodas emite tras crear, editar y eliminar', () async {
      final stream = repos.tarjetas.observarTodas().asBroadcastStream();
      expect((await esperar(stream, (_) => true)).length, 2);

      final tres = esperar(stream, (l) => l.length == 3);
      final nueva = await repos.tarjetas.guardar(
        TarjetaCredito(nombre: 'Amex', diaCorte: 1, diaPago: 15),
      );
      expect((await tres).any((t) => t.nombre == 'Amex'), isTrue);

      final editada = esperar(
        stream,
        (l) => l.any((t) => t.id == nueva.id && t.nombre == 'Amex Gold'),
      );
      await repos.tarjetas.guardar(nueva.copyWith(nombre: 'Amex Gold'));
      await editada;

      final dos = esperar(stream, (l) => l.length == 2);
      await repos.tarjetas.eliminar(nueva.id!);
      await dos;
    });

    test(
      'eliminar con movimientos avisa a tarjetas y a transacciones',
      () async {
        await repos.transacciones.guardar(gastoTc(10));
        final tarjetas = repos.tarjetas.observarTodas().asBroadcastStream();
        final movs = repos.transacciones.observar().asBroadcastStream();
        await esperar(tarjetas, (_) => true);
        await esperar(movs, (l) => l.length == 1);

        final t = esperar(tarjetas, (l) => l.length == 1);
        final m = esperar(movs, (l) => l.isEmpty);
        await repos.tarjetas.eliminar(visa.id!, conMovimientos: true);
        await t;
        await m;
      },
    );
  });

  group('Claves foráneas con tarjetas', () {
    test('borrar una categoría deja sus cuotas con categoría NULL, sin perder el plan', () async {
      final cuotas = await diferido(100, 3);
      await repos.categorias.eliminar(comida.id!);

      final restantes = await repos.transacciones.obtenerGrupo(
        cuotas.first.grupoDiferidoId!,
      );
      expect(restantes, hasLength(3));
      expect(restantes.map((c) => c.categoriaId), everyElement(isNull));
      expect(
        restantes.fold<int>(0, (s, c) => s + dolaresACentavos(c.monto)),
        10000,
      );
      expect((await saldosBd()).deudaDe(visa.id), 100);

      final r = await resumen(dic);
      expect(
        r.gastoSinCategoria,
        33.34,
        reason: 'la cuota del mes queda sin categoría',
      );
    });
  });

  group('Streams reactivos con tarjetas', () {
    test('una compra con tarjeta actualiza lista y totales', () async {
      final lista = repos.transacciones.observar().asBroadcastStream();
      expect(await esperar(lista, (_) => true), isEmpty);
      final llega = esperar(
        lista,
        (l) => l.length == 1 && l.first.esConTarjeta,
      );
      await repos.transacciones.guardar(gastoTc(20));
      await llega;
    });

    test('un diferido emite una sola vez con todas las cuotas', () async {
      final lista = repos.transacciones.observar().asBroadcastStream();
      await esperar(lista, (_) => true);
      final emitidas = <int>[];
      final sub = lista.listen((l) => emitidas.add(l.length));
      await diferido(100, 3);
      await esperar(lista, (l) => l.length == 3);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(
        emitidas.where((n) => n > 0 && n < 3),
        isEmpty,
        reason: 'nunca se ve un plan a medias',
      );
      await sub.cancel();
    });
  });
}
