import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/motion/app_motion.dart';
import '../../core/theme/chat_theme.dart';

/// Circular send/stop button (42dp visual inside 48dp hit target) with muted empty state,
/// active 0.9->1.0 scale, 150ms stop-icon morph, and 0.96 tactile press feedback.
class SendButton extends StatelessWidget {
  final bool hasText;
  final bool isGenerating;
  final VoidCallback? onSend;
  final VoidCallback? onStop;

  const SendButton({
    super.key,
    required this.hasText,
    required this.isGenerating,
    this.onSend,
    this.onStop,
  });

  @override
  Widget build(BuildContext context) {
    final chatTheme = ChatTheme.of(context);
    final reduceMotion = AppMotion.reduceMotion(context);
    final fast = AppMotion.duration(context, AppMotion.fast);

    final isEnabled = isGenerating || hasText;
    final bgColor = isEnabled ? chatTheme.accent : chatTheme.disabledAccent;
    final targetScale = isEnabled ? 1.0 : 0.90;

    void handleTap() {
      HapticFeedback.lightImpact();
      if (isGenerating) {
        onStop?.call();
      } else if (hasText) {
        onSend?.call();
      }
    }

    return Semantics(
      button: true,
      enabled: isEnabled,
      label: isGenerating ? 'Stop response' : 'Send message',
      child: Tooltip(
        message: isGenerating ? 'Stop response' : 'Send message',
        child: AppScaleOnTap(
          pressedScale: 0.96,
          onTap: isEnabled ? handleTap : null,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: AnimatedScale(
                scale: reduceMotion ? 1.0 : targetScale,
                duration: fast,
                curve: AppMotion.enter,
                child: AnimatedContainer(
                  duration: fast,
                  curve: AppMotion.standard,
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: bgColor,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: AppAnimatedSwitcher(
                      duration: AppMotion.fast,
                      child: isGenerating
                          ? Container(
                              key: const ValueKey('stop'),
                              width: 13,
                              height: 13,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            )
                          : const Icon(
                              Icons.arrow_upward_rounded,
                              key: ValueKey('send'),
                              color: Colors.white,
                              size: 20,
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
