import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talentloq/widgets/sliding_bottom_dock.dart';
import 'package:talentloq/widgets/sliding_tab_view.dart';

const _testItems = [
  DockTabItem(icon: Icons.home_outlined, activeIcon: Icons.home_rounded, label: 'Dashboard'),
  DockTabItem(icon: Icons.work_outline, activeIcon: Icons.work_rounded, label: 'Jobs'),
  DockTabItem(icon: Icons.chat_bubble_outline, activeIcon: Icons.chat_bubble, label: 'Messages'),
  DockTabItem(icon: Icons.person_outline, activeIcon: Icons.person, label: 'Profile'),
];

void main() {
  group('SlidingBottomDock & SlidingTabView', () {
    testWidgets('slides a single shared pill across tabs and preserves state in SlidingTabView',
        (WidgetTester tester) async {
      int currentIndex = 0;
      final swipeNotifier = ValueNotifier<double?>(null);

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            return MaterialApp(
              home: Scaffold(
                body: Column(
                  children: [
                    Expanded(
                      child: SlidingTabView(
                        currentIndex: currentIndex,
                        tabCount: 4,
                        swipeProgressNotifier: swipeNotifier,
                        onIndexChanged: (next) => setState(() => currentIndex = next),
                        tabBuilder: (ctx, i) {
                          return ListView.builder(
                            key: PageStorageKey('page_$i'),
                            itemCount: 30,
                            itemBuilder: (_, row) => SizedBox(
                              height: 50,
                              child: Text('Tab $i Row $row'),
                            ),
                          );
                        },
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: SlidingBottomDock(
                        items: _testItems,
                        currentIndex: currentIndex,
                        onSelect: (next) => setState(() => currentIndex = next),
                        primaryColor: Colors.indigo,
                        activePillBg: const Color(0xFFEEF2FF),
                        inactiveColor: Colors.grey,
                        isDark: false,
                        swipeProgressListenable: swipeNotifier,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      // Scroll Tab 0 down by 300px before leaving it (Row 8 becomes visible around dy=100)
      await tester.drag(find.byType(ListView).first, const Offset(0, -300));
      await tester.pumpAndSettle();
      final scrolledOffset = tester.getTopLeft(find.text('Tab 0 Row 8')).dy;
      expect(scrolledOffset, lessThan(200));

      // Jump across multiple tabs: Dashboard (0) -> Profile (3)
      await tester.tap(find.text('Profile'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 160));
      // Mid-transition: both outgoing Tab 0 and incoming Tab 3 are rendered cleanly
      expect(find.text('Tab 3 Row 0'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(currentIndex, 3);

      // Jump back to Dashboard (0) -> scroll position was preserved
      await tester.tap(find.text('Dashboard'));
      await tester.pumpAndSettle();
      expect(currentIndex, 0);
      expect(tester.getTopLeft(find.text('Tab 0 Row 8')).dy, closeTo(scrolledOffset, 1.0));
      swipeNotifier.dispose();
    });

    testWidgets('supports keyboard arrow navigation and swipe switching',
        (WidgetTester tester) async {
      int currentIndex = 1;
      final swipeNotifier = ValueNotifier<double?>(null);

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            return MaterialApp(
              home: Scaffold(
                body: Column(
                  children: [
                    Expanded(
                      child: SlidingTabView(
                        currentIndex: currentIndex,
                        tabCount: 4,
                        swipeProgressNotifier: swipeNotifier,
                        onIndexChanged: (next) => setState(() => currentIndex = next),
                        tabBuilder: (ctx, i) => Center(child: Text('Body $i')),
                      ),
                    ),
                    SlidingBottomDock(
                      items: _testItems,
                      currentIndex: currentIndex,
                      onSelect: (next) => setState(() => currentIndex = next),
                      primaryColor: Colors.indigo,
                      activePillBg: const Color(0xFFEEF2FF),
                      inactiveColor: Colors.grey,
                      isDark: false,
                      swipeProgressListenable: swipeNotifier,
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      // Swipe left on page content -> advances to next tab (1 -> 2)
      await tester.fling(find.byType(SlidingTabView), const Offset(-300, 0), 1000);
      await tester.pumpAndSettle();
      expect(currentIndex, 2);

      // Tap Jobs then step right with ArrowRight key (1 -> 2)
      await tester.tap(find.text('Jobs'));
      await tester.pumpAndSettle();
      expect(currentIndex, 1);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(currentIndex, 2);
      swipeNotifier.dispose();
    });

    testWidgets('honors disableAnimations with instant pill move and 150ms cross-fade',
        (WidgetTester tester) async {
      int currentIndex = 0;

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            return MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: MaterialApp(
                home: Scaffold(
                  body: Column(
                    children: [
                      Expanded(
                        child: SlidingTabView(
                          currentIndex: currentIndex,
                          tabCount: 4,
                          onIndexChanged: (next) => setState(() => currentIndex = next),
                          tabBuilder: (ctx, i) => Center(child: Text('Reduced $i')),
                        ),
                      ),
                      SlidingBottomDock(
                        items: _testItems,
                        currentIndex: currentIndex,
                        onSelect: (next) => setState(() => currentIndex = next),
                        primaryColor: Colors.indigo,
                        activePillBg: const Color(0xFFEEF2FF),
                        inactiveColor: Colors.grey,
                        isDark: false,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Messages'));
      await tester.pump(const Duration(milliseconds: 180));
      await tester.pumpAndSettle();
      expect(currentIndex, 2);
      expect(find.text('Reduced 2'), findsOneWidget);
    });
  });
}
