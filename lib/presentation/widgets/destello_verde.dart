import 'package:material_ui/material_ui.dart';

import '../theme/tema.dart';

const claveDestelloVerde = Key('destello-verde');

/// Parpadeo verde de confirmación al guardar. Se dibuja en el overlay raíz,
/// así que sigue visible mientras se regresa al Inicio.
void destelloVerde(BuildContext context) {
  final overlay = Overlay.of(context, rootOverlay: true);
  late final OverlayEntry entrada;
  entrada = OverlayEntry(
    builder: (_) => _Destello(
      alTerminar: () {
        entrada.remove();
        entrada.dispose();
      },
    ),
  );
  overlay.insert(entrada);
}

class _Destello extends StatefulWidget {
  const _Destello({required this.alTerminar});

  final VoidCallback alTerminar;

  @override
  State<_Destello> createState() => _DestelloState();
}

class _DestelloState extends State<_Destello>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animacion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  );

  late final Animation<double> _opacidad = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0, end: 0.55), weight: 25),
    TweenSequenceItem(tween: Tween(begin: 0.55, end: 0), weight: 75),
  ]).animate(_animacion);

  @override
  void initState() {
    super.initState();
    _animacion.forward().whenComplete(widget.alTerminar);
  }

  @override
  void dispose() {
    _animacion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    key: claveDestelloVerde,
    child: FadeTransition(
      opacity: _opacidad,
      child: const ColoredBox(
        color: colorPositivo,
        child: Center(
          child: Icon(Icons.check_circle, size: 96, color: Colors.white),
        ),
      ),
    ),
  );
}
