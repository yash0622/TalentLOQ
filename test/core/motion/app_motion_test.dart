import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talentloq/core/motion/app_motion.dart';

void main() {
  group('AppMotion design system', () {
    testWidgets('returns zero duration when disableAnimations is true', (tester) async {
      late bool reduced;
      late Duration resolved;

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Builder(
            builder: (context) {
              reduced = AppMotion.reduceMotion(context);
              resolved = AppMotion.duration(context, AppMotion.normal);
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(reduced, isTrue);
      expect(resolved, Duration.zero);
    });

    testWidgets('returns base duration when disableAnimations is false', (tester) async {
      late bool reduced;
      late Duration resolved;

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: false),
          child: Builder(
            builder: (context) {
              reduced = AppMotion.reduceMotion(context);
              resolved = AppMotion.duration(context, AppMotion.normal);
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(reduced, isFalse);
      expect(resolved, AppMotion.normal);
    });

    testWidgets('AppFadeSlideIn completes cleanly and honors disableAnimations', (tester) async {
      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            home: AppFadeSlideIn(child: Text('Instant Content')),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Instant Content'), findsOneWidget);

      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(disableAnimations: false),
          child: MaterialApp(
            home: AppFadeSlideIn(child: Text('Animated Content')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Animated Content'), findsOneWidget);
    });

    testWidgets('AppScaleOnTap handles tap and AppStaggeredItem caps stagger', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                AppScaleOnTap(
                  onTap: () => tapped = true,
                  child: const Text('Tap Me'),
                ),
                const AppStaggeredItem(
                  index: 12,
                  child: Text('Beyond Cap'),
                ),
                const AppAnimatedSwitcher(
                  child: Text('Switched', key: ValueKey('s1')),
                ),
              ],
            ),
          ),
        ),
      );

      await tester.tap(find.text('Tap Me'));
      await tester.pumpAndSettle();

      expect(tapped, isTrue);
      expect(find.text('Beyond Cap'), findsOneWidget);
      expect(find.text('Switched'), findsOneWidget);
    });

    testWidgets('AppLoadingSwitcher and AppAnimatedBanner transition cleanly', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                AppLoadingSwitcher(
                  isLoading: false,
                  child: Text('Submit'),
                ),
                AppAnimatedBanner(
                  visible: false,
                  child: SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Submit'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                AppLoadingSwitcher(
                  isLoading: true,
                  child: Text('Submit'),
                ),
                AppAnimatedBanner(
                  visible: true,
                  child: Text('Validation Error'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Validation Error'), findsOneWidget);
    });
  });
}
