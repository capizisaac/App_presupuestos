import 'package:finanzas_offline/domain/domain.dart';
import 'package:finanzas_offline/presentation/theme/tema.dart';
import 'package:finanzas_offline/presentation/widgets/destello_verde.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'ayudas.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  testWidgets('inicio con ingreso \$0: barra activa sobre la proyección', (
    tester,
  ) async {
    await montar(tester);

    expect(find.text('\$0.00'), findsWidgets);
    expect(find.text('\$0.00 / \$300.00'), findsOneWidget);
    expect(find.text('Calculado sobre tu ingreso proyectado.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('guardar: destello verde, vuelve al Inicio y actualiza', (
    tester,
  ) async {
    await montar(tester);

    await registrarGasto(tester, '12,50');
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(claveDestelloVerde), findsOneWidget);

    await asentar(tester);
    expect(find.byKey(claveDestelloVerde), findsNothing);
    expect(find.text('Registrar movimiento'), findsNothing);
    expect(find.text('\$12.50 / \$300.00'), findsOneWidget);
    expect(find.text('-\$12.50'), findsWidgets);
    await cerrar(tester);
  });

  testWidgets('monto vacío no guarda', (tester) async {
    await montar(tester);
    await tester.tap(find.byTooltip('Registrar movimiento'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(find.text('Ingresa un monto mayor a \$0.00'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('triple alerta al superar el 100 %', (tester) async {
    await montar(tester);
    expect(colorDeBarra(tester, 1), isNot(colorExceso));

    await registrarGasto(tester, '301');
    await asentar(tester);

    expect(notificaciones.enviadas, ['Presupuesto excedido: Comida']);
    expect(find.byKey(const Key('banner-alertas')), findsOneWidget);
    expect(colorDeBarra(tester, 1), colorExceso);

    await tester.tap(find.byKey(const Key('cerrar-banner')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('banner-alertas')), findsNothing);
    expect(colorDeBarra(tester, 1), colorExceso);

    // Más gasto en una categoría ya excedida no repite la notificación.
    await registrarGasto(tester, '5');
    await asentar(tester);
    expect(notificaciones.enviadas, hasLength(1));
    await cerrar(tester);
  });

  testWidgets('al 80 % la barra se pone ámbar sin notificar', (tester) async {
    await montar(tester);
    await registrarGasto(tester, '240');
    await asentar(tester);

    expect(colorDeBarra(tester, 1), colorAdvertencia);
    expect(notificaciones.enviadas, isEmpty);
    await cerrar(tester);
  });

  testWidgets('abrir la app ya excedido no repite la notificación', (
    tester,
  ) async {
    await montar(
      tester,
      sembrar: (comida) async {
        await repos.transacciones.guardar(
          Transaccion.gasto(
            monto: 500,
            fecha: DateTime.now(),
            categoriaId: comida.id,
          ),
        );
      },
    );

    expect(notificaciones.enviadas, isEmpty);
    expect(find.text('Comida excedió su límite'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('modal precargado: editar y eliminar desde el Inicio', (
    tester,
  ) async {
    await montar(
      tester,
      sembrar: (comida) async {
        await repos.transacciones.guardar(
          Transaccion.gasto(
            monto: 40,
            fecha: DateTime.now(),
            categoriaId: comida.id,
            descripcion: 'Mercado',
          ),
        );
      },
    );

    await tester.tap(find.text('Mercado'));
    await tester.pumpAndSettle();
    expect(find.text('40.00'), findsOneWidget);
    await tester.enterText(enCampo('campo-monto'), '55');
    await tester.ensureVisible(find.text('Guardar'));
    await tester.tap(find.text('Guardar'));
    await asentar(tester);
    expect(find.text('Editar movimiento'), findsNothing);
    expect(find.text('\$55.00 / \$300.00'), findsOneWidget);

    await tester.tap(find.text('Mercado'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Eliminar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
    await asentar(tester);
    expect(find.text('Mercado'), findsNothing);
    expect(find.text('\$0.00 / \$300.00'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('plantilla: solo se digita el monto del mes', (tester) async {
    await montar(
      tester,
      sembrar: (comida) async {
        await repos.plantillas.guardar(
          PlantillaGasto(nombre: 'Almuerzos', categoriaId: comida.id),
        );
      },
    );

    await tester.tap(find.byTooltip('Registrar movimiento'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Almuerzos'));
    await tester.pumpAndSettle();
    await tester.enterText(enCampo('campo-monto'), '18');
    await tester.tap(find.text('Guardar'));
    await asentar(tester);

    final guardado = (await tester.runAsync(repos.transacciones.obtener))!;
    expect(guardado.single.monto, 18);
    expect(guardado.single.descripcion, 'Almuerzos');
    expect(guardado.single.plantillaId, isNotNull);
    expect(find.text('\$18.00 / \$300.00'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('categorías: crear y cambiar a proyección fija', (tester) async {
    await montar(tester);
    await tester.tap(find.byTooltip('Categorías y presupuesto'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Categoría'));
    await tester.pumpAndSettle();
    await tester.enterText(enCampo('categoria-nombre'), 'Luz');
    await tester.enterText(enCampo('categoria-porcentaje'), '10');
    await tester.tap(find.text('Guardar'));
    await asentar(tester);
    expect(find.text('Tope actual: \$100.00'), findsOneWidget);

    await tester.tap(find.text('Proyección fija'));
    await asentar(tester);
    expect(controlador.configuracion.modoCalculo, ModoCalculo.proyeccion);
    await cerrar(tester);
  });

  testWidgets('historial: 7 días por defecto y filtros en vivo', (
    tester,
  ) async {
    final hoy = DateTime.now();
    await montar(
      tester,
      sembrar: (comida) async {
        for (final t in [
          Transaccion.gasto(
            monto: 1,
            fecha: hoy,
            categoriaId: comida.id,
            descripcion: 'Pan',
          ),
          Transaccion.ingreso(monto: 2, fecha: hoy, descripcion: 'Venta'),
          Transaccion.gasto(
            monto: 3,
            fecha: hoy.subtract(const Duration(days: 20)),
            descripcion: 'Antiguo',
          ),
        ]) {
          await repos.transacciones.guardar(t);
        }
      },
    );

    await tester.tap(find.text('Ver todos'));
    await asentar(tester);
    expect(find.text('Movimientos recientes'), findsOneWidget);
    expect(find.text('Pan'), findsOneWidget);
    expect(find.text('Antiguo'), findsNothing);

    await tester.tap(find.byTooltip('Filtros'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Solo ingresos'));
    await asentar(tester);
    expect(find.text('Venta'), findsOneWidget);
    expect(find.text('Pan'), findsNothing);

    await tester.tap(find.text('Todos'));
    await tester.tap(find.text('Últimos 30 días'));
    await asentar(tester);
    expect(find.text('Antiguo'), findsOneWidget);
    await cerrar(tester);
  });
}
