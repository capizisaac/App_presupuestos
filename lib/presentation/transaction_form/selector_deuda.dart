import 'package:material_ui/material_ui.dart';

import '../../domain/domain.dart';

/// Chips para elegir una deuda; el ícono indica si es con un banco o con una
/// persona.
class SelectorDeuda extends StatelessWidget {
  const SelectorDeuda({
    super.key,
    required this.deudas,
    required this.seleccionada,
    required this.alElegir,
  });

  final List<Deuda> deudas;
  final int? seleccionada;
  final ValueChanged<Deuda> alElegir;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final d in deudas)
        ChoiceChip(
          avatar: Icon(iconoAcreedor(d.acreedor), size: 18),
          label: Text(d.nombre),
          selected: d.id == seleccionada,
          onSelected: (_) => alElegir(d),
        ),
    ],
  );
}

IconData iconoAcreedor(TipoAcreedor acreedor) => switch (acreedor) {
  TipoAcreedor.banco => Icons.account_balance,
  TipoAcreedor.persona => Icons.person_outline,
};
