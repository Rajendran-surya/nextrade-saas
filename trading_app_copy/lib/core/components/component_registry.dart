/// Registry of Flutter components that can be rendered from backend
/// database configuration. Only components in this registry may be used —
/// no arbitrary code execution from database-supplied config.

import 'package:flutter/widgets.dart';

typedef WidgetBuilder = Widget Function(Map<String, dynamic> config);

class ComponentRegistry {
  static final Map<String, WidgetBuilder> _components = {};

  static void register(String name, WidgetBuilder builder) {
    _components[name] = builder;
  }

    static Widget? build(String name, Map<String, dynamic> config) {
    final builder = _components[name];
    if (builder == null) {
      debugPrint('Component not registered: $name');
      return const SizedBox.shrink();
    }
    return builder(config);
  }

  static List<String> registered() => _components.keys.toList();
}