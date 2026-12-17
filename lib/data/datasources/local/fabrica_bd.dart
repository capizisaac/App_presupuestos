import 'package:sqflite/sqflite.dart';

/// Fábrica de SQLite de la plataforma. En Android (y iOS nativo) es la del
/// plugin `sqflite`, que `AppDatabase` usa cuando recibe `null`.
///
/// En la web se usa `fabrica_bd_web.dart` (importación condicional).
DatabaseFactory? fabricaBaseDatosPlataforma() => null;
