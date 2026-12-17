/// Formatea un monto en USD: `$1,234.50`, `-$5.00`.
String formatoMoneda(double monto) {
  final centavos = (monto.abs() * 100).round();
  final entero = (centavos ~/ 100).toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  final decimales = (centavos % 100).toString().padLeft(2, '0');
  final signo = monto < 0 && centavos > 0 ? '-' : '';
  return '$signo\$$entero.$decimales';
}
