import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_preferences.dart';

class AppTheme {
  static const Color background = Color(0xFF0B111B);
  static const Color surface = Color(0xFF121D2C);
  static const Color accent = Color(0xFF4C8DFF);
  static const Color _darkIcon = Color(0xFFB7C5D8);
  static const Color _lightIcon = Color(0xFF53647A);

  static ThemeData dark(BuildContext context, {AppPreferences? preferences}) {
    final prefs = preferences ?? AppPreferences.instance;
    final selectedText = _fontTheme(ThemeData.dark().textTheme, prefs, const Color(0xFFDCE4EF), const Color(0xFFEAF0F8));
    return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    iconTheme: const IconThemeData(color: _darkIcon, size: 20),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: _darkIcon,
        disabledForegroundColor: Color(0xFF68758A),
        iconSize: 20,
      ),
    ),
    scaffoldBackgroundColor: background,
    colorScheme: const ColorScheme.dark(
      primary: accent,
      secondary: Color(0xFFD8B56D),
      surface: surface,
      error: Color(0xFFFF6B78),
      outline: Color(0xFF2A3B53),
      outlineVariant: Color(0xFF24344A),
      surfaceTint: Colors.transparent,
    ),
    textTheme: selectedText.copyWith(
      bodyLarge: selectedText.bodyLarge?.copyWith(fontSize: 14, height: 1.4, fontWeight: FontWeight.w500),
      bodyMedium: selectedText.bodyMedium?.copyWith(fontSize: 13, height: 1.4, fontWeight: FontWeight.w500),
      bodySmall: selectedText.bodySmall?.copyWith(fontSize: 12, height: 1.35, fontWeight: FontWeight.w500),
      labelLarge: selectedText.labelLarge?.copyWith(fontSize: 13, fontWeight: FontWeight.w600),
      labelMedium: selectedText.labelMedium?.copyWith(fontSize: 12, fontWeight: FontWeight.w600),
      labelSmall: selectedText.labelSmall?.copyWith(fontSize: 11, fontWeight: FontWeight.w600),
      titleSmall: selectedText.titleSmall?.copyWith(fontSize: 13, fontWeight: FontWeight.w700),
      titleMedium: selectedText.titleMedium?.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: background, foregroundColor: Color(0xFFE8EEF8),
      elevation: 0, centerTitle: false, surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Color(0xFFE8EEF8)),
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
      minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
    )),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(
      minimumSize: const Size(0, 42), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      side: const BorderSide(color: Color(0xFF2A3B53)),
      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
    )),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
    )),
    tabBarTheme: const TabBarThemeData(
      dividerColor: Colors.transparent, labelStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
      unselectedLabelStyle: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500),
      indicatorSize: TabBarIndicatorSize.label,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: const Color(0xFF172338), selectedColor: const Color(0xFF203B66),
      side: BorderSide.none, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
      labelStyle: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    ),
    listTileTheme: const ListTileThemeData(
      dense: true, minVerticalPadding: 6, horizontalTitleGap: 10,
      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 2),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: const Color(0xFF26364D), borderRadius: BorderRadius.circular(7)),
      textStyle: const TextStyle(fontSize: 10, color: Color(0xFFE8EEF8)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating, backgroundColor: const Color(0xFF1C2A40),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      contentTextStyle: const TextStyle(fontSize: 12, color: Color(0xFFE8EEF8)),
    ),
    visualDensity: prefs.visualDensity,
    splashFactory: InkSparkle.splashFactory,
    dividerColor: const Color(0xFF1D2A3D),
    dialogTheme: DialogThemeData(backgroundColor: surface, surfaceTintColor: Colors.transparent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
    popupMenuTheme: PopupMenuThemeData(color: surface, surfaceTintColor: Colors.transparent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
    cardTheme: CardThemeData(color: surface, elevation: 0, surfaceTintColor: Colors.transparent, margin: const EdgeInsets.all(6), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
    dataTableTheme: DataTableThemeData(
      headingRowColor: const WidgetStatePropertyAll(Color(0xFF182332)),
      dataRowColor: const WidgetStatePropertyAll(Colors.transparent),
      dividerThickness: 0.5,
      horizontalMargin: 12,
      columnSpacing: 20,
      headingTextStyle: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: .35, color: Color(0xFF9EADC1)),
      dataTextStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: Color(0xFFDCE4EF)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xFF172338),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF2A3D56))),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF263548))),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: accent, width: 1.2)),
      labelStyle: const TextStyle(color: Color(0xFF91A0B8)),
      hintStyle: const TextStyle(color: Color(0xFF71829B)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
    ),
  );

  }

  static ThemeData light(BuildContext context, {AppPreferences? preferences}) {
    final prefs = preferences ?? AppPreferences.instance;
    final lightText = _fontTheme(ThemeData.light().textTheme, prefs, const Color(0xFF1D2B40), const Color(0xFF101D30));
    return ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    iconTheme: const IconThemeData(color: _lightIcon, size: 20),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: _lightIcon,
        disabledForegroundColor: Color(0xFF9AA6B6),
        iconSize: 20,
      ),
    ),
    scaffoldBackgroundColor: const Color(0xFFF3F6FA),
    colorScheme: const ColorScheme.light(
      primary: Color(0xFF245FD6),
      secondary: Color(0xFF9B742F),
      surface: Colors.white,
      error: Color(0xFFB9384B),
      outline: Color(0xFFF0F2F6),
      outlineVariant: Color(0xFFF5F6F9),
    ),
    textTheme: lightText.copyWith(
      bodyLarge: lightText.bodyLarge?.copyWith(fontSize: 14, height: 1.4, letterSpacing: 0, fontWeight: FontWeight.w500),
      bodyMedium: lightText.bodyMedium?.copyWith(fontSize: 13, height: 1.4, letterSpacing: 0, fontWeight: FontWeight.w500),
      bodySmall: lightText.bodySmall?.copyWith(fontSize: 12, height: 1.35, letterSpacing: 0, fontWeight: FontWeight.w500, color: const Color(0xFF43536A)),
      labelLarge: lightText.labelLarge?.copyWith(letterSpacing: 0, fontWeight: FontWeight.w600),
      labelMedium: lightText.labelMedium?.copyWith(letterSpacing: 0, fontWeight: FontWeight.w600, color: const Color(0xFF43536A)),
      labelSmall: lightText.labelSmall?.copyWith(fontSize: 11, letterSpacing: 0, fontWeight: FontWeight.w600, color: const Color(0xFF526176)),
      titleMedium: lightText.titleMedium?.copyWith(letterSpacing: -.1, fontWeight: FontWeight.w700),
    ),
    hintColor: const Color(0xFF526176),
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFFF4F7FC), foregroundColor: Color(0xFF18263B),
      elevation: 0, centerTitle: false, surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Color(0xFF18263B)),
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
      minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
    )),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(
      minimumSize: const Size(0, 42), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      side: const BorderSide(color: Color(0xFFD9E1ED)),
      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
    )),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
    )),
    tabBarTheme: const TabBarThemeData(
      dividerColor: Colors.transparent, labelStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
      unselectedLabelStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
      indicatorSize: TabBarIndicatorSize.label,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: const Color(0xFFF0F3F8), selectedColor: const Color(0xFFE0EAFE),
      side: BorderSide.none, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
      labelStyle: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    ),
    listTileTheme: const ListTileThemeData(
      dense: true, minVerticalPadding: 6, horizontalTitleGap: 10,
      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 2),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating, backgroundColor: const Color(0xFF26364D),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      contentTextStyle: const TextStyle(fontSize: 12, color: Colors.white),
    ),
    visualDensity: prefs.visualDensity,
    splashFactory: InkSparkle.splashFactory,
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      margin: const EdgeInsets.all(6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    dividerColor: const Color(0xFFF0F2F6),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xFFF7F9FD),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFD9E1ED))),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFD9E1ED))),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF245FD6), width: 1.4)),
      labelStyle: const TextStyle(color: Color(0xFF65748B)),
    ),
  );
  }

  static TextTheme _fontTheme(TextTheme base, AppPreferences prefs, Color body, Color display) {
    final selected = switch (prefs.fontFamily) {
      'Inter' => GoogleFonts.interTextTheme(base),
      'Roboto' => GoogleFonts.robotoTextTheme(base),
      'Lato' => GoogleFonts.latoTextTheme(base),
      'Open Sans' => GoogleFonts.openSansTextTheme(base),
      _ => GoogleFonts.manropeTextTheme(base),
    };
    return selected.apply(bodyColor: body, displayColor: display);
  }
}
