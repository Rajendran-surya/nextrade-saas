import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_preferences.dart';

/// VS Code Dark+ inspired design tokens shared by every application screen.
class AppTheme {
  static const Color background = Color(0xFF1E1E1E);
  static const Color surface = Color(0xFF252526);
  static const Color elevatedSurface = Color(0xFF2D2D30);
  static const Color inputSurface = Color(0xFF3C3C3C);
  static const Color accent = Color(0xFF007ACC);
  static const Color textPrimary = Color(0xFFCCCCCC);
  static const Color textMuted = Color(0xFF9DA5B4);
  static const Color border = Color(0xFF3C3C3C);
  static const Color success = Color(0xFF4EC9B0);
  static const Color warning = Color(0xFFD7BA7D);
  static const Color danger = Color(0xFFF14C4C);
  static const Color _lightIcon = Color(0xFF53647A);

  static ThemeData dark(BuildContext context, {AppPreferences? preferences}) {
    final prefs = preferences ?? AppPreferences.instance;
    final selectedText = _fontTheme(
      ThemeData.dark().textTheme,
      prefs,
      textPrimary,
      const Color(0xFFE7E7E7),
    );
    final textTheme = selectedText.copyWith(
      bodyLarge: selectedText.bodyLarge?.copyWith(fontSize: 14, height: 1.4, color: textPrimary, fontWeight: FontWeight.w500),
      bodyMedium: selectedText.bodyMedium?.copyWith(fontSize: 13, height: 1.4, color: textPrimary, fontWeight: FontWeight.w500),
      bodySmall: selectedText.bodySmall?.copyWith(fontSize: 12, height: 1.35, color: textMuted, fontWeight: FontWeight.w500),
      labelLarge: selectedText.labelLarge?.copyWith(fontSize: 13, color: textPrimary, fontWeight: FontWeight.w600),
      labelMedium: selectedText.labelMedium?.copyWith(fontSize: 12, color: textPrimary, fontWeight: FontWeight.w600),
      labelSmall: selectedText.labelSmall?.copyWith(fontSize: 11, color: textMuted, fontWeight: FontWeight.w600),
      titleSmall: selectedText.titleSmall?.copyWith(fontSize: 13, color: textPrimary, fontWeight: FontWeight.w700),
      titleMedium: selectedText.titleMedium?.copyWith(fontSize: 15, color: const Color(0xFFE7E7E7), fontWeight: FontWeight.w700),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: background,
      canvasColor: background,
      colorScheme: const ColorScheme.dark(
        primary: accent,
        onPrimary: Colors.white,
        secondary: success,
        onSecondary: Color(0xFF101010),
        surface: surface,
        onSurface: textPrimary,
        error: danger,
        onError: Colors.white,
        outline: border,
        outlineVariant: Color(0xFF333337),
        surfaceTint: Colors.transparent,
      ),
      textTheme: textTheme,
      iconTheme: const IconThemeData(color: textMuted, size: 20),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: textMuted,
          disabledForegroundColor: const Color(0xFF666666),
          iconSize: 20,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: surface,
        foregroundColor: textPrimary,
        elevation: 0,
        centerTitle: false,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFFE7E7E7)),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        margin: const EdgeInsets.all(4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6),
          side: const BorderSide(color: border, width: .7),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: elevatedSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7), side: const BorderSide(color: border)),
        titleTextStyle: const TextStyle(color: Color(0xFFE7E7E7), fontSize: 17, fontWeight: FontWeight.w700),
        contentTextStyle: const TextStyle(color: textPrimary, fontSize: 13),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: elevatedSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 10,
        position: PopupMenuPosition.under,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: Color(0xFF50545C))),
        textStyle: const TextStyle(color: Color(0xFFF0F3F7), fontSize: 13, fontWeight: FontWeight.w600),
      ),
      dropdownButtonTheme: DropdownButtonThemeData(
        alignment: AlignmentDirectional.centerStart,
        borderRadius: BorderRadius.circular(10),
        dropdownColor: const Color(0xFF30343B),
        menuMaxHeight: 440,
        style: const TextStyle(color: Color(0xFFF0F3F7), fontSize: 13, fontWeight: FontWeight.w600),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        textStyle: const TextStyle(color: Color(0xFFF0F3F7), fontSize: 13, fontWeight: FontWeight.w600),
        menuStyle: MenuStyle(
          backgroundColor: const WidgetStatePropertyAll(Color(0xFF30343B)),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(10),
          side: const WidgetStatePropertyAll(BorderSide(color: Color(0xFF50545C))),
          shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
          padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 6)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: Colors.white,
          disabledBackgroundColor: const Color(0xFF333337),
          disabledForegroundColor: const Color(0xFF777777),
          minimumSize: const Size(0, 38),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          minimumSize: const Size(0, 38),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
          side: const BorderSide(color: border),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: const Color(0xFF75BEFF),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: inputSurface,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(5), borderSide: const BorderSide(color: border)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(5), borderSide: const BorderSide(color: border)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(5), borderSide: const BorderSide(color: accent, width: 1.4)),
        errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(5), borderSide: const BorderSide(color: danger)),
        focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(5), borderSide: const BorderSide(color: danger, width: 1.4)),
        labelStyle: const TextStyle(color: textMuted, fontSize: 13),
        hintStyle: const TextStyle(color: Color(0xFF858585), fontSize: 13),
      ),
      tabBarTheme: const TabBarThemeData(
        dividerColor: border,
        labelColor: Color(0xFFE7E7E7),
        unselectedLabelColor: textMuted,
        labelStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        unselectedLabelStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
        indicatorSize: TabBarIndicatorSize.label,
        indicatorColor: accent,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: elevatedSurface,
        selectedColor: const Color(0xFF094771),
        side: const BorderSide(color: border, width: .6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        labelStyle: const TextStyle(fontSize: 11, color: textPrimary, fontWeight: FontWeight.w600),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      ),
      listTileTheme: const ListTileThemeData(
        dense: true,
        minVerticalPadding: 6,
        horizontalTitleGap: 10,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        iconColor: textMuted,
        textColor: textPrimary,
      ),
      dataTableTheme: const DataTableThemeData(
        headingRowColor: WidgetStatePropertyAll(Color(0xFF2D2D30)),
        dataRowColor: WidgetStatePropertyAll(Colors.transparent),
        dividerThickness: .6,
        horizontalMargin: 12,
        columnSpacing: 20,
        headingTextStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .2, color: Color(0xFF9DA5B4)),
        dataTextStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: textPrimary),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: elevatedSurface, border: Border.all(color: border), borderRadius: BorderRadius.circular(5)),
        textStyle: const TextStyle(fontSize: 11, color: textPrimary),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: elevatedSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5), side: const BorderSide(color: border)),
        contentTextStyle: const TextStyle(fontSize: 13, color: textPrimary),
      ),
      dividerColor: border,
      visualDensity: prefs.visualDensity,
      splashFactory: InkSparkle.splashFactory,
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: accent, linearTrackColor: border),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStatePropertyAll(Color(0xFF5A5A5A)),
        trackColor: const WidgetStatePropertyAll(Colors.transparent),
        radius: const Radius.circular(2),
        thickness: const WidgetStatePropertyAll(7),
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
        style: IconButton.styleFrom(foregroundColor: _lightIcon, disabledForegroundColor: const Color(0xFF9AA6B6), iconSize: 20),
      ),
      scaffoldBackgroundColor: const Color(0xFFF3F6FA),
      colorScheme: const ColorScheme.light(
        primary: Color(0xFF245FD6),
        secondary: Color(0xFF16866B),
        surface: Colors.white,
        error: Color(0xFFB9384B),
        outline: Color(0xFFD9E1ED),
        outlineVariant: Color(0xFFE8EDF4),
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
      popupMenuTheme: PopupMenuThemeData(
        color: Colors.white, surfaceTintColor: Colors.transparent, elevation: 10,
        position: PopupMenuPosition.under,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: Color(0xFFD5DEEA))),
        textStyle: const TextStyle(color: Color(0xFF1D2B40), fontSize: 13, fontWeight: FontWeight.w600),
      ),
      dropdownButtonTheme: DropdownButtonThemeData(
        alignment: AlignmentDirectional.centerStart, borderRadius: BorderRadius.circular(10),
        dropdownColor: Colors.white, menuMaxHeight: 440,
        style: const TextStyle(color: Color(0xFF1D2B40), fontSize: 13, fontWeight: FontWeight.w600),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        textStyle: const TextStyle(color: Color(0xFF1D2B40), fontSize: 13, fontWeight: FontWeight.w600),
        menuStyle: MenuStyle(
          backgroundColor: const WidgetStatePropertyAll(Colors.white),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(10),
          side: const WidgetStatePropertyAll(BorderSide(color: Color(0xFFD5DEEA))),
          shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
          padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 6)),
        ),
      ),
      tabBarTheme: const TabBarThemeData(
        dividerColor: Colors.transparent, labelStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
        unselectedLabelStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.w500), indicatorSize: TabBarIndicatorSize.label,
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
        color: Colors.white, elevation: 0, surfaceTintColor: Colors.transparent, margin: const EdgeInsets.all(6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      dividerColor: const Color(0xFFF0F2F6),
      inputDecorationTheme: InputDecorationTheme(
        filled: true, fillColor: const Color(0xFFF7F9FD),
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
