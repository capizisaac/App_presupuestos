/// Flujos de interfaz completos con deudas (préstamos, aumentos y abonos) y
/// la creación de categorías desde el formulario, sobre la app real y SQLite
/// en memoria.
library;

import 'package:finanzas_offline/domain/domain.dart';
import 'package:finanzas_offline/presentation/widgets/barra_progreso.dart';
import 'package:finanzas_offline/presentation/transaction_form/formulario_movimiento.dart';
import 'package:finanzas_offline/presentation/widgets/destello_verde.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'ayudas.dart';

late Deuda _tio;

/// Ingreso de \$1,000 y, con [deuda], una deuda con "Tío Juan" que no se
/// recibió en efectivo.
Future<void> Function(Categoria) _base({
  double? deuda,
  bool recibida = false,
  DateTime? fechaLimite,
  int? diaPago,
  List<Transaccion> Function(Categoria comida)? extra,
}) => (comida) async {
  final hoy = DateTime.now();
  await repos.transacciones.guardar(
    Transaccion.ingreso(monto: 1000, fecha: hoy, descripcion: 'Sueldo'),
  );
  if (deuda != null) {
    _tio = await repos.deudas.crear(
      Deuda(nombre: 'Tío Juan', fechaLimite: fechaLimite, diaPago: diaPago),
      monto: deuda,
      recibidoEnEfectivo: recibida,
      fecha: hoy,
    );
  }
  for (final t in extra?.call(comida) ?? const <Transaccion>[]) {
    await repos.transacciones.guardar(t);
  }
};

String _texto(WidgetTester tester, String clave) =>
    tester.widget<Text>(find.byKey(Key(clave))).data!;

void _enBarra(String titulo, String texto) => expect(
  find.descendant(
    of: find.widgetWithText(BarraProgreso, titulo),
    matching: find.text(texto),
  ),
  findsOneWidget,
  reason: 'barra "$titulo" debería mostrar "$texto"',
);

Future<List<Transaccion>> _movimientos(WidgetTester tester) async =>
    (await tester.runAsync(repos.transacciones.obtener))!;

Future<void> _tocar(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> _guardar(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Guardar').last);
  await tester.tap(find.text('Guardar').last);
  await asentar(tester);
}

Future<void> _abrirDeudas(WidgetTester tester) =>
    _tocar(tester, find.byTooltip('Deudas'));

Future<void> _abrirDetalleTio(WidgetTester tester) async {
  await _abrirDeudas(tester);
  await _tocar(tester, find.text('Tío Juan'));
}

void main() {
  setUpAll(sqfliteFfiInit);

  group('Crear deudas', () {
    testWidgets('préstamo recibido: sube el efectivo, no el balance', (
      tester,
    ) async {
      await montar(tester, sembrar: _base());
      expect(find.byKey(const Key('total-deudas')), findsNothing);
      expect(_texto(tester, 'balance-neto'), '\$1,000.00');

      await _abrirDeudas(tester);
      expect(find.textContaining('Aún no tienes deudas'), findsOneWidget);
      await _tocar(tester, find.text('Deuda'));
      await tester.enterText(enCampo('campo-nombre-deuda'), 'Tío Juan');
      await tester.enterText(enCampo('campo-monto-deuda'), '500');
      await _tocar(tester, enCampo('interruptor-recibido'));
      await _tocar(tester, find.text('Banco'));
      await tester.enterText(enCampo('campo-dia-pago-deuda'), '10');
      await _guardar(tester);

      expect(find.text('Nueva deuda'), findsNothing, reason: 'se cerró');
      expect(_texto(tester, 'total-deudas-lista'), '\$500.00');
      expect(find.text('Falta pagar'), findsOneWidget);
      expect(find.text('Pago día 10'), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await asentar(tester);
      expect(_texto(tester, 'efectivo-disponible'), '\$1,500.00');
      expect(_texto(tester, 'total-deudas'), '\$500.00');
      expect(_texto(tester, 'balance-neto'), '\$1,000.00');
      expect(
        _texto(tester, 'total-ingresos'),
        '\$1,000.00',
        reason: 'un préstamo no es ingreso',
      );
      expect(find.text('Préstamo de Tío Juan'), findsOneWidget);
      expect(find.text('+\$500.00'), findsOneWidget);

      final deuda = (await tester.runAsync(repos.deudas.obtenerTodas))!.single;
      expect(deuda.acreedor, TipoAcreedor.banco);
      expect(deuda.diaPago, 10);
      await cerrar(tester);
    });

    testWidgets('deuda que ya se tenía: el efectivo no cambia', (tester) async {
      await montar(tester, sembrar: _base());
      await _abrirDeudas(tester);
      await _tocar(tester, find.text('Deuda'));
      await tester.enterText(enCampo('campo-nombre-deuda'), 'Tío Juan');
      await tester.enterText(enCampo('campo-monto-deuda'), '300');
      await _guardar(tester);
      await tester.tap(find.byType(BackButton));
      await asentar(tester);

      expect(_texto(tester, 'efectivo-disponible'), '\$1,000.00');
      expect(_texto(tester, 'total-deudas'), '\$300.00');
      expect(_texto(tester, 'balance-neto'), '\$700.00');
      await cerrar(tester);
    });

    testWidgets('el diálogo valida sin cerrar ni guardar', (tester) async {
      await montar(tester, sembrar: _base());
      await _abrirDeudas(tester);
      await _tocar(tester, find.text('Deuda'));
      await tester.enterText(enCampo('campo-nombre-deuda'), 'Tío Juan');
      await _guardar(tester);
      expect(
        find.text('Indica cuánto debes (mayor a \$0.00).'),
        findsOneWidget,
      );
      await tester.enterText(enCampo('campo-monto-deuda'), '100');
      await tester.enterText(enCampo('campo-nombre-deuda'), '  ');
      await _guardar(tester);
      expect(find.text('Indica a quién le debes.'), findsOneWidget);
      expect(find.text('Nueva deuda'), findsOneWidget);
      expect(await tester.runAsync(repos.deudas.obtenerTodas), isEmpty);
      await cerrar(tester);
    });
  });

  group('Abonar', () {
    testWidgets('desde el detalle: destello verde, regreso al Inicio, sin '
        'tocar barras ni gasto', (tester) async {
      await montar(
        tester,
        sembrar: _base(
          deuda: 300,
          extra: (comida) => [
            Transaccion.gasto(
              monto: 100,
              fecha: DateTime.now(),
              categoriaId: comida.id,
            ),
          ],
        ),
      );
      expect(_texto(tester, 'balance-neto'), '\$600.00');
      await _abrirDetalleTio(tester);
      expect(_texto(tester, 'saldo-deuda'), '\$300.00');
      expect(find.text('Abonado \$0.00 de \$300.00'), findsOneWidget);

      await _tocar(tester, find.text('Abonar'));
      expect(find.text('Abonar a deuda'), findsOneWidget);
      expect(find.text('Monto del abono'), findsOneWidget);
      expect(_texto(tester, 'saldo-deuda-formulario'), 'Debes \$300.00');
      expect(find.text('Categoría'), findsNothing, reason: 'no es gasto');
      await tester.enterText(enCampo('campo-monto'), '120');
      await tester.ensureVisible(find.text('Guardar'));
      await tester.tap(find.text('Guardar'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(claveDestelloVerde), findsOneWidget);
      await asentar(tester);

      expect(find.text('Mis finanzas'), findsOneWidget);
      expect(_texto(tester, 'efectivo-disponible'), '\$780.00');
      expect(_texto(tester, 'total-deudas'), '\$180.00');
      expect(
        _texto(tester, 'balance-neto'),
        '\$600.00',
        reason: 'abonar no cambia el balance neto real',
      );
      expect(_texto(tester, 'total-gastos'), '\$100.00');
      _enBarra('Comida', '\$100.00 / \$300.00');
      _enBarra('Gasto total', '\$100.00 / \$1,000.00');
      expect(find.text('Abono a Tío Juan'), findsOneWidget);

      final abono = (await _movimientos(tester))
          .firstWhere((t) => t.esAbonoDeuda);
      expect(abono.monto, 120);
      expect(abono.deudaId, _tio.id);
      expect(abono.categoriaId, isNull);

      await _abrirDetalleTio(tester);
      expect(_texto(tester, 'saldo-deuda'), '\$180.00');
      expect(find.text('Abonado \$120.00 de \$300.00'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('no se puede abonar más de lo que se debe', (tester) async {
      await montar(tester, sembrar: _base(deuda: 300));
      await _tocar(tester, find.byTooltip('Registrar movimiento'));
      await _tocar(tester, find.text('Abono'));
      await tester.enterText(enCampo('campo-monto'), '350');
      await _guardar(tester);
      expect(
        find.text('No puedes abonar más de lo que debes (\$300.00).'),
        findsOneWidget,
      );
      expect(
        (await _movimientos(tester)).where((t) => t.esAbonoDeuda),
        isEmpty,
      );

      await _tocar(tester, find.text('Pagar todo'));
      await _guardar(tester);
      expect(find.text('Mis finanzas'), findsOneWidget);
      expect(_texto(tester, 'total-deudas'), '\$0.00');
      await _abrirDeudas(tester);
      expect(find.text('Pagada'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('sin deudas no aparece la opción de abonar', (tester) async {
      await montar(tester, sembrar: _base());
      await _tocar(tester, find.byTooltip('Registrar movimiento'));
      expect(find.text('Abono'), findsNothing);
      expect(
        _texto(tester, 'ayuda-opciones'),
        textoOpcionesFaltantes(sinTarjetas: true, sinDeudas: true),
        reason: 'explica cómo hacer aparecer las opciones',
      );
      await cerrar(tester);
    });

    testWidgets('con tarjetas y deudas no hace falta la ayuda', (tester) async {
      await montar(
        tester,
        sembrar: (comida) async {
          await _base(deuda: 100)(comida);
          await repos.tarjetas.guardar(
            TarjetaCredito(nombre: 'Visa', diaCorte: 5, diaPago: 20),
          );
        },
      );
      await _tocar(tester, find.byTooltip('Registrar movimiento'));
      expect(find.text('Pago TC'), findsOneWidget);
      expect(find.text('Abono'), findsOneWidget);
      expect(find.byKey(const Key('ayuda-opciones')), findsNothing);
      await cerrar(tester);
    });

    testWidgets('con deudas pero sin tarjetas, la ayuda habla de tarjetas', (
      tester,
    ) async {
      await montar(tester, sembrar: _base(deuda: 100));
      await _tocar(tester, find.byTooltip('Registrar movimiento'));
      expect(find.text('Abono'), findsOneWidget);
      expect(
        _texto(tester, 'ayuda-opciones'),
        textoOpcionesFaltantes(sinTarjetas: true, sinDeudas: false),
      );
      await cerrar(tester);
    });
  });

  group('Aumentar y editar', () {
    testWidgets('aumentar la deuda sin recibir dinero', (tester) async {
      await montar(tester, sembrar: _base(deuda: 300));
      await _abrirDetalleTio(tester);
      await _tocar(tester, find.text('Aumentar deuda'));
      expect(find.text('Aumento de deuda'), findsOneWidget);
      expect(find.text('¿Recibiste este dinero?'), findsOneWidget);
      await tester.enterText(enCampo('campo-monto'), '25');
      await _guardar(tester);

      expect(_texto(tester, 'total-deudas'), '\$325.00');
      expect(_texto(tester, 'efectivo-disponible'), '\$1,000.00');
      await cerrar(tester);
    });

    testWidgets('el modal edita un abono con su saldo disponible', (
      tester,
    ) async {
      await montar(
        tester,
        sembrar: (comida) async {
          await _base(deuda: 300)(comida);
          await repos.transacciones.guardar(
            Transaccion.deDeuda(
              tipo: TipoTransaccion.abonoDeuda,
              monto: 100,
              fecha: DateTime.now(),
              deudaId: _tio.id!,
            ),
          );
        },
      );
      await _tocar(tester, find.text('Abono a Tío Juan'));
      expect(find.text('Editar movimiento'), findsOneWidget);
      expect(
        _texto(tester, 'saldo-deuda-formulario'),
        'Debes \$300.00',
        reason: 'su propio monto vuelve a estar disponible',
      );
      await tester.enterText(enCampo('campo-monto'), '300');
      await _guardar(tester);
      expect(_texto(tester, 'total-deudas'), '\$0.00');
      expect(_texto(tester, 'efectivo-disponible'), '\$700.00');
      await cerrar(tester);
    });

    testWidgets('eliminar una deuda borra también sus movimientos', (
      tester,
    ) async {
      await montar(tester, sembrar: _base(deuda: 300, recibida: true));
      expect(_texto(tester, 'efectivo-disponible'), '\$1,300.00');
      await _abrirDetalleTio(tester);
      await _tocar(tester, find.byTooltip('Eliminar deuda'));
      expect(find.textContaining('También se borrarán'), findsOneWidget);
      await _tocar(tester, find.text('Eliminar'));
      await asentar(tester);
      expect(find.textContaining('Aún no tienes deudas'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await asentar(tester);
      expect(find.byKey(const Key('total-deudas')), findsNothing);
      expect(_texto(tester, 'balance-neto'), '\$1,000.00');
      expect(await _movimientos(tester), hasLength(1));
      await cerrar(tester);
    });
  });

  group('Avisos', () {
    testWidgets('fecha máxima vencida: aviso en rojo y recordatorio', (
      tester,
    ) async {
      final hoy = DateTime.now();
      await montar(
        tester,
        sembrar: _base(
          deuda: 200,
          fechaLimite: DateTime(hoy.year, hoy.month, hoy.day - 2),
        ),
      );
      expect(
        find.text('Tío Juan: ya pasó la fecha máxima de pago'),
        findsOneWidget,
      );
      expect(find.text('Debes \$200.00'), findsOneWidget);
      expect(controlador.avisosDeuda.single.vencida, isTrue);
      expect(
        notificaciones.programadas.containsKey(
          AvisoDeuda.idNotificacion(_tio.id!),
        ),
        isFalse,
        reason: 'la fecha ya pasó: no hay nada que programar',
      );

      await _tocar(tester, find.text('Abonar'));
      expect(find.text('Abonar a deuda'), findsWidgets);
      await _tocar(tester, find.text('Pagar todo'));
      await _guardar(tester);
      expect(find.textContaining('fecha máxima'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('pago mensual cercano: aviso y notificación programada', (
      tester,
    ) async {
      final pago = DateTime.now().add(const Duration(days: 2));
      final lejos = DateTime.now().add(const Duration(days: 60));
      await montar(
        tester,
        sembrar: _base(deuda: 200, diaPago: pago.day, fechaLimite: lejos),
      );
      expect(find.text('Pago de Tío Juan: vence en 2 días'), findsOneWidget);
      final id = AvisoDeuda.idNotificacion(_tio.id!);
      expect(notificaciones.programadas[id]?.$2, 'Pago de deuda: Tío Juan');

      await _tocar(tester, find.text('Abonar'));
      await _tocar(tester, find.text('Pagar todo'));
      await _guardar(tester);
      expect(find.textContaining('Pago de Tío Juan'), findsNothing);
      expect(
        notificaciones.programadas.containsKey(id),
        isFalse,
        reason: 'pagada la deuda se cancela el recordatorio',
      );
      await cerrar(tester);
    });
  });

  testWidgets('historial: filtro "Deudas"', (tester) async {
    await montar(tester, sembrar: _base(deuda: 300, recibida: true));
    await _tocar(tester, find.text('Ver todos'));
    expect(find.text('Préstamo de Tío Juan'), findsOneWidget);
    expect(find.text('Sueldo'), findsOneWidget);

    await tester.tap(find.byTooltip('Filtros'));
    await tester.pumpAndSettle();
    await _tocar(tester, find.text('Deudas'));
    await asentar(tester);
    expect(find.text('Préstamo de Tío Juan'), findsOneWidget);
    expect(find.text('Sueldo'), findsNothing);

    await _tocar(tester, find.text('Efectivo'));
    await asentar(tester);
    expect(find.text('Préstamo de Tío Juan'), findsNothing);
    expect(find.text('Sueldo'), findsOneWidget);
    await cerrar(tester);
  });

  group('Nueva categoría desde el formulario', () {
    Future<void> abrirSelector(WidgetTester tester) async {
      await _tocar(tester, find.byTooltip('Registrar movimiento'));
      await _tocar(tester, find.byType(DropdownButtonFormField<int?>));
      await _tocar(tester, find.text('Nueva categoría').last);
    }

    testWidgets('se crea, queda elegida y el gasto va a ella', (tester) async {
      await montar(tester, sembrar: _base());
      await abrirSelector(tester);
      await tester.enterText(enCampo('categoria-nombre'), 'Mascotas');
      await tester.enterText(enCampo('categoria-porcentaje'), '5');
      await tester.tap(find.text('Guardar').last);
      await asentar(tester);

      expect(find.text('Nueva categoría').hitTestable(), findsNothing);
      expect(find.text('Mascotas'), findsOneWidget, reason: 'ya elegida');
      await tester.enterText(enCampo('campo-monto'), '20');
      await _guardar(tester);

      expect(find.text('Mis finanzas'), findsOneWidget);
      _enBarra('Mascotas', '\$20.00 / \$50.00');
      final gasto = (await _movimientos(tester)).firstWhere((t) => t.esGasto);
      final mascotas = (await tester.runAsync(repos.categorias.obtenerTodas))!
          .firstWhere((c) => c.nombre == 'Mascotas');
      expect(gasto.categoriaId, mascotas.id);
      await cerrar(tester);
    });

    testWidgets('al cancelar vuelve a la categoría que tenía', (tester) async {
      await montar(tester, sembrar: _base());
      await _tocar(tester, find.byTooltip('Registrar movimiento'));
      await _tocar(tester, find.byType(DropdownButtonFormField<int?>));
      await _tocar(tester, find.text('Comida').last);
      await _tocar(tester, find.byType(DropdownButtonFormField<int?>));
      await _tocar(tester, find.text('Nueva categoría').last);
      await _tocar(tester, find.text('Cancelar'));

      expect(find.text('Comida'), findsOneWidget);
      await tester.enterText(enCampo('campo-monto'), '15');
      await _guardar(tester);
      final gasto = (await _movimientos(tester)).firstWhere((t) => t.esGasto);
      expect(gasto.categoriaId, isNotNull);
      expect(
        await tester.runAsync(repos.categorias.obtenerTodas),
        hasLength(1),
      );
      await cerrar(tester);
    });
  });
}
