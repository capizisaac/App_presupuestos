import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../domain/domain.dart';
import '../../registro.dart';
import '../controllers/presupuesto_controller.dart';
import '../theme/tema.dart';
import '../transaction_form/modal_edicion.dart';
import '../transaction_form/transaction_form_screen.dart';
import '../widgets/diseno.dart';
import '../widgets/movimiento_tile.dart';
import '../widgets/formato.dart';
import 'tarjeta_dialog.dart';

/// Detalle de una tarjeta: resumen y desglose de consumos, diferidos y pagos.
class TarjetaDetalleScreen extends StatefulWidget {
  const TarjetaDetalleScreen({super.key, required this.tarjetaId});

  final int tarjetaId;

  @override
  State<TarjetaDetalleScreen> createState() => _TarjetaDetalleScreenState();
}

class _TarjetaDetalleScreenState extends State<TarjetaDetalleScreen> {
  late final Stream<List<Transaccion>> _movimientos = context
      .read<TransaccionRepository>()
      .observar(FiltroTransacciones(tarjetaId: widget.tarjetaId));

  Future<void> _eliminar(TarjetaCredito tarjeta) async {
    final repo = context.read<TarjetaCreditoRepository>();
    final navigator = Navigator.of(context);
    final mensajero = ScaffoldMessenger.of(context);
    try {
      final cantidad = await repo.contarMovimientos(tarjeta.id!);
      if (!mounted) return;
      final primera = await showDialog<bool>(
        context: context,
        builder: (_) => _Confirmar(
          titulo: 'Eliminar tarjeta',
          mensaje: '¿Eliminar "${tarjeta.nombre}"?',
          accion: 'Eliminar',
        ),
      );
      if (primera != true || !mounted) return;
      var conMovimientos = false;
      if (cantidad > 0) {
        final segunda = await showDialog<bool>(
          context: context,
          builder: (_) => _Confirmar(
            titulo: 'La tarjeta tiene movimientos',
            mensaje:
                'Tiene $cantidad movimientos (compras, cuotas y pagos). Si '
                'continúas se borrarán junto con la tarjeta y no se puede '
                'deshacer.',
            accion: 'Eliminar también sus $cantidad movimientos',
          ),
        );
        if (segunda != true) return;
        conMovimientos = true;
      }
      await repo.eliminar(tarjeta.id!, conMovimientos: conMovimientos);
      navigator.pop();
    } on ValidacionException catch (e) {
      mensajero.showSnackBar(SnackBar(content: Text(e.mensaje)));
    } catch (e) {
      registrarError('Error al eliminar tarjeta', e);
      mensajero.showSnackBar(
        const SnackBar(content: Text('No se pudo eliminar la tarjeta.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final control = context.watch<PresupuestoController>();
    final tarjeta = control.tarjeta(widget.tarjetaId);
    if (tarjeta == null) {
      return Scaffold(
        appBar: AppBar(title: const TituloBarra('Tarjeta')),
        body: const SizedBox.shrink(),
      );
    }
    final deuda = control.saldos.deudaDe(tarjeta.id);
    final disponible = tarjeta.calcularCupoDisponible(deuda);
    final uso = tarjeta.calcularPorcentajeUsoCupo(deuda);
    final color = Color(tarjeta.colorArgb);
    final tema = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: TituloBarra(tarjeta.nombre),
        actions: [
          IconButton(
            tooltip: 'Editar tarjeta',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => abrirDialogoTarjeta(context, tarjeta: tarjeta),
          ),
          IconButton(
            tooltip: 'Eliminar tarjeta',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _eliminar(tarjeta),
          ),
        ],
      ),
      body: Contenido(
        child: StreamBuilder<List<Transaccion>>(
          stream: _movimientos,
          builder: (context, snap) {
            final movs = snap.data ?? const <Transaccion>[];
            final corrientes = [
              for (final m in movs)
                if (m.esGasto && !m.esDiferido) m,
            ];
            final pagos = [
              for (final m in movs)
                if (m.esPagoTarjeta) m,
            ];
            final grupos = <String, List<Transaccion>>{};
            for (final m in movs) {
              if (m.esGasto && m.esDiferido) {
                (grupos[m.grupoDiferidoId!] ??= []).add(m);
              }
            }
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
                          nombre: const Text('Deuda actual'),
                          valor: Text(
                            formatoMoneda(deuda),
                            key: const Key('deuda-tarjeta'),
                            style: tema.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (disponible != null) ...[
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              minHeight: 8,
                              value: ((uso ?? 0) / 100).clamp(0.0, 1.0),
                              color: (uso ?? 0) >= 100 ? colorExceso : color,
                              backgroundColor: color.withValues(alpha: 0.15),
                            ),
                          ),
                          const SizedBox(height: 6),
                          NombreYValor(
                            nombre: const Text('Cupo disponible'),
                            valor: Text(
                              formatoMoneda(disponible),
                              style: tema.textTheme.titleSmall,
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Text(
                          'Corte día ${tarjeta.diaCorte} · Pago día '
                          '${tarjeta.diaPago}',
                          style: tema.textTheme.bodySmall,
                        ),
                        Text(
                          'Próximo pago: ${fechaCorta(context, tarjeta.proximaFechaPago(DateTime.now()))}',
                          style: tema.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => TransactionFormScreen(
                                tipoInicial: TipoTransaccion.pagoTarjeta,
                                tarjetaInicial: tarjeta,
                              ),
                            ),
                          ),
                          icon: const Icon(Icons.payments_outlined),
                          label: const Text('Pagar tarjeta'),
                        ),
                      ],
                    ),
                  ),
                ),
                _Seccion(
                  titulo: 'Consumos corrientes',
                  vacio: 'Sin consumos corrientes.',
                  hijos: [
                    for (final m in corrientes)
                      MovimientoTile(
                        key: ValueKey(m.id),
                        movimiento: m,
                        categoria: control.nombreCategoria(m.categoriaId),
                      ),
                  ],
                ),
                _Seccion(
                  titulo: 'Compras diferidas',
                  vacio: 'Sin compras diferidas.',
                  hijos: [
                    for (final cuotas in grupos.values)
                      _FilaDiferido(
                        cuotas: cuotas,
                        categoria: control.nombreCategoria(
                          cuotas.first.categoriaId,
                        ),
                      ),
                  ],
                ),
                _Seccion(
                  titulo: 'Pagos realizados',
                  vacio: 'Aún no hay pagos.',
                  hijos: [
                    for (final m in pagos)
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

class _FilaDiferido extends StatelessWidget {
  const _FilaDiferido({required this.cuotas, required this.categoria});

  final List<Transaccion> cuotas;
  final String categoria;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final ordenadas = [...cuotas]
      ..sort((a, b) => a.cuotaActual.compareTo(b.cuotaActual));
    final primera = ordenadas.first;
    final ahora = DateTime.now();
    final faltan = ordenadas.where((c) => c.fecha.isAfter(ahora)).length;
    final total = ordenadas.fold<double>(0, (s, c) => s + c.monto);
    return InkWell(
      onTap: () => abrirModalEdicion(context, primera),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            NombreYValor(
              nombre: Text(
                primera.descripcion.isEmpty ? categoria : primera.descripcion,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: tema.textTheme.titleSmall,
              ),
              valor: Text(
                formatoMoneda(total),
                style: tema.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              '${primera.totalCuotas} cuotas de ${formatoMoneda(primera.monto)}'
              ' · ${faltan == 0 ? 'todas cargadas' : 'faltan $faltan por cargar'}',
              style: tema.textTheme.bodySmall?.copyWith(
                color: tema.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Confirmar extends StatelessWidget {
  const _Confirmar({
    required this.titulo,
    required this.mensaje,
    required this.accion,
  });

  final String titulo;
  final String mensaje;
  final String accion;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(titulo),
    content: Text(mensaje),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, true),
        child: Text(accion),
      ),
    ],
  );
}
