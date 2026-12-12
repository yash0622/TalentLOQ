import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talentloq/network/api_client.dart';
import 'package:talentloq/screens/auth/onboarding_screen.dart';
import 'package:talentloq/theme/auth_theme.dart';
import 'package:talentloq/widgets/auth/auth_mode_switch.dart';

class _MockAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;

  _MockAdapter(this.handler);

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

  group('OnboardingScreen minimal UI, sliding switch, and auto role detection', () {
    late HttpClientAdapter originalAdapter;

    setUp(() {
      FlutterSecureStorage.setMockInitialValues({});
      originalAdapter = ApiClient.instance.dio.httpClientAdapter;
    });

    tearDown(() {
      ApiClient.instance.dio.httpClientAdapter = originalAdapter;
    });

    Widget wrapScreen({
      bool disableAnimations = false,
      double textScale = 1.0,
    }) {
      return MaterialApp(
        theme: ThemeData.light(useMaterial3: true).copyWith(
          extensions: const [AuthTheme.light],
        ),
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(360, 740),
            textScaler: TextScaler.linear(textScale),
            disableAnimations: disableAnimations,
          ),
          child: OnboardingScreen(onLoginComplete: () {}),
        ),
      );
    }

    testWidgets(
        'renders minimal card-wrapped Login / Sign up views without Remember me, Mobile number, or big headings on 360px phone at 1.3x text scale',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 740));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(wrapScreen(textScale: 1.3));
      await tester.pumpAndSettle();

      // Zero recruiter selector UI and removed Remember me / Mobile number
      expect(find.text('Recruiter'), findsNothing);
      expect(find.text('Student'), findsNothing);
      expect(find.textContaining('I am a recruiter'), findsNothing);
      expect(find.text('Remember me'), findsNothing);
      expect(find.byType(Switch), findsNothing);
      expect(find.text('Mobile number'), findsNothing);
      expect(find.byKey(const ValueKey('signup_mobile_field')), findsNothing);

      // Uses high-contrast light icon asset on light surface
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Image &&
              w.image is AssetImage &&
              (w.image as AssetImage).assetName ==
                  'assets/logo/talentloq_icon_light.png',
        ),
        findsOneWidget,
      );

      // Login view visible inside card, without big Login heading (only switch + CTA have 'Login')
      expect(find.byType(AuthModeSwitch), findsOneWidget);
      expect(find.byKey(const ValueKey('auth_form_card')), findsOneWidget);
      expect(find.text('Login'), findsNWidgets(2));
      expect(find.text('Sign in to continue.'), findsOneWidget);
      expect(find.text('Forgot password?'), findsOneWidget);
      expect(find.byTooltip('Show password'), findsOneWidget);

      // Type email and switch to Sign up -> email preserved, Forgot password? hidden
      await tester.enterText(
        find.byKey(const ValueKey('auth_email_field')),
        'student@gsfcuniversity.ac.in',
      );
      await tester.tap(find.text('Sign up').first);
      await tester.pumpAndSettle();

      expect(find.text('Create an account to get started.'), findsOneWidget);
      expect(find.text('Sign up'), findsNWidgets(2));
      expect(find.text('Forgot password?'), findsNothing);
      expect(find.text('Remember me'), findsNothing);
      expect(find.byKey(const ValueKey('signup_mobile_field')), findsNothing);
      expect(
        find.byKey(const ValueKey('signup_full_name_field')),
        findsOneWidget,
      );

      final preservedEmail = tester.widget<TextFormField>(
        find.byKey(const ValueKey('auth_email_field')),
      );
      expect(preservedEmail.controller?.text, 'student@gsfcuniversity.ac.in');
    });

    testWidgets('supports reduced motion switch cleanly', (tester) async {
      await tester.pumpWidget(wrapScreen(disableAnimations: true));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Sign up').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 180));
      expect(find.text('Create an account to get started.'), findsOneWidget);
      expect(find.text('Forgot password?'), findsNothing);

      await tester.tap(find.text('Login').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 180));
      expect(find.text('Sign in to continue.'), findsOneWidget);
      expect(find.text('Forgot password?'), findsOneWidget);
    });

    testWidgets('allows original recruiter email login and hides Retry on 401 wrong credentials', (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 740));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      var postedEmail = '';
      ApiClient.instance.dio.httpClientAdapter = _MockAdapter((options) async {
        postedEmail = (options.data as Map)['email'] as String;
        return ResponseBody.fromString(
          jsonEncode({'detail': 'Invalid email or password'}),
          401,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      await tester.pumpWidget(wrapScreen());
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('auth_email_field')),
        'talentloq.recruiter@gmail.com',
      );
      await tester.enterText(
        find.byKey(const ValueKey('password_login')),
        'WrongPass1!',
      );
      final submitFinder = find.byKey(const ValueKey('cta_false'));
      await tester.ensureVisible(submitFinder);
      await tester.tap(submitFinder);
      await tester.pumpAndSettle();

      expect(postedEmail, 'talentloq.recruiter@gmail.com');
      expect(find.text('Email or password is incorrect.'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
    });

    testWidgets('shows Retry action on network connection error', (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 740));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      ApiClient.instance.dio.httpClientAdapter = _MockAdapter((options) async {
        throw DioException.connectionError(
          requestOptions: options,
          reason: 'Socket unreachable',
        );
      });

      await tester.pumpWidget(wrapScreen());
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('auth_email_field')),
        '24bt04d231@gsfcuniversity.ac.in',
      );
      await tester.enterText(
        find.byKey(const ValueKey('password_login')),
        'Chintan@1303',
      );
      final submitFinder = find.byKey(const ValueKey('cta_false'));
      await tester.ensureVisible(submitFinder);
      await tester.tap(submitFinder);
      await tester.pumpAndSettle();

      expect(
        find.text("Can't reach the server. Check your connection and try again."),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsOneWidget);
    });
  });
}
