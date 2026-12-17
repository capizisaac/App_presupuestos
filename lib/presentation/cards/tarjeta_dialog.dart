import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../domain/domain.dart';
import '../../registro.dart';
import '../widgets/formato.dart';

/// Colores disponibles para una tarjeta (sin rojo ni ámbar: son de alerta).
const coloresTarjeta = <String>[
  '#4F46E5',
  '#2563EB',
  '#0891B2',
  '#0F766E',
  '#9333EA',
  '#64748B',
];

/// Crea o edita una tarjeta de crédito.
Future<void> abrirDialogoTarjeta(
  BuildContext context, {
  TarjetaCredito? tarjeta,
}) => showDialog<void>(
  context: context,
  builder: (_) => _DialogoTarjeta(tarjeta: tarjeta),
);

class _DialogoTarjeta extends StatefulWidget {
  const _DialogoTarjeta({this.tarjeta});

  final TarjetaCredito? tarjeta;

  @override
  State<_DialogoTarjeta> createState() => _DialogoTarjetaState();
}

class _DialogoTarjetaState extends State<_DialogoTarjeta> {
  late final _nombre = TextEditingController(text: widget.tarjeta?.nombre);
  late final _cupo = TextEditingController(
    text: widget.tarjeta?.cupoTotal == null
        ? ''
        : montoEditable(widget.tarjeta!.cupoTotal!),
  );
  late final _corte = TextEditingController(
    text: widget.tarjeta == null ? '' : '${widget.tarjeta!.diaCorte}',
  );
  late final _pago = TextEditingController(
    text: widget.tarjeta == null ? '' : '${widget.tarjeta!.diaPago}',
  );
  late String _color = widget.tarjeta?.colorHex ?? coloresTarjeta.first;
  String? _error;
  bool _guardando = false;

  @override
  void dispose() {
    _nombre.dispose();
    _cupo.dispose();
    _corte.dispose();
    _pago.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (_guardando) return;
    final repo = context.read<TarjetaCreditoRepository>();
    final navigator = Navigator.of(context);
    final cupoTexto = _cupo.text.trim();
    final cupo = cupoTexto.isEmpty ? null : leerMonto(cupoTexto);
    final corte = int.tryParse(_corte.text.trim());
    final pago = int.tryParse(_pago.text.trim());
    if (cupoTexto.isNotEmpty && cupo == null) {
      setState(() => _error = 'El cupo no es un monto válido.');
      return;
    }
    if (corte == null || pago == null) {
      setState(() => _error = 'Indica el día de corte y el día de pago.');
      return;
    }
    setState(() => _guardando = true);
    try {
      final base = widget.tarjeta;
      await repo.guardar(
        TarjetaCredito(
          id: base?.id,
          nombre: _nombre.text,
          cupoTotal: cupo,
          diaCorte: corte,
          diaPago: pago,
          colorHex: _color,
        ),
      );
      navigator.pop();
    } on ValidacionException catch (e) {
      if (mounted) {
        setState(() {
          _guardando = false;
          _error = e.mensaje;
        });
      }
    } catch (e) {
      registrarError('Error al guardar tarjeta', e);
      if (mounted) {
        setState(() {
          _guardando = false;
          _error = 'No se pudo guardar la tarjeta.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    InputDecoration deco(String etiqueta, {String? prefijo}) =>
        InputDecoration(labelText: etiqueta, prefixText: prefijo);
    return AlertDialog(
      title: Text(widget.tarjeta == null ? 'Nueva tarjeta' : 'Editar tarjeta'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('campo-nombre-tarjeta'),
            controller: _nombre,
            autofocus: widget.tarjeta == null,
            textCapitalization: TextCapitalization.words,
            decoration: deco('Nombre (ej. Visa Pichincha)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _cupo,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [formatoEntradaMonto],
            decoration: deco('Cupo (opcional)', prefijo: '\$ '),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _corte,
            keyboardType: TextInputType.number,
            decoration: deco('Día de corte (1 a 31)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _pago,
            keyboardType: TextInputType.number,
            decoration: deco('Día de pago (1 a 31)'),
          ),
          const SizedBox(height: 16),
          Text('Color', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final hex in coloresTarjeta)
                Semantics(
                  button: true,
                  selected: hex == _color,
                  label: 'Color $hex',
                  child: GestureDetector(
                    onTap: () => setState(() => _color = hex),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Color(
                          int.parse('FF${hex.substring(1)}', radix: 16),
                        ),
                        shape: BoxShape.circle,
                        border: hex == _color
                            ? Border.all(color: Colors.black87, width: 3)
                            : null,
                      ),
                      child: hex == _color
                          ? const Icon(Icons.check, color: Colors.white)
                          : null,
                    ),
                  ),
                ),
            ],
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _guardando ? null : _guardar,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
