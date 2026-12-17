/// PresupuestoController con tarjetas: saldos, avisos de pago y recordatorios
/// del sistema, sobre SQLite real en memoria y un reloj fijo.
library;

import 'dart:async';

import 'package:finanzas_offline/data/repositorios_locales.dart';
import 'package:finanzas_offline/domain/domain.dart';
import 'package:finanzas_offline/presentation/controllers/historial_controller.dart';
import 'package:finanzas_offline/presentation/controllers/presupuesto_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'ayudas.dart';

/// Cuenta cuántas veces se programa cada recordatorio.
class _Contadora extends NotificacionesFalsas {
  final programaciones = <int, int>{};

  @override
  Future<void> programar({
    required int id,
    required String titulo,
    required String mensaje,
    required DateTime fecha,
  }) {
    programaciones[id] = (programaciones[id] ?? 0) + 1;
    return super.programar(
      id: id,
      titulo: titulo,
      mensaje: mensaje,
      fecha: fecha,
    );
  }
}

void main() {
  late RepositoriosLocales datos;
  late _Contadora avisos;
  late PresupuestoController control;
  late Categoria comida;
  late TarjetaCredito visa;
  var ahora = DateTime(2026, 12, 12, 8);

  setUpAll(sqfliteFfiInit);

  /// Espera (máx. 5 s) a que [condicion] sea cierta tras alguna notificación.
  Future<void> hasta(bool Function() condicion) async {
    if (condicion()) return;
    final listo = Completer<void>();
    void alCambiar() {
      if (condicion() && !listo.isCompleted) listo.complete();
    }

    control.addListener(alCambiar);
    try {
      await listo.future.timeout(
        const Duration(seconds: 5),
        onTimeout: () => throw TestFailure('Tiempo agotado esperando cambios'),
      );
    } finally {
      control.removeListener(alCambiar);
    }
  }

  /// Deja terminar las demás lecturas pendientes tras una escritura.
  Future<void> reposar() =>
      Future<void>.delayed(const Duration(milliseconds: 120));

  setUp(() async {
    ahora = DateTime(2026, 12, 12, 8); // faltan 3 días para el día 15
    datos = await RepositoriosLocales.abrir(
      factory: databaseFactoryFfi,
      ruta: inMemoryDatabasePath,
    );
    await datos.configuracion.guardar(
      ConfiguracionPresupuesto(ingresoProyectado: 1000),
    );
    comida = await datos.categorias.guardar(
      Categoria(nombre: 'Comida', porcentaje: 30),
    );
    visa = await datos.tarjetas.guardar(
      TarjetaCredito(nombre: 'Visa', cupoTotal: 2000, diaCorte: 5, diaPago: 15),
    );
    await datos.transacciones.guardar(
      Transaccion.ingreso(monto: 1000, fecha: DateTime(2026, 12, 1, 9)),
    );
    avisos = _Contadora();
    control = PresupuestoController(
      categorias: datos.categorias,
      transacciones: datos.transacciones,
      plantillas: datos.plantillas,
      configuracion: datos.configuracion,
      tarjetas: datos.tarjetas,
      deudas: datos.deudas,
      notificaciones: avisos,
      reloj: () => ahora,
    );
    await control.iniciar();
  });

  tearDown(() async {
    control.dispose();
    await datos.cerrar();
  });

  Transaccion gastoTc(double monto, {DateTime? fecha, int? tarjeta}) =>
      Transaccion.gasto(
        monto: monto,
        fecha: fecha ?? DateTime(2026, 12, 11, 12),
        categoriaId: comida.id,
        metodoPago: MetodoPago.tarjetaCredito,
        tarjetaId: tarjeta ?? visa.id,
      );

  double gastadoComida() => control.resumen!.categorias
      .firstWhere((e) => e.categoria.id == comida.id)
      .gastado;

  int idAviso() => AvisoPago.idNotificacion(visa.id!);

  group('Saldos', () {
    test('al iniciar, sin compras con tarjeta: solo efectivo', () {
      expect(control.tarjetas, [visa]);
      expect(control.saldos.efectivoDisponible, 1000);
      expect(control.saldos.deudaTotal, 0);
      expect(control.saldos.balanceNetoReal, 1000);
      expect(control.avisosPago, isEmpty);
    });

    test(
      'un gasto TC corriente sube la deuda y la barra, no el efectivo',
      () async {
        await datos.transacciones.guardar(gastoTc(120));
        await hasta(() => control.saldos.deudaDe(visa.id) == 120);
        await hasta(() => gastadoComida() == 120);

        expect(control.saldos.efectivoDisponible, 1000);
        expect(control.saldos.balanceNetoReal, 880);
        expect(control.resumen!.gastosTotales, 120);
        expect(control.resumen!.gastosConTarjeta, 120);
      },
    );

    test(
      'pagar la tarjeta baja efectivo y deuda; balance y barras no cambian',
      () async {
        await datos.transacciones.guardar(gastoTc(200));
        await hasta(() => control.saldos.deudaDe(visa.id) == 200);
        await hasta(() => gastadoComida() == 200);
        final balance = control.saldos.balanceNetoReal;

        await datos.transacciones.guardar(
          Transaccion.pagoTarjeta(
            monto: 150,
            fecha: DateTime(2026, 12, 11, 13),
            tarjetaId: visa.id!,
          ),
        );
        await hasta(() => control.saldos.deudaDe(visa.id) == 50);
        await reposar();

        expect(control.saldos.efectivoDisponible, 850);
        expect(control.saldos.balanceNetoReal, balance);
        expect(gastadoComida(), 200, reason: 'el pago no es un gasto');
        expect(control.resumen!.gastosTotales, 200);
        expect(control.recientes.first.esPagoTarjeta, isTrue);
      },
    );

    test('pagar de más deja saldo a favor y sube el balance', () async {
      await datos.transacciones.guardar(gastoTc(100));
      await datos.transacciones.guardar(
        Transaccion.pagoTarjeta(
          monto: 130,
          fecha: DateTime(2026, 12, 11, 13),
          tarjetaId: visa.id!,
        ),
      );
      await hasta(() => control.saldos.deudaDe(visa.id) == -30);
      await reposar();

      expect(control.saldos.deudaTotal, 0);
      expect(control.saldos.saldoAFavorTotal, 30);
      expect(control.saldos.balanceNetoReal, 900);
      expect(control.avisosPago, isEmpty, reason: 'sin deuda no hay aviso');
    });

    test(
      'un diferido: deuda total, solo la cuota del mes en la barra',
      () async {
        await datos.transacciones.reemplazar(
          nuevas: PlanDiferido.desdeTotal(montoTotal: 100, cuotas: 3).generar(
            fecha: DateTime(2026, 12, 11, 12),
            tarjetaId: visa.id!,
            categoriaId: comida.id,
            descripcion: 'Laptop',
          ),
        );
        await hasta(() => control.saldos.deudaDe(visa.id) == 100);
        await hasta(() => gastadoComida() == 33.34);
        await reposar();

        expect(control.saldos.efectivoDisponible, 1000);
        expect(control.resumen!.gastosTotales, 33.34);
        expect(
          control.recientes
              .where((t) => t.esDiferido)
              .map((t) => t.cuotaActual),
          [1],
          reason: 'las cuotas futuras no aparecen en Últimos movimientos',
        );
      },
    );

    test(
      'al cambiar de mes llega la cuota siguiente a barras y recientes',
      () async {
        await datos.transacciones.reemplazar(
          nuevas: PlanDiferido.desdeTotal(montoTotal: 100, cuotas: 3).generar(
            fecha: DateTime(2026, 12, 11, 12),
            tarjetaId: visa.id!,
            categoriaId: comida.id,
          ),
        );
        await hasta(() => gastadoComida() == 33.34);

        ahora = DateTime(2027, 1, 12, 8);
        control.refrescar();
        await hasta(() => gastadoComida() == 33.33);
        await reposar();

        expect(control.periodo, PeriodoPresupuesto.mesDe(DateTime(2027, 1)));
        expect(
          control.recientes
              .where((t) => t.esDiferido)
              .map((t) => t.cuotaActual),
          [2, 1],
          reason: 'ya se cargó la cuota de enero; la de febrero sigue futura',
        );
        expect(
          control.saldos.deudaDe(visa.id),
          100,
          reason: 'la deuda no depende del mes',
        );
      },
    );

    test('eliminar una cuota borra la compra y recalcula todo', () async {
      final cuotas = await datos.transacciones.reemplazar(
        nuevas: PlanDiferido.desdeTotal(montoTotal: 100, cuotas: 3).generar(
          fecha: DateTime(2026, 12, 11, 12),
          tarjetaId: visa.id!,
          categoriaId: comida.id,
        ),
      );
      await hasta(() => control.saldos.deudaDe(visa.id) == 100);
      await datos.transacciones.eliminar(cuotas[2].id!);
      await hasta(() => control.saldos.deudaDe(visa.id) == 0);
      await hasta(() => gastadoComida() == 0);
      expect(control.saldos.balanceNetoReal, 1000);
    });
  });

  group('Aviso de pago dentro de la app', () {
    test('con deuda y 3 días o menos para el pago hay aviso', () async {
      await datos.transacciones.guardar(gastoTc(80));
      await hasta(() => control.avisosPago.isNotEmpty);

      final aviso = control.avisosPago.single;
      expect(aviso.tarjeta.id, visa.id);
      expect(aviso.deuda, 80);
      expect(aviso.diasRestantes, 3);
      expect(aviso.fechaPago, DateTime(2026, 12, 15));
    });

    test('el aviso se actualiza al pagar y desaparece al saldar', () async {
      await datos.transacciones.guardar(gastoTc(80));
      await hasta(() => control.avisosPago.isNotEmpty);

      await datos.transacciones.guardar(
        Transaccion.pagoTarjeta(
          monto: 30,
          fecha: DateTime(2026, 12, 11, 14),
          tarjetaId: visa.id!,
        ),
      );
      await hasta(() => control.avisosPago.single.deuda == 50);

      await datos.transacciones.guardar(
        Transaccion.pagoTarjeta(
          monto: 50,
          fecha: DateTime(2026, 12, 11, 15),
          tarjetaId: visa.id!,
        ),
      );
      await hasta(() => control.avisosPago.isEmpty);
    });

    test('lejos del pago no hay aviso; al acercarse el día aparece', () async {
      ahora = DateTime(2026, 12, 1, 8);
      await datos.transacciones.guardar(gastoTc(80));
      await hasta(() => control.saldos.deudaDe(visa.id) == 80);
      await reposar();
      expect(control.avisosPago, isEmpty, reason: 'faltan 14 días');

      ahora = DateTime(2026, 12, 15, 8);
      control.refrescar();
      // Un cambio cualquiera dispara el recálculo con el reloj nuevo.
      await datos.transacciones.guardar(gastoTc(1));
      await hasta(() => control.avisosPago.isNotEmpty);
      expect(control.avisosPago.single.diasRestantes, 0);
    });

    test('con varias tarjetas se ordenan por cercanía del pago', () async {
      final otra = await datos.tarjetas.guardar(
        TarjetaCredito(nombre: 'Diners', diaCorte: 1, diaPago: 13),
      );
      await datos.transacciones.guardar(gastoTc(10));
      await datos.transacciones.guardar(gastoTc(20, tarjeta: otra.id));
      await hasta(() => control.avisosPago.length == 2);
      expect(control.avisosPago.map((a) => a.tarjeta.nombre), [
        'Diners',
        'Visa',
      ]);
    });
  });

  group('Recordatorios del sistema', () {
    test('sin deuda no hay nada programado y se limpia el de la tarjeta', () {
      expect(avisos.programadas, isEmpty);
      expect(
        avisos.canceladas,
        contains(idAviso()),
        reason: 'al abrir se retira lo que pudo quedar de otra sesión',
      );
    });

    test('al tener deuda se programa 3 días antes a las 9:00', () async {
      await datos.transacciones.guardar(gastoTc(80));
      await hasta(() => avisos.programadas.containsKey(idAviso()));

      final (fecha, titulo) = avisos.programadas[idAviso()]!;
      expect(fecha, DateTime(2026, 12, 12, 9));
      expect(fecha.isAfter(ahora), isTrue);
      expect(titulo, contains('Visa'));
    });

    test('no se reprograma mientras nada cambia', () async {
      await datos.transacciones.guardar(gastoTc(80));
      await hasta(() => avisos.programadas.containsKey(idAviso()));
      await datos.transacciones.guardar(gastoTc(5));
      await hasta(() => control.saldos.deudaDe(visa.id) == 85);
      await reposar();
      expect(avisos.programaciones[idAviso()], 1);
    });

    test(
      'con el pago ya pasado de este mes se programa para el siguiente',
      () async {
        ahora = DateTime(2026, 12, 20, 8);
        await datos.transacciones.guardar(gastoTc(80));
        await hasta(() => avisos.programadas.containsKey(idAviso()));
        expect(avisos.programadas[idAviso()]!.$1, DateTime(2027, 1, 12, 9));
      },
    );

    test('se cancela al saldar la deuda', () async {
      await datos.transacciones.guardar(gastoTc(80));
      await hasta(() => avisos.programadas.containsKey(idAviso()));
      avisos.canceladas.clear();

      await datos.transacciones.guardar(
        Transaccion.pagoTarjeta(
          monto: 80,
          fecha: DateTime(2026, 12, 11, 15),
          tarjetaId: visa.id!,
        ),
      );
      await hasta(() => !avisos.programadas.containsKey(idAviso()));
      expect(avisos.canceladas, contains(idAviso()));
    });

    test('se cancela al eliminar la tarjeta con sus movimientos', () async {
      await datos.transacciones.guardar(gastoTc(80));
      await hasta(() => avisos.programadas.containsKey(idAviso()));

      await datos.tarjetas.eliminar(visa.id!, conMovimientos: true);
      await hasta(() => control.tarjetas.isEmpty);
      await hasta(() => !avisos.programadas.containsKey(idAviso()));

      await hasta(() => control.saldos.deudaTotal == 0);
      expect(avisos.programadas, isEmpty);
      expect(control.avisosPago, isEmpty);
      expect(control.saldos.deudaTotal, 0);
    });

    test(
      'se cancela al eliminar los movimientos de la compra (deuda a cero)',
      () async {
        final g = await datos.transacciones.guardar(gastoTc(80));
        await hasta(() => avisos.programadas.containsKey(idAviso()));
        await datos.transacciones.eliminar(g.id!);
        await hasta(() => !avisos.programadas.containsKey(idAviso()));
      },
    );

    test('cada tarjeta tiene su propio recordatorio', () async {
      final otra = await datos.tarjetas.guardar(
        TarjetaCredito(nombre: 'Diners', diaCorte: 1, diaPago: 28),
      );
      await datos.transacciones.guardar(gastoTc(10));
      await datos.transacciones.guardar(gastoTc(20, tarjeta: otra.id));
      await hasta(() => avisos.programadas.length == 2);

      expect(avisos.programadas.keys.toSet(), {
        AvisoPago.idNotificacion(visa.id!),
        AvisoPago.idNotificacion(otra.id!),
      });
      expect(
        avisos.programadas[AvisoPago.idNotificacion(otra.id!)]!.$1,
        DateTime(2026, 12, 25, 9),
      );
    });

    test('editar el día de pago reprograma el recordatorio', () async {
      await datos.transacciones.guardar(gastoTc(80));
      await hasta(() => avisos.programadas.containsKey(idAviso()));
      await datos.tarjetas.guardar(visa.copyWith(diaPago: 25));
      await hasta(
        () => avisos.programadas[idAviso()]?.$1 == DateTime(2026, 12, 22, 9),
      );
      expect(avisos.programaciones[idAviso()], 2);
    });
  });

  group('Nombres y filtros del historial', () {
    test('nombreTarjeta y tarjeta eliminada', () async {
      expect(control.nombreTarjeta(visa.id), 'Visa');
      expect(control.tarjeta(visa.id), visa);
      expect(control.nombreTarjeta(9999), 'Tarjeta eliminada');
      expect(control.nombreTarjeta(null), 'Tarjeta eliminada');
    });

    test('HistorialController.cambiarMetodo y combinaciones imposibles', () async {
      await datos.transacciones.guardar(gastoTc(20));
      await datos.transacciones.guardar(
        Transaccion.pagoTarjeta(
          monto: 5,
          fecha: DateTime(2026, 12, 11, 15),
          tarjetaId: visa.id!,
        ),
      );
      await datos.transacciones.guardar(
        Transaccion.gasto(
          monto: 7,
          fecha: DateTime(2026, 12, 11, 16),
          categoriaId: comida.id,
        ),
      );
      final h = HistorialController(datos.transacciones, reloj: () => ahora);
      addTearDown(h.dispose);
      Future<void> esperarLista(bool Function(List<Transaccion>) c) async {
        for (var i = 0; i < 100; i++) {
          final m = h.movimientos;
          if (m != null && c(m)) return;
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        throw TestFailure(
          'La lista del historial no llegó a: ${h.movimientos}',
        );
      }

      await esperarLista((m) => m.length == 3);

      h.cambiarMetodo(FiltroMetodoPago.pagosTarjeta);
      await esperarLista((m) => m.length == 1 && m.single.esPagoTarjeta);
      expect(h.hayFiltrosActivos, isTrue);

      h.cambiarMetodo(FiltroMetodoPago.tarjetaCredito);
      await esperarLista((m) => m.length == 1 && m.single.esConTarjeta);

      h.cambiarMetodo(FiltroMetodoPago.efectivo);
      await esperarLista(
        (m) => m.every((t) => !t.esConTarjeta && !t.esPagoTarjeta),
      );
      expect(h.movimientos, hasLength(1));

      // Pagos de TC no tienen categoría: elegir una categoría quita ese filtro.
      h.cambiarMetodo(FiltroMetodoPago.pagosTarjeta);
      h.cambiarCategoria(comida.id);
      expect(h.metodo, isNull);
      expect(h.tipo, isNull);

      h.limpiar();
      expect(h.metodo, isNull);
      expect(h.hayFiltrosActivos, isFalse);
      await esperarLista((m) => m.length == 3);
    });

    test('el historial con "Todo" tampoco muestra cuotas futuras', () async {
      await datos.transacciones.reemplazar(
        nuevas: PlanDiferido.desdeTotal(
          montoTotal: 100,
          cuotas: 3,
        ).generar(fecha: DateTime(2026, 12, 11, 12), tarjetaId: visa.id!),
      );
      final h = HistorialController(datos.transacciones, reloj: () => ahora);
      addTearDown(h.dispose);
      h.cambiarDias(null);
      for (var i = 0; i < 100 && (h.movimientos?.length ?? 0) < 2; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      // Ingreso del 1 de diciembre + la cuota 1; nunca las cuotas 2 y 3.
      expect(
        h.movimientos!.where((t) => t.esDiferido).map((t) => t.cuotaActual),
        [1],
      );
    });
  });
}
