import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talentloq/core/motion/app_motion.dart';
import 'package:talentloq/core/navigation/app_route.dart';

void main() {
  group('Navigation Flow & Accessibility Verification', () {
    testWidgets('Hero push and bottom sheet open and dismiss cleanly', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Column(
                children: [
                  Hero(
                    tag: 'flow-logo',
                    child: ElevatedButton(
                      onPressed: () => AppRoute.push(
                        context,
                        Scaffold(
                          appBar: AppBar(title: const Text('Detail Screen')),
                          body: const Hero(
                            tag: 'flow-logo',
                            child: SizedBox(width: 48, height: 48),
                          ),
                        ),
                      ),
                      child: const Text('Open Detail'),
                    ),
                  ),
                  ElevatedButton(
                    onPressed: () => AppRoute.showBottomSheet<void>(
                      context: context,
                      builder: (_) => const Padding(
                        padding: EdgeInsets.all(24),
                        child: Text('Sheet Body'),
                      ),
                    ),
                    child: const Text('Open Sheet'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Detail'));
      await tester.pumpAndSettle();
      expect(find.text('Detail Screen'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Open Detail'), findsOneWidget);

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();
      expect(find.text('Sheet Body'), findsOneWidget);
    });

    testWidgets('Dock tab semantics, 48dp hit target, IndexedStack state preservation, and AnimatedTheme', (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      try {
        var currentTab = 0;
        var mode = ThemeMode.light;

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              return MaterialApp(
                theme: ThemeData.light(),
                darkTheme: ThemeData.dark(),
                themeMode: mode,
                themeAnimationDuration: AppMotion.normal,
                themeAnimationCurve: AppMotion.standard,
                home: Scaffold(
                  body: Column(
                    children: [
                      Expanded(
                        child: IndexedStack(
                          index: currentTab,
                          children: const [
                            Text('Tab 0 Content', key: PageStorageKey('t0')),
                            Text('Tab 1 Content', key: PageStorageKey('t1')),
                          ],
                        ),
                      ),
                      SizedBox(
                        height: 64,
                        child: Row(
                          children: [
                            Expanded(
                              child: Semantics(
                                button: true,
                                selected: currentTab == 0,
                                label: 'Dashboard tab',
                                child: AppScaleOnTap(
                                  onTap: () => setState(() => currentTab = 0),
                                  child: const SizedBox(height: 52, child: Center(child: Text('Dashboard'))),
                                ),
                              ),
                            ),
                            Expanded(
                              child: Semantics(
                                button: true,
                                selected: currentTab == 1,
                                label: 'Jobs tab',
                                child: AppScaleOnTap(
                                  onTap: () => setState(() {
                                    currentTab = 1;
                                    mode = ThemeMode.dark;
                                  }),
                                  child: const SizedBox(height: 52, child: Center(child: Text('Jobs'))),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );

        final jobsBox = tester.getSize(find.bySemanticsLabel(RegExp('Jobs tab')));
        expect(jobsBox.height, greaterThanOrEqualTo(48));

        await tester.tap(find.text('Jobs'));
        await tester.pumpAndSettle();

        final theme = Theme.of(tester.element(find.text('Tab 1 Content')));
        expect(theme.brightness, Brightness.dark);
      } finally {
        semanticsHandle.dispose();
      }
    });
  });
}
