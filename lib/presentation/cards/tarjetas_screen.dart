import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../domain/domain.dart';
import '../controllers/presupuesto_controller.dart';
import '../theme/tema.dart';
import '../widgets/diseno.dart';
import 'tarjeta_detalle_screen.dart';
import 'tarjeta_dialog.dart';

/// Lista de tarjetas de crédito con su deuda y uso de cupo.
class TarjetasScreen extends StatelessWidget {
  const TarjetasScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final control = context.watch<PresupuestoController>();
    final tarjetas = control.tarjetas;
    return Scaffold(
      appBar: AppBar(title: const TituloBarra('Tarjetas de crédito')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => abrirDialogoTarjeta(context),
        icon: const Icon(Icons.add),
        label: const Text('Tarjeta'),
      ),
      body: Contenido(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          children: [
            if (tarjetas.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Text(
                  'Aún no tienes tarjetas. Agrega la primera para registrar '
                  'compras corrientes, diferidos y pagos.',
                ),
              ),
            for (final t in tarjetas)
              _TarjetaFila(tarjeta: t, deuda: control.saldos.deudaDe(t.id)),
          ],
        ),
      ),
    );
  }
}

String fechaCorta(BuildContext context, DateTime fecha) =>
    MaterialLocalizations.of(context).formatMediumDate(fecha);

class _TarjetaFila extends StatelessWidget {
  const _TarjetaFila({required this.tarjeta, required this.deuda});

  final TarjetaCredito tarjeta;
  final double deuda;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final color = Color(tarjeta.colorArgb);
    final uso = tarjeta.calcularPorcentajeUsoCupo(deuda);
    final proxima = tarjeta.proximaFechaPago(DateTime.now());
    return Card(
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => TarjetaDetalleScreen(tarjetaId: tarjeta.id!),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Insignia(color: color, icono: Icons.credit_card),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      tarjeta.nombre,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: tema.textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              NombreYValor(
                nombre: Text('Deuda', style: tema.textTheme.bodyMedium),
                valor: Text(
                  formatoMoneda(deuda),
                  style: tema.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: deuda > 0 ? null : colorPositivo,
                  ),
                ),
              ),
              if (uso != null) ...[
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    minHeight: 8,
                    value: (uso / 100).clamp(0.0, 1.0),
                    color: uso >= 100 ? colorExceso : color,
                    backgroundColor: color.withValues(alpha: 0.15),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${uso.floor()} % del cupo de '
                  '${formatoMoneda(tarjeta.cupoTotal!)}',
                  style: tema.textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 6),
              Text(
                'Corte día ${tarjeta.diaCorte} · Pago día ${tarjeta.diaPago}',
                style: tema.textTheme.bodySmall,
              ),
              Text(
                'Próximo pago: ${fechaCorta(context, proxima)}',
                style: tema.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
