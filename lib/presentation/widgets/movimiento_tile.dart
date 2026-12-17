import 'package:material_ui/material_ui.dart';

import 'package:provider/provider.dart';

import '../../domain/domain.dart';
import '../controllers/presupuesto_controller.dart';
import '../theme/tema.dart';
import '../transaction_form/modal_edicion.dart';
import 'diseno.dart';
import 'formato.dart';

/// Fila de un movimiento; al tocarla abre el modal de edición rápida.
class MovimientoTile extends StatelessWidget {
  const MovimientoTile({
    super.key,
    required this.movimiento,
    required this.categoria,
  });

  final Transaccion movimiento;
  final String categoria;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final ingreso = movimiento.esIngreso;
    final pago = movimiento.esPagoTarjeta;
    final control = context.watch<PresupuestoController>();
    final tarjeta = control.tarjeta(movimiento.tarjetaId);
    final nombreTarjeta = control.nombreTarjeta(movimiento.tarjetaId);
    final marcaTc = movimiento.esConTarjeta
        ? (movimiento.esDiferido
              ? 'TC • Cuota ${movimiento.cuotaActual}/${movimiento.totalCuotas}'
              : 'TC • Corriente')
        : null;
    final etiqueta = ingreso
        ? 'Ingreso'
        : pago
        ? 'Pago TC • $nombreTarjeta'
        : marcaTc == null
        ? categoria
        : '$categoria · $marcaTc';
    final titulo = movimiento.descripcion.isNotEmpty
        ? movimiento.descripcion
        : pago
        ? 'Pago de tarjeta'
        : etiqueta;
    final colorInsignia = ingreso
        ? colorPositivo
        : pago
        ? colorMarca
        : tarjeta != null && movimiento.esConTarjeta
        ? Color(tarjeta.colorArgb)
        : colorCategoria(movimiento.categoriaId);
    return InkWell(
      onTap: () => abrirModalEdicion(context, movimiento),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Insignia(
              color: colorInsignia,
              icono: ingreso
                  ? Icons.south_west
                  : pago
                  ? Icons.credit_score
                  : movimiento.esConTarjeta
                  ? Icons.credit_card
                  : Icons.north_east,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  NombreYValor(
                    nombre: Text(
                      titulo,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: tema.textTheme.titleSmall,
                    ),
                    valor: Text(
                      '${ingreso ? '+' : '-'}'
                      '${formatoMoneda(movimiento.monto)}',
                      style: tema.textTheme.titleSmall?.copyWith(
                        color: ingreso ? colorPositivo : null,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$etiqueta · '
                    '${formatoFechaHora(context, movimiento.fecha)}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: tema.textTheme.bodySmall?.copyWith(
                      color: tema.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
