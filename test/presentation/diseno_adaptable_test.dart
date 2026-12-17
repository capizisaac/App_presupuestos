/// Diseño adaptable: las pantallas de tarjetas y deuda no se desbordan en un
/// teléfono pequeño (320 × 640 lógicos) con la letra al 135 %.
library;

import 'package:finanzas_offline/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'ayudas.dart';

const _nombreLargo = 'Banco Pichincha Visa Signature Platinum Internacional';
const _categoriaLarga = 'Alimentación y supermercado del hogar familiar';

/// Ejecuta [cuerpo] capturando `FlutterError.onError` (desbordes de RenderFlex
/// y demás). Restaura el manejador original ANTES de que un fallo llegue al
/// framework de pruebas.
Future<void> _capturando(
  Future<void> Function(void Function(String pantalla) revisar) cuerpo,
) async {
  final errores = <String>[];
  final anterior = FlutterError.onError;
  FlutterError.onError = (detalle) => errores.add(
    '${detalle.exceptionAsString()}\n'
    '${detalle.stack?.toString().split('\n').take(6).join('\n')}',
  );
  void revisar(String pantalla) {
    if (errores.isEmpty) return;
    final detalle = errores.join('\n---\n');
    errores.clear();
    throw TestFailure('Errores de Flutter en "$pantalla":\n$detalle');
  }

  try {
    await cuerpo(revisar);
  } finally {
    FlutterError.onError = anterior;
  }
}

void _telefonoPequenoConLetraGrande(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 1.35;
  addTearDown(tester.platformDispatcher.clearAllTestValues);
}

void main() {
  setUpAll(sqfliteFfiInit);

  testWidgets('Inicio, formularios, tarjetas y filtros a 320×640 con letra al '
      '135 % no se desbordan', (tester) async {
    await _capturando((revisar) async {
      await montar(
        tester,
        proyeccion: 1234567.89,
        sembrar: (comida) async {
          final hoy = DateTime.now();
          await repos.categorias.guardar(
            Categoria(nombre: _categoriaLarga, porcentaje: 20),
          );
          final visa = await repos.tarjetas.guardar(
            TarjetaCredito(
              nombre: _nombreLargo,
              cupoTotal: 99999.99,
              diaCorte: 5,
              // Pago en 2 días: el Inicio muestra el aviso de pago.
              diaPago: hoy.add(const Duration(days: 2)).day,
              colorHex: '#0F766E',
            ),
          );
          final diners = await repos.tarjetas.guardar(
            TarjetaCredito(nombre: 'Diners', diaCorte: 1, diaPago: 31),
          );
          await repos.transacciones.guardar(
            Transaccion.ingreso(
              monto: 1234567.89,
              fecha: hoy,
              descripcion: 'Sueldo y comisiones anuales de la empresa',
            ),
          );
          await repos.transacciones.guardar(
            Transaccion.gasto(
              monto: 98765.43,
              fecha: hoy,
              categoriaId: comida.id,
              descripcion:
                  'Compra de mercado grande en el supermercado '
                  'de la esquina con tarjeta',
              metodoPago: MetodoPago.tarjetaCredito,
              tarjetaId: visa.id,
            ),
          );
          await repos.transacciones.reemplazar(
            nuevas: PlanDiferido.desdeTotal(montoTotal: 12345.67, cuotas: 24)
                .generar(
                  fecha: hoy,
                  tarjetaId: diners.id!,
                  categoriaId: comida.id,
                  descripcion: 'Refrigeradora de dos puertas con dispensador',
                ),
          );
          await repos.transacciones.guardar(
            Transaccion.pagoTarjeta(
              monto: 1500.5,
              fecha: hoy,
              tarjetaId: visa.id!,
              descripcion: 'Pago parcial de la tarjeta del banco principal',
            ),
          );
        },
      );

      _telefonoPequenoConLetraGrande(tester);
      await asentar(tester);
      expect(
        tester.view.physicalSize / tester.view.devicePixelRatio,
        const Size(320, 640),
      );
      expect(
        MediaQuery.of(tester.element(find.byType(Scaffold).first)).textScaler
            .scale(10),
        closeTo(13.5, 1e-9),
        reason: 'la letra realmente está al 135 %',
      );

      // ---- Inicio: tarjetas, deuda y aviso de pago ----
      expect(find.textContaining('Pago de $_nombreLargo'), findsOneWidget);
      expect(find.byKey(const Key('deuda-tc')), findsOneWidget);
      revisar('Inicio');
      await tester.drag(find.byType(ListView).first, const Offset(0, -900));
      await tester.pumpAndSettle();
      revisar('Inicio desplazado');
      await tester.drag(find.byType(ListView).first, const Offset(0, 900));
      await tester.pumpAndSettle();

      // ---- Formulario: gasto en efectivo, tarjeta corriente y diferido ----
      await tester.tap(find.byTooltip('Registrar movimiento'));
      await asentar(tester);
      revisar('Formulario (gasto en efectivo)');

      await tester.tap(find.text('Tarjeta de crédito'));
      await asentar(tester);
      revisar('Formulario (tarjeta corriente)');

      await tester.ensureVisible(find.text('Diferido'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Diferido'));
      await tester.pumpAndSettle();
      await tester.enterText(enCampo('campo-monto'), '123456.78');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('vista-previa-diferido')), findsOneWidget);
      revisar('Formulario (modo diferido, monto total)');

      await tester.ensureVisible(find.text('Valor de cuota'));
      await tester.tap(find.text('Valor de cuota'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('campo-cuotas')), '60');
      await tester.pumpAndSettle();
      revisar('Formulario (modo diferido, valor de cuota, 60 cuotas)');

      await tester.enterText(find.byKey(const Key('campo-cuotas')), '1');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Guardar'));
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      revisar('Formulario (error de cuotas)');

      // ---- Formulario en modo pago ----
      await tester.ensureVisible(find.text('Pago TC'));
      await tester.tap(find.text('Pago TC'));
      await asentar(tester);
      revisar('Formulario (pago de tarjeta)');
      await tester.ensureVisible(find.text('Pagar todo'));
      await tester.tap(find.text('Pagar todo'));
      await tester.pumpAndSettle();
      revisar('Formulario (pago, "Pagar todo")');
      await tester.enterText(enCampo('campo-monto'), '99999999');
      await tester.ensureVisible(find.text('Guardar'));
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      revisar('Formulario (pago, error de monto)');
      await tester.tap(find.byType(BackButton));
      await asentar(tester);

      // ---- Lista y detalle de tarjetas ----
      await tester.tap(find.byTooltip('Tarjetas de crédito'));
      await asentar(tester);
      revisar('Lista de tarjetas');

      await tester.tap(find.byType(FloatingActionButton));
      await asentar(tester);
      revisar('Diálogo de tarjeta');
      await tester.tap(find.text('Cancelar'));
      await asentar(tester);

      await tester.tap(find.textContaining('Banco Pichincha').first);
      await asentar(tester);
      revisar('Detalle de tarjeta (Visa)');
      await tester.drag(find.byType(ListView).first, const Offset(0, -700));
      await tester.pumpAndSettle();
      revisar('Detalle de tarjeta (Visa) desplazado');
      await tester.tap(find.byType(BackButton));
      await asentar(tester);

      await tester.tap(find.text('Diners'));
      await asentar(tester);
      revisar('Detalle de tarjeta (Diners, diferido)');
      await tester.drag(find.byType(ListView).first, const Offset(0, -500));
      await tester.pumpAndSettle();
      revisar('Detalle de tarjeta (Diners) desplazado');
      await tester.tap(find.byType(BackButton));
      await asentar(tester);
      await tester.tap(find.byType(BackButton));
      await asentar(tester);

      // ---- Modal de edición de una cuota ----
      await tester.scrollUntilVisible(
        find.textContaining('Refrigeradora'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Refrigeradora').first);
      await asentar(tester);
      expect(find.text('Editar movimiento'), findsOneWidget);
      revisar('Modal de edición (cuota de un diferido)');
      await tester.drag(
        find.byType(SingleChildScrollView).last,
        const Offset(0, -600),
      );
      await tester.pumpAndSettle();
      revisar('Modal de edición desplazado');
      await tester.binding.handlePopRoute(); // cierra el modal
      await asentar(tester);

      // ---- Historial y panel de filtros ----
      await tester.drag(find.byType(ListView).first, const Offset(0, 3000));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Ver todos'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ver todos'));
      await asentar(tester);
      revisar('Historial');
      await tester.tap(find.byTooltip('Filtros'));
      await asentar(tester);
      revisar('Panel de filtros');
      await tester.tap(find.widgetWithText(ChoiceChip, 'Pagos de TC'));
      await asentar(tester);
      revisar('Panel de filtros (Pagos de TC)');
      await tester.tap(find.widgetWithText(ChoiceChip, 'Tarjeta de crédito'));
      await asentar(tester);
      revisar('Panel de filtros (Tarjeta de crédito)');
      await tester.scrollUntilVisible(
        find.widgetWithText(ChoiceChip, _categoriaLarga),
        200,
        scrollable: find.descendant(
          of: find.byType(Drawer),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, _categoriaLarga));
      await asentar(tester);
      revisar('Panel de filtros (categoría larga)');
    });
    await cerrar(tester);
  });

  testWidgets('sin tarjetas el Inicio y el formulario también caben', (
    tester,
  ) async {
    await _capturando((revisar) async {
      await montar(tester, proyeccion: 0);
      _telefonoPequenoConLetraGrande(tester);
      await asentar(tester);
      revisar('Inicio sin tarjetas');

      await tester.tap(find.byTooltip('Registrar movimiento'));
      await asentar(tester);
      expect(
        find.text('Pago TC'),
        findsNothing,
        reason: 'sin tarjetas no se ofrece pagar una',
      );
      expect(find.text('Tarjeta de crédito'), findsNothing);
      revisar('Formulario sin tarjetas');
    });
    await cerrar(tester);
  });
}
