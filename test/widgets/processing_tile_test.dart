import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talentloq/widgets/processing_tile.dart';

void main() {
  group('ProcessingTile Widget Tests', () {
    testWidgets('scopes generating overlay only to the active tile with no spinner or centered pill',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                SizedBox(
                  width: 320,
                  height: 110,
                  child: ProcessingTile(
                    isProcessing: true,
                    statusLabel: 'Verifying criteria…',
                    child: Card(child: Center(child: Text('10th Marksheet'))),
                  ),
                ),
                SizedBox(
                  width: 320,
                  height: 110,
                  child: ProcessingTile(
                    isProcessing: false,
                    statusLabel: 'Verifying criteria…',
                    child: Card(child: Center(child: Text('Resume PDF'))),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 50));

      // No centered spinner badge anywhere
      expect(find.byType(CircularProgressIndicator), findsNothing);
      // Only the processing tile renders the sparkle accent & muted bottom-left label
      expect(find.byIcon(Icons.auto_awesome_rounded), findsOneWidget);
      expect(find.text('Verifying criteria…'), findsOneWidget);
      // Both tiles retain their intrinsic size without shifting
      expect(tester.getSize(find.byType(ProcessingTile).first), const Size(320, 110));
      expect(tester.getSize(find.byType(ProcessingTile).last), const Size(320, 110));
    });

    testWidgets('fades overlay out over ~400ms on completion without leaving animation active',
        (WidgetTester tester) async {
      bool processing = true;
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            return MaterialApp(
              home: Scaffold(
                body: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 300,
                        height: 100,
                        child: ProcessingTile(
                          isProcessing: processing,
                          statusLabel: 'Verifying criteria…',
                          child: const Text('UG Marksheet'),
                        ),
                      ),
                      ElevatedButton(
                        onPressed: () => setState(() => processing = false),
                        child: const Text('Done'),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      );

      expect(find.text('Verifying criteria…'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pump();
      // Mid-transition (~200ms) overlay still developing out cleanly
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle(const Duration(milliseconds: 300));

      expect(find.byIcon(Icons.auto_awesome_rounded), findsNothing);
      expect(find.text('UG Marksheet'), findsOneWidget);
    });

    testWidgets('honors disableAnimations (reduced motion) with static gradient and live semantics',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 300,
                height: 100,
                child: ProcessingTile(
                  isProcessing: true,
                  statusLabel: 'Verifying criteria',
                  child: Text('Resume'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      expect(find.bySemanticsLabel('Verifying criteria'), findsOneWidget);
      expect(find.byIcon(Icons.auto_awesome_rounded), findsOneWidget);
    });
  });
}
