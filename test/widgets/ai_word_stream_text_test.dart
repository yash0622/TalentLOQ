import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talentloq/widgets/ai_word_stream_text.dart';

void main() {
  testWidgets('AiWordStreamText streams words and invokes onComplete', (tester) async {
    var completed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AiWordStreamText(
            fullText: 'Hello world',
            wordDuration: const Duration(milliseconds: 10),
            onComplete: () => completed = true,
          ),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 60));
    expect(completed, isTrue);
    expect(find.text('Hello world'), findsOneWidget);
  });
}
