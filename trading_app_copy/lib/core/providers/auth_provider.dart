import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart';
import '../api/api_client.dart';
import '../api/endpoints.dart';
import '../services/storage_service.dart';

enum UserRole { superAdmin, saasAdmin, trader, viewer }

extension UserRoleExtension on UserRole {
  String get displayName {
    switch (this) {
      case UserRole.superAdmin: return 'Super Admin';
      case UserRole.saasAdmin: return 'SaaS Admin';
      case UserRole.trader: return 'Trader';
      case UserRole.viewer: return 'Viewer';
    }
  }
}

class AuthState {
  final bool isAuthenticated;
  final bool isInitializing;
  final UserRole? role;
  final String? name;
  final String? email;
  final String? tenantId;
  final String? accessToken;
  final String? refreshToken;
  final String? error;
  final dynamic user;
  final bool hasAcceptedRiskDisclaimer;
  final bool riskDisclaimerStatusLoaded;

  AuthState({
    this.isAuthenticated = false,
    this.isInitializing = false,
    this.role,
    this.name,
    this.email,
    this.tenantId,
    this.accessToken,
    this.refreshToken,
    this.error,
    this.user,
    this.hasAcceptedRiskDisclaimer = false,
    this.riskDisclaimerStatusLoaded = false,
  });

  AuthState copyWith({
    bool? isAuthenticated,
    bool? isInitializing,
    UserRole? role,
    String? name,
    String? email,
    String? tenantId,
    String? accessToken,
    String? refreshToken,
    String? error,
    dynamic user,
    bool? hasAcceptedRiskDisclaimer,
    bool? riskDisclaimerStatusLoaded,
  }) => AuthState(
    isAuthenticated: isAuthenticated ?? this.isAuthenticated,
    isInitializing: isInitializing ?? this.isInitializing,
    role: role ?? this.role,
    name: name ?? this.name,
    email: email ?? this.email,
    tenantId: tenantId ?? this.tenantId,
    accessToken: accessToken ?? this.accessToken,
    refreshToken: refreshToken ?? this.refreshToken,
    error: error ?? this.error,
    user: user ?? this.user,
    hasAcceptedRiskDisclaimer: hasAcceptedRiskDisclaimer ?? this.hasAcceptedRiskDisclaimer,
    riskDisclaimerStatusLoaded: riskDisclaimerStatusLoaded ?? this.riskDisclaimerStatusLoaded,
  );
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);

class AuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() => AuthState(isInitializing: true);

  UserRole _parseRole(dynamic value) {
    final role = (value ?? '').toString().toLowerCase();
    if (role.contains('super_admin')) return UserRole.superAdmin;
    if (role.contains('saas_admin')) return UserRole.saasAdmin;
    if (role.contains('trader')) return UserRole.trader;
    return UserRole.viewer;
  }

  Future<bool> login(String email, String password, String tenantSlug) async {
    try {
      final res = await ApiClient.instance.post(
        Endpoints.authLogin,
        data: {'email': email, 'password': password, 'deviceId': 'flutter-web'},
        options: Options(headers: {'x-tenant-id': tenantSlug}),
      );
      final payload = Map<String, dynamic>.from(res.data['data'] as Map);
      final user = payload['user'] is Map
          ? Map<String, dynamic>.from(payload['user'] as Map)
          : <String, dynamic>{'email': email};
      final accessToken = payload['accessToken']?.toString();
      final refreshToken = payload['refreshToken']?.toString();
      if (accessToken == null || refreshToken == null) {
        throw Exception('The API did not return valid session tokens');
      }
      await StorageService.saveSession(
        accessToken: accessToken,
        refreshToken: refreshToken,
        tenantId: user['tenantId']?.toString() ?? tenantSlug,
        user: user,
      );
      state = AuthState(
        isAuthenticated: true,
        isInitializing: true,
        role: _parseRole(user['role'] ?? (user['roles'] is List && (user['roles'] as List).isNotEmpty ? user['roles'][0] : null)),
        name: user['name']?.toString() ?? email.split('@').first,
        email: user['email']?.toString() ?? email,
        tenantId: user['tenantId']?.toString() ?? tenantSlug,
        accessToken: accessToken,
        refreshToken: refreshToken,
        user: user,
        hasAcceptedRiskDisclaimer: false,
        riskDisclaimerStatusLoaded: false,
      );
      await refreshRiskDisclaimerStatus();
      return true;
    } on DioException catch (e) {
      final body = e.response?.data;
      String? serverMessage;
      if (body is Map) {
        final error = body['error'];
        if (error is Map && error['message'] != null) {
          final message = error['message'];
          serverMessage = message is List ? message.join(' · ') : message.toString();
        } else if (body['message'] != null) {
          final message = body['message'];
          serverMessage = message is List ? message.join(' · ') : message.toString();
        } else if (error is String && error.trim().isNotEmpty) {
          serverMessage = error;
        }
      } else if (body is String && body.trim().isNotEmpty) {
        serverMessage = body;
      }
      final status = e.response?.statusCode;
      final detail = serverMessage?.trim();
      final message = detail != null && detail.isNotEmpty
          ? detail
          : status == 401
              ? 'Invalid email, password, or inactive account. Check your credentials and workspace.'
              : status == 403
                  ? 'Your account does not have permission to sign in to this workspace.'
                  : status == 404
                      ? 'Login service or workspace was not found. Check the API URL and workspace name.'
                      : status != null
                          ? 'Sign-in failed (HTTP ' + status.toString() + '). ' + (e.message ?? 'Please try again.')
                          : 'Cannot reach the NexTrade server. Check your connection and API server.';
      state = AuthState(error: message);
      return false;
    } catch (e) {
      state = AuthState(error: e.toString());
      return false;
    }
  }

  Future<void> restoreSession() async {
    try {
      final token = await StorageService.getAccessToken();
      if (token == null || token.isEmpty) {
        state = AuthState(isInitializing: false);
        return;
      }
      final response = await ApiClient.instance.get(Endpoints.authMe);
      final raw = response.data is Map ? response.data['data'] : null;
      final user = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
      final roles = user['roles'] is List ? user['roles'] as List : <dynamic>[];
      state = AuthState(
        isInitializing: true,
        isAuthenticated: true,
        role: _parseRole(user['role'] ?? (roles.isNotEmpty ? roles.first : null)),
        name: user['name']?.toString() ?? user['email']?.toString().split('@').first,
        email: user['email']?.toString(),
        tenantId: user['tenantId']?.toString() ?? await StorageService.getTenantId(),
        accessToken: token,
        user: user,
        hasAcceptedRiskDisclaimer: false,
        riskDisclaimerStatusLoaded: false,
      );
      await refreshRiskDisclaimerStatus();
    } catch (_) {
      await StorageService.clear();
      state = AuthState(isInitializing: false, error: 'Session expired. Please sign in again.');
    }
  }

  Future<bool> refreshRiskDisclaimerStatus() async {
    if (!state.isAuthenticated) return false;
    try {
      final response = await ApiClient.instance.get(Endpoints.authRiskDisclaimerStatus);
      final root = response.data;
      final payload = root is Map && root['data'] is Map ? root['data'] as Map : root;
      if (payload is! Map || payload['accepted'] is! bool) {
        throw Exception('The server returned an invalid risk-disclaimer status.');
      }
      state = state.copyWith(
        isInitializing: false,
        hasAcceptedRiskDisclaimer: payload['accepted'] == true,
        riskDisclaimerStatusLoaded: true,
      );
      return true;
    } catch (_) {
      state = state.copyWith(
        isInitializing: false,
        riskDisclaimerStatusLoaded: false,
        error: 'Unable to verify your saved risk-disclaimer acceptance. Please retry.',
      );
      return false;
    }
  }

  Future<bool> recordRiskDisclaimerAcceptance() async {
    if (!state.isAuthenticated) return false;
    try {
      final response = await ApiClient.instance.post(
        Endpoints.authRiskDisclaimerAccept,
        data: const {},
      );
      final root = response.data;
      final payload = root is Map && root['data'] is Map ? root['data'] as Map : root;
      if (payload is! Map || payload['saved'] != true) return false;
      state = state.copyWith(hasAcceptedRiskDisclaimer: true, riskDisclaimerStatusLoaded: true);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> expireSession() async {
    await StorageService.clear();
    state = AuthState(error: 'Session expired. Please sign in again.');
  }

  void applyProfile(Map<String, dynamic> profile) {
    final current = state.user is Map ? Map<String, dynamic>.from(state.user as Map) : <String, dynamic>{};
    current.addAll(profile);
    final first = (current['firstName'] ?? '').toString().trim();
    final last = (current['lastName'] ?? '').toString().trim();
    final displayName = [first, last].where((part) => part.isNotEmpty).join(' ');
    state = state.copyWith(
      name: displayName.isEmpty ? state.name : displayName,
      user: current,
    );
  }

  Future<void> logout() async {
    try {
      await ApiClient.instance.post(Endpoints.authLogout);
    } catch (_) {
      // Clear the local session even if the server is unreachable.
    }
    await StorageService.clear();
    state = AuthState();
  }

  set isAuthenticated(bool value) {
    state = state.copyWith(isAuthenticated: value);
  }
}
