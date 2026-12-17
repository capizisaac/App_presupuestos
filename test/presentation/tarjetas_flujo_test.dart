/// Flujos de interfaz completos con tarjetas de crédito, diferidos y pagos,
/// sobre la app real y SQLite en memoria.
library;

import 'package:finanzas_offline/domain/domain.dart';
import 'package:finanzas_offline/presentation/widgets/barra_progreso.dart';
import 'package:finanzas_offline/presentation/widgets/destello_verde.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'ayudas.dart';

late TarjetaCredito _visa;

/// Ingreso de \$1,000 y una tarjeta Visa con pago dentro de [diasParaPago].
Future<void> Function(Categoria) _base({
  int diasParaPago = 12,
  List<Transaccion> Function(Categoria comida, TarjetaCredito visa)? extra,
}) => (comida) async {
  final hoy = DateTime.now();
  _visa = await repos.tarjetas.guardar(
    TarjetaCredito(
      nombre: 'Visa',
      cupoTotal: 2000,
      diaCorte: 5,
      diaPago: hoy.add(Duration(days: diasParaPago)).day,
    ),
  );
  await repos.transacciones.guardar(
    Transaccion.ingreso(monto: 1000, fecha: hoy, descripcion: 'Sueldo'),
  );
  for (final t in extra?.call(comida, _visa) ?? const <Transaccion>[]) {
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

Future<void> _guardarFormulario(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Guardar'));
  await tester.tap(find.text('Guardar'));
  await asentar(tester);
}

Future<void> _elegirCategoria(WidgetTester tester, String nombre) async {
  await tester.ensureVisible(find.byType(DropdownButtonFormField<int?>));
  await tester.tap(find.byType(DropdownButtonFormField<int?>));
  await tester.pumpAndSettle();
  await tester.tap(find.text(nombre).last);
  await tester.pumpAndSettle();
}

Future<void> _abrirFormulario(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Registrar movimiento'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(sqfliteFfiInit);

  group('Tarjetas: crear y administrar', () {
    testWidgets('crear una tarjeta desde la lista', (tester) async {
      await montar(tester);
      expect(
        find.byKey(const Key('deuda-tc')),
        findsNothing,
        reason: 'sin tarjetas la cabecera es la de siempre',
      );

      await tester.tap(find.byTooltip('Tarjetas de crédito'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Aún no tienes tarjetas'), findsOneWidget);

      await tester.tap(find.text('Tarjeta'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('campo-nombre-tarjeta')),
        'Visa Pichincha',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Cupo (opcional)'),
        '1500',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Día de corte (1 a 31)'),
        '5',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Día de pago (1 a 31)'),
        '20',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
      await asentar(tester);

      expect(find.text('Visa Pichincha'), findsOneWidget);
      expect(find.text('0 % del cupo de \$1,500.00'), findsOneWidget);
      expect(find.text('Corte día 5 · Pago día 20'), findsOneWidget);
      expect(find.textContaining('Próximo pago:'), findsOneWidget);

      final guardadas = (await tester.runAsync(repos.tarjetas.obtenerTodas))!;
      expect(guardadas.single.nombre, 'Visa Pichincha');
      expect(guardadas.single.cupoTotal, 1500);
      expect(guardadas.single.diaCorte, 5);
      expect(guardadas.single.diaPago, 20);

      // De vuelta en el Inicio ya hay cabecera de efectivo / deuda.
      await tester.tap(find.byType(BackButton));
      await asentar(tester);
      expect(_texto(tester, 'deuda-tc'), '\$0.00');
      expect(find.text('Balance neto real'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('el diálogo valida días y nombre sin cerrar ni guardar', (
      tester,
    ) async {
      await montar(tester);
      await tester.tap(find.byTooltip('Tarjetas de crédito'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tarjeta'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
      await asentar(tester);
      expect(
        find.text('Indica el día de corte y el día de pago.'),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const Key('campo-nombre-tarjeta')),
        'X',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Día de corte (1 a 31)'),
        '40',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Día de pago (1 a 31)'),
        '5',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
      await asentar(tester);
      expect(
        find.textContaining('El día de corte debe estar entre 1 y 31'),
        findsOneWidget,
      );
      expect(find.text('Nueva tarjeta'), findsOneWidget, reason: 'no se cerró');
      expect((await tester.runAsync(repos.tarjetas.obtenerTodas))!, isEmpty);
      await cerrar(tester);
    });

    testWidgets('lista y detalle: deuda, cupo y secciones', (tester) async {
      await montar(
        tester,
        sembrar: _base(
          extra: (comida, visa) => [
            Transaccion.gasto(
              monto: 400,
              fecha: DateTime.now(),
              categoriaId: comida.id,
              descripcion: 'Cena',
              metodoPago: MetodoPago.tarjetaCredito,
              tarjetaId: visa.id,
            ),
            Transaccion.pagoTarjeta(
              monto: 100,
              fecha: DateTime.now(),
              tarjetaId: visa.id!,
            ),
            ...PlanDiferido.desdeTotal(montoTotal: 300, cuotas: 3).generar(
              fecha: DateTime.now(),
              tarjetaId: visa.id!,
              categoriaId: comida.id,
              descripcion: 'Sofá',
            ),
          ],
        ),
      );

      await tester.tap(find.byTooltip('Tarjetas de crédito'));
      await asentar(tester);
      expect(find.text('\$600.00'), findsOneWidget, reason: '400 + 300 − 100');
      expect(find.text('30 % del cupo de \$2,000.00'), findsOneWidget);

      await tester.tap(find.text('Visa'));
      await asentar(tester);
      expect(_texto(tester, 'deuda-tarjeta'), '\$600.00');
      expect(
        find.text('\$1,400.00'),
        findsOneWidget,
        reason: 'cupo disponible',
      );
      expect(find.text('Consumos corrientes'), findsOneWidget);
      expect(find.text('Compras diferidas'), findsOneWidget);
      expect(find.text('Pagos realizados'), findsOneWidget);
      expect(
        find.text('3 cuotas de \$100.00 · faltan 2 por cargar'),
        findsOneWidget,
      );
      expect(
        find.textContaining('3 cuotas de \$100.00'),
        findsOneWidget,
        reason: 'el diferido se muestra agrupado, no cuota por cuota',
      );
      expect(find.text('Cena'), findsOneWidget);

      await tester.tap(find.text('Pagar tarjeta'));
      await asentar(tester);
      expect(find.text('Debes \$600.00'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets(
      'eliminar una tarjeta con movimientos pide doble confirmación',
      (tester) async {
        await montar(
          tester,
          sembrar: _base(
            extra: (comida, visa) => [
              Transaccion.gasto(
                monto: 50,
                fecha: DateTime.now(),
                categoriaId: comida.id,
                metodoPago: MetodoPago.tarjetaCredito,
                tarjetaId: visa.id,
              ),
            ],
          ),
        );
        await tester.tap(find.byTooltip('Tarjetas de crédito'));
        await asentar(tester);
        await tester.tap(find.text('Visa'));
        await asentar(tester);

        // Se cancela en el segundo diálogo: no se borra nada.
        await tester.tap(find.byTooltip('Eliminar tarjeta'));
        await asentar(tester);
        await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
        await asentar(tester);
        expect(find.text('La tarjeta tiene movimientos'), findsOneWidget);
        await tester.tap(find.text('Cancelar'));
        await asentar(tester);
        expect(
          (await tester.runAsync(repos.tarjetas.obtenerTodas))!,
          hasLength(1),
        );
        expect(await _movimientos(tester), hasLength(2));

        // Ahora sí.
        await tester.tap(find.byTooltip('Eliminar tarjeta'));
        await asentar(tester);
        await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
        await asentar(tester);
        await tester.tap(find.text('Eliminar también sus 1 movimientos'));
        await asentar(tester);

        expect((await tester.runAsync(repos.tarjetas.obtenerTodas))!, isEmpty);
        final restantes = await _movimientos(tester);
        expect(restantes.single.esIngreso, isTrue);
        expect(find.textContaining('Aún no tienes tarjetas'), findsOneWidget);
        expect(
          notificaciones.programadas,
          isEmpty,
          reason: 'el recordatorio de pago se cancela con la tarjeta',
        );
        await cerrar(tester);
      },
    );

    testWidgets('eliminar una tarjeta sin movimientos es directo', (
      tester,
    ) async {
      await montar(tester, sembrar: _base());
      await tester.tap(find.byTooltip('Tarjetas de crédito'));
      await asentar(tester);
      await tester.tap(find.text('Visa'));
      await asentar(tester);
      await tester.tap(find.byTooltip('Eliminar tarjeta'));
      await asentar(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
      await asentar(tester);
      expect(find.text('La tarjeta tiene movimientos'), findsNothing);
      expect((await tester.runAsync(repos.tarjetas.obtenerTodas))!, isEmpty);
      await cerrar(tester);
    });
  });

  group('Gasto con tarjeta corriente', () {
    testWidgets('suma a la barra y a la deuda TC sin restar efectivo', (
      tester,
    ) async {
      await montar(tester, sembrar: _base());
      expect(_texto(tester, 'efectivo-disponible'), '\$1,000.00');
      expect(_texto(tester, 'deuda-tc'), '\$0.00');
      expect(_texto(tester, 'balance-neto'), '\$1,000.00');

      await _abrirFormulario(tester);
      await tester.tap(find.text('Tarjeta de crédito'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Visa'))
            .selected,
        isTrue,
        reason: 'la única tarjeta queda elegida',
      );
      await _elegirCategoria(tester, 'Comida');
      await tester.enterText(enCampo('campo-monto'), '50');
      await _guardarFormulario(tester);

      expect(find.text('Mis finanzas'), findsOneWidget);
      expect(find.byKey(claveDestelloVerde), findsNothing);
      expect(_texto(tester, 'efectivo-disponible'), '\$1,000.00');
      expect(_texto(tester, 'deuda-tc'), '\$50.00');
      expect(_texto(tester, 'balance-neto'), '\$950.00');
      expect(_texto(tester, 'total-gastos'), '\$50.00');
      _enBarra('Comida', '\$50.00 / \$300.00');
      _enBarra('Gasto total', '\$50.00 / \$1,000.00');
      expect(find.textContaining('TC • Corriente'), findsWidgets);

      final t = (await _movimientos(tester)).firstWhere((t) => t.esGasto);
      expect(t.metodoPago, MetodoPago.tarjetaCredito);
      expect(t.tarjetaId, _visa.id);
      expect(t.totalCuotas, 1);
      await cerrar(tester);
    });

    testWidgets('con varias tarjetas se elige a cuál va el gasto', (
      tester,
    ) async {
      await montar(
        tester,
        sembrar: (c) async {
          await _base()(c);
          await repos.tarjetas.guardar(
            TarjetaCredito(nombre: 'Diners', diaCorte: 1, diaPago: 28),
          );
        },
      );
      await _abrirFormulario(tester);
      await tester.tap(find.text('Tarjeta de crédito'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Diners'));
      await tester.pumpAndSettle();
      await tester.enterText(enCampo('campo-monto'), '12.50');
      await _guardarFormulario(tester);

      final t = (await _movimientos(tester)).firstWhere((t) => t.esGasto);
      expect(t.tarjetaId, isNot(_visa.id));
      expect(controlador.saldos.deudaDe(t.tarjetaId), 12.5);
      expect(controlador.saldos.deudaDe(_visa.id), 0);
      await cerrar(tester);
    });

    testWidgets('en efectivo el gasto sigue restando efectivo', (tester) async {
      await montar(tester, sembrar: _base());
      await _abrirFormulario(tester);
      await _elegirCategoria(tester, 'Comida');
      await tester.enterText(enCampo('campo-monto'), '30');
      await _guardarFormulario(tester);

      expect(_texto(tester, 'efectivo-disponible'), '\$970.00');
      expect(_texto(tester, 'deuda-tc'), '\$0.00');
      expect(_texto(tester, 'balance-neto'), '\$970.00');
      expect(find.textContaining('TC •'), findsNothing);
      await cerrar(tester);
    });
  });

  group('Gasto diferido', () {
    testWidgets('vista previa, una sola cuota en la barra y deuda completa', (
      tester,
    ) async {
      await montar(tester, sembrar: _base());
      await _abrirFormulario(tester);
      await tester.tap(find.text('Tarjeta de crédito'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Diferido'));
      await tester.pumpAndSettle();
      expect(find.text('Número de cuotas'), findsOneWidget);
      expect(find.text('Monto total de la compra'), findsOneWidget);

      await tester.enterText(enCampo('campo-monto'), '100');
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(find.byKey(const Key('vista-previa-diferido')))
            .data,
        contains('3 cuotas de \$33.34'),
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('vista-previa-diferido')))
            .data,
        contains('Total \$100.00'),
      );
      await _elegirCategoria(tester, 'Comida');
      await tester.enterText(
        find.widgetWithText(TextField, 'Descripción (opcional)'),
        'Laptop',
      );
      await _guardarFormulario(tester);

      expect(find.text('Mis finanzas'), findsOneWidget);
      expect(_texto(tester, 'deuda-tc'), '\$100.00');
      expect(_texto(tester, 'efectivo-disponible'), '\$1,000.00');
      expect(_texto(tester, 'balance-neto'), '\$900.00');
      expect(_texto(tester, 'total-gastos'), '\$33.34');
      _enBarra('Comida', '\$33.34 / \$300.00');
      expect(find.textContaining('Cuota 1/3'), findsOneWidget);
      expect(find.textContaining('Cuota 2/3'), findsNothing);
      expect(find.textContaining('Cuota 3/3'), findsNothing);
      expect(find.text('Laptop'), findsOneWidget);

      final cuotas =
          (await _movimientos(tester)).where((t) => t.esDiferido).toList()
            ..sort((a, b) => a.cuotaActual.compareTo(b.cuotaActual));
      expect(cuotas.map((c) => c.monto), [33.34, 33.33, 33.33]);
      expect(
        cuotas.fold<int>(0, (s, c) => s + dolaresACentavos(c.monto)),
        10000,
      );
      expect(cuotas.map((c) => c.grupoDiferidoId).toSet(), hasLength(1));
      expect(cuotas[1].fecha.month, (cuotas[0].fecha.month % 12) + 1);
      await cerrar(tester);
    });

    testWidgets('valor de cuota: total = cuota × cuotas y cuotas a mano', (
      tester,
    ) async {
      await montar(tester, sembrar: _base());
      await _abrirFormulario(tester);
      await tester.tap(find.text('Tarjeta de crédito'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Diferido'));
      await tester.pumpAndSettle();
      await _tocar(tester, find.text('Valor de cuota'));
      expect(find.text('Valor de cada cuota'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('campo-cuotas')), '4');
      await tester.enterText(enCampo('campo-monto'), '45');
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(find.byKey(const Key('vista-previa-diferido')))
            .data,
        contains('4 cuotas de \$45.00'),
      );
      await _guardarFormulario(tester);

      expect(_texto(tester, 'deuda-tc'), '\$180.00');
      expect(_texto(tester, 'total-gastos'), '\$45.00');
      expect(find.textContaining('Cuota 1/4'), findsWidgets);
      await cerrar(tester);
    });

    testWidgets('cuotas inválidas no guardan nada', (tester) async {
      await montar(tester, sembrar: _base());
      await _abrirFormulario(tester);
      await tester.tap(find.text('Tarjeta de crédito'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Diferido'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('campo-cuotas')), '1');
      await tester.enterText(enCampo('campo-monto'), '100');
      await tester.pumpAndSettle();
      expect(find.text('Indica de 2 a 60 cuotas.'), findsOneWidget);
      expect(find.byKey(const Key('vista-previa-diferido')), findsNothing);
      await _guardarFormulario(tester);

      expect(
        find.text('Revisa el monto y las cuotas (2 a 60).'),
        findsOneWidget,
      );
      expect((await _movimientos(tester)).where((t) => t.esGasto), isEmpty);
      await cerrar(tester);
    });

    testWidgets(
      'las cuotas futuras no salen en Últimos movimientos ni en el historial',
      (tester) async {
        await montar(
          tester,
          sembrar: _base(
            extra: (comida, visa) =>
                PlanDiferido.desdeTotal(montoTotal: 90, cuotas: 3).generar(
                  fecha: DateTime.now(),
                  tarjetaId: visa.id!,
                  categoriaId: comida.id,
                  descripcion: 'Sofá',
                ),
          ),
        );
        expect(find.textContaining('Cuota 1/3'), findsOneWidget);
        expect(find.textContaining('Cuota 2/3'), findsNothing);

        await tester.tap(find.text('Ver todos'));
        await asentar(tester);
        expect(find.textContaining('Cuota 1/3'), findsOneWidget);
        expect(find.textContaining('Cuota 2/3'), findsNothing);
        expect(find.textContaining('Cuota 3/3'), findsNothing);

        // Ni siquiera con "Todo".
        await tester.tap(find.byTooltip('Filtros'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ChoiceChip, 'Todo'));
        await asentar(tester);
        expect(find.textContaining('Cuota 1/3'), findsOneWidget);
        expect(find.textContaining('Cuota 2/3'), findsNothing);
        await cerrar(tester);
      },
    );
  });

  group('Pagar la tarjeta desde el formulario', () {
    Future<void> Function(Categoria) conDeuda200() => _base(
      extra: (comida, visa) => [
        Transaccion.gasto(
          monto: 200,
          fecha: DateTime.now(),
          categoriaId: comida.id,
          descripcion: 'Cena',
          metodoPago: MetodoPago.tarjetaCredito,
          tarjetaId: visa.id,
        ),
      ],
    );

    testWidgets(
      'destello verde, regreso al Inicio, sin tocar barras ni gasto',
      (tester) async {
        await montar(tester, sembrar: conDeuda200());
        expect(_texto(tester, 'deuda-tc'), '\$200.00');
        expect(_texto(tester, 'efectivo-disponible'), '\$1,000.00');
        expect(_texto(tester, 'balance-neto'), '\$800.00');
        _enBarra('Comida', '\$200.00 / \$300.00');

        await _abrirFormulario(tester);
        await tester.tap(find.text('Pago TC'));
        await tester.pumpAndSettle();
        expect(find.text('Debes \$200.00'), findsOneWidget);
        expect(find.text('Monto a pagar'), findsOneWidget);
        expect(
          find.text('Categoría'),
          findsNothing,
          reason: 'un pago no es gasto',
        );
        await tester.tap(find.text('Pagar todo'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<TextField>(enCampo('campo-monto')).controller!.text,
          '200.00',
        );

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
        expect(find.text('Pagar tarjeta'), findsNothing);
        expect(find.byKey(claveDestelloVerde), findsNothing);
        expect(_texto(tester, 'efectivo-disponible'), '\$800.00');
        expect(_texto(tester, 'deuda-tc'), '\$0.00');
        expect(
          _texto(tester, 'balance-neto'),
          '\$800.00',
          reason: 'pagar no cambia el balance neto real',
        );
        expect(_texto(tester, 'total-gastos'), '\$200.00');
        _enBarra('Comida', '\$200.00 / \$300.00');
        _enBarra('Gasto total', '\$200.00 / \$1,000.00');
        expect(find.text('Pago de tarjeta'), findsOneWidget);
        expect(find.textContaining('Pago TC • Visa'), findsOneWidget);

        final pago = (await _movimientos(tester))
            .firstWhere((t) => t.esPagoTarjeta);
        expect(pago.monto, 200);
        expect(pago.tarjetaId, _visa.id);
        expect(pago.categoriaId, isNull);
        expect(notificaciones.enviadas, isEmpty);
        await cerrar(tester);
      },
    );

    testWidgets('no se puede pagar más de lo que se debe', (tester) async {
      await montar(tester, sembrar: conDeuda200());
      await _abrirFormulario(tester);
      await tester.tap(find.text('Pago TC'));
      await tester.pumpAndSettle();
      await tester.enterText(enCampo('campo-monto'), '250');
      await _guardarFormulario(tester);

      expect(
        find.text('No puedes pagar más de lo que debes (\$200.00).'),
        findsOneWidget,
      );
      expect(
        (await _movimientos(tester)).where((t) => t.esPagoTarjeta),
        isEmpty,
      );
      expect(find.text('Pagar tarjeta'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('pago parcial deja la deuda restante', (tester) async {
      await montar(tester, sembrar: conDeuda200());
      await _abrirFormulario(tester);
      await tester.tap(find.text('Pago TC'));
      await tester.pumpAndSettle();
      await tester.enterText(enCampo('campo-monto'), '75.50');
      await _guardarFormulario(tester);

      expect(_texto(tester, 'deuda-tc'), '\$124.50');
      expect(_texto(tester, 'efectivo-disponible'), '\$924.50');
      expect(_texto(tester, 'balance-neto'), '\$800.00');
      await cerrar(tester);
    });

    testWidgets('sin deuda no hay nada que pagar', (tester) async {
      await montar(tester, sembrar: _base());
      await _abrirFormulario(tester);
      await tester.tap(find.text('Pago TC'));
      await tester.pumpAndSettle();
      expect(find.text('Sin deuda pendiente'), findsOneWidget);
      expect(find.text('Pagar todo'), findsNothing);
      await tester.enterText(enCampo('campo-monto'), '10');
      await _guardarFormulario(tester);
      expect(
        find.text('Esta tarjeta no tiene deuda por pagar.'),
        findsOneWidget,
      );
      expect(
        (await _movimientos(tester)).where((t) => t.esPagoTarjeta),
        isEmpty,
      );
      await cerrar(tester);
    });

    testWidgets(
      'el aviso de pago del Inicio abre el formulario ya en modo pago',
      (tester) async {
        await montar(
          tester,
          sembrar: (c) async {
            await _base(
              diasParaPago: 2,
              extra: (comida, visa) => [
                Transaccion.gasto(
                  monto: 80,
                  fecha: DateTime.now(),
                  categoriaId: comida.id,
                  metodoPago: MetodoPago.tarjetaCredito,
                  tarjetaId: visa.id,
                ),
              ],
            )(c);
          },
        );
        expect(find.text('Pago de Visa: vence en 2 días'), findsOneWidget);
        expect(find.text('Debes \$80.00'), findsOneWidget);
        expect(controlador.avisosPago.single.diasRestantes, 2);
        expect(notificaciones.programadas, hasLength(1));

        await tester.tap(find.text('Pagar'));
        await tester.pumpAndSettle();
        expect(find.text('Pagar tarjeta'), findsWidgets);
        expect(find.text('Monto a pagar'), findsOneWidget);
        expect(find.text('Debes \$80.00'), findsOneWidget);
        await tester.tap(find.text('Pagar todo'));
        await tester.pumpAndSettle();
        await _guardarFormulario(tester);

        expect(
          find.textContaining('Pago de Visa'),
          findsNothing,
          reason: 'saldada la deuda desaparece el aviso',
        );
        expect(_texto(tester, 'deuda-tc'), '\$0.00');
        expect(
          notificaciones.programadas,
          isEmpty,
          reason: 'y se cancela el recordatorio del sistema',
        );
        await cerrar(tester);
      },
    );

    testWidgets('lejos del día de pago no hay aviso en el Inicio', (
      tester,
    ) async {
      await montar(
        tester,
        sembrar: (c) async {
          // Pago dentro de ~10 días: aún no toca avisar.
          await _base(
            diasParaPago: 10,
            extra: (comida, visa) => [
              Transaccion.gasto(
                monto: 80,
                fecha: DateTime.now(),
                categoriaId: comida.id,
                metodoPago: MetodoPago.tarjetaCredito,
                tarjetaId: visa.id,
              ),
            ],
          )(c);
        },
      );
      expect(find.textContaining('Pago de Visa'), findsNothing);
      expect(controlador.avisosPago, isEmpty);
      expect(
        notificaciones.programadas,
        hasLength(1),
        reason: 'sí queda programado el recordatorio del sistema',
      );
      await cerrar(tester);
    });
  });

  group('Editar y eliminar desde el modal', () {
    Future<void> Function(Categoria) conSofa() => _base(
      extra: (comida, visa) =>
          PlanDiferido.desdeTotal(montoTotal: 100, cuotas: 3).generar(
            fecha: DateTime.now(),
            tarjetaId: visa.id!,
            categoriaId: comida.id,
            descripcion: 'Laptop',
          ),
    );

    testWidgets('editar una cuota edita la compra completa', (tester) async {
      await montar(tester, sembrar: conSofa());
      _enBarra('Comida', '\$33.34 / \$300.00');

      await tester.tap(find.text('Laptop'));
      await asentar(tester);
      expect(find.text('Editar movimiento'), findsOneWidget);
      expect(
        tester.widget<TextField>(enCampo('campo-monto')).controller!.text,
        '100.00',
        reason: 'se carga el total de la compra, no la cuota',
      );
      expect(find.text('Monto total de la compra'), findsOneWidget);
      expect(
        tester.widget<TextField>(enCampo('campo-cuotas')).controller!.text,
        '3',
      );

      await tester.enterText(enCampo('campo-monto'), '120');
      await _tocar(tester, find.widgetWithText(ChoiceChip, '6'));
      await _guardarFormulario(tester);

      expect(find.text('Editar movimiento'), findsNothing);
      final cuotas = (await _movimientos(tester))
          .where((t) => t.esDiferido)
          .toList();
      expect(cuotas, hasLength(6));
      expect(cuotas.map((c) => c.monto).toSet(), {20.0});
      expect(cuotas.map((c) => c.grupoDiferidoId).toSet(), hasLength(1));
      expect(_texto(tester, 'deuda-tc'), '\$120.00');
      expect(_texto(tester, 'total-gastos'), '\$20.00');
      _enBarra('Comida', '\$20.00 / \$300.00');
      expect(find.textContaining('Cuota 1/6'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('eliminar una cuota borra todas las cuotas', (tester) async {
      await montar(tester, sembrar: conSofa());
      await tester.tap(find.text('Laptop'));
      await asentar(tester);
      await tester.tap(find.byTooltip('Eliminar'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('se borrará la compra completa (3 cuotas)'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
      await asentar(tester);

      expect((await _movimientos(tester)).where((t) => t.esGasto), isEmpty);
      expect(find.text('Laptop'), findsNothing);
      expect(_texto(tester, 'deuda-tc'), '\$0.00');
      expect(_texto(tester, 'balance-neto'), '\$1,000.00');
      _enBarra('Comida', '\$0.00 / \$300.00');
      await cerrar(tester);
    });

    testWidgets('una cuota puede dejar de ser diferida (pasar a corriente)', (
      tester,
    ) async {
      await montar(tester, sembrar: conSofa());
      await tester.tap(find.text('Laptop'));
      await asentar(tester);
      await _tocar(tester, find.text('Corriente'));
      await _guardarFormulario(tester);

      final gastos = (await _movimientos(tester))
          .where((t) => t.esGasto)
          .toList();
      expect(gastos, hasLength(1));
      expect(gastos.single.esDiferido, isFalse);
      expect(gastos.single.monto, 100);
      expect(gastos.single.esConTarjeta, isTrue);
      expect(_texto(tester, 'deuda-tc'), '\$100.00');
      _enBarra('Comida', '\$100.00 / \$300.00');
      expect(find.textContaining('TC • Corriente'), findsWidgets);
      await cerrar(tester);
    });

    testWidgets('un gasto con tarjeta se edita y pasa a efectivo', (
      tester,
    ) async {
      await montar(
        tester,
        sembrar: _base(
          extra: (comida, visa) => [
            Transaccion.gasto(
              monto: 60,
              fecha: DateTime.now(),
              categoriaId: comida.id,
              descripcion: 'Zapatos',
              metodoPago: MetodoPago.tarjetaCredito,
              tarjetaId: visa.id,
            ),
          ],
        ),
      );
      expect(_texto(tester, 'deuda-tc'), '\$60.00');
      await tester.tap(find.text('Zapatos'));
      await asentar(tester);
      await _tocar(
        tester,
        find.descendant(
          of: find.byType(SegmentedButton<MetodoPago>),
          matching: find.text('Efectivo'),
        ),
      );
      await _guardarFormulario(tester);

      expect(_texto(tester, 'deuda-tc'), '\$0.00');
      expect(_texto(tester, 'efectivo-disponible'), '\$940.00');
      final t = (await _movimientos(tester)).firstWhere((t) => t.esGasto);
      expect(t.metodoPago, MetodoPago.efectivo);
      expect(t.tarjetaId, isNull);
      await cerrar(tester);
    });

    testWidgets('editar y eliminar un pago de tarjeta', (tester) async {
      await montar(
        tester,
        sembrar: _base(
          extra: (comida, visa) => [
            Transaccion.gasto(
              monto: 100,
              fecha: DateTime.now(),
              categoriaId: comida.id,
              metodoPago: MetodoPago.tarjetaCredito,
              tarjetaId: visa.id,
            ),
            Transaccion.pagoTarjeta(
              monto: 40,
              fecha: DateTime.now(),
              tarjetaId: visa.id!,
              descripcion: 'Abono',
            ),
          ],
        ),
      );
      expect(_texto(tester, 'deuda-tc'), '\$60.00');

      await tester.tap(find.text('Abono'));
      await asentar(tester);
      expect(
        tester.widget<TextField>(enCampo('campo-monto')).controller!.text,
        '40.00',
      );
      // Al editar, su propio monto vuelve a contar como deuda pagable.
      expect(find.text('Debes \$100.00'), findsOneWidget);
      await tester.enterText(enCampo('campo-monto'), '100');
      await _guardarFormulario(tester);
      expect(_texto(tester, 'deuda-tc'), '\$0.00');
      expect(_texto(tester, 'efectivo-disponible'), '\$900.00');
      expect(_texto(tester, 'balance-neto'), '\$900.00');

      await tester.tap(find.text('Abono'));
      await asentar(tester);
      await tester.tap(find.byTooltip('Eliminar'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
      await asentar(tester);
      expect(_texto(tester, 'deuda-tc'), '\$100.00');
      expect(_texto(tester, 'efectivo-disponible'), '\$1,000.00');
      await cerrar(tester);
    });
  });

  group('Historial con tarjetas', () {
    Future<void> Function(Categoria) mezcla() => _base(
      extra: (comida, visa) => [
        Transaccion.gasto(
          monto: 3,
          fecha: DateTime.now(),
          categoriaId: comida.id,
          descripcion: 'Pan',
        ),
        Transaccion.gasto(
          monto: 20,
          fecha: DateTime.now(),
          categoriaId: comida.id,
          descripcion: 'Cena',
          metodoPago: MetodoPago.tarjetaCredito,
          tarjetaId: visa.id,
        ),
        ...PlanDiferido.desdeTotal(montoTotal: 90, cuotas: 3).generar(
          fecha: DateTime.now(),
          tarjetaId: visa.id!,
          categoriaId: comida.id,
          descripcion: 'Sofá',
        ),
        Transaccion.pagoTarjeta(
          monto: 15,
          fecha: DateTime.now(),
          tarjetaId: visa.id!,
        ),
      ],
    );

    testWidgets('filtro "Pagos de TC" y demás formas de pago, en vivo', (
      tester,
    ) async {
      await montar(tester, sembrar: mezcla());
      await tester.tap(find.text('Ver todos'));
      await asentar(tester);

      expect(find.text('Pan'), findsOneWidget);
      expect(find.text('Cena'), findsOneWidget);
      expect(find.text('Sofá'), findsOneWidget);
      expect(find.text('Sueldo'), findsOneWidget);
      expect(find.text('Pago de tarjeta'), findsOneWidget);
      expect(find.textContaining('TC • Corriente'), findsWidgets);
      expect(find.textContaining('TC • Cuota 1/3'), findsOneWidget);
      expect(find.textContaining('Pago TC • Visa'), findsOneWidget);

      await tester.tap(find.byTooltip('Filtros'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Pagos de TC'));
      await asentar(tester);
      expect(find.text('Pago de tarjeta'), findsOneWidget);
      for (final t in ['Pan', 'Cena', 'Sofá', 'Sueldo']) {
        expect(find.text(t), findsNothing, reason: t);
      }
      expect(
        tester.widget<Text>(find.byKey(const Key('resumen-filtros'))).data,
        contains('Pagos de TC'),
      );

      await tester.tap(find.widgetWithText(ChoiceChip, 'Tarjeta de crédito'));
      await asentar(tester);
      expect(find.text('Cena'), findsOneWidget);
      expect(find.text('Sofá'), findsOneWidget);
      expect(find.textContaining('TC • Cuota 1/3'), findsOneWidget);
      expect(find.textContaining('TC • Cuota 2/3'), findsNothing);
      for (final t in ['Pan', 'Sueldo', 'Pago de tarjeta']) {
        expect(find.text(t), findsNothing, reason: t);
      }

      await tester.tap(find.widgetWithText(ChoiceChip, 'Efectivo'));
      await asentar(tester);
      expect(find.text('Pan'), findsOneWidget);
      expect(find.text('Sueldo'), findsOneWidget);
      for (final t in ['Cena', 'Sofá', 'Pago de tarjeta']) {
        expect(find.text(t), findsNothing, reason: t);
      }

      await tester.tap(find.widgetWithText(ChoiceChip, 'Cualquiera'));
      await asentar(tester);
      expect(find.text('Pago de tarjeta'), findsOneWidget);
      expect(find.text('Pan'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('"Solo ingresos" y "Pagos de TC" no se combinan', (
      tester,
    ) async {
      await montar(tester, sembrar: mezcla());
      await tester.tap(find.text('Ver todos'));
      await asentar(tester);
      await tester.tap(find.byTooltip('Filtros'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Pagos de TC'));
      await asentar(tester);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Solo ingresos'));
      await asentar(tester);
      // El filtro de pagos se quita solo: la lista muestra ingresos, no vacía.
      expect(find.text('Sueldo'), findsOneWidget);
      expect(find.text('No hay movimientos con este filtro.'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('tocar un movimiento del historial abre el modal precargado', (
      tester,
    ) async {
      await montar(tester, sembrar: mezcla());
      await tester.tap(find.text('Ver todos'));
      await asentar(tester);
      await tester.tap(find.text('Cena'));
      await asentar(tester);
      expect(find.text('Editar movimiento'), findsOneWidget);
      expect(
        tester.widget<TextField>(enCampo('campo-monto')).controller!.text,
        '20.00',
      );
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Visa'))
            .selected,
        isTrue,
      );
      await cerrar(tester);
    });
  });
}
