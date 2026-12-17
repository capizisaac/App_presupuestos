import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../domain/domain.dart';
import '../widgets/confirmar.dart';
import 'formulario_movimiento.dart';

/// Modal precargado para editar o eliminar sin salir de la pantalla actual.
Future<void> abrirModalEdicion(BuildContext context, Transaccion movimiento) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Editar movimiento',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Eliminar',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _eliminar(context, movimiento),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              FormularioMovimiento(
                inicial: movimiento,
                alGuardar: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );

Future<void> _eliminar(BuildContext context, Transaccion movimiento) async {
  final repo = context.read<TransaccionRepository>();
  final navigator = Navigator.of(context);
  final si = await confirmarEliminacion(
    context,
    titulo: 'Eliminar movimiento',
    mensaje: movimiento.esDiferido
        ? 'Es una cuota de una compra diferida: se borrará la compra '
              'completa (${movimiento.totalCuotas} cuotas). Esta acción no se '
              'puede deshacer.'
        : 'Esta acción no se puede deshacer.',
  );
  if (!si) return;
  await repo.eliminar(movimiento.id!);
  navigator.pop();
}
