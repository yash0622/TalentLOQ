import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/motion/app_motion.dart';
import '../../theme/auth_theme.dart';

/// Segmented Login / Sign up pill toggle with one shared sliding black indicator.
class AuthModeSwitch extends StatelessWidget {
  final bool isSignUp;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  const AuthModeSwitch({
    super.key,
    required this.isSignUp,
    required this.onChanged,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final authTheme = AuthTheme.of(context);
    final reduce = AppMotion.reduceMotion(context);
    final pillDur = reduce ? Duration.zero : AppMotion.authSwitch;
    final colorDur = reduce ? Duration.zero : AppMotion.authColorFade;

    return RepaintBoundary(
      child: Container(
        height: 52,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: authTheme.pillTrackFill,
          borderRadius: BorderRadius.circular(14),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final segmentWidth = constraints.maxWidth / 2;
            return Stack(
              children: [
                AnimatedAlign(
                  alignment:
                      isSignUp ? Alignment.centerRight : Alignment.centerLeft,
                  duration: pillDur,
                  curve: AppMotion.motionEmphasized,
                  child: Container(
                    width: segmentWidth,
                    height: double.infinity,
                    decoration: BoxDecoration(
                      color: authTheme.primaryActionFill,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                Row(
                  children: [
                    _SegmentLabel(
                      label: 'Login',
                      selected: !isSignUp,
                      enabled: enabled,
                      duration: colorDur,
                      selectedColor: authTheme.primaryActionText,
                      unselectedColor: authTheme.pillInactiveText,
                      baseStyle: theme.textTheme.labelLarge,
                      onTap: () {
                        if (enabled && isSignUp) {
                          HapticFeedback.selectionClick();
                          onChanged(false);
                        }
                      },
                    ),
                    _SegmentLabel(
                      label: 'Sign up',
                      selected: isSignUp,
                      enabled: enabled,
                      duration: colorDur,
                      selectedColor: authTheme.primaryActionText,
                      unselectedColor: authTheme.pillInactiveText,
                      baseStyle: theme.textTheme.labelLarge,
                      onTap: () {
                        if (enabled && !isSignUp) {
                          HapticFeedback.selectionClick();
                          onChanged(true);
                        }
                      },
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SegmentLabel extends StatelessWidget {
  final String label;
  final bool selected;
  final bool enabled;
  final Duration duration;
  final Color selectedColor;
  final Color unselectedColor;
  final TextStyle? baseStyle;
  final VoidCallback onTap;

  const _SegmentLabel({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.duration,
    required this.selectedColor,
    required this.unselectedColor,
    required this.baseStyle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final style = (baseStyle ?? const TextStyle()).copyWith(
      color: selected ? selectedColor : unselectedColor,
      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
    );

    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        enabled: enabled,
        label: '$label mode',
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(10),
          child: Center(
            child: AnimatedDefaultTextStyle(
              duration: duration,
              curve: AppMotion.motionStandard,
              style: style,
              child: Text(label),
            ),
          ),
        ),
      ),
    );
  }
}
