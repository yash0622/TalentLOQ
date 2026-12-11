import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talentloq/core/navigation/app_route.dart';

void main() {
  group('AppRoute platform-adaptive navigation', () {
    testWidgets('uses PageRouteBuilder with zero transition under disableAnimations', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        late Route<void> builtRoute;
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: MaterialApp(
              home: Builder(
                builder: (context) {
                  builtRoute = AppRoute.build<void>(context, const Scaffold(body: Text('Detail')));
                  return ElevatedButton(
                    onPressed: () => AppRoute.push(context, const Scaffold(body: Text('Detail'))),
                    child: const Text('Go'),
                  );
                },
              ),
            ),
          ),
        );

        expect(builtRoute, isA<PageRouteBuilder<void>>());
        expect((builtRoute as PageRouteBuilder<void>).transitionDuration, Duration.zero);

        await tester.tap(find.text('Go'));
        await tester.pumpAndSettle();
        expect(find.text('Detail'), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('uses CupertinoPageRoute on iOS for native swipe-back support', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        late Route<void> builtRoute;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) {
                builtRoute = AppRoute.build<void>(context, const Scaffold(body: Text('Detail')));
                return const SizedBox.shrink();
              },
            ),
          ),
        );

        expect(builtRoute, isA<CupertinoPageRoute<void>>());
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });
}
