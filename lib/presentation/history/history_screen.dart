import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../domain/domain.dart';
import '../controllers/historial_controller.dart';
import '../controllers/presupuesto_controller.dart';
import '../widgets/diseno.dart';
import '../widgets/movimiento_tile.dart';

String _etiquetaRango(int? dias) =>
    dias == null ? 'Todo' : 'Últimos $dias días';

String _etiquetaMetodo(FiltroMetodoPago m) => switch (m) {
  FiltroMetodoPago.efectivo => 'Efectivo',
  FiltroMetodoPago.tarjetaCredito => 'Tarjeta de crédito',
  FiltroMetodoPago.pagosTarjeta => 'Pagos de TC',
  FiltroMetodoPago.deudas => 'Deudas',
};

/// Pantalla 2: historial con filtros laterales en tiempo real.
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) =>
        HistorialController(context.read<TransaccionRepository>()),
    child: const _Historial(),
  );
}

class _Historial extends StatefulWidget {
  const _Historial();

  @override
  State<_Historial> createState() => _HistorialState();
}

class _HistorialState extends State<_Historial> {
  late final AppLifecycleListener _ciclo;

  @override
  void initState() {
    super.initState();
    _ciclo = AppLifecycleListener(
      onResume: () => context.read<HistorialController>().refrescar(),
    );
  }

  @override
  void dispose() {
    _ciclo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final historial = context.watch<HistorialController>();
    final presupuesto = context.watch<PresupuestoController>();
    final movimientos = historial.movimientos;

    // Si la categoría filtrada se eliminó, se quita el filtro.
    final idFiltrado = historial.categoriaId;
    if (idFiltrado != null &&
        !presupuesto.categorias.any((c) => c.id == idFiltrado)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) historial.cambiarCategoria(null);
      });
    }

    return Scaffold(
      appBar: AppBar(
        title: const TituloBarra('Movimientos recientes'),
        actions: [
          Builder(
            builder: (context) => IconButton(
              tooltip: 'Filtros',
              icon: Badge(
                isLabelVisible: historial.hayFiltrosActivos,
                child: const Icon(Icons.filter_list),
              ),
              onPressed: () => Scaffold.of(context).openEndDrawer(),
            ),
          ),
        ],
      ),
      endDrawer: const _PanelFiltros(),
      body: Contenido(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Text(
                [
                  _etiquetaRango(historial.dias),
                  switch (historial.tipo) {
                    null => 'Todos',
                    TipoTransaccion.gasto => 'Solo gastos',
                    TipoTransaccion.ingreso => 'Solo ingresos',
                    TipoTransaccion.pagoTarjeta => 'Pagos de tarjeta',
                    TipoTransaccion.prestamoRecibido => 'Préstamos recibidos',
                    TipoTransaccion.cargoDeuda => 'Aumentos de deuda',
                    TipoTransaccion.abonoDeuda => 'Abonos a deudas',
                  },
                  if (historial.metodo != null)
                    _etiquetaMetodo(historial.metodo!),
                  if (idFiltrado != null)
                    presupuesto.nombreCategoria(idFiltrado),
                ].join(' · '),
                key: const Key('resumen-filtros'),
              ),
            ),
            Expanded(
              child: movimientos == null
                  ? const SizedBox.shrink()
                  : movimientos.isEmpty
                  ? const Center(
                      child: Text('No hay movimientos con este filtro.'),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: movimientos.length,
                      itemBuilder: (_, i) {
                        final t = movimientos[i];
                        return Card(
                          key: ValueKey(t.id),
                          margin: const EdgeInsets.only(bottom: 8),
                          child: MovimientoTile(
                            movimiento: t,
                            categoria: presupuesto.nombreCategoria(
                              t.categoriaId,
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PanelFiltros extends StatelessWidget {
  const _PanelFiltros();

  @override
  Widget build(BuildContext context) {
    final historial = context.watch<HistorialController>();
    final categorias = context.watch<PresupuestoController>().categorias;
    final titulo = Theme.of(context).textTheme.titleSmall;

    Widget chip(String texto, bool activo, VoidCallback alTocar) => ChoiceChip(
      label: Text(texto),
      selected: activo,
      onSelected: (_) => alTocar(),
    );

    return Drawer(
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Filtros', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            Text('Tipo', style: titulo),
            Wrap(
              spacing: 8,
              children: [
                chip(
                  'Todos',
                  historial.tipo == null,
                  () => historial.cambiarTipo(null),
                ),
                chip(
                  'Solo gastos',
                  historial.tipo == TipoTransaccion.gasto,
                  () => historial.cambiarTipo(TipoTransaccion.gasto),
                ),
                chip(
                  'Solo ingresos',
                  historial.tipo == TipoTransaccion.ingreso,
                  () => historial.cambiarTipo(TipoTransaccion.ingreso),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Forma de pago', style: titulo),
            Wrap(
              spacing: 8,
              children: [
                chip(
                  'Cualquiera',
                  historial.metodo == null,
                  () => historial.cambiarMetodo(null),
                ),
                for (final m in FiltroMetodoPago.values)
                  chip(
                    _etiquetaMetodo(m),
                    historial.metodo == m,
                    () => historial.cambiarMetodo(m),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Rango de tiempo', style: titulo),
            Wrap(
              spacing: 8,
              children: [
                for (final d in HistorialController.rangos)
                  chip(
                    _etiquetaRango(d),
                    historial.dias == d,
                    () => historial.cambiarDias(d),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Categoría', style: titulo),
            Wrap(
              spacing: 8,
              children: [
                chip(
                  'Todas',
                  historial.categoriaId == null,
                  () => historial.cambiarCategoria(null),
                ),
                for (final c in categorias)
                  chip(
                    c.nombre,
                    historial.categoriaId == c.id,
                    () => historial.cambiarCategoria(c.id),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            OutlinedButton(
              onPressed: historial.limpiar,
              child: const Text('Restablecer filtros'),
            ),
          ],
        ),
      ),
    );
  }
}
