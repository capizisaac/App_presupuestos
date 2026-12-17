import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Fecha y hora legibles según el idioma del dispositivo.
String formatoFechaHora(BuildContext context, DateTime fecha) {
  final l = MaterialLocalizations.of(context);
  return '${l.formatMediumDate(fecha)} · '
      '${l.formatTimeOfDay(TimeOfDay.fromDateTime(fecha))}';
}

/// Fecha legible sin hora ("17 dic 2026").
String fechaCorta(BuildContext context, DateTime fecha) =>
    MaterialLocalizations.of(context).formatMediumDate(fecha);

/// Acepta montos con punto o coma decimal y máximo 2 decimales.
final formatoEntradaMonto = TextInputFormatter.withFunction(
  (anterior, nuevo) => RegExp(r'^\d{0,9}([.,]\d{0,2})?$').hasMatch(nuevo.text)
      ? nuevo
      : anterior,
);

double? leerMonto(String texto) =>
    double.tryParse(texto.trim().replaceAll(',', '.'));

/// Texto editable para un monto existente (sin separador de miles).
String montoEditable(double monto) => monto.toStringAsFixed(2);

/// Porcentaje sin ceros sobrantes: `30`, `33.33`.
String formatoPorcentaje(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

/// Porcentaje usado sin contradecir el color de la barra: por debajo del límite
/// trunca (79.6 % → 79) y por encima redondea hacia arriba (100.3 % → 101).
String formatoUso(double proporcion) {
  final porcentaje = proporcion * 100;
  final entero = proporcion > 1 + 1e-9
      ? (porcentaje - 1e-6).ceil()
      : (porcentaje + 1e-6).floor();
  return '$entero % usado';
}
