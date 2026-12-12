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
      expect(lightExt!.background, const Color(0xFFFFFFFF));
      expect(lightExt.userBubble, const Color(0xFF111111));
      expect(lightExt.userBubbleText, const Color(0xFFFFFFFF));
      expect(darkExt!.background, const Color(0xFF262624));
      expect(darkExt.userBubble, const Color(0xFF111111));
      expect(lightExt.accent, const Color(0xFF00A884));
      expect(lightExt.disabledAccent.a, closeTo(0.40, 0.01));
      expect(lightExt.assistantTextStyle.fontFamily, isNull);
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

    testWidgets('Selected FilterChip label resolves high-contrast onPrimary in both dark and light themes', (tester) async {
      for (final mode in [ThemeMode.dark, ThemeMode.light]) {
        final theme = mode == ThemeMode.dark ? AppTheme.darkTheme : AppTheme.lightTheme;
        late Color? selectedTextColor;
        late Color? unselectedTextColor;
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey(mode),
            theme: theme,
            home: Scaffold(
              body: Column(
                children: [
                  FilterChip(
                    selected: true,
                    onSelected: (_) {},
                    label: Builder(
                      builder: (ctx) {
                        selectedTextColor = DefaultTextStyle.of(ctx).style.color;
                        return const Text('All (0)');
                      },
                    ),
                  ),
                  FilterChip(
                    selected: false,
                    onSelected: (_) {},
                    label: Builder(
                      builder: (ctx) {
                        unselectedTextColor = DefaultTextStyle.of(ctx).style.color;
                        return const Text('Pending (0)');
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(selectedTextColor, equals(theme.colorScheme.onPrimary));
        expect(selectedTextColor, isNot(equals(theme.colorScheme.primary)));
        expect(unselectedTextColor, equals(theme.colorScheme.onSurface));
      }
    });
  });
}
