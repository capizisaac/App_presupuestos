import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../domain/domain.dart';
import '../controllers/presupuesto_controller.dart';
import '../theme/tema.dart';
import '../widgets/destello_verde.dart';
import '../widgets/formato.dart';
import '../../registro.dart';
import '../categories/categoria_dialog.dart';
import 'plantilla_dialog.dart';
import 'selector_deuda.dart';
import 'selector_tarjeta.dart';

/// Formulario de ingreso/gasto, compartido por la pantalla de registro y el
/// modal de edición rápida (cuando recibe [inicial]).
class FormularioMovimiento extends StatefulWidget {
  const FormularioMovimiento({
    super.key,
    this.inicial,
    this.tipoInicial,
    this.tarjetaInicial,
    this.deudaInicial,
    required this.alGuardar,
  });

  final Transaccion? inicial;

  /// Tipo con el que se abre un formulario nuevo (p. ej. pago de tarjeta).
  final TipoTransaccion? tipoInicial;

  /// Tarjeta preseleccionada en un formulario nuevo.
  final int? tarjetaInicial;

  /// Deuda preseleccionada en un formulario nuevo (abono o aumento).
  final int? deudaInicial;

  /// Se llama tras persistir, justo después de lanzar el destello verde.
  final VoidCallback alGuardar;

  @override
  State<FormularioMovimiento> createState() => _FormularioMovimientoState();
}

/// Valor del selector de categoría que abre "Nueva categoría" (los ids
/// reales de SQLite siempre son positivos).
const _opcionNuevaCategoria = -1;

class _FormularioMovimientoState extends State<FormularioMovimiento> {
  late TipoTransaccion _tipo =
      widget.inicial?.tipo ?? widget.tipoInicial ?? TipoTransaccion.gasto;
  late MetodoPago _metodo = widget.inicial?.metodoPago ?? MetodoPago.efectivo;
  late int? _tarjetaId = widget.inicial?.tarjetaId ?? widget.tarjetaInicial;
  late int? _deudaId = widget.inicial?.deudaId ?? widget.deudaInicial;
  late bool _diferido = widget.inicial?.esDiferido ?? false;
  late int? _cuotas = widget.inicial?.esDiferido ?? false
      ? widget.inicial!.totalCuotas
      : 3;

  /// Si el monto digitado es el total de la compra (o el valor de cada cuota).
  bool _montoEsTotal = true;

  /// Mientras se carga la compra completa de una cuota que se está editando.
  bool _cargandoGrupo = false;
  late int? _categoriaId = widget.inicial?.categoriaId;

  /// Cambia para que el selector de categoría vuelva a leer su valor.
  int _versionCategoria = 0;
  late int? _plantillaId = widget.inicial?.plantillaId;

  /// `null` = "ahora" (se toma al momento de guardar).
  late DateTime? _fecha = widget.inicial?.fecha;

  late final _monto = TextEditingController(
    text: widget.inicial == null ? '' : montoEditable(widget.inicial!.monto),
  );
  late final _descripcion = TextEditingController(
    text: widget.inicial?.descripcion,
  );
  late final _cuotasTexto = TextEditingController(text: '${_cuotas ?? ''}');
  final _focoMonto = FocusNode();
  String? _errorMonto;
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    final inicial = widget.inicial;
    if (inicial != null && inicial.esDiferido && inicial.esConTarjeta) {
      _cargarCompraCompleta(inicial);
    }
  }

  /// Al editar una cuota se edita la compra completa: total, cuotas y fecha.
  Future<void> _cargarCompraCompleta(Transaccion cuota) async {
    final repo = context.read<TransaccionRepository>();
    setState(() => _cargandoGrupo = true);
    try {
      final grupo = await repo.obtenerGrupo(cuota.grupoDiferidoId!);
      final ordenadas = PlanDiferido.ordenarGrupo(grupo);
      final plan = PlanDiferido.desdeGrupo(ordenadas);
      if (!mounted) return;
      setState(() {
        _monto.text = montoEditable(plan.montoTotal);
        _cuotas = plan.cuotas;
        _cuotasTexto.text = '${plan.cuotas}';
        _fecha = ordenadas.first.fecha;
        _montoEsTotal = true;
      });
    } catch (e) {
      registrarError('No se pudo leer la compra diferida', e);
      // Si el grupo no se puede leer, se edita solo el valor de la cuota.
      if (mounted) setState(() => _montoEsTotal = false);
    } finally {
      if (mounted) setState(() => _cargandoGrupo = false);
    }
  }

  @override
  void dispose() {
    _cuotasTexto.dispose();
    _monto.dispose();
    _descripcion.dispose();
    _focoMonto.dispose();
    super.dispose();
  }

  void _usarPlantilla(PlantillaGasto? p) {
    final anterior = context
        .read<PresupuestoController>()
        .plantillas
        .where((otra) => otra.id == _plantillaId)
        .firstOrNull;
    final descripcionAutomatica = _descripcion.text == anterior?.nombre;
    setState(() {
      _plantillaId = p?.id;
      if (p != null) {
        _categoriaId = p.categoriaId;
        // No pisa una descripción escrita por el usuario.
        if (_descripcion.text.isEmpty || descripcionAutomatica) {
          _descripcion.text = p.nombre;
        }
      } else {
        // Deshace solo lo que la plantilla había autocompletado.
        if (descripcionAutomatica) _descripcion.clear();
        if (_categoriaId == anterior?.categoriaId) _categoriaId = null;
      }
    });
    if (p != null) _focoMonto.requestFocus();
  }

  /// Crea una categoría sin salir del formulario y la deja elegida.
  Future<void> _nuevaCategoria() async {
    final creada = await abrirDialogoCategoria(context);
    if (!mounted) return;
    setState(() {
      if (creada != null) _categoriaId = creada.id;
      // Al cancelar, el selector vuelve a la categoría que tenía.
      _versionCategoria++;
    });
  }

  Future<void> _elegirFecha() async {
    final actual = _fecha ?? DateTime.now();
    final hoy = DateTime.now();
    final dia = await showDatePicker(
      context: context,
      initialDate: actual,
      firstDate: DateTime(2000),
      lastDate: actual.isAfter(hoy) ? actual : hoy,
    );
    if (dia == null || !mounted) return;
    final hora = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(actual),
    );
    if (!mounted) return;
    setState(() {
      _fecha = DateTime(
        dia.year,
        dia.month,
        dia.day,
        hora?.hour ?? actual.hour,
        hora?.minute ?? actual.minute,
      );
    });
  }

  void _elegirTipo(TipoTransaccion tipo) {
    final control = context.read<PresupuestoController>();
    final tarjetas = control.tarjetas;
    setState(() {
      _tipo = tipo;
      if (tipo.esDeDeuda && control.deuda(_deudaId) == null) {
        // Sugiere la primera deuda que aún tiene saldo.
        _deudaId =
            control.deudas
                .where((d) => control.saldos.saldoDeDeuda(d.id) > 0)
                .firstOrNull
                ?.id ??
            control.deudas.firstOrNull?.id;
      }
      final usaTarjeta =
          tipo == TipoTransaccion.pagoTarjeta ||
          (tipo == TipoTransaccion.gasto &&
              _metodo == MetodoPago.tarjetaCredito);
      if (usaTarjeta && _tarjetaId == null && tarjetas.isNotEmpty) {
        _tarjetaId = tarjetas.first.id;
      }
      _errorMonto = null;
    });
  }

  void _elegirMetodo(MetodoPago metodo) {
    final tarjetas = context.read<PresupuestoController>().tarjetas;
    setState(() {
      _metodo = metodo;
      if (metodo == MetodoPago.tarjetaCredito &&
          _tarjetaId == null &&
          tarjetas.isNotEmpty) {
        _tarjetaId = tarjetas.first.id;
      }
    });
  }

  void _cambiarCuotas(int? cuotas) => setState(() {
    _cuotas = cuotas;
    _cuotasTexto.text = cuotas == null ? '' : '$cuotas';
  });

  PlanDiferido? _plan() {
    final monto = leerMonto(_monto.text);
    final n = _cuotas;
    if (monto == null ||
        n == null ||
        n < PlanDiferido.minimoCuotas ||
        n > Transaccion.maximoCuotas ||
        redondearACentavos(monto) <= 0) {
      return null;
    }
    try {
      return _montoEsTotal
          ? PlanDiferido.desdeTotal(montoTotal: monto, cuotas: n)
          : PlanDiferido.desdeCuota(cuotaMensual: monto, cuotas: n);
    } on ValidacionException {
      return null;
    }
  }

  /// Deuda que todavía se puede pagar; al editar un pago, su propio monto
  /// vuelve a estar disponible.
  double _deudaPagable(PresupuestoController control) {
    final inicial = widget.inicial;
    var deuda = control.saldos.deudaDe(_tarjetaId);
    if (inicial != null &&
        inicial.esPagoTarjeta &&
        inicial.tarjetaId == _tarjetaId) {
      deuda += inicial.monto;
    }
    return redondearACentavos(deuda);
  }

  /// Saldo de la deuda que todavía se puede abonar; al editar un abono, su
  /// propio monto vuelve a estar disponible.
  double _saldoAbonable(PresupuestoController control) {
    final inicial = widget.inicial;
    var saldo = control.saldos.saldoDeDeuda(_deudaId);
    if (inicial != null &&
        inicial.esAbonoDeuda &&
        inicial.deudaId == _deudaId) {
      saldo += inicial.monto;
    }
    return redondearACentavos(saldo);
  }

  Future<void> _guardar() async {
    if (_guardando || _cargandoGrupo) return;
    final monto = leerMonto(_monto.text);
    if (monto == null || redondearACentavos(monto) <= 0) {
      setState(() => _errorMonto = 'Ingresa un monto mayor a \$0.00');
      return;
    }
    final repo = context.read<TransaccionRepository>();
    final control = context.read<PresupuestoController>();
    final mensajero = ScaffoldMessenger.of(context);
    final inicial = widget.inicial;
    final fecha = _fecha ?? DateTime.now();
    final esGasto = _tipo == TipoTransaccion.gasto;
    final esPago = _tipo == TipoTransaccion.pagoTarjeta;
    final conTarjeta =
        esGasto &&
        _metodo == MetodoPago.tarjetaCredito &&
        control.tarjetas.isNotEmpty;
    final tarjetaValida = control.tarjetas.any((t) => t.id == _tarjetaId);

    if ((esPago || conTarjeta) && !tarjetaValida) {
      mensajero.showSnackBar(
        const SnackBar(content: Text('Elige una tarjeta de crédito.')),
      );
      return;
    }
    if (_tipo.esDeDeuda && control.deuda(_deudaId) == null) {
      mensajero.showSnackBar(const SnackBar(content: Text('Elige una deuda.')));
      return;
    }
    if (_tipo == TipoTransaccion.abonoDeuda) {
      final saldo = _saldoAbonable(control);
      if (saldo <= 0) {
        setState(() => _errorMonto = 'Esta deuda ya está pagada.');
        return;
      }
      if (redondearACentavos(monto) > saldo) {
        setState(
          () => _errorMonto =
              'No puedes abonar más de lo que debes (${formatoMoneda(saldo)}).',
        );
        return;
      }
    }
    if (esPago) {
      final deuda = _deudaPagable(control);
      if (deuda <= 0) {
        setState(() => _errorMonto = 'Esta tarjeta no tiene deuda por pagar.');
        return;
      }
      if (redondearACentavos(monto) > deuda) {
        setState(
          () => _errorMonto =
              'No puedes pagar más de lo que debes (${formatoMoneda(deuda)}).',
        );
        return;
      }
    }
    PlanDiferido? plan;
    if (conTarjeta && _diferido) {
      plan = _plan();
      if (plan == null) {
        setState(() => _errorMonto = 'Revisa el monto y las cuotas (2 a 60).');
        return;
      }
    }

    final categoriaId =
        esGasto && control.categorias.any((c) => c.id == _categoriaId)
        ? _categoriaId
        : null;
    final plantillaId =
        esGasto && control.plantillas.any((p) => p.id == _plantillaId)
        ? _plantillaId
        : null;

    setState(() => _guardando = true);
    try {
      if (plan != null) {
        await repo.reemplazar(
          anterior: inicial,
          nuevas: plan.generar(
            fecha: fecha,
            tarjetaId: _tarjetaId!,
            categoriaId: categoriaId,
            descripcion: _descripcion.text,
            plantillaId: plantillaId,
            grupoDiferidoId: inicial?.grupoDiferidoId,
          ),
        );
      } else {
        final id = (inicial?.esDiferido ?? false) ? null : inicial?.id;
        final t = switch (_tipo) {
          TipoTransaccion.ingreso => Transaccion.ingreso(
            id: id,
            monto: monto,
            fecha: fecha,
            descripcion: _descripcion.text,
          ),
          TipoTransaccion.pagoTarjeta => Transaccion.pagoTarjeta(
            id: id,
            monto: monto,
            fecha: fecha,
            tarjetaId: _tarjetaId!,
            descripcion: _descripcion.text,
          ),
          TipoTransaccion.prestamoRecibido ||
          TipoTransaccion.cargoDeuda ||
          TipoTransaccion.abonoDeuda => Transaccion.deDeuda(
            id: id,
            tipo: _tipo,
            monto: monto,
            fecha: fecha,
            deudaId: _deudaId!,
            descripcion: _descripcion.text,
          ),
          TipoTransaccion.gasto => Transaccion.gasto(
            id: id,
            monto: monto,
            fecha: fecha,
            categoriaId: categoriaId,
            descripcion: _descripcion.text,
            plantillaId: plantillaId,
            metodoPago: conTarjeta
                ? MetodoPago.tarjetaCredito
                : MetodoPago.efectivo,
            tarjetaId: conTarjeta ? _tarjetaId : null,
          ),
        };
        if (inicial != null && inicial.esDiferido) {
          // Deja de ser una cuota: se reemplaza la compra completa.
          await repo.reemplazar(anterior: inicial, nuevas: [t]);
        } else {
          await repo.guardar(t);
        }
      }
      if (!mounted) return;
      FocusScope.of(context).unfocus();
      destelloVerde(context);
      widget.alGuardar();
    } on ValidacionException catch (e) {
      if (mounted) setState(() => _guardando = false);
      mensajero.showSnackBar(SnackBar(content: Text(e.mensaje)));
    } catch (e) {
      registrarError('Error al guardar', e);
      if (mounted) setState(() => _guardando = false);
      mensajero.showSnackBar(
        const SnackBar(content: Text('No se pudo guardar el movimiento.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final control = context.watch<PresupuestoController>();
    final tema = Theme.of(context);
    final esGasto = _tipo == TipoTransaccion.gasto;
    final esPago = _tipo == TipoTransaccion.pagoTarjeta;
    final hayTarjetas = control.tarjetas.isNotEmpty;
    final conTarjeta =
        esGasto && hayTarjetas && _metodo == MetodoPago.tarjetaCredito;
    final diferido = conTarjeta && _diferido;
    final fecha = _fecha;
    final mostrarPago = hayTarjetas || (widget.inicial?.esPagoTarjeta ?? false);
    final esAbono = _tipo == TipoTransaccion.abonoDeuda;
    final esAumento = _tipo.aumentaDeuda;
    final mostrarAbono =
        control.deudas.isNotEmpty || (widget.inicial?.esAbonoDeuda ?? false);
    final plan = diferido ? _plan() : null;
    final deuda = esPago ? _deudaPagable(control) : 0.0;
    final saldoDeuda = esAbono ? _saldoAbonable(control) : 0.0;
    final cuotaDeuda = esAbono ? control.deuda(_deudaId)?.cuotaMensual : null;
    // Al abonar solo se ofrecen las deudas con saldo (y la del abono editado).
    final deudasElegibles = [
      for (final d in control.deudas)
        if (!esAbono ||
            control.saldos.saldoDeDeuda(d.id) > 0 ||
            d.id == _deudaId)
          d,
    ];
    final cuotasInvalidas =
        _cuotasTexto.text.isNotEmpty &&
        (_cuotas == null ||
            _cuotas! < PlanDiferido.minimoCuotas ||
            _cuotas! > Transaccion.maximoCuotas);

    final etiquetaMonto = esPago
        ? 'Monto a pagar'
        : esAbono
        ? 'Monto del abono'
        : esAumento
        ? 'Monto que aumenta la deuda'
        : diferido
        ? (_montoEsTotal ? 'Monto total de la compra' : 'Valor de cada cuota')
        : 'Monto';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (esAumento) ...[
          Text('Aumento de deuda', style: tema.textTheme.titleMedium),
          const SizedBox(height: 12),
          SelectorDeuda(
            deudas: control.deudas,
            seleccionada: _deudaId,
            alElegir: (d) => setState(() => _deudaId = d.id),
          ),
          const SizedBox(height: 16),
          Text('¿Recibiste este dinero?', style: tema.textTheme.labelLarge),
          const SizedBox(height: 8),
          SegmentedButton<TipoTransaccion>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: TipoTransaccion.prestamoRecibido,
                label: Text('Sí, en efectivo'),
              ),
              ButtonSegment(
                value: TipoTransaccion.cargoDeuda,
                label: Text('No'),
              ),
            ],
            selected: {_tipo},
            onSelectionChanged: (s) => setState(() => _tipo = s.first),
          ),
          const SizedBox(height: 6),
          Text(
            _tipo == TipoTransaccion.prestamoRecibido
                ? 'Se suma a tu efectivo, pero no cuenta como ingreso: '
                      'hay que devolverlo.'
                : 'Solo sube la deuda (por ejemplo, intereses o una deuda '
                      'que ya tenías).',
            style: tema.textTheme.bodySmall,
          ),
        ] else
          SegmentedButton<TipoTransaccion>(
            showSelectedIcon: !mostrarPago && !mostrarAbono,
            segments: [
              const ButtonSegment(
                value: TipoTransaccion.gasto,
                label: Text('Gasto'),
              ),
              const ButtonSegment(
                value: TipoTransaccion.ingreso,
                label: Text('Ingreso'),
              ),
              if (mostrarPago)
                const ButtonSegment(
                  value: TipoTransaccion.pagoTarjeta,
                  label: Text('Pago TC'),
                ),
              if (mostrarAbono)
                const ButtonSegment(
                  value: TipoTransaccion.abonoDeuda,
                  label: Text('Abono'),
                ),
            ],
            selected: {_tipo},
            onSelectionChanged: (s) => _elegirTipo(s.first),
          ),
        // Explica por qué no salen "Pago TC" o "Abono" en este teléfono.
        if (!esAumento &&
            widget.inicial == null &&
            (!mostrarPago || !mostrarAbono)) ...[
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline,
                size: 16,
                color: tema.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  textoOpcionesFaltantes(
                    sinTarjetas: !mostrarPago,
                    sinDeudas: !mostrarAbono,
                  ),
                  key: const Key('ayuda-opciones'),
                  style: tema.textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ],
        if (esGasto) ...[
          const SizedBox(height: 16),
          Text('Plantillas', style: tema.textTheme.labelLarge),
          Wrap(
            spacing: 8,
            children: [
              for (final p in control.plantillas)
                GestureDetector(
                  onLongPress: () =>
                      abrirDialogoPlantilla(context, plantilla: p),
                  child: ChoiceChip(
                    label: Text(p.nombre),
                    selected: p.id == _plantillaId,
                    onSelected: (si) => _usarPlantilla(si ? p : null),
                  ),
                ),
              ActionChip(
                avatar: const Icon(Icons.add, size: 18),
                label: const Text('Nueva'),
                onPressed: () => abrirDialogoPlantilla(context),
              ),
            ],
          ),
          if (control.plantillas.isNotEmpty)
            Text(
              'Mantén presionada una plantilla para editarla.',
              style: tema.textTheme.bodySmall,
            ),
        ],
        if (esGasto && hayTarjetas) ...[
          const SizedBox(height: 16),
          SegmentedButton<MetodoPago>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: MetodoPago.efectivo,
                label: Text('Efectivo'),
              ),
              ButtonSegment(
                value: MetodoPago.tarjetaCredito,
                label: Text('Tarjeta de crédito'),
              ),
            ],
            selected: {_metodo},
            onSelectionChanged: (s) => _elegirMetodo(s.first),
          ),
        ],
        if (conTarjeta) ...[
          const SizedBox(height: 12),
          SelectorTarjeta(
            tarjetas: control.tarjetas,
            seleccionada: _tarjetaId,
            alElegir: (t) => setState(() => _tarjetaId = t.id),
          ),
          const SizedBox(height: 12),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('Corriente')),
              ButtonSegment(value: true, label: Text('Diferido')),
            ],
            selected: {_diferido},
            onSelectionChanged: (s) => setState(() => _diferido = s.first),
          ),
        ],
        if (diferido) ...[
          const SizedBox(height: 12),
          Text('Número de cuotas', style: tema.textTheme.labelLarge),
          Wrap(
            spacing: 8,
            children: [
              for (final n in const [3, 6, 12, 24])
                ChoiceChip(
                  label: Text('$n'),
                  selected: _cuotas == n,
                  onSelected: (_) => _cambiarCuotas(n),
                ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('campo-cuotas'),
            controller: _cuotasTexto,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(2),
            ],
            decoration: InputDecoration(
              labelText: 'Cuotas (2 a 60)',
              errorText: cuotasInvalidas ? 'Indica de 2 a 60 cuotas.' : null,
            ),
            onChanged: (v) => setState(() => _cuotas = int.tryParse(v)),
          ),
          const SizedBox(height: 8),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: true, label: Text('Monto total')),
              ButtonSegment(value: false, label: Text('Valor de cuota')),
            ],
            selected: {_montoEsTotal},
            onSelectionChanged: (s) => setState(() => _montoEsTotal = s.first),
          ),
        ],
        if (esPago) ...[
          const SizedBox(height: 16),
          SelectorTarjeta(
            tarjetas: control.tarjetas,
            seleccionada: _tarjetaId,
            alElegir: (t) => setState(() {
              _tarjetaId = t.id;
              _errorMonto = null;
            }),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                deuda > 0
                    ? 'Debes ${formatoMoneda(deuda)}'
                    : 'Sin deuda pendiente',
                style: tema.textTheme.titleSmall,
              ),
              if (deuda > 0)
                ActionChip(
                  label: const Text('Pagar todo'),
                  onPressed: () => setState(() {
                    _monto.text = montoEditable(deuda);
                    _errorMonto = null;
                  }),
                ),
            ],
          ),
        ],
        if (esAbono) ...[
          const SizedBox(height: 16),
          SelectorDeuda(
            deudas: deudasElegibles,
            seleccionada: _deudaId,
            alElegir: (d) => setState(() {
              _deudaId = d.id;
              _errorMonto = null;
            }),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                saldoDeuda > 0
                    ? 'Debes ${formatoMoneda(saldoDeuda)}'
                    : 'Sin saldo pendiente',
                key: const Key('saldo-deuda-formulario'),
                style: tema.textTheme.titleSmall,
              ),
              if (cuotaDeuda != null && saldoDeuda > 0)
                ActionChip(
                  label: Text(
                    'Cuota ${formatoMoneda(cuotaDeuda < saldoDeuda ? cuotaDeuda : saldoDeuda)}',
                  ),
                  onPressed: () => setState(() {
                    _monto.text = montoEditable(
                      cuotaDeuda < saldoDeuda ? cuotaDeuda : saldoDeuda,
                    );
                    _errorMonto = null;
                  }),
                ),
              if (saldoDeuda > 0)
                ActionChip(
                  label: const Text('Pagar todo'),
                  onPressed: () => setState(() {
                    _monto.text = montoEditable(saldoDeuda);
                    _errorMonto = null;
                  }),
                ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        TextField(
          key: const Key('campo-monto'),
          controller: _monto,
          focusNode: _focoMonto,
          autofocus: widget.inicial == null,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [formatoEntradaMonto],
          style: tema.textTheme.headlineMedium?.copyWith(
            color: colorMarca,
            fontWeight: FontWeight.w800,
          ),
          decoration: InputDecoration(
            labelText: etiquetaMonto,
            prefixText: '\$ ',
            errorText: _errorMonto,
          ),
          onChanged: (_) => setState(() => _errorMonto = null),
          onSubmitted: (_) => _guardar(),
        ),
        if (diferido && plan != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '${plan.cuotas} cuotas de ${formatoMoneda(plan.cuotaMensual)} · '
              'Total ${formatoMoneda(plan.montoTotal)} '
              '(sin intereses calculados por la app)',
              key: const Key('vista-previa-diferido'),
              style: tema.textTheme.bodyMedium,
            ),
          ),
        if (esGasto) ...[
          const SizedBox(height: 12),
          DropdownButtonFormField<int?>(
            // La key fuerza a refrescar el valor al elegir una plantilla.
            key: ValueKey((
              _plantillaId,
              control.categorias.length,
              _versionCategoria,
            )),
            initialValue: control.categorias.any((c) => c.id == _categoriaId)
                ? _categoriaId
                : null,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Categoría'),
            items: [
              const DropdownMenuItem(child: Text('Sin categoría')),
              for (final c in control.categorias)
                DropdownMenuItem(value: c.id, child: Text(c.nombre)),
              const DropdownMenuItem(
                value: _opcionNuevaCategoria,
                child: Row(
                  children: [
                    Icon(Icons.add, size: 20, color: colorMarca),
                    SizedBox(width: 8),
                    Text(
                      'Nueva categoría',
                      style: TextStyle(
                        color: colorMarca,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            onChanged: (v) {
              if (v == _opcionNuevaCategoria) {
                _nuevaCategoria();
              } else {
                _categoriaId = v;
              }
            },
          ),
        ],
        const SizedBox(height: 12),
        TextField(
          controller: _descripcion,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Descripción (opcional)',
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _elegirFecha,
          icon: const Icon(Icons.event),
          label: Text(
            fecha == null ? 'Ahora' : formatoFechaHora(context, fecha),
          ),
        ),
        if (diferido)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Fecha de compra: la cuota 1 se carga ese día y las demás '
              'una por mes.',
              style: tema.textTheme.bodySmall,
            ),
          ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: (_guardando || _cargandoGrupo) ? null : _guardar,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

/// Ayuda bajo el tipo de movimiento cuando faltan tarjetas o deudas: dice
/// dónde agregarlas para que aparezcan sus opciones.
String textoOpcionesFaltantes({
  required bool sinTarjetas,
  required bool sinDeudas,
}) {
  if (sinTarjetas && sinDeudas) {
    return 'Para pagar con tarjeta de crédito o abonar a una deuda, primero '
        'agrégalas en el Inicio, con los íconos de arriba.';
  }
  if (sinTarjetas) {
    return 'Para pagar con tarjeta de crédito, primero agrega tu tarjeta en '
        'el Inicio, con el ícono de tarjeta de arriba.';
  }
  return 'Para abonar a una deuda, primero agrégala en el Inicio, con el '
      'ícono de Deudas de arriba.';
}
