import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../domain/domain.dart';
import '../controllers/presupuesto_controller.dart';
import '../theme/tema.dart';
import '../transaction_form/selector_deuda.dart';
import '../widgets/diseno.dart';
import '../widgets/formato.dart';
import 'deuda_detalle_screen.dart';
import 'deuda_dialog.dart';

/// Lista de deudas con bancos o personas y lo que falta pagar de cada una.
class DeudasScreen extends StatelessWidget {
  const DeudasScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final control = context.watch<PresupuestoController>();
    final deudas = control.deudas;
    final tema = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const TituloBarra('Deudas')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => abrirDialogoDeuda(context),
        icon: const Icon(Icons.add),
        label: const Text('Deuda'),
      ),
      body: Contenido(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          children: [
            if (deudas.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Text(
                  'Aún no tienes deudas registradas. Agrega un préstamo de un '
                  'banco o el dinero que le debes a alguien para llevar la '
                  'cuenta de tus abonos.',
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
                child: NombreYValor(
                  nombre: Text(
                    'Total por pagar',
                    style: tema.textTheme.titleMedium,
                  ),
                  valor: Text(
                    formatoMoneda(control.saldos.totalDeudas),
                    key: const Key('total-deudas-lista'),
                    style: tema.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            for (final d in deudas)
              _DeudaFila(deuda: d, saldo: control.saldos.saldoDeDeuda(d.id)),
          ],
        ),
      ),
    );
  }
}

/// "Pago día 10 · Cuota $50.00" y la fecha máxima, si las tiene.
List<String> detallesDeuda(BuildContext context, Deuda deuda, double saldo) {
  final pago = [
    if (deuda.diaPago != null) 'Pago día ${deuda.diaPago}',
    if (deuda.cuotaMensual != null)
      'Cuota ${formatoMoneda(deuda.cuotaMensual!)}',
  ].join(' · ');
  final limite = deuda.fechaLimite;
  final dias = deuda.diasHastaLimite(DateTime.now());
  String? plazo;
  if (limite != null && dias != null) {
    plazo = 'Pagar hasta ${fechaCorta(context, limite)}';
    if (saldo > 0) plazo += ' · ${textoPlazo(dias)}';
  }
  return [if (pago.isNotEmpty) pago, ?plazo];
}

/// "faltan 5 días", "vence hoy", "venció hace 2 días".
String textoPlazo(int dias) => switch (dias) {
  < -1 => 'venció hace ${-dias} días',
  -1 => 'venció ayer',
  0 => 'vence hoy',
  1 => 'vence mañana',
  _ => 'faltan $dias días',
};

class _DeudaFila extends StatelessWidget {
  const _DeudaFila({required this.deuda, required this.saldo});

  final Deuda deuda;
  final double saldo;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final pagada = saldo <= 0;
    final vencida = !pagada && (deuda.diasHastaLimite(DateTime.now()) ?? 0) < 0;
    return Card(
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => DeudaDetalleScreen(deudaId: deuda.id!),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Insignia(
                    color: pagada ? colorPositivo : colorMarca,
                    icono: iconoAcreedor(deuda.acreedor),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      deuda.nombre,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: tema.textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              NombreYValor(
                nombre: Text(
                  pagada ? 'Pagada' : 'Falta pagar',
                  style: tema.textTheme.bodyMedium,
                ),
                valor: Text(
                  formatoMoneda(pagada ? 0 : saldo),
                  style: tema.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: pagada ? colorPositivo : null,
                  ),
                ),
              ),
              for (final linea in detallesDeuda(context, deuda, saldo))
                Text(
                  linea,
                  style: tema.textTheme.bodySmall?.copyWith(
                    color: vencida && linea.startsWith('Pagar hasta')
                        ? colorExceso
                        : null,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
