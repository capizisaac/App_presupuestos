import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../domain/domain.dart';
import '../controllers/presupuesto_controller.dart';
import '../widgets/confirmar.dart';
import '../widgets/formato.dart';

/// Crea, edita o elimina una categoría (nombre + porcentaje).
///
/// Devuelve la categoría guardada, o `null` si se canceló o se eliminó.
Future<Categoria?> abrirDialogoCategoria(
  BuildContext context, {
  Categoria? categoria,
}) => showDialog<Categoria>(
  context: context,
  builder: (_) => _DialogoCategoria(categoria: categoria),
);

class _DialogoCategoria extends StatefulWidget {
  const _DialogoCategoria({this.categoria});

  final Categoria? categoria;

  @override
  State<_DialogoCategoria> createState() => _DialogoCategoriaState();
}

class _DialogoCategoriaState extends State<_DialogoCategoria> {
  late final _nombre = TextEditingController(text: widget.categoria?.nombre);
  late final _porcentaje = TextEditingController(
    text: widget.categoria == null
        ? ''
        : formatoPorcentaje(widget.categoria!.porcentaje),
  );
  String? _error;

  @override
  void dispose() {
    _nombre.dispose();
    _porcentaje.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final porcentaje = leerMonto(_porcentaje.text);
    if (porcentaje == null) {
      setState(() => _error = 'Ingresa un porcentaje entre 0 y 100.');
      return;
    }
    final repo = context.read<CategoriaRepository>();
    final navigator = Navigator.of(context);
    try {
      final guardada = await repo.guardar(
        Categoria(
          id: widget.categoria?.id,
          nombre: _nombre.text,
          porcentaje: porcentaje,
        ),
      );
      navigator.pop(guardada);
    } on ValidacionException catch (e) {
      setState(() => _error = e.mensaje);
    }
  }

  Future<void> _eliminar() async {
    final repo = context.read<CategoriaRepository>();
    final navigator = Navigator.of(context);
    final si = await confirmarEliminacion(
      context,
      titulo: 'Eliminar categoría',
      mensaje: 'Sus gastos no se borran: quedan como "Sin categoría".',
    );
    if (!si) return;
    await repo.eliminar(widget.categoria!.id!);
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final disponible = const CalculadoraPresupuesto().porcentajeDisponible(
      context.watch<PresupuestoController>().categorias,
      excluirId: widget.categoria?.id,
    );
    return AlertDialog(
      title: Text(
        widget.categoria == null ? 'Nueva categoría' : 'Editar categoría',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('categoria-nombre'),
              controller: _nombre,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nombre'),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('categoria-porcentaje'),
              controller: _porcentaje,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Porcentaje',
                suffixText: '%',
                helperText:
                    'Del ingreso. Libre: ${formatoPorcentaje(disponible)} %',
                errorText: _error,
                errorMaxLines: 3,
              ),
            ),
          ],
        ),
      ),
      actions: [
        if (widget.categoria != null)
          TextButton(onPressed: _eliminar, child: const Text('Eliminar')),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _guardar, child: const Text('Guardar')),
      ],
    );
  }
}
