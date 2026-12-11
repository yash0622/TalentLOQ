import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talentloq/core/motion/app_motion.dart';
import 'package:talentloq/core/navigation/app_route.dart';
import 'package:talentloq/widgets/processing_tile.dart';

void main() {
  group('Smoothness System & Low-End Tier', () {
    tearDown(() {
      AppMotion.debugForceLowEnd = null;
    });

    testWidgets('low-end device tier skips heavy blur shaders in ProcessingTile and trims decorative durations',
        (WidgetTester tester) async {
      AppMotion.debugForceLowEnd = true;

      late Duration tiered;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              tiered = AppMotion.tierDuration(context, AppMotion.slow);
              expect(AppMotion.allowHeavyEffects(context), isFalse);
              return const Scaffold(
                body: SizedBox(
                  width: 300,
                  height: 100,
                  child: ProcessingTile(
                    isProcessing: true,
                    statusLabel: 'Verifying...',
                    child: Text('Resume'),
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));

      // Low-end tier omits per-frame ImageFiltered blur layers
      expect(find.byType(ImageFiltered), findsNothing);
      expect(tiered.inMilliseconds, lessThan(AppMotion.slow.inMilliseconds));
    });

    testWidgets('AppAnimatedButton, AppShakeOnError, AppTopProgressBar, and AppRoute.showDialog work cleanly',
        (WidgetTester tester) async {
      var loading = false;
      var shakeTrigger = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              return Scaffold(
                body: Column(
                  children: [
                    AppTopProgressBar(visible: loading),
                    AppShakeOnError(
                      shakeTrigger: shakeTrigger,
                      child: AppAnimatedButton(
                        isLoading: loading,
                        onPressed: () => setState(() {
                          loading = true;
                          shakeTrigger++;
                        }),
                        child: const Text('Continue'),
                      ),
                    ),
                    ElevatedButton(
                      onPressed: () {
                        setState(() => loading = false);
                        AppRoute.showDialog<void>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Motion Dialog'),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('Close'),
                              ),
                            ],
                          ),
                        );
                      },
                      child: const Text('Open Dialog'),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );

      expect(find.text('Continue'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      await tester.tap(find.text('Open Dialog'));
      await tester.pumpAndSettle();
      expect(find.text('Motion Dialog'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Motion Dialog'), findsNothing);
    });

    testWidgets('frame build micro-benchmark stays smoothly budgeted under 60-frame scroll',
        (WidgetTester tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView.builder(
              controller: controller,
              itemCount: 200,
              itemBuilder: (ctx, i) => RepaintBoundary(
                child: AppScaleOnTap(
                  onTap: () {},
                  child: ListTile(title: Text('Row $i')),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final sw = Stopwatch()..start();
      for (var frame = 0; frame < 30; frame++) {
        controller.jumpTo(frame * 40.0);
        await tester.pump(const Duration(milliseconds: 16));
      }
      sw.stop();

      // Ensure 30 pumped frames complete briskly in widget harness (< 2000ms total)
      expect(sw.elapsedMilliseconds, lessThan(2000));
    });
  });
}
