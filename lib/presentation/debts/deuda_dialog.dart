import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../domain/domain.dart';
import '../../registro.dart';
import '../widgets/formato.dart';

/// Crea o edita una deuda. Al crearla se indica cuánto se debe y si ese
/// dinero se acaba de recibir (se suma al efectivo).
Future<void> abrirDialogoDeuda(BuildContext context, {Deuda? deuda}) =>
    showDialog<void>(
      context: context,
      builder: (_) => _DialogoDeuda(deuda: deuda),
    );

class _DialogoDeuda extends StatefulWidget {
  const _DialogoDeuda({this.deuda});

  final Deuda? deuda;

  @override
  State<_DialogoDeuda> createState() => _DialogoDeudaState();
}

class _DialogoDeudaState extends State<_DialogoDeuda> {
  late final bool _nueva = widget.deuda == null;
  late final _nombre = TextEditingController(text: widget.deuda?.nombre);
  final _monto = TextEditingController();
  late final _diaPago = TextEditingController(
    text: widget.deuda?.diaPago == null ? '' : '${widget.deuda!.diaPago}',
  );
  late final _cuota = TextEditingController(
    text: widget.deuda?.cuotaMensual == null
        ? ''
        : montoEditable(widget.deuda!.cuotaMensual!),
  );
  late TipoAcreedor _acreedor = widget.deuda?.acreedor ?? TipoAcreedor.persona;
  late DateTime? _fechaLimite = widget.deuda?.fechaLimite;
  bool _recibido = false;
  String? _error;
  bool _guardando = false;

  @override
  void dispose() {
    _nombre.dispose();
    _monto.dispose();
    _diaPago.dispose();
    _cuota.dispose();
    super.dispose();
  }

  Future<void> _elegirFechaLimite() async {
    final hoy = DateTime.now();
    final actual = _fechaLimite ?? DateTime(hoy.year, hoy.month + 1, hoy.day);
    final elegida = await showDatePicker(
      context: context,
      initialDate: actual,
      firstDate: DateTime(2000),
      lastDate: DateTime(hoy.year + 40),
    );
    if (elegida != null && mounted) setState(() => _fechaLimite = elegida);
  }

  Future<void> _guardar() async {
    if (_guardando) return;
    final repo = context.read<DeudaRepository>();
    final navigator = Navigator.of(context);

    double? monto;
    if (_nueva) {
      monto = leerMonto(_monto.text);
      if (monto == null || redondearACentavos(monto) <= 0) {
        setState(() => _error = 'Indica cuánto debes (mayor a \$0.00).');
        return;
      }
    }
    final diaTexto = _diaPago.text.trim();
    final dia = diaTexto.isEmpty ? null : int.tryParse(diaTexto);
    if (diaTexto.isNotEmpty && dia == null) {
      setState(() => _error = 'El día de pago no es válido.');
      return;
    }
    final cuotaTexto = _cuota.text.trim();
    final cuota = cuotaTexto.isEmpty ? null : leerMonto(cuotaTexto);
    if (cuotaTexto.isNotEmpty && cuota == null) {
      setState(() => _error = 'La cuota no es un monto válido.');
      return;
    }

    setState(() => _guardando = true);
    try {
      final deuda = Deuda(
        id: widget.deuda?.id,
        nombre: _nombre.text,
        acreedor: _acreedor,
        diaPago: dia,
        cuotaMensual: cuota,
        fechaLimite: _fechaLimite,
      );
      if (_nueva) {
        await repo.crear(
          deuda,
          monto: monto!,
          recibidoEnEfectivo: _recibido,
          fecha: DateTime.now(),
        );
      } else {
        await repo.guardar(deuda);
      }
      navigator.pop();
    } on ValidacionException catch (e) {
      if (mounted) {
        setState(() {
          _guardando = false;
          _error = e.mensaje;
        });
      }
    } catch (e) {
      registrarError('Error al guardar deuda', e);
      if (mounted) {
        setState(() {
          _guardando = false;
          _error = 'No se pudo guardar la deuda.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final limite = _fechaLimite;
    return AlertDialog(
      title: Text(_nueva ? 'Nueva deuda' : 'Editar deuda'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<TipoAcreedor>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: TipoAcreedor.persona,
                icon: Icon(Icons.person_outline),
                label: Text('Persona'),
              ),
              ButtonSegment(
                value: TipoAcreedor.banco,
                icon: Icon(Icons.account_balance),
                label: Text('Banco'),
              ),
            ],
            selected: {_acreedor},
            onSelectionChanged: (s) => setState(() => _acreedor = s.first),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('campo-nombre-deuda'),
            controller: _nombre,
            autofocus: _nueva,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: '¿A quién le debes?',
              hintText: _acreedor == TipoAcreedor.banco
                  ? 'Ej. Préstamo Banco Pichincha'
                  : 'Ej. Tío Juan',
            ),
          ),
          if (_nueva) ...[
            const SizedBox(height: 12),
            TextField(
              key: const Key('campo-monto-deuda'),
              controller: _monto,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [formatoEntradaMonto],
              decoration: const InputDecoration(
                labelText: '¿Cuánto debes?',
                prefixText: '\$ ',
              ),
            ),
            const SizedBox(height: 4),
            SwitchListTile(
              key: const Key('interruptor-recibido'),
              contentPadding: EdgeInsets.zero,
              value: _recibido,
              onChanged: (v) => setState(() => _recibido = v),
              title: const Text('Recibí este dinero ahora'),
              subtitle: const Text(
                'Se suma a tu efectivo, sin contar como ingreso. Déjalo '
                'apagado si es una deuda que ya tenías.',
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text('Opcional', style: tema.textTheme.labelLarge),
          const SizedBox(height: 4),
          TextField(
            key: const Key('campo-dia-pago-deuda'),
            controller: _diaPago,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Día de pago mensual (1 a 31)',
              helperText: 'Te avisamos 3 días antes.',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _cuota,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [formatoEntradaMonto],
            decoration: const InputDecoration(
              labelText: 'Cuota mensual',
              prefixText: '\$ ',
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('boton-fecha-limite'),
                  onPressed: _elegirFechaLimite,
                  icon: const Icon(Icons.event),
                  label: Text(
                    limite == null
                        ? 'Fecha máxima de pago'
                        : 'Pagar hasta: ${fechaCorta(context, limite)}',
                  ),
                ),
              ),
              if (limite != null)
                IconButton(
                  tooltip: 'Quitar fecha máxima',
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() => _fechaLimite = null),
                ),
            ],
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _error!,
                style: TextStyle(color: tema.colorScheme.error),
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
