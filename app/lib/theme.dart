import 'package:flutter/material.dart';

const railRed = Color(0xffa22236);
const railInk = Color(0xff242526);
const railCanvas = Color(0xfff5f3ee);
const railDivider = Color(0xffd9d5cf);
const railOutline = Color(0xff77716e);

ThemeData railTheme() {
  const shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(8)),
  );
  const fieldBorder = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(6)),
    borderSide: BorderSide(color: railOutline),
  );
  final colors = ColorScheme.fromSeed(seedColor: railRed).copyWith(
    primary: railRed,
    onPrimary: Colors.white,
    primaryContainer: const Color(0xfff6e5e8),
    onPrimaryContainer: const Color(0xff711828),
    surface: Colors.white,
    onSurface: railInk,
    onSurfaceVariant: const Color(0xff55514f),
    outline: railOutline,
    outlineVariant: railDivider,
  );
  final base = ThemeData(
    colorScheme: colors,
    fontFamily: 'Titillium Web',
    scaffoldBackgroundColor: railCanvas,
  );

  return base.copyWith(
    textTheme: base.textTheme.copyWith(
      headlineMedium: base.textTheme.headlineMedium?.copyWith(
        fontWeight: FontWeight.w700,
      ),
      titleLarge: base.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
      ),
      titleMedium: base.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: railInk,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: Colors.white,
      border: fieldBorder,
      enabledBorder: fieldBorder,
      focusedBorder: fieldBorder.copyWith(
        borderSide: const BorderSide(color: railRed, width: 2),
      ),
    ),
    dividerTheme: const DividerThemeData(color: railDivider),
    cardTheme: const CardThemeData(
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(8)),
        side: BorderSide(color: railDivider),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 46),
        shape: shape,
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: shape,
        minimumSize: const Size(48, 44),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: colors.primaryContainer,
      indicatorShape: shape,
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: Colors.white,
      indicatorColor: colors.primaryContainer,
      indicatorShape: shape,
      selectedLabelTextStyle: const TextStyle(
        color: railRed,
        fontWeight: FontWeight.w700,
      ),
    ),
    listTileTheme: const ListTileThemeData(
      selectedTileColor: Color(0xfff6e5e8),
      contentPadding: EdgeInsets.symmetric(horizontal: 20, vertical: 6),
    ),
  );
}
