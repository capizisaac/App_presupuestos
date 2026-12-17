import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../domain/domain.dart';
import 'controllers/presupuesto_controller.dart';
import 'home/home_screen.dart';
import 'theme/tema.dart';
import 'widgets/banner_alertas.dart';

/// Raíz de la app. Recibe solo abstracciones del dominio.
class FinanzasApp extends StatefulWidget {
  const FinanzasApp({
    super.key,
    required this.categorias,
    required this.transacciones,
    required this.plantillas,
    required this.configuracion,
    required this.tarjetas,
    required this.deudas,
    required this.controlador,
  });

  final CategoriaRepository categorias;
  final TransaccionRepository transacciones;
  final PlantillaGastoRepository plantillas;
  final ConfiguracionRepository configuracion;
  final TarjetaCreditoRepository tarjetas;
  final DeudaRepository deudas;
  final PresupuestoController controlador;

  @override
  State<FinanzasApp> createState() => _FinanzasAppState();
}

class _FinanzasAppState extends State<FinanzasApp> {
  late final AppLifecycleListener _ciclo;

  @override
  void initState() {
    super.initState();
    _ciclo = AppLifecycleListener(onResume: widget.controlador.refrescar);
  }

  @override
  void dispose() {
    _ciclo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      Provider<CategoriaRepository>.value(value: widget.categorias),
      Provider<TransaccionRepository>.value(value: widget.transacciones),
      Provider<PlantillaGastoRepository>.value(value: widget.plantillas),
      Provider<ConfiguracionRepository>.value(value: widget.configuracion),
      Provider<TarjetaCreditoRepository>.value(value: widget.tarjetas),
      Provider<DeudaRepository>.value(value: widget.deudas),
      ChangeNotifierProvider<PresupuestoController>.value(
        value: widget.controlador,
      ),
    ],
    child: MaterialApp(
      title: 'Finanzas',
      debugShowCheckedModeBanner: false,
      theme: temaFinanzas(),
      locale: const Locale('es', 'EC'),
      supportedLocales: const [Locale('es', 'EC'), Locale('es')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // La letra del sistema se respeta hasta un 35 % más grande; por encima
      // de eso los montos dejan de ser legibles en un teléfono.
      builder: (context, child) => MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.35,
        child: BannerAlertas(child: child!),
      ),
      home: const HomeScreen(),
    ),
  );
}
