import 'package:material_ui/material_ui.dart';

import 'data/datasources/local/fabrica_bd.dart'
    if (dart.library.js_interop) 'data/datasources/local/fabrica_bd_web.dart';
import 'data/repositorios_locales.dart';
import 'data/services/notificaciones_locales.dart'
    if (dart.library.js_interop) 'data/services/notificaciones_web.dart';
import 'presentation/app.dart';
import 'presentation/controllers/presupuesto_controller.dart';

/// Raíz de composición: conecta la capa de datos con la presentación.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final repos = await RepositoriosLocales.abrir(
    factory: fabricaBaseDatosPlataforma(),
  );
  final notificaciones = NotificacionesLocales();
  await notificaciones.inicializar();

  final controlador = PresupuestoController(
    categorias: repos.categorias,
    transacciones: repos.transacciones,
    plantillas: repos.plantillas,
    configuracion: repos.configuracion,
    tarjetas: repos.tarjetas,
    deudas: repos.deudas,
    notificaciones: notificaciones,
  );
  // La base es local: se cargan los datos antes del primer frame (sin loaders).
  await controlador.iniciar();

  runApp(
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

  await notificaciones.solicitarPermiso();
}
