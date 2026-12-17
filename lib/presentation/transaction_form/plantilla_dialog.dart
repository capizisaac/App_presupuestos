import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../domain/domain.dart';
import '../controllers/presupuesto_controller.dart';
import '../widgets/confirmar.dart';

/// Crea, edita o elimina una plantilla de gasto recurrente (sin monto fijo).
Future<void> abrirDialogoPlantilla(
  BuildContext context, {
  PlantillaGasto? plantilla,
}) => showDialog<void>(
  context: context,
  builder: (_) => _DialogoPlantilla(plantilla: plantilla),
);

class _DialogoPlantilla extends StatefulWidget {
  const _DialogoPlantilla({this.plantilla});

  final PlantillaGasto? plantilla;

  @override
  State<_DialogoPlantilla> createState() => _DialogoPlantillaState();
}

class _DialogoPlantillaState extends State<_DialogoPlantilla> {
  late final _nombre = TextEditingController(text: widget.plantilla?.nombre);
  late int? _categoriaId = widget.plantilla?.categoriaId;
  String? _error;

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final repo = context.read<PlantillaGastoRepository>();
    final navigator = Navigator.of(context);
    try {
      final base = widget.plantilla;
      await repo.guardar(
        PlantillaGasto(
          id: base?.id,
          nombre: _nombre.text,
          categoriaId: _categoriaId,
          nota: base?.nota ?? '',
          diaRecordatorio: base?.diaRecordatorio,
        ),
      );
      navigator.pop();
    } on ValidacionException catch (e) {
      setState(() => _error = e.mensaje);
    }
  }

  Future<void> _eliminar() async {
    final repo = context.read<PlantillaGastoRepository>();
    final navigator = Navigator.of(context);
    final si = await confirmarEliminacion(
      context,
      titulo: 'Eliminar plantilla',
      mensaje: 'Los gastos ya registrados con ella se conservan.',
    );
    if (!si) return;
    await repo.eliminar(widget.plantilla!.id!);
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final categorias = context.watch<PresupuestoController>().categorias;
    return AlertDialog(
      title: Text(
        widget.plantilla == null ? 'Nueva plantilla' : 'Editar plantilla',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('plantilla-nombre'),
              controller: _nombre,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Nombre (p. ej. Luz)',
                errorText: _error,
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int?>(
              initialValue: categorias.any((c) => c.id == _categoriaId)
                  ? _categoriaId
                  : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Categoría'),
              items: [
                const DropdownMenuItem(child: Text('Sin categoría')),
                for (final c in categorias)
                  DropdownMenuItem(value: c.id, child: Text(c.nombre)),
              ],
              onChanged: (v) => _categoriaId = v,
            ),
          ],
        ),
      ),
      actions: [
        if (widget.plantilla != null)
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
