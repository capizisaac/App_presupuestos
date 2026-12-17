import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../domain/domain.dart';
import '../cards/tarjetas_screen.dart';
import '../categories/categories_screen.dart';
import '../controllers/presupuesto_controller.dart';
import '../debts/deudas_screen.dart';
import '../history/history_screen.dart';
import '../theme/tema.dart';
import '../transaction_form/transaction_form_screen.dart';
import '../widgets/barra_progreso.dart';
import '../widgets/diseno.dart';
import '../widgets/movimiento_tile.dart';

/// Pantalla 1: balance neto, barras de gasto y últimos movimientos.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  void _abrir(BuildContext context, Widget pantalla) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => pantalla));

  @override
  Widget build(BuildContext context) {
    final control = context.watch<PresupuestoController>();
    final resumen = control.resumen;

    return Scaffold(
      appBar: AppBar(
        title: const TituloBarra('Mis finanzas'),
        actions: [
          IconButton(
            tooltip: 'Deudas',
            icon: const Icon(Icons.request_quote_outlined),
            onPressed: () => _abrir(context, const DeudasScreen()),
          ),
          IconButton(
            tooltip: 'Tarjetas de crédito',
            icon: const Icon(Icons.credit_card),
            onPressed: () => _abrir(context, const TarjetasScreen()),
          ),
          IconButton(
            tooltip: 'Categorías y presupuesto',
            icon: const Icon(Icons.tune),
            onPressed: () => _abrir(context, const CategoriesScreen()),
          ),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: FloatingActionButton(
        shape: const CircleBorder(),
        tooltip: 'Registrar movimiento',
        onPressed: () => _abrir(context, const TransactionFormScreen()),
        child: const Icon(Icons.add, size: 32),
      ),
      body: resumen == null
          ? Center(
              child: control.error == null
                  ? const SizedBox.shrink()
                  : const Text('No se pudieron leer los datos locales.'),
            )
          : Contenido(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                children: _contenido(context, control, resumen),
              ),
            ),
    );
  }

  List<Widget> _contenido(
    BuildContext context,
    PresupuestoController control,
    ResumenPresupuesto resumen,
  ) {
    final tema = Theme.of(context);
    final titulo = tema.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w700,
    );
    final sinBase = resumen.baseCalculo <= 0;
    void irACategorias() => _abrir(context, const CategoriesScreen());
    void irAHistorial() => _abrir(context, const HistoryScreen());

    Widget tarjeta(List<Widget> hijos) => Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: hijos,
        ),
      ),
    );

    return [
      _CabeceraBalance(
        resumen: resumen,
        saldos: control.saldos,
        hayTarjetas: control.tarjetas.isNotEmpty,
        hayDeudas: control.deudas.isNotEmpty,
        alTocarDeuda: () => _abrir(context, const TarjetasScreen()),
        alTocarDeudas: () => _abrir(context, const DeudasScreen()),
      ),
      for (final aviso in control.avisosDeuda)
        _AvisoDeuda(
          aviso: aviso,
          alAbonar: () => _abrir(
            context,
            TransactionFormScreen(
              tipoInicial: TipoTransaccion.abonoDeuda,
              deudaInicial: aviso.deuda,
            ),
          ),
        ),
      for (final aviso in control.avisosPago)
        _AvisoPagoTarjeta(
          aviso: aviso,
          alPagar: () => _abrir(
            context,
            TransactionFormScreen(
              tipoInicial: TipoTransaccion.pagoTarjeta,
              tarjetaInicial: aviso.tarjeta,
            ),
          ),
        ),
      if (!sinBase && resumen.estadoTotal.esExceso)
        _Aviso(
          titulo: 'Superaste tu gasto total',
          detalle:
              '${formatoMoneda(resumen.gastosTotales - resumen.baseCalculo)} '
              'por encima de tu base del mes',
        ),
      if (!sinBase)
        for (final e in resumen.categoriasEnExceso)
          _Aviso(
            titulo: '${e.categoria.nombre} excedió su límite',
            detalle: '${formatoMoneda(e.excedente)} por encima del tope',
          ),
      if (sinBase)
        Card(
          child: ListTile(
            leading: const Icon(Icons.info_outline, color: colorMarca),
            title: const Text('Define tu ingreso proyectado'),
            subtitle: const Text(
              'Así las barras tendrán referencia desde el día 1.',
            ),
            onTap: irACategorias,
          ),
        ),
      tarjeta([
        BarraProgreso(
          titulo: 'Gasto total',
          gastado: resumen.gastosTotales,
          limite: resumen.baseCalculo,
          estado: resumen.estadoTotal,
          sinBase: sinBase,
        ),
        if (!sinBase && resumen.usaProyeccion)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Calculado sobre tu ingreso proyectado.',
              style: tema.textTheme.bodySmall,
            ),
          ),
      ]),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
        child: Text('Por categoría', style: titulo),
      ),
      tarjeta([
        if (resumen.categorias.isEmpty)
          TextButton(
            onPressed: irACategorias,
            child: const Text('Crear mis categorías'),
          ),
        for (final e in resumen.categorias)
          BarraProgreso(
            key: ValueKey('barra-${e.categoria.id}'),
            titulo: e.categoria.nombre,
            gastado: e.gastado,
            limite: e.limite,
            estado: e.estado,
            sinBase: sinBase,
            color: colorCategoria(e.categoria.id),
            conInsignia: true,
          ),
        if (resumen.gastoSinCategoria > 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              'Sin categoría: ${formatoMoneda(resumen.gastoSinCategoria)}',
            ),
          ),
      ]),
      InkWell(
        onTap: irAHistorial,
        child: Padding(
          padding: const EdgeInsets.only(left: 4),
          child: NombreYValor(
            nombre: Text('Últimos movimientos', style: titulo),
            valor: TextButton(
              onPressed: irAHistorial,
              child: const Text('Ver todos'),
            ),
          ),
        ),
      ),
      Card(
        child: Column(
          children: [
            if (control.recientes.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text('Aún no hay movimientos.'),
              ),
            for (final t in control.recientes)
              MovimientoTile(
                key: ValueKey(t.id),
                movimiento: t,
                categoria: control.nombreCategoria(t.categoriaId),
              ),
          ],
        ),
      ),
    ];
  }
}

class _Aviso extends StatelessWidget {
  const _Aviso({required this.titulo, required this.detalle});

  final String titulo;
  final String detalle;

  @override
  Widget build(BuildContext context) => Card(
    color: const Color(0xFFFFE4EA),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          const Icon(Icons.warning_amber, color: colorExceso),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo, style: Theme.of(context).textTheme.titleSmall),
                Text(detalle, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _AvisoPagoTarjeta extends StatelessWidget {
  const _AvisoPagoTarjeta({required this.aviso, required this.alPagar});

  final AvisoPago aviso;
  final VoidCallback alPagar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final cuando = switch (aviso.diasRestantes) {
      <= 0 => 'vence hoy',
      1 => 'vence mañana',
      final n => 'vence en $n días',
    };
    return Card(
      color: const Color(0xFFFFF4DB),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            const Icon(Icons.event_available, color: colorAdvertenciaTexto),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Pago de ${aviso.tarjeta.nombre}: $cuando',
                    style: tema.titleSmall,
                  ),
                  Wrap(
                    spacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Debes ${formatoMoneda(aviso.deuda)}',
                        style: tema.bodyMedium?.copyWith(
                          color: colorAdvertenciaTexto,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(64, 40),
                        ),
                        onPressed: alPagar,
                        child: const Text('Pagar'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AvisoDeuda extends StatelessWidget {
  const _AvisoDeuda({required this.aviso, required this.alAbonar});

  final AvisoDeuda aviso;
  final VoidCallback alAbonar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final nombre = aviso.deuda.nombre;
    final titulo = switch (aviso.motivo) {
      MotivoAvisoDeuda.pagoMensual => switch (aviso.diasRestantes) {
        <= 0 => 'Pago de $nombre: vence hoy',
        1 => 'Pago de $nombre: vence mañana',
        final n => 'Pago de $nombre: vence en $n días',
      },
      MotivoAvisoDeuda.fechaLimite => switch (aviso.diasRestantes) {
        < 0 => '$nombre: ya pasó la fecha máxima de pago',
        0 => '$nombre: hoy es la fecha máxima de pago',
        1 => '$nombre: mañana es la fecha máxima de pago',
        final n => '$nombre: fecha máxima de pago en $n días',
      },
    };
    final vencida = aviso.vencida;
    return Card(
      color: vencida ? const Color(0xFFFFE4EA) : const Color(0xFFFFF4DB),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(
              vencida ? Icons.warning_amber : Icons.event_available,
              color: vencida ? colorExceso : colorAdvertenciaTexto,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titulo, style: tema.titleSmall),
                  Wrap(
                    spacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Debes ${formatoMoneda(aviso.saldo)}',
                        style: tema.bodyMedium?.copyWith(
                          color: vencida ? colorExceso : colorAdvertenciaTexto,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(64, 40),
                        ),
                        onPressed: alAbonar,
                        child: const Text('Abonar'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CabeceraBalance extends StatelessWidget {
  const _CabeceraBalance({
    required this.resumen,
    required this.saldos,
    required this.hayTarjetas,
    required this.hayDeudas,
    required this.alTocarDeuda,
    required this.alTocarDeudas,
  });

  final ResumenPresupuesto resumen;
  final SaldosActuales saldos;
  final bool hayTarjetas;
  final bool hayDeudas;
  final VoidCallback alTocarDeuda;
  final VoidCallback alTocarDeudas;

  @override
  Widget build(BuildContext context) {
    final deficit = saldos.enDeficit;
    final textos = Theme.of(context).textTheme;
    final aFavor = saldos.deudaTotal <= 0 && saldos.saldoAFavorTotal > 0;
    final conDeudas = hayTarjetas || hayDeudas;
    return Container(
      key: const Key('cabecera-balance'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: deficit
              ? const [Color(0xFF9F1239), colorExceso]
              : const [colorMarca, colorMarcaFinal],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            conDeudas ? 'Balance neto real' : 'Efectivo disponible',
            style: textos.bodyMedium?.copyWith(color: Colors.white),
          ),
          // Una sola línea: los montos largos se reducen, no se parten.
          Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                formatoMoneda(saldos.balanceNetoReal),
                key: const Key('balance-neto'),
                style: textos.displaySmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (conDeudas) ...[
            Row(
              children: [
                Expanded(
                  child: _Total(
                    clave: const Key('efectivo-disponible'),
                    etiqueta: 'Efectivo',
                    icono: Icons.payments_outlined,
                    monto: saldos.efectivoDisponible,
                  ),
                ),
                if (hayTarjetas) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: _Total(
                      clave: const Key('deuda-tc'),
                      etiqueta: aFavor ? 'Saldo a favor' : 'Deuda TC',
                      icono: Icons.credit_card,
                      monto: aFavor
                          ? saldos.saldoAFavorTotal
                          : saldos.deudaTotal,
                      resaltado: true,
                      alTocar: alTocarDeuda,
                    ),
                  ),
                ],
                if (hayDeudas) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: _Total(
                      clave: const Key('total-deudas'),
                      etiqueta: 'Deudas',
                      icono: Icons.request_quote_outlined,
                      monto: saldos.totalDeudas,
                      resaltado: true,
                      alTocar: alTocarDeudas,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Expanded(
                child: _Total(
                  clave: const Key('total-ingresos'),
                  etiqueta: 'Ingresos del mes',
                  icono: Icons.south_west,
                  monto: resumen.ingresosTotales,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Total(
                  clave: const Key('total-gastos'),
                  etiqueta: 'Gastos del mes',
                  icono: Icons.north_east,
                  monto: resumen.gastosTotales,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Total extends StatelessWidget {
  const _Total({
    required this.clave,
    required this.etiqueta,
    required this.icono,
    required this.monto,
    this.resaltado = false,
    this.alTocar,
  });

  final Key clave;
  final String etiqueta;
  final IconData icono;
  final double monto;
  final bool resaltado;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    return Material(
      color: Colors.white.withValues(alpha: resaltado ? 0.26 : 0.14),
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: alTocar,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  children: [
                    Icon(icono, size: 14, color: Colors.white),
                    const SizedBox(width: 4),
                    Text(
                      etiqueta,
                      style: textos.bodySmall?.copyWith(color: Colors.white),
                    ),
                  ],
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  formatoMoneda(monto),
                  key: clave,
                  style: textos.titleMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
