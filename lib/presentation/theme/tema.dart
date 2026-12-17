import 'package:material_ui/material_ui.dart';

import '../../domain/domain.dart';

const colorMarca = Color(0xFF4F46E5);
const colorMarcaFinal = Color(0xFF7C3AED);
const colorFondo = Color(0xFFF4F3FB);

const colorPositivo = Color(0xFF047857);
const colorExceso = Color(0xFFE11D48);

/// Ámbar para la barra; [colorAdvertenciaTexto] es su versión legible en texto.
const colorAdvertencia = Color(0xFFF59E0B);
const colorAdvertenciaTexto = Color(0xFFB45309);

// Sin rojos ni ámbar: esos colores solo significan alerta.
const _coloresCategoria = [
  Color(0xFF2563EB),
  Color(0xFF0891B2),
  Color(0xFF9333EA),
  Color(0xFF0F766E),
  Color(0xFF4F46E5),
  Color(0xFFA21CAF),
];

/// Color fijo de cada categoría (depende de su id, no del orden en pantalla).
Color colorCategoria(int? id) => id == null
    ? const Color(0xFF64748B)
    : _coloresCategoria[id % _coloresCategoria.length];

Color colorDeEstado(EstadoAlerta estado, Color normal) => switch (estado) {
  EstadoAlerta.normal => normal,
  EstadoAlerta.advertencia => colorAdvertencia,
  EstadoAlerta.exceso => colorExceso,
};

ThemeData temaFinanzas() {
  final esquema = ColorScheme.fromSeed(seedColor: colorMarca).copyWith(
    primary: colorMarca,
    onPrimary: Colors.white,
    surface: colorFondo,
    secondaryContainer: const Color(0xFFE0E0FF),
    onSecondaryContainer: const Color(0xFF312E81),
  );
  final redondeado = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(16),
  );
  OutlineInputBorder borde(Color color, [double ancho = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: color, width: ancho),
      );

  return ThemeData(
    colorScheme: esquema,
    scaffoldBackgroundColor: colorFondo,
    appBarTheme: AppBarTheme(
      backgroundColor: colorFondo,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'Roboto',
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: esquema.onSurface,
      ),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: borde(const Color(0xFFD9D7EC)),
      enabledBorder: borde(const Color(0xFFD9D7EC)),
      focusedBorder: borde(colorMarca, 2),
      errorBorder: borde(colorExceso),
      focusedErrorBorder: borde(colorExceso, 2),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: redondeado,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 52),
        backgroundColor: Colors.white,
        side: const BorderSide(color: Color(0xFFD9D7EC)),
        shape: redondeado,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: Colors.white,
        selectedBackgroundColor: colorMarca,
        selectedForegroundColor: Colors.white,
        side: const BorderSide(color: Color(0xFFD9D7EC)),
        minimumSize: const Size(48, 48),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: colorMarca,
      foregroundColor: Colors.white,
    ),
    chipTheme: const ChipThemeData(
      backgroundColor: Colors.white,
      shape: StadiumBorder(side: BorderSide(color: Color(0xFFD9D7EC))),
    ),
    dividerTheme: const DividerThemeData(color: Color(0xFFECEBF6)),
    drawerTheme: const DrawerThemeData(backgroundColor: colorFondo),
  );
}
