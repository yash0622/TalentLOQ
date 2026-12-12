import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talentloq/core/theme/chat_theme.dart';
import 'package:talentloq/widgets/chat/markdown_view.dart';
import 'package:talentloq/widgets/chat/message_list.dart';
import 'package:talentloq/widgets/chat/scroll_to_bottom_button.dart';
import 'package:talentloq/widgets/chat/user_message_bubble.dart';

void main() {
  group('UserMessageBubble & MessageList', () {
    testWidgets('UserMessageBubble plays entry animation once and opens Copy/Edit/Retry menu', (tester) async {
      var animatedDone = false;
      String? editedText;
      String? retriedText;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [ChatTheme.light]),
          home: Scaffold(
            body: UserMessageBubble(
              messageId: 'u1',
              text: 'Find Python roles',
              animateEntry: true,
              onEntryAnimated: () => animatedDone = true,
              onEdit: (v) => editedText = v,
              onRetry: (v) => retriedText = v,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(animatedDone, isTrue);

      await tester.longPress(find.text('Find Python roles'));
      await tester.pumpAndSettle();

      expect(find.text('Copy'), findsOneWidget);
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(editedText, 'Find Python roles');

      await tester.longPress(find.text('Find Python roles'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(retriedText, 'Find Python roles');
    });

    testWidgets('MessageList shows ScrollToBottomButton when scrolled up and pauses auto-pin', (tester) async {
      final streamNotifier = ValueNotifier<String>('initial');
      final controller = ScrollController();
      addTearDown(streamNotifier.dispose);
      addTearDown(controller.dispose);

      final items = List.generate(30, (i) => 'Message $i');

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [ChatTheme.light]),
          home: Scaffold(
            body: MessageList<String>(
              controller: controller,
              items: items,
              itemId: (s) => s,
              streamingTextListenable: streamNotifier,
              itemBuilder: (_, item, _) => SizedBox(
                height: 60,
                child: Text(item),
              ),
            ),
          ),
        ),
      );

      // Jump to bottom first
      controller.jumpTo(controller.position.maxScrollExtent);
      await tester.pump();
      expect(tester.widget<AnimatedOpacity>(
        find.descendant(
          of: find.byType(ScrollToBottomButton),
          matching: find.byType(AnimatedOpacity),
        ),
      ).opacity, 0.0);

      // Scroll up > 80dp from bottom
      controller.jumpTo(controller.position.maxScrollExtent - 300);
      await tester.pumpAndSettle();

      expect(tester.widget<AnimatedOpacity>(
        find.descendant(
          of: find.byType(ScrollToBottomButton),
          matching: find.byType(AnimatedOpacity),
        ),
      ).opacity, 1.0);

      final savedOffset = controller.position.pixels;
      streamNotifier.value = 'initial + streamed token';
      await tester.pump();
      // Should stay where the user scrolled (not forced back to bottom)
      expect(controller.position.pixels, savedOffset);
    });

    testWidgets('MessageList reserves bottom clearance and MarkdownView inherits theme font and bullets', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            fontFamily: 'Inter',
            extensions: const [ChatTheme.light],
          ),
          home: Scaffold(
            body: Column(
              children: [
                const MarkdownView(
                  data: 'I can help you with:\n\n- Search students\n- Compare profiles',
                ),
                Expanded(
                  child: MessageList<String>(
                    items: const ['m1'],
                    itemId: (s) => s,
                    itemBuilder: (_, item, _) => Text(item),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      final listView = tester.widget<ListView>(find.byType(ListView));
      final padding = listView.padding! as EdgeInsets;
      expect(padding.bottom, greaterThanOrEqualTo(80));

      final mdBodies = tester.widgetList<MarkdownBody>(find.byType(MarkdownBody)).toList();
      expect(mdBodies, isNotEmpty);
      for (final mdBody in mdBodies) {
        expect(mdBody.styleSheet?.p?.fontFamily, 'Inter');
        expect(mdBody.styleSheet?.p?.fontFamily, isNot('Newsreader'));
      }
      expect(find.textContaining('Search students'), findsOneWidget);
      expect(find.textContaining('Compare profiles'), findsOneWidget);
    });
  });
}
