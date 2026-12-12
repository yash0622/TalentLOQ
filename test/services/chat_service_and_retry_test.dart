import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talentloq/core/theme/chat_theme.dart';
import 'package:talentloq/models/models.dart';
import 'package:talentloq/network/api_client.dart';
import 'package:talentloq/screens/chat/chat_screen.dart';
import 'package:talentloq/services/chat_service.dart';
import 'package:talentloq/widgets/chat/user_message_bubble.dart';

typedef _AdapterHandler = Future<ResponseBody> Function(RequestOptions options);

class _MockHttpClientAdapter implements HttpClientAdapter {
  final _AdapterHandler handler;

  _MockHttpClientAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ChatService AI error surfacing & ChatScreen retry deduplication', () {
    late HttpClientAdapter originalAdapter;

    setUp(() {
      FlutterSecureStorage.setMockInitialValues({});
      originalAdapter = ApiClient.instance.dio.httpClientAdapter;
    });

    tearDown(() {
      ApiClient.instance.dio.httpClientAdapter = originalAdapter;
    });

    test(
      'ChatService surfaces connection diagnostics for AI bots and uses 60s receiveTimeout',
      () async {
        RequestOptions? capturedOptions;
        ApiClient.instance.dio.httpClientAdapter = _MockHttpClientAdapter((
          options,
        ) async {
          capturedOptions = options;
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
            message: 'Connection refused',
          );
        });

        final service = ChatService();

        await expectLater(
          service.sendMessage(
            recipientId: 'recruiter_ai_bot',
            text: 'what is your name',
            conversationId: 'recruiter_ai_bot',
          ),
          throwsA(
            predicate(
              (e) =>
                  e is Exception &&
                  e.toString().contains('Cannot reach server at'),
            ),
          ),
        );

        expect(capturedOptions?.receiveTimeout, const Duration(seconds: 60));
      },
    );

    test(
      'ChatService surfaces 401/detail errors for AI bots while keeping offline fallback for peer chat',
      () async {
        ApiClient.instance.dio.httpClientAdapter = _MockHttpClientAdapter((
          options,
        ) async {
          return ResponseBody.fromString(
            jsonEncode({'detail': 'Token expired'}),
            401,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        });

        final service = ChatService();

        await expectLater(
          service.sendMessage(
            recipientId: 'recruiter_ai_bot',
            text: 'hello',
            conversationId: 'recruiter_ai_bot',
          ),
          throwsA(
            predicate(
              (e) => e is Exception && e.toString().contains('Token expired'),
            ),
          ),
        );

        final peerFallback = await service.sendMessage(
          recipientId: 'recruiter-1',
          text: 'hello recruiter',
          conversationId: 'conv-peer-1',
        );
        expect(peerFallback, isNotNull);
        expect(peerFallback!.userMessage.text, 'hello recruiter');
        expect(peerFallback.botResponse, isNull);
      },
    );

    testWidgets(
      'ChatScreen retry does not duplicate the trailing user bubble after failure',
      (tester) async {
        final messages = <ChatMessage>[];
        var attempts = 0;

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              return MaterialApp(
                theme: ThemeData(extensions: const [ChatTheme.light]),
                home: Scaffold(
                  resizeToAvoidBottomInset: false,
                  body: ChatScreen(
                    messages: messages,
                    onUserMessageAdded: (m) => setState(() => messages.add(m)),
                    onAssistantMessageCommitted: (m) =>
                        setState(() => messages.add(m)),
                    onSendMessage: (prompt) async {
                      attempts++;
                      if (attempts == 1) {
                        throw Exception('Cannot reach server at http://127.0.0.1:8000.');
                      }
                      return ChatMessage(
                        id: 'bot-1',
                        senderId: 'recruiter_ai_bot',
                        senderName: 'Talent Scout',
                        text: 'I am TalentLOQ Recruiter AI.',
                        time: 'Just now',
                        isMe: false,
                      );
                    },
                  ),
                ),
              );
            },
          ),
        );

        // Send initial prompt -> fails and shows diagnostic error banner.
        await tester.enterText(find.byType(TextField), 'what is your name');
        await tester.pump();
        await tester.tap(find.byTooltip('Send message'));
        await tester.pumpAndSettle();

        expect(find.byType(UserMessageBubble), findsOneWidget);
        expect(find.text('what is your name'), findsOneWidget);
        expect(
          find.textContaining('Cannot reach server at http://127.0.0.1:8000.'),
          findsOneWidget,
        );

        // Trigger Retry via the long-press menu on the failed user bubble text.
        await tester.longPress(find.text('what is your name'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Retry').last);
        await tester.pumpAndSettle();

        expect(attempts, 2);
        // Crucial assertion: still only ONE user bubble, plus the assistant reply.
        expect(find.byType(UserMessageBubble), findsOneWidget);
        expect(find.text('what is your name'), findsOneWidget);
        expect(find.text('I am TalentLOQ Recruiter AI.'), findsOneWidget);
      },
    );
  });
}
