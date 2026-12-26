import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../services/storage_service.dart';
import 'endpoints.dart';

class ApiClient {
  static Dio? _instance;
  static Future<String?>? _refreshInFlight;
  static VoidCallback? onSessionExpired;

  static Dio get instance {
    _instance ??= _create();
    return _instance!;
  }

  static Dio _create() {
    const baseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://localhost:4001');
    final dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 10),
        headers: {'Content-Type': 'application/json'},
      ),
    );

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await StorageService.getAccessToken();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          final tenantId = await StorageService.getTenantId();
          if (tenantId != null && tenantId.isNotEmpty) {
            options.headers['X-Tenant-ID'] = tenantId;
          }
          handler.next(options);
        },
        onError: (error, handler) async {
          final request = error.requestOptions;
          final status = error.response?.statusCode;
          final isAuthEndpoint = request.path.contains('/auth/login') ||
              request.path.contains('/auth/refresh');
          final responseData = error.response?.data;
          final isBrokerAuthFailure = responseData is Map &&
              (responseData['broker']?.toString().toUpperCase() == 'ANGELONE' ||
               responseData['broker']?.toString().toUpperCase() == 'ANGEL ONE');
          final alreadyRetried = request.extra['authRetry'] == true;

          // A broker's HTTP 401 must not expire the NexTrade user session.
          if (status != 401 || isAuthEndpoint || isBrokerAuthFailure || alreadyRetried) {
            handler.next(error);
            return;
          }

          try {
            final newToken = await _refreshAccessToken(dio.options.baseUrl);
            if (newToken == null) {
              onSessionExpired?.call();
              handler.next(error);
              return;
            }

            request.headers['Authorization'] = 'Bearer $newToken';
            request.extra['authRetry'] = true;
            final response = await dio.fetch<dynamic>(request);
            handler.resolve(response);
          } catch (_) {
            onSessionExpired?.call();
            handler.next(error);
          }
        },
      ),
    );

    return dio;
  }

  static Future<String?> _refreshAccessToken(String baseUrl) {
    final pending = _refreshInFlight;
    if (pending != null) return pending;

    final future = () async {
      final refreshToken = await StorageService.getRefreshToken();
      if (refreshToken == null || refreshToken.isEmpty) return null;

      // Use a separate Dio instance so refresh requests cannot recurse through
      // the authenticated request interceptor.
      final refreshDio = Dio(BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 10),
        headers: {'Content-Type': 'application/json'},
      ));
      final response = await refreshDio.post(
        Endpoints.authRefresh,
        data: {'refreshToken': refreshToken},
      );
      final root = response.data;
      final payload = root is Map && root['data'] is Map
          ? Map<String, dynamic>.from(root['data'] as Map)
          : (root is Map ? Map<String, dynamic>.from(root) : <String, dynamic>{});
      final accessToken = payload['accessToken']?.toString();
      final rotatedRefreshToken = payload['refreshToken']?.toString();
      if (accessToken == null || accessToken.isEmpty ||
          rotatedRefreshToken == null || rotatedRefreshToken.isEmpty) {
        return null;
      }
      final tenantId = await StorageService.getTenantId() ?? '';
      await StorageService.saveSession(
        accessToken: accessToken,
        refreshToken: rotatedRefreshToken,
        tenantId: tenantId,
      );
      return accessToken;
    }();

    _refreshInFlight = future;
    return future.whenComplete(() => _refreshInFlight = null);
  }
}
