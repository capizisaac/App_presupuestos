import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../domain/domain.dart';
import '../../registro.dart';
import '../controllers/presupuesto_controller.dart';
import '../theme/tema.dart';
import '../transaction_form/transaction_form_screen.dart';
import '../widgets/diseno.dart';
import '../widgets/movimiento_tile.dart';
import 'deuda_dialog.dart';
import 'deudas_screen.dart';

/// Detalle de una deuda: cuánto falta, cuánto se ha abonado, préstamos y
/// abonos. Desde aquí se abona o se aumenta la deuda.
class DeudaDetalleScreen extends StatefulWidget {
  const DeudaDetalleScreen({super.key, required this.deudaId});

  final int deudaId;

  @override
  State<DeudaDetalleScreen> createState() => _DeudaDetalleScreenState();
}

class _DeudaDetalleScreenState extends State<DeudaDetalleScreen> {
  late final Stream<List<Transaccion>> _movimientos = context
      .read<TransaccionRepository>()
      .observar(FiltroTransacciones(deudaId: widget.deudaId));

  void _abrirFormulario(Deuda deuda, TipoTransaccion tipo) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              TransactionFormScreen(tipoInicial: tipo, deudaInicial: deuda),
        ),
      );

  Future<void> _eliminar(Deuda deuda) async {
    final repo = context.read<DeudaRepository>();
    final navigator = Navigator.of(context);
    final mensajero = ScaffoldMessenger.of(context);
    try {
      final cantidad = await repo.contarMovimientos(deuda.id!);
      if (!mounted) return;
      final si = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Eliminar deuda'),
          content: Text(
            cantidad == 0
                ? '¿Eliminar "${deuda.nombre}"?'
                : '¿Eliminar "${deuda.nombre}"? También se borrarán sus '
                      '$cantidad movimientos (préstamos y abonos) y tu '
                      'efectivo se recalculará sin ellos. No se puede '
                      'deshacer.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Eliminar'),
            ),
          ],
        ),
      );
      if (si != true) return;
      await repo.eliminar(deuda.id!, conMovimientos: true);
      navigator.pop();
    } catch (e) {
      registrarError('Error al eliminar deuda', e);
      mensajero.showSnackBar(
        const SnackBar(content: Text('No se pudo eliminar la deuda.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final control = context.watch<PresupuestoController>();
    final deuda = control.deuda(widget.deudaId);
    if (deuda == null) {
      return Scaffold(
        appBar: AppBar(title: const TituloBarra('Deuda')),
        body: const SizedBox.shrink(),
      );
    }
    final saldo = control.saldos.saldoDeDeuda(deuda.id);
    final tema = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: TituloBarra(deuda.nombre),
        actions: [
          IconButton(
            tooltip: 'Editar deuda',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => abrirDialogoDeuda(context, deuda: deuda),
          ),
          IconButton(
            tooltip: 'Eliminar deuda',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _eliminar(deuda),
          ),
        ],
      ),
      body: Contenido(
        child: StreamBuilder<List<Transaccion>>(
          stream: _movimientos,
          builder: (context, snap) {
            final movs = snap.data ?? const <Transaccion>[];
            final abonos = [
              for (final m in movs)
                if (m.esAbonoDeuda) m,
            ];
            final aumentos = [
              for (final m in movs)
                if (m.tipo.aumentaDeuda) m,
            ];
            final prestado = aumentos.fold(0.0, (s, m) => s + m.monto);
            final abonado = abonos.fold(0.0, (s, m) => s + m.monto);
            final avance = prestado <= 0
                ? 0.0
                : (abonado / prestado).clamp(0.0, 1.0);
            final pagada = saldo <= 0 && movs.isNotEmpty;

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        NombreYValor(
                          nombre: Text(pagada ? '¡Pagada!' : 'Falta pagar'),
                          valor: Text(
                            formatoMoneda(saldo < 0 ? 0 : saldo),
                            key: const Key('saldo-deuda'),
                            style: tema.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: pagada ? colorPositivo : null,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            minHeight: 8,
                            value: avance,
                            color: colorPositivo,
                            backgroundColor: colorPositivo.withValues(
                              alpha: 0.15,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Abonado ${formatoMoneda(abonado)} de '
                          '${formatoMoneda(prestado)}',
                          style: tema.textTheme.bodySmall,
                        ),
                        if (saldo < 0)
                          Text(
                            'Abonaste ${formatoMoneda(-saldo)} de más.',
                            style: tema.textTheme.bodySmall,
                          ),
                        for (final linea in detallesDeuda(
                          context,
                          deuda,
                          saldo,
                        ))
                          Text(linea, style: tema.textTheme.bodySmall),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (saldo > 0)
                              FilledButton.icon(
                                onPressed: () => _abrirFormulario(
                                  deuda,
                                  TipoTransaccion.abonoDeuda,
                                ),
                                icon: const Icon(Icons.payments_outlined),
                                label: const Text('Abonar'),
                              ),
                            OutlinedButton.icon(
                              onPressed: () => _abrirFormulario(
                                deuda,
                                TipoTransaccion.cargoDeuda,
                              ),
                              icon: const Icon(Icons.add),
                              label: const Text('Aumentar deuda'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                _Seccion(
                  titulo: 'Abonos',
                  vacio: 'Aún no hay abonos.',
                  hijos: [
                    for (final m in abonos)
                      MovimientoTile(
                        key: ValueKey(m.id),
                        movimiento: m,
                        categoria: '',
                      ),
                  ],
                ),
                _Seccion(
                  titulo: 'Préstamos y aumentos',
                  vacio: 'Sin movimientos.',
                  hijos: [
                    for (final m in aumentos)
                      MovimientoTile(
                        key: ValueKey(m.id),
                        movimiento: m,
                        categoria: '',
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Seccion extends StatelessWidget {
  const _Seccion({
    required this.titulo,
    required this.vacio,
    required this.hijos,
  });

  final String titulo;
  final String vacio;
  final List<Widget> hijos;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
          child: Text(
            titulo,
            style: tema.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        Card(
          child: hijos.isEmpty
              ? Padding(padding: const EdgeInsets.all(16), child: Text(vacio))
              : Column(children: hijos),
        ),
      ],
    );
  }
}
