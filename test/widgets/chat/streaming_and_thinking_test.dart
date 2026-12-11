import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talentloq/core/theme/chat_theme.dart';
import 'package:talentloq/widgets/chat/chat_stream_controller.dart';
import 'package:talentloq/widgets/chat/streaming_text.dart';
import 'package:talentloq/widgets/chat/thinking_indicator.dart';

void main() {
  group('ChatStreamController, ThinkingIndicator & StreamingText', () {
    test('batches rapid incoming stream tokens on ~40ms cadence and supports stop()', () async {
      final controller = ChatStreamController(flushInterval: const Duration(milliseconds: 40));
      addTearDown(controller.dispose);

      var emissions = 0;
      controller.text.addListener(() => emissions++);

      final streamCtrl = StreamController<String>();
      controller.startStream(streamCtrl.stream);

      streamCtrl.add('Hello ');
      streamCtrl.add('from ');
      streamCtrl.add('Claude ');
      streamCtrl.add('stream');
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(controller.text.value, 'Hello from Claude stream');
      expect(emissions, 1);

      controller.stop();
      streamCtrl.add(' ignored');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(controller.text.value, 'Hello from Claude stream');
      expect(controller.isStreaming.value, isFalse);

      await streamCtrl.close();
    });

    testWidgets('ThinkingIndicator respects disableAnimations and StreamingText fades trailing cursor out', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [ChatTheme.light]),
          home: const MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: Column(
                children: [
                  ThinkingIndicator(),
                  StreamingText(text: 'Partial chunk', isStreaming: true),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('Thinking...'), findsOneWidget);
      expect(find.byType(ChatBrandGlyph), findsNWidgets(2));

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [ChatTheme.light]),
          home: const Scaffold(
            body: StreamingText(text: 'Completed text', isStreaming: false),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Completed text', findRichText: true), findsOneWidget);
    });
  });
}
