import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppPreferences extends ChangeNotifier {
  AppPreferences._();
  static final AppPreferences instance = AppPreferences._();

  String appName = 'NexTrade';
  String whatsappNumber = '';
  String fontFamily = 'Manrope';
  String fontSize = 'Default';
  String layoutDensity = 'Comfortable';
  String? logoBase64;
  String? faviconBase64;

  double get fontScale => switch (fontSize) {
    'Small' => 0.94,
    'Large' => 1.04,
    _ => 1.0,
  };

  VisualDensity get visualDensity => switch (layoutDensity) {
    'Compact' => VisualDensity.compact,
    'Spacious' => const VisualDensity(horizontal: 0.5, vertical: 0.5),
    _ => VisualDensity.standard,
  };

  Uint8List? get logoBytes {
    final value = logoBase64;
    if (value == null || value.isEmpty) return null;
    try { return base64Decode(value); } catch (_) { return null; }
  }

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    appName = p.getString('nextrade_brand_name') ?? appName;
    whatsappNumber = p.getString('nextrade_whatsapp') ?? whatsappNumber;
    fontFamily = p.getString('nextrade_font_family') ?? fontFamily;
    fontSize = p.getString('nextrade_font_size') ?? fontSize;
    layoutDensity = p.getString('nextrade_layout_density') ?? layoutDensity;
    logoBase64 = p.getString('nextrade_logo_base64');
    faviconBase64 = p.getString('nextrade_favicon_base64');
    notifyListeners();
  }

  Future<void> setAppearance({String? family, String? size, String? density}) async {
    final p = await SharedPreferences.getInstance();
    if (family != null) { fontFamily = family; await p.setString('nextrade_font_family', family); }
    if (size != null) { fontSize = size; await p.setString('nextrade_font_size', size); }
    if (density != null) { layoutDensity = density; await p.setString('nextrade_layout_density', density); }
    notifyListeners();
  }

  Future<void> applyBranding({required String name, required String whatsapp, String? logo, bool clearLogo = false, String? favicon, bool clearFavicon = false}) async {
    appName = name.trim().isEmpty ? 'NexTrade' : name.trim();
    whatsappNumber = whatsapp.replaceAll(RegExp(r'[^0-9]'), '');
    if (logo != null) logoBase64 = logo;
    if (clearLogo) logoBase64 = null;
    if (favicon != null) faviconBase64 = favicon;
    if (clearFavicon) faviconBase64 = null;
    final p = await SharedPreferences.getInstance();
    await p.setString('nextrade_brand_name', appName);
    await p.setString('nextrade_whatsapp', whatsappNumber);
    if (logo != null) await p.setString('nextrade_logo_base64', logo);
    if (clearLogo) await p.remove('nextrade_logo_base64');
    if (favicon != null) await p.setString('nextrade_favicon_base64', favicon);
    if (clearFavicon) await p.remove('nextrade_favicon_base64');
    notifyListeners();
  }
}
