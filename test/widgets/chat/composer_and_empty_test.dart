import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talentloq/core/theme/chat_theme.dart';
import 'package:talentloq/widgets/chat/chat_skeleton_list.dart';
import 'package:talentloq/widgets/chat/composer.dart';
import 'package:talentloq/widgets/chat/send_button.dart';
import 'package:talentloq/widgets/chat/suggestion_chips.dart';

void main() {
  group('Composer, SendButton, SuggestionChips & ChatHistorySkeleton', () {
    testWidgets('SendButton switches disabled -> enabled -> stop square cleanly', (tester) async {
      var sends = 0;
      var stops = 0;

      // Empty state: disabled and not tappable
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [ChatTheme.light]),
          home: Scaffold(
            body: SendButton(
              hasText: false,
              isGenerating: false,
              onSend: () => sends++,
              onStop: () => stops++,
            ),
          ),
        ),
      );
      await tester.tap(find.byType(SendButton));
      await tester.pumpAndSettle();
      expect(sends, 0);

      // Has text: enabled, scales to 1.0, invokes onSend
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [ChatTheme.light]),
          home: Scaffold(
            body: SendButton(
              hasText: true,
              isGenerating: false,
              onSend: () => sends++,
              onStop: () => stops++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(SendButton));
      expect(sends, 1);

      // Generating state: shows stop square and invokes onStop
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [ChatTheme.light]),
          home: Scaffold(
            body: SendButton(
              hasText: false,
              isGenerating: true,
              onSend: () => sends++,
              onStop: () => stops++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.arrow_upward_rounded), findsNothing);
      await tester.tap(find.byType(SendButton));
      expect(stops, 1);
    });

    testWidgets('Composer grows multi-line and clears text while keeping focus on send', (tester) async {
      final controller = TextEditingController();
      final focusNode = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focusNode.dispose);

      var sentCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [ChatTheme.light]),
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: Composer(
                controller: controller,
                focusNode: focusNode,
                onSend: () => sentCount++,
                onAttach: () {},
                onTools: () {},
              ),
            ),
          ),
        ),
      );

      final singleLineHeight = tester.getSize(find.byType(TextField)).height;
      await tester.enterText(find.byType(TextField), 'Line 1\nLine 2\nLine 3\nLine 4');
      await tester.pumpAndSettle();
      final multiLineHeight = tester.getSize(find.byType(TextField)).height;
      expect(multiLineHeight, greaterThan(singleLineHeight));

      await tester.tap(find.byType(SendButton));
      await tester.pumpAndSettle();

      expect(sentCount, 1);
      expect(controller.text, isEmpty);
      expect(focusNode.hasFocus, isTrue);
    });

    testWidgets('SuggestionChips stagger cleanly under disableAnimations and ChatHistorySkeleton renders', (tester) async {
      String? picked;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [ChatTheme.light]),
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: Column(
                children: [
                  Expanded(
                    child: SuggestionChips(
                      title: 'How can I help?',
                      subtitle: 'Ask about roles or candidates',
                      suggestions: const ['Find AI jobs', 'Top CGPA picks'],
                      onSelect: (v) => picked = v,
                    ),
                  ),
                  const SizedBox(height: 120, child: ChatHistorySkeleton()),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Find AI jobs'));
      expect(picked, 'Find AI jobs');
    });
  });
}
