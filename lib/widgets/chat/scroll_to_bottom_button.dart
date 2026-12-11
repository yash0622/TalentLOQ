import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/motion/app_motion.dart';
import '../../core/theme/chat_theme.dart';

/// Floating 150ms fade+scale button to snap back to the latest message.
class ScrollToBottomButton extends StatelessWidget {
  final bool visible;
  final VoidCallback onTap;

  const ScrollToBottomButton({
    super.key,
    required this.visible,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final chatTheme = ChatTheme.of(context);
    final dur = AppMotion.duration(context, AppMotion.fast);

    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        opacity: visible ? 1.0 : 0.0,
        duration: dur,
        curve: AppMotion.enter,
        child: AnimatedScale(
          scale: visible ? 1.0 : 0.85,
          duration: dur,
          curve: AppMotion.enter,
          child: Semantics(
            button: true,
            label: 'Scroll to bottom',
            child: Tooltip(
              message: 'Scroll to bottom',
              child: AppScaleOnTap(
                pressedScale: 0.96,
                onTap: () {
                  HapticFeedback.lightImpact();
                  onTap();
                },
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: chatTheme.composerSurface,
                    shape: BoxShape.circle,
                    border: Border.all(color: chatTheme.divider, width: 1),
                    boxShadow: [chatTheme.composerShadow],
                  ),
                  child: Center(
                    child: Icon(
                      Icons.arrow_downward_rounded,
                      size: 20,
                      color: chatTheme.textPrimary,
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
