import 'package:material_ui/material_ui.dart';

import '../../domain/domain.dart';

/// Chips para elegir una tarjeta; cada uno lleva el color de su tarjeta.
class SelectorTarjeta extends StatelessWidget {
  const SelectorTarjeta({
    super.key,
    required this.tarjetas,
    required this.seleccionada,
    required this.alElegir,
  });

  final List<TarjetaCredito> tarjetas;
  final int? seleccionada;
  final ValueChanged<TarjetaCredito> alElegir;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final t in tarjetas)
        ChoiceChip(
          avatar: CircleAvatar(backgroundColor: Color(t.colorArgb), radius: 7),
          label: Text(t.nombre),
          selected: t.id == seleccionada,
          onSelected: (_) => alElegir(t),
        ),
    ],
  );
}
