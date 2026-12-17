import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../controllers/presupuesto_controller.dart';
import '../theme/tema.dart';

/// Banner interno que aparece sobre cualquier pantalla al excederse un límite.
class BannerAlertas extends StatelessWidget {
  const BannerAlertas({super.key, required this.child});

  final Widget child;

  /// Alertas detalladas; el resto se resume para no tapar la pantalla.
  static const _maximoDetalladas = 2;

  @override
  Widget build(BuildContext context) {
    final alertas = context.watch<PresupuestoController>().alertas;
    // La estructura no cambia al aparecer el banner, así que el Navigator
    // conserva su estado. El banner empuja el contenido: no tapa la barra
    // superior ni el botón de volver.
    return Column(
      children: [
        if (alertas.isEmpty)
          const SizedBox.shrink()
        else
          Material(
            key: const Key('banner-alertas'),
            color: colorExceso,
            elevation: 6,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber, color: Colors.white),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final a in alertas.take(_maximoDetalladas))
                            Text(
                              '${a.titulo}\n${a.mensaje}',
                              style: const TextStyle(color: Colors.white),
                            ),
                          if (alertas.length > _maximoDetalladas)
                            Text(
                              'y ${alertas.length - _maximoDetalladas} más. '
                              'Revisa las barras en rojo.',
                              style: const TextStyle(color: Colors.white),
                            ),
                        ],
                      ),
                    ),
                    // Sin tooltip: este banner vive sobre el Navigator.
                    IconButton(
                      key: const Key('cerrar-banner'),
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: context
                          .read<PresupuestoController>()
                          .descartarAlertas,
                    ),
                  ],
                ),
              ),
            ),
          ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: alertas.isNotEmpty,
            child: child,
          ),
        ),
      ],
    );
  }
}
