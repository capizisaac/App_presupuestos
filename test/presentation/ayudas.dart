import 'package:finanzas_offline/data/repositorios_locales.dart';
import 'package:finanzas_offline/domain/domain.dart';
import 'package:finanzas_offline/presentation/app.dart';
import 'package:finanzas_offline/presentation/controllers/presupuesto_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Utilidades compartidas por las pruebas de interfaz.
class NotificacionesFalsas implements ServicioNotificaciones {
  final enviadas = <String>[];
  final canceladas = <int>[];

  /// id → (fecha, título) de los recordatorios programados vigentes.
  final programadas = <int, (DateTime, String)>{};

  @override
  Future<void> cancelar(int id) async {
    canceladas.add(id);
    programadas.remove(id);
  }

  @override
  Future<void> programar({
    required int id,
    required String titulo,
    required String mensaje,
    required DateTime fecha,
  }) async => programadas[id] = (fecha, titulo);

  @override
  Future<void> mostrar({
    required int id,
    required String titulo,
    required String mensaje,
  }) async => enviadas.add(titulo);
}

late RepositoriosLocales repos;
late PresupuestoController controlador;
late NotificacionesFalsas notificaciones;

/// Abre la base en memoria, siembra datos y monta la app.
Future<void> montar(
  WidgetTester tester, {
  double proyeccion = 1000,
  DateTime Function() reloj = DateTime.now,
  Future<void> Function(Categoria comida)? sembrar,
}) async {
  tester.view.physicalSize = const Size(1200, 2600);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);

  await tester.runAsync(() async {
    // Base nueva aunque una prueba anterior haya fallado sin cerrarla.
    await databaseFactoryFfiNoIsolate.deleteDatabase(inMemoryDatabasePath);
    repos = await RepositoriosLocales.abrir(
      factory: databaseFactoryFfiNoIsolate,
      ruta: inMemoryDatabasePath,
    );
    await repos.configuracion.guardar(
      ConfiguracionPresupuesto(ingresoProyectado: proyeccion),
    );
    final comida = await repos.categorias.guardar(
      Categoria(nombre: 'Comida', porcentaje: 30), // tope $300
    );
    await sembrar?.call(comida);
    notificaciones = NotificacionesFalsas();
    controlador = PresupuestoController(
      categorias: repos.categorias,
      transacciones: repos.transacciones,
      plantillas: repos.plantillas,
      configuracion: repos.configuracion,
      tarjetas: repos.tarjetas,
      deudas: repos.deudas,
      notificaciones: notificaciones,
      reloj: reloj,
    );
    await controlador.iniciar();
  });

  await tester.pumpWidget(
    FinanzasApp(
      categorias: repos.categorias,
      transacciones: repos.transacciones,
      plantillas: repos.plantillas,
      configuracion: repos.configuracion,
      tarjetas: repos.tarjetas,
      deudas: repos.deudas,
      controlador: controlador,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> cerrar(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.runAsync(() async {
    controlador.dispose();
    await repos.cerrar();
  });
}

/// Deja correr las consultas reales de SQLite y las animaciones.
Future<void> asentar(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pumpAndSettle();
}

Finder enCampo(String clave) => find.byKey(Key(clave));

Color colorDeBarra(WidgetTester tester, int indice) => tester
    .widgetList<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
    .elementAt(indice)
    .color!;

Future<void> registrarGasto(WidgetTester tester, String monto) async {
  await tester.tap(find.byTooltip('Registrar movimiento'));
  await tester.pumpAndSettle();
  await tester.tap(find.byType(DropdownButtonFormField<int?>));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Comida').last);
  await tester.pumpAndSettle();
  await tester.enterText(enCampo('campo-monto'), monto);
  await tester.tap(find.text('Guardar'));
}
