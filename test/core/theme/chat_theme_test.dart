import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:talentloq/core/theme/chat_theme.dart';
import 'package:talentloq/theme/app_theme.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('ChatTheme ThemeExtension', () {
    test('registers light and dark tokens on AppTheme and lerps cleanly', () {
      final lightExt = AppTheme.lightTheme.extension<ChatTheme>();
      final darkExt = AppTheme.darkTheme.extension<ChatTheme>();

      expect(lightExt, isNotNull);
      expect(darkExt, isNotNull);
      expect(lightExt!.background, const Color(0xFFFAF9F5));
      expect(lightExt.userBubble, const Color(0xFFF0EEE6));
      expect(darkExt!.background, const Color(0xFF262624));
      expect(darkExt.userBubble, const Color(0xFF3A3A37));
      expect(lightExt.accent, const Color(0xFFD97757));
      expect(lightExt.disabledAccent.a, closeTo(0.40, 0.01));
      expect(lightExt.assistantTextStyle.fontFamily, 'Newsreader');
      expect(lightExt.assistantTextStyle.height, 1.6);

      final mid = lightExt.lerp(darkExt, 0.5);
      expect(mid.background, Color.lerp(lightExt.background, darkExt.background, 0.5));
    });

    testWidgets('ChatTheme.of resolves extension matching brightness', (tester) async {
      late ChatTheme resolved;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: ThemeMode.dark,
          home: Builder(
            builder: (context) {
              resolved = ChatTheme.of(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(resolved.background, ChatTheme.dark.background);
      expect(resolved.userBubble, ChatTheme.dark.userBubble);
    });
  });
}
