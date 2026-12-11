import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/motion/app_motion.dart';
import '../../core/theme/chat_theme.dart';
import 'thinking_indicator.dart';

/// Empty-state greeting with terracotta brand glyph and 40ms-staggered prompt chips.
class SuggestionChips extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<String> suggestions;
  final ValueChanged<String> onSelect;

  const SuggestionChips({
    super.key,
    required this.title,
    required this.subtitle,
    required this.suggestions,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final chatTheme = ChatTheme.of(context);
    final visibleSuggestions = suggestions.take(4).toList(growable: false);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: ChatTheme.phoneHorizontalPadding,
          vertical: 24,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: ChatTheme.maxContentWidth),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ChatBrandGlyph(size: 36),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: chatTheme.assistantTextStyle.copyWith(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.45,
                  color: chatTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 24),
              ...List.generate(visibleSuggestions.length, (index) {
                final prompt = visibleSuggestions[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: AppFadeSlideIn(
                    delay: Duration(
                      milliseconds:
                          index * AppMotion.staggerStep.inMilliseconds,
                    ),
                    duration: AppMotion.normal,
                    beginOffset: const Offset(0, 0.22),
                    child: Semantics(
                      button: true,
                      label: prompt,
                      child: AppScaleOnTap(
                        pressedScale: 0.96,
                        onTap: () {
                          HapticFeedback.lightImpact();
                          onSelect(prompt);
                        },
                        child: Container(
                          width: double.infinity,
                          constraints: const BoxConstraints(minHeight: 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: chatTheme.composerSurface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: chatTheme.divider),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  prompt,
                                  style: chatTheme.userTextStyle.copyWith(
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(
                                Icons.arrow_forward_rounded,
                                size: 16,
                                color: chatTheme.textSecondary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }
}
