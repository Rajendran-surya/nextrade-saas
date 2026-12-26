import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class StorageService {
  static const _accessToken = 'access_token';
  static const _refreshToken = 'refresh_token';
  static const _tenantId = 'tenant_id';
  static const _user = 'user';
  static const _savedEmail = 'saved_login_email';
  static const _savedPassword = 'saved_login_password';
  static const _savedTenant = 'saved_login_tenant';

  static final FlutterSecureStorage _secure = const FlutterSecureStorage();

  static Future<void> saveSession({
    required String accessToken,
    required String refreshToken,
    required String tenantId,
    Map<String, dynamic>? user,
  }) async {
    await _secure.write(key: _accessToken, value: accessToken);
    await _secure.write(key: _refreshToken, value: refreshToken);
    await _secure.write(key: _tenantId, value: tenantId);
    if (user != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_user, user.toString());
    }
  }

  static Future<void> saveLoginCredentials({required String email, required String password, required String tenantId}) async {
    await _secure.write(key: _savedEmail, value: email);
    await _secure.write(key: _savedPassword, value: password);
    await _secure.write(key: _savedTenant, value: tenantId);
  }

  static Future<Map<String, String?>> getLoginCredentials() async => {
    'email': await _secure.read(key: _savedEmail),
    'password': await _secure.read(key: _savedPassword),
    'tenantId': await _secure.read(key: _savedTenant),
  };

  static Future<void> clearLoginCredentials() async {
    await _secure.delete(key: _savedEmail);
    await _secure.delete(key: _savedPassword);
    await _secure.delete(key: _savedTenant);
  }

  static Future<String?> getAccessToken() => _secure.read(key: _accessToken);
  static Future<String?> getRefreshToken() => _secure.read(key: _refreshToken);
  static Future<String?> getTenantId() => _secure.read(key: _tenantId);

  static Future<void> clear() async {
    await _secure.delete(key: _accessToken);
    await _secure.delete(key: _refreshToken);
    await _secure.delete(key: _tenantId);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_user);
  }
}