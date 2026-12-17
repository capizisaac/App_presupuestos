/// Los cuatro escenarios críticos de UX, verificados de punta a punta sobre la
/// interfaz real y SQLite en memoria.
library;

import 'package:finanzas_offline/domain/domain.dart';
import 'package:finanzas_offline/presentation/theme/tema.dart';
import 'package:finanzas_offline/presentation/widgets/barra_progreso.dart';
import 'package:finanzas_offline/presentation/widgets/destello_verde.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'ayudas.dart';

const _banner = Key('banner-alertas');

/// Color de la barra cuyo título es [titulo].
Color _color(WidgetTester tester, String titulo) => tester
    .widget<LinearProgressIndicator>(
      find.descendant(
        of: find.widgetWithText(BarraProgreso, titulo),
        matching: find.byType(LinearProgressIndicator),
      ),
    )
    .color!;

/// Comprueba que la barra [titulo] muestre [texto].
void _enBarra(String titulo, String texto) => expect(
  find.descendant(
    of: find.widgetWithText(BarraProgreso, titulo),
    matching: find.text(texto),
  ),
  findsOneWidget,
  reason: 'barra "$titulo" debería mostrar "$texto"',
);

Finder _enBanner(String texto) => find.descendant(
  of: find.byKey(_banner),
  matching: find.textContaining(texto),
);

/// Guarda un movimiento directamente en el repositorio y refresca la interfaz.
Future<Transaccion> _guardar(WidgetTester tester, Transaccion t) async {
  final guardado = (await tester.runAsync(
    () => repos.transacciones.guardar(t),
  ))!;
  await asentar(tester);
  return guardado;
}

/// Abre el modal del movimiento [descripcion] y cambia su monto.
Future<void> _editarMonto(
  WidgetTester tester,
  String descripcion,
  String monto,
) async {
  await tester.tap(find.text(descripcion));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('campo-monto')), monto);
  await tester.ensureVisible(find.text('Guardar'));
  await tester.tap(find.text('Guardar'));
  await asentar(tester);
}

/// Abre el modal del movimiento [descripcion] y lo elimina.
Future<void> _eliminar(WidgetTester tester, String descripcion) async {
  await tester.tap(find.text(descripcion));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Eliminar'));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
  await asentar(tester);
}

Future<void> Function(Categoria) _gasto(double monto, String descripcion) =>
    (comida) async {
      await repos.transacciones.guardar(
        Transaccion.gasto(
          monto: monto,
          fecha: DateTime.now(),
          categoriaId: comida.id,
          descripcion: descripcion,
        ),
      );
    };

void main() {
  setUpAll(sqfliteFfiInit);

  group('Escenario 1: ingreso \$0.00 al iniciar el mes', () {
    testWidgets('todas las barras activas contra la proyección', (
      tester,
    ) async {
      await montar(
        tester,
        sembrar: (_) async {
          await repos.categorias.guardar(
            Categoria(nombre: 'Luz', porcentaje: 10),
          );
        },
      );

      expect(
        tester.widget<Text>(find.byKey(const Key('total-ingresos'))).data,
        '\$0.00',
      );
      _enBarra('Gasto total', '\$0.00 / \$1,000.00');
      _enBarra('Comida', '\$0.00 / \$300.00');
      _enBarra('Luz', '\$0.00 / \$100.00');
      _enBarra('Comida', '0 % usado');
      await cerrar(tester);
    });

    testWidgets('sin proyección las barras siguen visibles', (tester) async {
      await montar(tester, proyeccion: 0);

      _enBarra('Comida', 'Sin base de cálculo');
      expect(find.text('Define tu ingreso proyectado'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('la proyección escrita se guarda aunque no se pulse ✓', (
      tester,
    ) async {
      await montar(tester, proyeccion: 0);

      await tester.tap(find.text('Define tu ingreso proyectado'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('campo-proyeccion')), '800');
      await tester.tap(find.byType(BackButton));
      await asentar(tester);

      _enBarra('Comida', '\$0.00 / \$240.00');
      await cerrar(tester);
    });

    testWidgets('cambio de mes con la app abierta: barras del mes nuevo', (
      tester,
    ) async {
      var ahora = DateTime(2026, 12, 31, 23, 50);
      await montar(
        tester,
        reloj: () => ahora,
        sembrar: (comida) async {
          await repos.transacciones.guardar(
            Transaccion.gasto(monto: 250, fecha: ahora, categoriaId: comida.id),
          );
        },
      );
      _enBarra('Comida', '\$250.00 / \$300.00');

      ahora = DateTime(2027, 1, 1, 0, 5);
      final comida = controlador.categorias.single;
      await _guardar(
        tester,
        Transaccion.gasto(monto: 20, fecha: ahora, categoriaId: comida.id),
      );

      _enBarra('Comida', '\$20.00 / \$300.00');
      expect(notificaciones.enviadas, isEmpty);
      await cerrar(tester);
    });
  });

  group('Escenario 2: gasto desde plantilla recurrente', () {
    Future<void> conPlantillaLuz(Categoria comida) async {
      await repos.plantillas.guardar(
        PlantillaGasto(nombre: 'Luz', categoriaId: comida.id),
      );
    }

    testWidgets('monto digitado, destello, Inicio y barras al instante', (
      tester,
    ) async {
      await montar(tester, sembrar: conPlantillaLuz);

      await tester.tap(find.byTooltip('Registrar movimiento'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Luz'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('campo-monto')), '23,45');
      await tester.tap(find.text('Guardar'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(claveDestelloVerde), findsOneWidget);
      await asentar(tester);

      expect(find.text('Mis finanzas'), findsOneWidget);
      expect(find.text('Registrar movimiento'), findsNothing);
      expect(find.byKey(claveDestelloVerde), findsNothing);
      expect(
        tester.widget<Text>(find.byKey(const Key('balance-neto'))).data,
        '-\$23.45',
      );
      _enBarra('Gasto total', '\$23.45 / \$1,000.00');
      _enBarra('Comida', '\$23.45 / \$300.00');
      expect(find.text('Luz'), findsOneWidget); // en Últimos movimientos
      await cerrar(tester);
    });

    testWidgets('quitar la plantilla también quita lo que autocompletó', (
      tester,
    ) async {
      await montar(tester, sembrar: conPlantillaLuz);

      await tester.tap(find.byTooltip('Registrar movimiento'));
      await tester.pumpAndSettle();
      final chip = find.widgetWithText(ChoiceChip, 'Luz');
      await tester.tap(chip);
      await tester.pumpAndSettle();
      await tester.tap(chip);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('campo-monto')), '9');
      await tester.tap(find.text('Guardar'));
      await asentar(tester);

      final t = (await tester.runAsync(repos.transacciones.obtener))!.single;
      expect(t.plantillaId, isNull);
      expect(t.descripcion, isEmpty);
      expect(t.categoriaId, isNull);
      await cerrar(tester);
    });
  });

  group('Escenario 3: editar y eliminar recalcula sin reiniciar', () {
    testWidgets('desde Inicio: barras, tarjeta y banner se actualizan', (
      tester,
    ) async {
      await montar(tester, sembrar: _gasto(100, 'Mercado'));

      await _editarMonto(tester, 'Mercado', '350');
      _enBarra('Comida', '\$350.00 / \$300.00');
      expect(_color(tester, 'Comida'), colorExceso);
      expect(find.text('Comida excedió su límite'), findsOneWidget);
      expect(_enBanner('\$350.00 de \$300.00'), findsOneWidget);

      // Sigue excedida: el banner debe mostrar la cifra nueva, no la vieja.
      await _editarMonto(tester, 'Mercado', '320');
      expect(_enBanner('\$320.00 de \$300.00'), findsOneWidget);
      expect(_enBanner('\$350.00'), findsNothing);
      expect(notificaciones.enviadas, hasLength(1));

      expect(notificaciones.canceladas, isEmpty);

      await _editarMonto(tester, 'Mercado', '90');
      // La notificación del sistema ya no es cierta: se retira.
      expect(notificaciones.canceladas, [controlador.categorias.single.id]);
      _enBarra('Comida', '30 % usado');
      expect(find.byKey(_banner), findsNothing);
      expect(find.text('Comida excedió su límite'), findsNothing);

      await _eliminar(tester, 'Mercado');
      _enBarra('Comida', '\$0.00 / \$300.00');
      _enBarra('Gasto total', '\$0.00 / \$1,000.00');
      await cerrar(tester);
    });

    testWidgets('desde Historial: la lista y el Inicio se recalculan', (
      tester,
    ) async {
      await montar(tester, sembrar: _gasto(100, 'Mercado'));
      await tester.tap(find.text('Ver todos'));
      await asentar(tester);

      await _editarMonto(tester, 'Mercado', '310');
      expect(find.text('Movimientos recientes'), findsOneWidget);
      expect(find.text('-\$310.00'), findsOneWidget);
      expect(_enBanner('\$310.00 de \$300.00'), findsOneWidget);

      await _eliminar(tester, 'Mercado');
      expect(find.text('No hay movimientos con este filtro.'), findsOneWidget);
      expect(find.byKey(_banner), findsNothing);

      await tester.tap(find.byType(BackButton));
      await asentar(tester);
      _enBarra('Comida', '\$0.00 / \$300.00');
      expect(find.text('Comida excedió su límite'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('sin base de cálculo desaparecen los avisos de exceso', (
      tester,
    ) async {
      await montar(tester);
      final comida = controlador.categorias.single;
      await _guardar(
        tester,
        Transaccion.gasto(
          monto: 400,
          fecha: DateTime.now(),
          categoriaId: comida.id,
        ),
      );
      expect(find.byKey(_banner), findsOneWidget);

      await tester.runAsync(
        () => repos.configuracion.guardar(ConfiguracionPresupuesto()),
      );
      await asentar(tester);

      expect(find.byKey(_banner), findsNothing);
      await cerrar(tester);
    });
  });

  group('Escenario 4: advertencia al 80 % y triple alerta al exceder', () {
    testWidgets('umbrales: color, porcentaje y alertas coinciden', (
      tester,
    ) async {
      await montar(tester);
      final primario = colorCategoria(controlador.categorias.single.id);
      final comida = controlador.categorias.single;
      var t = await _guardar(
        tester,
        Transaccion.gasto(
          monto: 239,
          fecha: DateTime.now(),
          categoriaId: comida.id,
        ),
      );
      Future<void> con(double monto) async =>
          t = await _guardar(tester, t.copyWith(monto: monto));

      // 79.67 %: todavía normal, y el texto no puede decir "80 %".
      _enBarra('Comida', '79 % usado');
      expect(_color(tester, 'Comida'), primario);

      await con(240);
      _enBarra('Comida', '80 % usado');
      expect(_color(tester, 'Comida'), colorAdvertencia);

      await con(299);
      _enBarra('Comida', '99 % usado');
      expect(_color(tester, 'Comida'), colorAdvertencia);

      await con(300);
      _enBarra('Comida', '100 % usado');
      expect(_color(tester, 'Comida'), colorAdvertencia);
      expect(notificaciones.enviadas, isEmpty);
      expect(find.byKey(_banner), findsNothing);

      // 100.33 %: las tres alertas a la vez, y el texto ya no dice "100 %".
      await con(301);
      _enBarra('Comida', '101 % usado');
      expect(_color(tester, 'Comida'), colorExceso);
      expect(notificaciones.enviadas, ['Presupuesto excedido: Comida']);
      expect(_enBanner('Presupuesto excedido: Comida'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('exceso del gasto total: banner, push y aviso persistente', (
      tester,
    ) async {
      await montar(tester);
      await _guardar(
        tester,
        Transaccion.gasto(monto: 1001, fecha: DateTime.now()),
      );

      expect(notificaciones.enviadas, ['Gasto total excedido']);
      expect(_enBanner('Gasto total excedido'), findsOneWidget);
      expect(_color(tester, 'Gasto total'), colorExceso);

      // El aviso permanece en el Inicio aunque se cierre el banner.
      await tester.tap(find.byKey(const Key('cerrar-banner')));
      await tester.pumpAndSettle();
      expect(find.text('Superaste tu gasto total'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('el banner no bloquea la barra superior', (tester) async {
      await montar(tester);
      await _guardar(
        tester,
        Transaccion.gasto(monto: 1001, fecha: DateTime.now()),
      );
      expect(find.byKey(_banner), findsOneWidget);

      await tester.tap(find.byTooltip('Categorías y presupuesto'));
      await tester.pumpAndSettle();

      expect(find.text('Modo de cálculo'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('muchas categorías excedidas: el banner no tapa la pantalla', (
      tester,
    ) async {
      await montar(
        tester,
        sembrar: (_) async {
          for (var i = 1; i <= 7; i++) {
            final c = await repos.categorias.guardar(
              Categoria(nombre: 'Rubro $i', porcentaje: 5),
            );
            await repos.transacciones.guardar(
              Transaccion.gasto(
                monto: 45,
                fecha: DateTime.now(),
                categoriaId: c.id,
              ),
            );
          }
        },
      );
      // Bajar la proyección excede las 7 categorías y el total de golpe.
      await tester.runAsync(
        () => repos.configuracion.guardar(
          ConfiguracionPresupuesto(ingresoProyectado: 100),
        ),
      );
      await asentar(tester);

      expect(notificaciones.enviadas, hasLength(8));
      expect(_enBanner('y 6 más'), findsOneWidget);
      expect(tester.getSize(find.byKey(_banner)).height, lessThan(260));
      await cerrar(tester);
    });
  });
}
