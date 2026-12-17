import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../domain/domain.dart';
import '../controllers/presupuesto_controller.dart';
import '../theme/tema.dart';
import '../widgets/diseno.dart';
import '../widgets/formato.dart';
import '../cards/tarjetas_screen.dart';
import 'categoria_dialog.dart';

/// Pantalla 4: categorías, modo de cálculo e ingreso proyectado.
class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  late final _proyeccion = TextEditingController(text: _textoInicial());

  String _textoInicial() {
    final v = context
        .read<PresupuestoController>()
        .configuracion
        .ingresoProyectado;
    return v > 0 ? montoEditable(v) : '';
  }

  @override
  void dispose() {
    _proyeccion.dispose();
    super.dispose();
  }

  Future<void> _guardarProyeccion() async {
    final repo = context.read<ConfiguracionRepository>();
    final config = context.read<PresupuestoController>().configuracion;
    final mensajero = ScaffoldMessenger.of(context);
    final texto = _proyeccion.text.trim();
    final monto = texto.isEmpty ? 0.0 : leerMonto(texto);
    if (monto == null || monto == config.ingresoProyectado) return;
    FocusScope.of(context).unfocus();
    await repo.guardar(config.copyWith(ingresoProyectado: monto));
    mensajero.showSnackBar(
      const SnackBar(content: Text('Proyección guardada.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final control = context.watch<PresupuestoController>();
    final config = control.configuracion;
    final resumen = control.resumen;
    final tema = Theme.of(context);
    final asignado = resumen?.porcentajeAsignadoTotal ?? 0;

    // Salir sin pulsar ✓ no debe perder la proyección escrita.
    return PopScope(
      onPopInvokedWithResult: (seCerro, _) {
        if (seCerro) _guardarProyeccion();
      },
      child: Scaffold(
        appBar: AppBar(title: const TituloBarra('Categorías y presupuesto')),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => abrirDialogoCategoria(context),
          icon: const Icon(Icons.add),
          label: const Text('Categoría'),
        ),
        body: Contenido(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              Text('Modo de cálculo', style: tema.textTheme.titleMedium),
              const SizedBox(height: 8),
              SegmentedButton<ModoCalculo>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: ModoCalculo.dinamico,
                    label: Text('Dinámico'),
                  ),
                  ButtonSegment(
                    value: ModoCalculo.proyeccion,
                    label: Text('Proyección fija'),
                  ),
                ],
                selected: {config.modoCalculo},
                onSelectionChanged: (s) => context
                    .read<ConfiguracionRepository>()
                    .guardar(config.copyWith(modoCalculo: s.first)),
              ),
              const SizedBox(height: 8),
              Text(
                config.modoCalculo == ModoCalculo.dinamico
                    ? 'Los topes siguen tu ingreso real del mes. Mientras sea '
                          '\$0.00 se usa el ingreso proyectado.'
                    : 'Los topes se calculan siempre sobre el ingreso proyectado.',
                style: tema.textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              TextField(
                key: const Key('campo-proyeccion'),
                controller: _proyeccion,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [formatoEntradaMonto],
                decoration: InputDecoration(
                  labelText: 'Ingreso proyectado del mes',
                  prefixText: '\$ ',
                  suffixIcon: IconButton(
                    tooltip: 'Guardar proyección',
                    icon: const Icon(Icons.check),
                    onPressed: _guardarProyeccion,
                  ),
                ),
                onSubmitted: (_) => _guardarProyeccion(),
              ),
              const SizedBox(height: 12),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.credit_card, color: colorMarca),
                  title: const Text('Tarjetas de crédito'),
                  subtitle: const Text('Cupos, deudas, diferidos y pagos'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const TarjetasScreen(),
                    ),
                  ),
                ),
              ),
              const Divider(height: 32),
              Text('Categorías', style: tema.textTheme.titleMedium),
              Text(
                'Asignado: ${formatoPorcentaje(asignado)} % · '
                'Base: ${formatoMoneda(resumen?.baseCalculo ?? 0)}',
                style: tema.textTheme.bodySmall,
              ),
              if (asignado > 100)
                const Text(
                  'La suma de porcentajes supera el 100 % de tu ingreso.',
                  style: TextStyle(color: colorExceso),
                ),
              if (control.categorias.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'Aún no tienes categorías. Crea la primera con "+".',
                  ),
                ),
              for (final e in resumen?.categorias ?? const <EstadoCategoria>[])
                Card(
                  margin: const EdgeInsets.only(top: 8),
                  child: InkWell(
                    onTap: () =>
                        abrirDialogoCategoria(context, categoria: e.categoria),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Insignia(
                            color: colorCategoria(e.categoria.id),
                            texto: e.categoria.nombre,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  e.categoria.nombre,
                                  style: tema.textTheme.titleSmall,
                                ),
                                Text(
                                  'Tope actual: ${formatoMoneda(e.limite)}',
                                  style: tema.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${formatoPorcentaje(e.categoria.porcentaje)} %',
                            style: tema.textTheme.titleMedium?.copyWith(
                              color: colorMarca,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
