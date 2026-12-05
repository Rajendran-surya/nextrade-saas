import 'package:flutter_riverpod/flutter_riverpod.dart';

class AppConfig {
  final List<dynamic> modules;
  final List<dynamic> menus;
  final List<dynamic> pages;
  final Map<String, dynamic> theme;
  final Map<String, dynamic> preferences;
  AppConfig({
    required this.modules,
    required this.menus,
    required this.pages,
    required this.theme,
    required this.preferences,
  });
}

class ConfigNotifier extends Notifier<AppConfig?> {
  @override
  AppConfig? build() => null;

  void load(List<dynamic> modules, List<dynamic> menus, List<dynamic> pages,
      Map<String, dynamic> theme, Map<String, dynamic> preferences) {
    state = AppConfig(
      modules: modules,
      menus: menus,
      pages: pages,
      theme: theme,
      preferences: preferences,
    );
  }
}

final configProvider = NotifierProvider<ConfigNotifier, AppConfig?>(ConfigNotifier.new);