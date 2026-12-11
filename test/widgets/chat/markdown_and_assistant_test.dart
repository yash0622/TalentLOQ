import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talentloq/core/theme/chat_theme.dart';
import 'package:talentloq/widgets/chat/assistant_message.dart';
import 'package:talentloq/widgets/chat/code_block.dart';
import 'package:talentloq/widgets/chat/markdown_view.dart';

void main() {
  group('CodeBlock, MarkdownView & AssistantMessage', () {
    testWidgets('CodeBlock renders language header, code, and morphs copy icon on tap', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [ChatTheme.light]),
          home: const Scaffold(
            body: CodeBlock(
              language: 'dart',
              code: 'void main() => print("hi");',
            ),
          ),
        ),
      );

      expect(find.text('dart'), findsOneWidget);
      expect(find.byIcon(Icons.copy_rounded), findsOneWidget);

      await tester.tap(find.byIcon(Icons.copy_rounded));
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byIcon(Icons.check_rounded), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.copy_rounded), findsOneWidget);
    });

    testWidgets('MarkdownView handles unclosed fence during streaming cleanly', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [ChatTheme.light]),
          home: const Scaffold(
            body: SingleChildScrollView(
              child: MarkdownView(
                isStreaming: true,
                data: 'Intro paragraph.\n\n```python\ndef solve():',
              ),
            ),
          ),
        ),
      );

      expect(find.text('Intro paragraph.', findRichText: true), findsOneWidget);
      expect(find.byType(CodeBlock), findsOneWidget);
      expect(find.text('python'), findsOneWidget);
    });

    testWidgets('AssistantMessage hides actions while streaming and fades them in on finish', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [ChatTheme.light]),
          home: const Scaffold(
            body: AssistantMessage(
              text: 'Streaming answer',
              isStreaming: true,
            ),
          ),
        ),
      );

      expect(find.byIcon(Icons.copy_rounded), findsNothing);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [ChatTheme.light]),
          home: Scaffold(
            body: AssistantMessage(
              text: 'Finished answer',
              isStreaming: false,
              onRegenerate: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.copy_rounded), findsOneWidget);
      expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
      expect(find.byIcon(Icons.thumb_up_outlined), findsOneWidget);
      expect(find.byIcon(Icons.thumb_down_outlined), findsOneWidget);
    });
  });
}
