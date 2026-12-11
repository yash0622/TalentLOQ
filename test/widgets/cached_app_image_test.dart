import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talentloq/widgets/cached_app_image.dart';

void main() {
  group('CachedAppImage Widget Tests', () {
    testWidgets('renders initial fallback when URL is empty', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: CachedAppImage(
              imageUrl: '',
              width: 44,
              height: 44,
              fallbackText: 'Google',
            ),
          ),
        ),
      );

      expect(find.text('G'), findsOneWidget);
      expect(find.byType(CachedNetworkImage), findsNothing);
    });

    testWidgets('uses CachedNetworkImage with bounded memCache dimensions and zero fade under disableAnimations', (tester) async {
      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true, devicePixelRatio: 2.0),
          child: MaterialApp(
            home: Scaffold(
              body: CachedAppImage(
                imageUrl: 'https://example.com/logo.png',
                width: 40,
                height: 40,
                borderRadius: 10,
              ),
            ),
          ),
        ),
      );

      final image = tester.widget<CachedNetworkImage>(find.byType(CachedNetworkImage));
      expect(image.memCacheWidth, 80);
      expect(image.memCacheHeight, 80);
      expect(image.fadeInDuration, Duration.zero);
    });
  });
}
