import 'package:flutter/foundation.dart';

/// Registra un error solo en compilaciones de depuración.
///
/// Los errores de SQLite incluyen la sentencia y sus valores (montos,
/// descripciones): en la app publicada no deben quedar en el registro del
/// teléfono.
void registrarError(String contexto, Object error) {
  if (kDebugMode) debugPrint('$contexto: $error');
}
