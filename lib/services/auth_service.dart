import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../core/auth/role_resolver.dart';
import '../network/api_client.dart';
import '../utils/jwt_decoder_util.dart';
import 'token_storage_service.dart';

enum AuthErrorKind {
  invalidCredentials,
  network,
  server,
  accountOrRole,
  rateLimited,
  unknown,
}

class AuthException implements Exception {
  final String message;
  final AuthErrorKind kind;
  final int? statusCode;

  const AuthException(
    this.message, {
    required this.kind,
    this.statusCode,
  });

  bool get isRetryable =>
      kind == AuthErrorKind.network || kind == AuthErrorKind.server;

  @override
  String toString() => message;
}

enum AuthStatus {
  success,
  otpRequired,
  untrustedDeviceBlocked,
  error,
}

class AuthLoginResult {
  final AuthStatus status;
  final String? message;
  final String? tempToken;
  final bool mustChangePassword;

  AuthLoginResult({
    required this.status,
    this.message,
    this.tempToken,
    this.mustChangePassword = false,
  });
}

class AuthService {
  final Dio _dio = ApiClient.instance.dio;
  final TokenStorageService _tokenStorage = TokenStorageService();

  // In-memory registered user cache
  static final Set<String> _registeredEmailsSet = {};

  /// Student Registration (POST /auth/register)
  Future<bool> register({
    required String fullName,
    required String email,
    required String password,
    String education = '',
    double cgpa = 0.0,
    int activeBacklogs = 0,
    int closedBacklogs = 0,
    List<String> skills = const [],
  }) async {
    final cleanName = fullName.trim().isEmpty ? 'Student User' : fullName.trim();
    final cleanEmail = RoleResolver.normalizeEmail(email);
    final cleanPassword = password.trim();

    if (RoleResolver.isReservedRecruiterEmail(cleanEmail)) {
      throw Exception('Recruiter accounts cannot self-register. Please sign in with this email.');
    }

    // Campus domain check delegated to centralized RoleResolver
    if (!RoleResolver.isStudentEmail(cleanEmail)) {
      throw Exception('Only GSFC University student emails (@gsfcuniversity.ac.in) are allowed to register.');
    }

    final cleanEducation = education.trim().isEmpty ? 'Pending Document Verification' : education.trim();
    final cleanCgpa = (cgpa < 0.0 || cgpa > 10.0) ? 0.0 : cgpa;
    final cleanSkills = skills;

    try {
      final response = await _dio.post(
        '/auth/register',
        data: {
          'full_name': cleanName,
          'email': cleanEmail,
          'password': cleanPassword,
          'education': cleanEducation,
          'CGPA': cleanCgpa,
          'active_backlogs': activeBacklogs,
          'closed_backlogs': closedBacklogs,
          'skills': cleanSkills,
        },
        options: Options(
          headers: {'Content-Type': 'application/json'},
        ),
      );

      if (response.statusCode == 201 || response.statusCode == 200) {
        _registeredEmailsSet.add(cleanEmail);
        await _tokenStorage.saveRegisteredEmail(cleanEmail);
        // Password hashed on server; not stored in plaintext
        await _tokenStorage.saveStudentProfile(
          email: cleanEmail,
          fullName: cleanName,
          education: cleanEducation,
          cgpa: cleanCgpa,
          activeBacklogs: activeBacklogs,
          closedBacklogs: closedBacklogs,
          skills: cleanSkills,
        );
        return true;
      }
      return false;
    } on DioException catch (e) {
      if (e.response != null && e.response?.data != null) {
        final data = e.response?.data;
        if (data is Map && data.containsKey('detail')) {
          final detail = data['detail'];
          if (detail is String) {
            throw Exception(detail);
          } else if (detail is List && detail.isNotEmpty) {
            final firstItem = detail.first;
            if (firstItem is Map && firstItem.containsKey('msg')) {
              final locList = (firstItem['loc'] as List?)?.where((x) => x.toString() != 'body').toList();
              final locStr = locList != null && locList.isNotEmpty ? locList.join(' -> ') : '';
              final msg = firstItem['msg'].toString();
              throw Exception(locStr.isNotEmpty ? "Field '$locStr': $msg" : msg);
            }
          }
        }
      }
      throw Exception('Cannot connect to backend server. Please make sure the backend server is reachable.');
    }
  }

  /// Login Method (POST /auth/login) - Handles 2-Step Recruiter Flow & Student Direct Login
  Future<AuthLoginResult> login({
    required String email,
    required String password,
    String? captchaToken,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    final cleanPassword = password.trim();
    final payload = <String, dynamic>{
      'email': cleanEmail,
      'password': cleanPassword,
    };
    if (captchaToken != null && captchaToken.isNotEmpty) {
      payload['captcha_token'] = captchaToken;
    }

    const int maxAttempts = 2; // Initial try + 1 automatic retry for transient network failures
    for (int attempt = 1; attempt <= maxAttempts; attempt++) {
      final url = '${_dio.options.baseUrl}/auth/login';
      if (kDebugMode) {
        debugPrint(
          '[AuthService] POST $url (attempt $attempt/$maxAttempts, email=$cleanEmail)',
        );
      }

      try {
        final response = await _dio.post('/auth/login', data: payload);
        final data = response.data;

        if (kDebugMode) {
          final safeSummary = data is Map
              ? data.map(
                  (k, v) => MapEntry(
                    k,
                    (k == 'access_token' ||
                            k == 'refresh_token' ||
                            k == 'temp_token')
                        ? '<redacted>'
                        : v,
                  ),
                )
              : data;
          debugPrint(
            '[AuthService] Response ${response.statusCode} $url -> $safeSummary',
          );
        }

        if (data is Map<String, dynamic>) {
          // Recruiter 2-Step Flow: OTP Required
          if (data['status'] == 'otp_required') {
            return AuthLoginResult(
              status: AuthStatus.otpRequired,
              message: data['message'] ?? 'OTP verification required',
              tempToken: data['temp_token'],
            );
          }

          // Direct Login Success (Student / Fully Authenticated)
          if (data.containsKey('access_token') &&
              data.containsKey('refresh_token')) {
            final accessToken = data['access_token'] as String;
            final refreshToken = data['refresh_token'] as String;
            final mustChange = data['must_change_password'] as bool? ?? false;

            await _tokenStorage.saveAccessToken(accessToken);
            await _tokenStorage.saveRefreshToken(refreshToken);

            final role =
                JwtDecoderUtil.getRoleFromToken(accessToken) ?? 'student';
            await _tokenStorage.saveUserRole(role);
            await _tokenStorage.saveIsLoggedIn(true);

            return AuthLoginResult(
              status: AuthStatus.success,
              mustChangePassword: mustChange,
            );
          }
        }

        throw const AuthException(
          'Something went wrong. Please try again.',
          kind: AuthErrorKind.unknown,
        );
      } on DioException catch (e) {
        final statusCode = e.response?.statusCode;
        final rawData = e.response?.data;

        if (kDebugMode) {
          debugPrint(
            '[AuthService] Login DioException ($url): '
            'type=${e.type.name}, status=$statusCode, '
            'errorType=${e.error?.runtimeType}, error=${e.error ?? e.message}, '
            'body=$rawData',
          );
        }

        if (e.response == null &&
            _isTransientNetworkError(e) &&
            attempt < maxAttempts) {
          await Future<void>.delayed(const Duration(milliseconds: 400));
          continue;
        }

        if (e.response != null) {
          final detail = _extractDetail(rawData);

          if (statusCode == 429) {
            throw AuthException(
              detail ??
                  'Too many login attempts. Please wait a moment before trying again.',
              kind: AuthErrorKind.rateLimited,
              statusCode: statusCode,
            );
          }

          if (statusCode == 403 &&
              detail != null &&
              detail.contains('Unrecognized device')) {
            return AuthLoginResult(
              status: AuthStatus.untrustedDeviceBlocked,
              message: detail,
            );
          }

          if (statusCode == 401 || statusCode == 403) {
            throw AuthException(
              'Email or password is incorrect.',
              kind: AuthErrorKind.invalidCredentials,
              statusCode: statusCode,
            );
          }

          if (statusCode == 400 || statusCode == 404 || statusCode == 422) {
            final friendly = (detail == null || detail.isEmpty)
                ? 'Account not found or not eligible for sign in.'
                : (detail == 'Incorrect email'
                    ? "This email can't be used to sign in. Check your email or create an account."
                    : detail);
            throw AuthException(
              friendly,
              kind: AuthErrorKind.accountOrRole,
              statusCode: statusCode,
            );
          }

          if (statusCode != null && statusCode >= 500) {
            throw AuthException(
              'Something went wrong on our side. Try again in a moment.',
              kind: AuthErrorKind.server,
              statusCode: statusCode,
            );
          }

          throw AuthException(
            detail ?? 'Something went wrong. Please try again.',
            kind: AuthErrorKind.unknown,
            statusCode: statusCode,
          );
        }

        if (_isTransientNetworkError(e) ||
            e.type == DioExceptionType.badCertificate) {
          throw const AuthException(
            "Can't reach the server. Check your connection and try again.",
            kind: AuthErrorKind.network,
          );
        }

        throw const AuthException(
          'Something went wrong. Please try again.',
          kind: AuthErrorKind.unknown,
        );
      } on AuthException {
        rethrow;
      } catch (e, st) {
        if (kDebugMode) {
          debugPrint('[AuthService] Unexpected login error (${e.runtimeType}): $e\n$st');
        }
        throw const AuthException(
          'Something went wrong. Please try again.',
          kind: AuthErrorKind.unknown,
        );
      }
    }

    throw const AuthException(
      "Can't reach the server. Check your connection and try again.",
      kind: AuthErrorKind.network,
    );
  }

  static bool _isTransientNetworkError(DioException e) {
    return e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.sendTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.connectionError ||
        e.type == DioExceptionType.unknown;
  }

  static String? _extractDetail(dynamic data) {
    if (data is Map && data['detail'] != null) {
      final text = data['detail'].toString().trim();
      return text.isEmpty ? null : text;
    }
    if (data is String && data.trim().isNotEmpty) {
      return data.trim();
    }
    return null;
  }

  /// Verify Recruiter 6-Digit OTP (POST /auth/verify-otp)
  Future<AuthLoginResult> verifyOtp({
    required String tempToken,
    required String otp,
  }) async {
    try {
      final response = await _dio.post('/auth/verify-otp', data: {
        'temp_token': tempToken,
        'otp': otp,
      });

      final data = response.data;
      if (data is Map<String, dynamic> && data.containsKey('access_token')) {
        final accessToken = data['access_token'] as String;
        final refreshToken = data['refresh_token'] as String;
        final mustChange = data['must_change_password'] as bool? ?? false;

        await _tokenStorage.saveAccessToken(accessToken);
        await _tokenStorage.saveRefreshToken(refreshToken);

        final role = JwtDecoderUtil.getRoleFromToken(accessToken) ?? 'recruiter';
        await _tokenStorage.saveUserRole(role);
        await _tokenStorage.saveIsLoggedIn(true);

        return AuthLoginResult(
          status: AuthStatus.success,
          mustChangePassword: mustChange,
        );
      }
      return AuthLoginResult(status: AuthStatus.error, message: 'OTP verification failed');
    } on DioException catch (e) {
      if (e.response != null && e.response?.data != null) {
        final msg = e.response?.data['detail'] ?? 'Invalid or expired OTP';
        throw Exception(msg.toString());
      }
      throw Exception('Network error during OTP verification. Please verify server connection.');
    } catch (_) {
      throw Exception('Network error during OTP verification. Please verify server connection.');
    }
  }

  /// Fetch user notifications and direct messages (GET /auth/notifications)
  Future<Map<String, dynamic>> getUserNotifications() async {
    try {
      final response = await _dio.get('/auth/notifications');
      if (response.statusCode == 200 && response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
    } catch (_) {}
    return {'notifications': [], 'messages': []};
  }

  /// Register device FCM token (POST /notifications/device-token) with single retry.
  Future<bool> registerDeviceToken(String fcmToken) async {
    final payload = {
      'token': fcmToken,
      'platform': defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
      'app_version': '1.0.0',
    };
    for (int attempt = 0; attempt < 2; attempt++) {
      try {
        final response = await _dio.post('/notifications/device-token', data: payload);
        if (response.statusCode == 200) return true;
      } catch (e) {
        debugPrint('[AuthService] registerDeviceToken attempt ${attempt + 1} failed: $e');
        if (attempt == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 1200));
        }
      }
    }
    return false;
  }

  /// Logout (POST /auth/logout)
  Future<void> logout() async {
    try {
      final refreshToken = await _tokenStorage.getRefreshToken();
      await Future.wait([
        _dio.delete('/notifications/device-token').catchError((_) => Response(requestOptions: RequestOptions())),
        if (refreshToken != null && refreshToken.isNotEmpty)
          _dio.post('/auth/logout', data: {'refresh_token': refreshToken}).catchError((_) => Response(requestOptions: RequestOptions())),
      ]).timeout(const Duration(seconds: 2), onTimeout: () => []);
    } catch (_) {
      // Ignore errors on logout
    } finally {
      await _tokenStorage.clearTokens();
    }
  }

  /// Request Password Reset OTP (POST /auth/forgot-password)
  Future<Map<String, dynamic>> forgotPassword(String email) async {
    try {
      final response = await _dio.post(
        '/auth/forgot-password',
        data: {'email': email.trim().toLowerCase()},
      );
      if (response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
      return {'message': 'Verification code sent.'};
    } on DioException catch (e) {
      final errorDetail = e.response?.data is Map
          ? (e.response?.data['detail'] ?? e.response?.data['message'] ?? e.message)
          : e.message;
      throw Exception(errorDetail ?? 'Failed to request password reset.');
    }
  }

  /// Reset Password with OTP (POST /auth/reset-password)
  Future<Map<String, dynamic>> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
  }) async {
    try {
      final response = await _dio.post(
        '/auth/reset-password',
        data: {
          'email': email.trim().toLowerCase(),
          'otp': otp.trim(),
          'new_password': newPassword.trim(),
        },
      );
      if (response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
      return {'message': 'Password reset successfully.'};
    } on DioException catch (e) {
      final errorDetail = e.response?.data is Map
          ? (e.response?.data['detail'] ?? e.response?.data['message'] ?? e.message)
          : e.message;
      throw Exception(errorDetail ?? 'Failed to reset password.');
    }
  }
}