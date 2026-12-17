/// Utilidades puras para manejar montos en dólares (USD).
///
/// El dominio expone montos como `double` (dólares), pero se normalizan a
/// 2 decimales para evitar arrastrar errores de coma flotante. La capa de
/// datos los persiste como enteros en centavos.
library;

/// Redondea un monto en dólares a centavos (2 decimales).
double redondearACentavos(double monto) => (monto * 100).round() / 100;

/// Convierte dólares a centavos enteros (para persistencia).
int dolaresACentavos(double monto) => (monto * 100).round();

/// Convierte centavos enteros a dólares.
double centavosADolares(int centavos) => centavos / 100;
