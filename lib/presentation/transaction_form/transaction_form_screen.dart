import 'package:material_ui/material_ui.dart';

import '../../domain/domain.dart';
import '../widgets/diseno.dart';
import 'formulario_movimiento.dart';

/// Pantalla 3: registro de un movimiento. Al guardar vuelve al Inicio.
///
/// Con [tipoInicial] = pago de tarjeta (y opcionalmente [tarjetaInicial]) se
/// abre directamente en modo "Pagar tarjeta"; con un movimiento de deuda (y
/// [deudaInicial]), en "Abonar" o "Aumentar deuda".
class TransactionFormScreen extends StatelessWidget {
  const TransactionFormScreen({
    super.key,
    this.tipoInicial,
    this.tarjetaInicial,
    this.deudaInicial,
  });

  final TipoTransaccion? tipoInicial;
  final TarjetaCredito? tarjetaInicial;
  final Deuda? deudaInicial;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: TituloBarra(switch (tipoInicial) {
        TipoTransaccion.pagoTarjeta => 'Pagar tarjeta',
        TipoTransaccion.abonoDeuda => 'Abonar a deuda',
        TipoTransaccion.prestamoRecibido ||
        TipoTransaccion.cargoDeuda => 'Aumentar deuda',
        _ => 'Registrar movimiento',
      }),
    ),
    body: SafeArea(
      child: Contenido(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: FormularioMovimiento(
            tipoInicial: tipoInicial,
            tarjetaInicial: tarjetaInicial?.id,
            deudaInicial: deudaInicial?.id,
            alGuardar: () =>
                Navigator.of(context).popUntil((ruta) => ruta.isFirst),
          ),
        ),
      ),
    ),
  );
}
