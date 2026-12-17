import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

/// Fábrica de SQLite en el navegador: SQLite compilado a WebAssembly
/// (`web/sqlite3.wasm`) y guardado en IndexedDB, dentro del propio teléfono.
/// Mismo esquema, migraciones y consultas que en Android.
///
/// Corre en la página y no en un worker aparte: la app tiene una sola pestaña
/// y así `sqlite3.wasm` siempre sale de la caché sin conexión (en Safari los
/// workers no siempre pasan por el service worker).
DatabaseFactory? fabricaBaseDatosPlataforma() =>
    databaseFactoryFfiWebNoWebWorker;
