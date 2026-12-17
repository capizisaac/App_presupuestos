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
    final control = context.watch<PresupuestoController>();
    final tarjeta = control.tarjeta(movimiento.tarjetaId);
    final nombreTarjeta = control.nombreTarjeta(movimiento.tarjetaId);
    final nombreDeuda = control.nombreDeuda(movimiento.deudaId);
    final marcaTc = movimiento.esConTarjeta
        ? (movimiento.esDiferido
              ? 'TC • Cuota ${movimiento.cuotaActual}/${movimiento.totalCuotas}'
              : 'TC • Corriente')
        : null;
    final etiqueta = switch (movimiento.tipo) {
      TipoTransaccion.ingreso => 'Ingreso',
      TipoTransaccion.pagoTarjeta => 'Pago TC • $nombreTarjeta',
      TipoTransaccion.prestamoRecibido => 'Préstamo recibido • $nombreDeuda',
      TipoTransaccion.cargoDeuda => 'Aumento de deuda • $nombreDeuda',
      TipoTransaccion.abonoDeuda => 'Abono a deuda • $nombreDeuda',
      TipoTransaccion.gasto =>
        marcaTc == null ? categoria : '$categoria · $marcaTc',
    };
    final titulo = movimiento.descripcion.isNotEmpty
        ? movimiento.descripcion
        : switch (movimiento.tipo) {
            TipoTransaccion.pagoTarjeta => 'Pago de tarjeta',
            TipoTransaccion.prestamoRecibido => 'Préstamo de $nombreDeuda',
            TipoTransaccion.cargoDeuda => 'Aumento de deuda',
            TipoTransaccion.abonoDeuda => 'Abono a $nombreDeuda',
            _ => etiqueta,
          };
    // Un aumento de deuda no mueve efectivo: se muestra sin signo.
    final entra =
        ingreso || movimiento.tipo == TipoTransaccion.prestamoRecibido;
    final signo = movimiento.tipo == TipoTransaccion.cargoDeuda
        ? ''
        : entra
        ? '+'
        : '-';
    final colorInsignia = switch (movimiento.tipo) {
      TipoTransaccion.ingreso ||
      TipoTransaccion.prestamoRecibido => colorPositivo,
      TipoTransaccion.pagoTarjeta || TipoTransaccion.abonoDeuda => colorMarca,
      TipoTransaccion.cargoDeuda => colorAdvertenciaTexto,
      TipoTransaccion.gasto =>
        tarjeta != null && movimiento.esConTarjeta
            ? Color(tarjeta.colorArgb)
            : colorCategoria(movimiento.categoriaId),
    };
    final icono = switch (movimiento.tipo) {
      TipoTransaccion.ingreso => Icons.south_west,
      TipoTransaccion.pagoTarjeta => Icons.credit_score,
      TipoTransaccion.prestamoRecibido => Icons.savings_outlined,
      TipoTransaccion.cargoDeuda => Icons.trending_up,
      TipoTransaccion.abonoDeuda => Icons.handshake_outlined,
      TipoTransaccion.gasto =>
        movimiento.esConTarjeta ? Icons.credit_card : Icons.north_east,
    };
    return InkWell(
      onTap: () => abrirModalEdicion(context, movimiento),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Insignia(color: colorInsignia, icono: icono),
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
                      '$signo${formatoMoneda(movimiento.monto)}',
                      style: tema.textTheme.titleSmall?.copyWith(
                        color: entra ? colorPositivo : null,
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
