import 'package:material_ui/material_ui.dart';

import '../../domain/domain.dart';
import '../theme/tema.dart';
import 'diseno.dart';
import 'formato.dart';

/// Barra de consumo que cambia de color: normal, ámbar (80 %) y rojo (100 %+).
/// Sin base de cálculo se muestra activa pero neutra.
class BarraProgreso extends StatelessWidget {
  const BarraProgreso({
    super.key,
    required this.titulo,
    required this.gastado,
    required this.limite,
    required this.estado,
    this.sinBase = false,
    this.color = colorMarca,
    this.conInsignia = false,
  });

  final String titulo;
  final double gastado;
  final double limite;
  final EstadoAlerta estado;
  final bool sinBase;

  /// Color en estado normal; las alertas siempre usan ámbar y rojo.
  final Color color;
  final bool conInsignia;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final colorBarra = sinBase
        ? tema.colorScheme.outline
        : colorDeEstado(estado, color);
    final alerta = !sinBase && estado != EstadoAlerta.normal;
    final colorDetalle = !alerta
        ? tema.colorScheme.onSurfaceVariant
        : estado == EstadoAlerta.exceso
        ? colorExceso
        : colorAdvertenciaTexto;
    final proporcion = EstadoAlerta.proporcionConsumida(
      gasto: gastado,
      limite: limite,
    );
    final detalle = sinBase
        ? 'Sin base de cálculo'
        : proporcion.isFinite
        ? formatoUso(proporcion)
        : 'Sin presupuesto';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (conInsignia) ...[
            Insignia(color: color, texto: titulo),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                NombreYValor(
                  nombre: Text(titulo, style: tema.textTheme.titleSmall),
                  valor: Text(
                    '${formatoMoneda(gastado)} / ${formatoMoneda(limite)}',
                    style: tema.textTheme.bodyMedium,
                  ),
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: sinBase ? 0 : proporcion.clamp(0.0, 1.0),
                  minHeight: 8,
                  color: colorBarra,
                  backgroundColor: colorBarra.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(4),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    if (alerta) ...[
                      Icon(Icons.warning_amber, size: 14, color: colorDetalle),
                      const SizedBox(width: 4),
                    ],
                    Flexible(
                      child: Text(
                        detalle,
                        style: tema.textTheme.bodySmall?.copyWith(
                          color: colorDetalle,
                          fontWeight: alerta ? FontWeight.w700 : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
