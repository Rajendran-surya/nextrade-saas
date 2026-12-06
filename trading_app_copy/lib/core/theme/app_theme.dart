import 'package:flutter/material.dart';

class AppTheme {
  static const Color background = Color(0xFF080D18);
  static const Color surface = Color(0xFF111A2B);
  static const Color accent = Color(0xFF4D8DFF);

  static ThemeData dark(BuildContext context) => ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: background,
    colorScheme: const ColorScheme.dark(
      primary: accent,
      secondary: Color(0xFFD8B56D),
      surface: surface,
      error: Color(0xFFFF6B78),
      outline: Color(0xFF2A3B53),
      outlineVariant: Color(0xFF1D2A3D),
      surfaceTint: Colors.transparent,
    ),
    fontFamily: 'Inter',
    visualDensity: VisualDensity.standard,
    splashFactory: InkSparkle.splashFactory,
    dividerColor: const Color(0xFF1D2A3D),
    dialogTheme: DialogThemeData(backgroundColor: surface, surfaceTintColor: Colors.transparent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
    popupMenuTheme: PopupMenuThemeData(color: surface, surfaceTintColor: Colors.transparent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
    cardTheme: CardThemeData(color: surface, elevation: 0, surfaceTintColor: Colors.transparent, margin: const EdgeInsets.all(6), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xFF172338),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF1D2A3D))),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF1D2A3D))),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: accent, width: 1.4)),
      labelStyle: const TextStyle(color: Color(0xFF91A0B8)),
      hintStyle: const TextStyle(color: Color(0xFF71829B)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
    ),
  );

  static ThemeData light(BuildContext context) => ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    scaffoldBackgroundColor: const Color(0xFFF4F7FC),
    colorScheme: const ColorScheme.light(
      primary: Color(0xFF245FD6),
      secondary: Color(0xFF9B742F),
      surface: Colors.white,
      error: Color(0xFFB9384B),
    ),
    fontFamily: 'Inter',
    visualDensity: VisualDensity.standard,
    splashFactory: InkSparkle.splashFactory,
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      margin: const EdgeInsets.all(6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    dividerColor: const Color(0xFFE1E7F0),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xFFF7F9FD),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFD9E1ED))),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFD9E1ED))),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF245FD6), width: 1.4)),
      labelStyle: const TextStyle(color: Color(0xFF65748B)),
    ),
  );
}
