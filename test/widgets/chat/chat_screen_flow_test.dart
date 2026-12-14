import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talentloq/core/theme/chat_theme.dart';
import 'package:talentloq/models/models.dart';
import 'package:talentloq/screens/chat/chat_screen.dart';
import 'package:talentloq/widgets/chat/message_list.dart';
import 'package:talentloq/widgets/chat/send_button.dart';
import 'package:talentloq/widgets/chat/thinking_indicator.dart';
import 'package:talentloq/widgets/chat/user_message_bubble.dart';

class _BuildSpy extends StatelessWidget {
  final String label;
  final VoidCallback onBuild;

  const _BuildSpy({
    required this.label,
    required this.onBuild,
  });

  @override
  Widget build(BuildContext context) {
    onBuild();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(label),
    );
  }
}

void main() {
  group('ChatScreen Flow & Streaming Rebuild Isolation', () {
    testWidgets('full send sequence: bubble entry -> thinking -> streamed response -> action row', (tester) async {
      final messages = <ChatMessage>[];
      final completer = Completer<ChatMessage?>();

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            return MaterialApp(
              theme: ThemeData(extensions: const [ChatTheme.light]),
              home: Scaffold(
                resizeToAvoidBottomInset: false,
                body: ChatScreen(
                  messages: messages,
                  suggestions: const ['Suggest AI drives'],
                  onUserMessageAdded: (m) => setState(() => messages.add(m)),
                  onAssistantMessageCommitted: (m) => setState(() => messages.add(m)),
                  onSendMessage: (_) => completer.future,
                ),
              ),
            );
          },
        ),
      );

      // Tap suggestion chip -> inserts user bubble + shows ThinkingIndicator
      await tester.tap(find.text('Suggest AI drives'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        find.descendant(
          of: find.byType(UserMessageBubble),
          matching: find.text('Suggest AI drives'),
        ),
        findsOneWidget,
      );
      expect(find.byType(ThinkingIndicator), findsOneWidget);

      // Complete async call -> streams and commits assistant message + fades in action row
      completer.complete(
        ChatMessage(
          id: 'bot-1',
          senderId: 'ai',
          senderName: 'Assistant',
          text: 'Here are two top **AI/ML** drives ready for you.',
          time: 'Just now',
          isMe: false,
        ),
      );

      await tester.pumpAndSettle();

      expect(find.byType(ThinkingIndicator), findsNothing);
      expect(find.byIcon(Icons.copy_rounded), findsOneWidget);
      expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
    });

    testWidgets('inline error banner with Retry recovers cleanly without modal', (tester) async {
      final messages = <ChatMessage>[];
      var attempt = 0;

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            return MaterialApp(
              theme: ThemeData(extensions: const [ChatTheme.light]),
              home: Scaffold(
                resizeToAvoidBottomInset: false,
                body: ChatScreen(
                  messages: messages,
                  suggestions: const ['Check eligibility'],
                  onUserMessageAdded: (m) => setState(() => messages.add(m)),
                  onAssistantMessageCommitted: (m) => setState(() => messages.add(m)),
                  onSendMessage: (_) async {
                    attempt++;
                    if (attempt == 1) return null;
                    return ChatMessage(
                      id: 'bot-ok',
                      senderId: 'ai',
                      senderName: 'Assistant',
                      text: 'You meet criteria.',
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

      await tester.tap(find.text('Check eligibility'));
      await tester.pumpAndSettle();

      expect(find.text('Retry'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('You meet criteria.', findRichText: true), findsOneWidget);
      expect(find.byIcon(Icons.copy_rounded), findsOneWidget);
    });

    testWidgets('Stop button cancels in-flight response without hanging timers', (tester) async {
      final messages = <ChatMessage>[];
      final completer = Completer<ChatMessage?>();

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            return MaterialApp(
              theme: ThemeData(extensions: const [ChatTheme.light]),
              home: Scaffold(
                resizeToAvoidBottomInset: false,
                body: ChatScreen(
                  messages: messages,
                  suggestions: const ['Tell me more'],
                  onUserMessageAdded: (m) => setState(() => messages.add(m)),
                  onAssistantMessageCommitted: (m) => setState(() => messages.add(m)),
                  onSendMessage: (_) => completer.future,
                ),
              ),
            );
          },
        ),
      );

      await tester.tap(find.text('Tell me more'));
      await tester.pump();
      expect(find.byType(ThinkingIndicator), findsOneWidget);

      // Tap Stop button while generating
      await tester.tap(find.byType(SendButton));
      await tester.pumpAndSettle();

      expect(find.byType(ThinkingIndicator), findsNothing);
      expect(find.byIcon(Icons.arrow_upward_rounded), findsOneWidget);
    });

    testWidgets('streaming updates do NOT rebuild earlier messages in MessageList', (tester) async {
      final streamNotifier = ValueNotifier<String>('Chunk 0');
      addTearDown(streamNotifier.dispose);

      var earlierBuilds = 0;
      final items = ['Earlier msg 1', 'Earlier msg 2'];

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [ChatTheme.light]),
          home: Scaffold(
            body: MessageList<String>(
              items: items,
              itemId: (s) => s,
              streamingTextListenable: streamNotifier,
              activeFooter: ValueListenableBuilder<String>(
                valueListenable: streamNotifier,
                builder: (_, text, _) => Text('Active: $text'),
              ),
              itemBuilder: (_, item, index) {
                if (index == 0) {
                  return _BuildSpy(
                    label: item,
                    onBuild: () => earlierBuilds++,
                  );
                }
                return Text(item);
              },
            ),
          ),
        ),
      );

      expect(earlierBuilds, 1);

      streamNotifier.value = 'Chunk 1';
      await tester.pump();
      streamNotifier.value = 'Chunk 2';
      await tester.pump();
      streamNotifier.value = 'Chunk 3';
      await tester.pump();

      expect(find.text('Active: Chunk 3'), findsOneWidget);
      expect(earlierBuilds, 1);
    });

    testWidgets('live SSE stream callback streams chunks and commits resolved message', (tester) async {
      final messages = <ChatMessage>[];
      final streamController = StreamController<String>();
      void Function(ChatMessage resolved)? onResolvedCb;

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            return MaterialApp(
              theme: ThemeData(extensions: const [ChatTheme.light]),
              home: Scaffold(
                resizeToAvoidBottomInset: false,
                body: ChatScreen(
                  messages: messages,
                  suggestions: const ['Find Python developers'],
                  onUserMessageAdded: (m) => setState(() => messages.add(m)),
                  onAssistantMessageCommitted: (m) => setState(() => messages.add(m)),
                  onSendMessage: (_) async => null,
                  onStreamMessage: (_, onResolved) {
                    onResolvedCb = onResolved;
                    return streamController.stream;
                  },
                ),
              ),
            );
          },
        ),
      );

      await tester.tap(find.text('Find Python developers'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(ThinkingIndicator), findsOneWidget);

      streamController.add('Found ');
      streamController.add('1 candidate.');
      await tester.pump(const Duration(milliseconds: 80));

      expect(find.byType(ThinkingIndicator), findsNothing);
      expect(find.textContaining('Found 1 candidate.'), findsOneWidget);

      onResolvedCb?.call(
        ChatMessage(
          id: 'msg-sse-1',
          senderId: 'recruiter_ai_bot',
          senderName: 'Talent Scout',
          text: 'Found 1 candidate.',
          time: 'Just now',
          isMe: false,
        ),
      );
      await streamController.close();
      await tester.pumpAndSettle();

      expect(messages.any((m) => m.id == 'msg-sse-1' && !m.isMe), isTrue);
    });
  });
}
