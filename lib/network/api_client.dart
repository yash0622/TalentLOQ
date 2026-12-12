import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpClient, Platform, Socket;
import 'package:flutter/foundation.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import '../services/token_storage_service.dart';
import 'cert_pinning_config.dart';

class ApiClient {
  static final ApiClient instance = ApiClient._internal();
  late final Dio dio;
  final TokenStorageService _tokenStorage = TokenStorageService();
  void Function()? onForceLogout;
  Completer<bool>? _refreshCompleter;
  Future<void>? _debugHostWarmFuture;

  ApiClient._internal() {
    dio = Dio(
      BaseOptions(
        baseUrl: _getBaseUrl(),
        connectTimeout: const Duration(seconds: 10),
        sendTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 30),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );

    if (kDebugMode &&
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        const String.fromEnvironment('API_URL').isEmpty &&
        !Platform.environment.containsKey('FLUTTER_TEST')) {
      _debugHostWarmFuture = _warmAndroidDebugHost();
    }

    // Apply TLS Certificate Pinning on native mobile/desktop platforms (bypass on Web)
    if (!kIsWeb) {
      if (dio.httpClientAdapter is IOHttpClientAdapter) {
        (dio.httpClientAdapter as IOHttpClientAdapter).createHttpClient = () {
          final client = HttpClient();
          client.badCertificateCallback = (cert, host, port) {
            return CertPinningConfig.validateCertificate(cert, host, port);
          };
          return client;
        };
      }
    }

    // Attach Dio Interceptor
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          if (_debugHostWarmFuture != null) {
            await _debugHostWarmFuture;
            _debugHostWarmFuture = null;
            options.baseUrl = dio.options.baseUrl;
          }

          // Attach persistent Device ID header
          final deviceId = await _tokenStorage.getOrCreateDeviceId();
          options.headers['X-Device-ID'] = deviceId;

          // Attach Bearer Access Token if present
          final accessToken = await _tokenStorage.getAccessToken();
          if (accessToken != null && accessToken.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $accessToken';
          }

          // Bypass ngrok free browser warning interstitial
          options.headers['ngrok-skip-browser-warning'] = 'true';

          return handler.next(options);
        },
        onError: (error, handler) async {
          // Handle 401 Unauthorized -> Attempt Silent Refresh
          if (error.response?.statusCode == 401) {
            final path = error.requestOptions.path;
            if (!path.contains('/auth/login') && !path.contains('/auth/refresh')) {
              final isRefreshed = await attemptSilentRefresh();
              if (isRefreshed) {
                // Retry original request with new token
                final newAccessToken = await _tokenStorage.getAccessToken();
                error.requestOptions.headers['Authorization'] = 'Bearer $newAccessToken';
                try {
                  final response = await dio.fetch(error.requestOptions);
                  return handler.resolve(response);
                } catch (retryError) {
                  return handler.reject(error);
                }
              } else {
                // Silent refresh failed -> Force Logout
                await _tokenStorage.clearTokens();
                onForceLogout?.call();
              }
            }
          } else if (error.response == null &&
              kDebugMode &&
              !kIsWeb &&
              defaultTargetPlatform == TargetPlatform.android &&
              const String.fromEnvironment('API_URL').isEmpty &&
              !Platform.environment.containsKey('FLUTTER_TEST') &&
              error.requestOptions.extra['_retriedDebugHost'] != true) {
            final fallbackUrl = await _findReachableAndroidDebugUrl(
              exclude: dio.options.baseUrl,
            );
            if (fallbackUrl != null) {
              dio.options.baseUrl = fallbackUrl;
              final opts = error.requestOptions.copyWith(
                baseUrl: fallbackUrl,
                extra: {
                  ...error.requestOptions.extra,
                  '_retriedDebugHost': true,
                },
              );
              try {
                final retryResponse = await dio.fetch(opts);
                return handler.resolve(retryResponse);
              } catch (retryErr) {
                if (retryErr is DioException) {
                  return handler.next(retryErr);
                }
              }
            }
          }
          return handler.next(error);
        },
      ),
    );
  }

  Future<void> _warmAndroidDebugHost() async {
    final reachable = await _findReachableAndroidDebugUrl(exclude: '');
    if (reachable != null) {
      dio.options.baseUrl = reachable;
      debugPrint('[ApiClient] Using reachable debug host: $reachable');
    } else {
      debugPrint(
        '[ApiClient] No local debug host reachable (${dio.options.baseUrl}). '
        'For physical devices, run `adb reverse tcp:8000 tcp:8000` or pass '
        '--dart-define=API_URL=http://<PC_IP>:8000.',
      );
    }
  }

  static const String _devLanUrl = String.fromEnvironment('DEV_LAN_URL');
  static const String _devTunnelUrl = String.fromEnvironment(
    'DEV_TUNNEL_URL',
    defaultValue: 'https://unrecorded-unpretended-loretta.ngrok-free.dev',
  );

  Future<String?> _findReachableAndroidDebugUrl({required String exclude}) async {
    final candidates = <String>[
      if (_devLanUrl.trim().isNotEmpty) _devLanUrl.trim(),
      'http://127.0.0.1:8000',
      'http://10.0.2.2:8000',
    ].where((candidate) => candidate != exclude).toList();

    if (candidates.isNotEmpty) {
      final results = await Future.wait(
        candidates.map((candidate) async {
          final uri = Uri.parse(candidate);
          try {
            final socket = await Socket.connect(
              uri.host,
              uri.port,
              timeout: const Duration(milliseconds: 450),
            );
            socket.destroy();
            return candidate;
          } catch (_) {
            return null;
          }
        }),
      );

      for (final reachable in results) {
        if (reachable != null) return reachable;
      }
    }

    final tunnel = _devTunnelUrl.trim();
    if (tunnel.isNotEmpty &&
        tunnel != exclude &&
        await _isHealthyBackendUrl(tunnel)) {
      return tunnel;
    }
    return null;
  }

  Future<bool> _isHealthyBackendUrl(String baseUrl) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 2)
      ..badCertificateCallback = CertPinningConfig.validateCertificate;
    try {
      final req = await client
          .getUrl(Uri.parse('$baseUrl/health'))
          .timeout(const Duration(seconds: 2));
      req.headers.set('ngrok-skip-browser-warning', 'true');
      req.headers.set('Accept', 'application/json');
      final res = await req.close().timeout(const Duration(seconds: 2));
      if (res.statusCode != 200) return false;
      final body = await res
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 2));
      final parsed = jsonDecode(body);
      return parsed is Map && parsed['status'] == 'healthy';
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  String _getBaseUrl() {
    const envUrl = String.fromEnvironment('API_URL');
    if (envUrl.isNotEmpty) {
      return envUrl;
    }

    // In local debug mode, default to loopback (override with --dart-define=API_URL=... for physical devices)
    if (kDebugMode) {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        return 'http://10.0.2.2:8000';
      }
      return 'http://127.0.0.1:8000';
    }

    if (kIsWeb) {
      return '/api';
    }

    throw StateError(
      'API_URL not set. Pass --dart-define=API_URL=https://your-backend-url at build time.',
    );
  }

  Future<bool> attemptSilentRefresh() async {
    if (_refreshCompleter != null) {
      return _refreshCompleter!.future;
    }

    final completer = Completer<bool>();
    _refreshCompleter = completer;

    try {
      final refreshToken = await _tokenStorage.getRefreshToken();
      if (refreshToken == null || refreshToken.isEmpty) {
        completer.complete(false);
        return false;
      }

      final response = await dio.post(
        '/auth/refresh',
        data: {'refresh_token': refreshToken},
        options: Options(headers: {'Authorization': ''}),
      );

      if (response.statusCode == 200 && response.data != null) {
        final newAccessToken = response.data['access_token'];
        final newRefreshToken = response.data['refresh_token'];
        if (newAccessToken != null && newRefreshToken != null) {
          await _tokenStorage.saveAccessToken(newAccessToken);
          await _tokenStorage.saveRefreshToken(newRefreshToken);
          completer.complete(true);
          return true;
        }
      }
      completer.complete(false);
      return false;
    } catch (e) {
      debugPrint('[ApiClient] Silent refresh failed: $e');
      if (!completer.isCompleted) {
        completer.complete(false);
      }
      return false;
    } finally {
      _refreshCompleter = null;
    }
  }
}