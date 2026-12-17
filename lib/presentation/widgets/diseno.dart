import 'package:material_ui/material_ui.dart';

/// Centra el contenido y limita su ancho en tablets o en horizontal.
class Contenido extends StatelessWidget {
  const Contenido({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 600),
      child: child,
    ),
  );
}

/// Título de la barra superior: se reduce antes que cortarse.
class TituloBarra extends StatelessWidget {
  const TituloBarra(this.texto, {super.key});

  final String texto;

  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, child: Text(texto));
}

/// Nombre a la izquierda y valor a la derecha; si no caben juntos, el valor
/// pasa a la línea de abajo en lugar de apretar el nombre.
class NombreYValor extends StatelessWidget {
  const NombreYValor({super.key, required this.nombre, required this.valor});

  final Widget nombre;
  final Widget valor;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 2,
      children: [nombre, valor],
    ),
  );
}

/// Círculo de color con la inicial o un icono. No crece con el tamaño de letra.
class Insignia extends StatelessWidget {
  const Insignia({super.key, required this.color, this.texto, this.icono});

  final Color color;
  final String? texto;
  final IconData? icono;

  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(14),
    ),
    child: icono != null
        ? Icon(icono, color: color, size: 22)
        : Text(
            texto == null || texto!.isEmpty
                ? '?'
                : texto!.characters.first.toUpperCase(),
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              color: color,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
  );
}
