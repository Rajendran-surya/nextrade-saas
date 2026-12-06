import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeModeController extends ValueNotifier<ThemeMode> {
  ThemeModeController() : super(ThemeMode.dark);

  static const _storageKey = 'nextrade_theme_mode';

  Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    value = preferences.getString(_storageKey) == 'light' ? ThemeMode.light : ThemeMode.dark;
  }

  Future<void> toggle() async {
    value = value == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_storageKey, value == ThemeMode.light ? 'light' : 'dark');
  }
}

final themeModeController = ThemeModeController();
