import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talentloq/network/api_client.dart';
import 'package:talentloq/services/auth_service.dart';

class _StubAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;

  _StubAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => handler(options);

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AuthService Unit Tests & Regression Suite', () {
    late AuthService authService;
    late HttpClientAdapter originalAdapter;

    setUp(() {
      FlutterSecureStorage.setMockInitialValues({});
      originalAdapter = ApiClient.instance.dio.httpClientAdapter;
      authService = AuthService();
    });

    tearDown(() {
      ApiClient.instance.dio.httpClientAdapter = originalAdapter;
    });

    test('Unregistered domain email throws registration restriction exception', () async {
      expect(
        () async => await authService.register(
          fullName: 'Test Student',
          email: 'user@gmail.com',
          password: 'Password123!',
          education: 'B.Tech CS',
          cgpa: 8.5,
          skills: ['Flutter', 'Python'],
        ),
        throwsA(isA<Exception>()),
      );
    });

    test('Transient network failure retries once and throws retryable network AuthException', () async {
      var attempts = 0;
      ApiClient.instance.dio.httpClientAdapter = _StubAdapter((options) async {
        attempts++;
        throw DioException.connectionError(
          requestOptions: options,
          reason: 'Connection refused',
        );
      });

      await expectLater(
        authService.login(
          email: 'unregistered_random_user_12345@gsfcuniversity.ac.in',
          password: 'WrongPassword123!',
        ),
        throwsA(
          isA<AuthException>()
              .having((e) => e.kind, 'kind', AuthErrorKind.network)
              .having((e) => e.isRetryable, 'isRetryable', isTrue)
              .having(
                (e) => e.message,
                'message',
                "Can't reach the server. Check your connection and try again.",
              ),
        ),
      );
      expect(attempts, 2);
    });

    test('HTTP 401 returns non-retryable invalid credentials AuthException without retry', () async {
      var attempts = 0;
      ApiClient.instance.dio.httpClientAdapter = _StubAdapter((options) async {
        attempts++;
        return ResponseBody.fromString(
          jsonEncode({'detail': 'Invalid email or password'}),
          401,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      await expectLater(
        authService.login(
          email: 'telentloqrecruiter@gmail.com',
          password: 'WrongPassword123!',
        ),
        throwsA(
          isA<AuthException>()
              .having((e) => e.kind, 'kind', AuthErrorKind.invalidCredentials)
              .having((e) => e.isRetryable, 'isRetryable', isFalse)
              .having((e) => e.message, 'message', 'Email or password is incorrect.'),
        ),
      );
      expect(attempts, 1);
    });

    test('HTTP 500 returns retryable server AuthException', () async {
      ApiClient.instance.dio.httpClientAdapter = _StubAdapter((options) async {
        return ResponseBody.fromString(
          jsonEncode({'detail': 'Internal error'}),
          500,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      await expectLater(
        authService.login(
          email: '24bt04d231@gsfcuniversity.ac.in',
          password: 'Password123!',
        ),
        throwsA(
          isA<AuthException>()
              .having((e) => e.kind, 'kind', AuthErrorKind.server)
              .having((e) => e.isRetryable, 'isRetryable', isTrue)
              .having(
                (e) => e.message,
                'message',
                'Something went wrong on our side. Try again in a moment.',
              ),
        ),
      );
    });
  });
}
