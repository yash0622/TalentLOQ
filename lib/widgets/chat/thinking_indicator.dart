import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/motion/app_motion.dart';
import '../../core/theme/chat_theme.dart';

/// TalentLOQ AI brand mark matching the interlocking TL app icon.
class ChatBrandGlyph extends StatelessWidget {
  final double size;
  final Color? color;

  const ChatBrandGlyph({
    super.key,
    this.size = 22,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final resolvedColor = color ?? ChatTheme.of(context).accent;

    final image = Image.asset(
      'assets/logo/talentloq_agent_icon.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, _, _) => Icon(
        Icons.auto_awesome_rounded,
        size: size,
        color: resolvedColor,
      ),
    );

    if (!isDark) {
      return SizedBox(
        width: size,
        height: size,
        child: image,
      );
    }

    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.12),
      decoration: BoxDecoration(
        color: ChatTheme.of(context).textPrimary,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: image,
    );
  }
}

/// Thinking state row with rotating + pulsing terracotta glyph and cross-fading status.
class ThinkingIndicator extends StatefulWidget {
  final double glyphSize;
  final List<String> labels;

  const ThinkingIndicator({
    super.key,
    this.glyphSize = 20,
    this.labels = const ['Thinking...', 'Analyzing context...', 'Preparing response...'],
  });

  @override
  State<ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<ThinkingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Timer? _labelTimer;
  int _labelIndex = 0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppMotion.thinkingRotate,
    );
    if (widget.labels.length > 1) {
      _labelTimer = Timer.periodic(AppMotion.thinkingLabelCycle, (_) {
        if (!mounted) return;
        setState(() {
          _labelIndex = (_labelIndex + 1) % widget.labels.length;
        });
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduceMotion(context)) {
      _controller.stop();
      _controller.value = 0.25;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _labelTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chatTheme = ChatTheme.of(context);
    final reduceMotion = AppMotion.reduceMotion(context);
    final staticGlyph = ChatBrandGlyph(
      size: widget.glyphSize,
      color: chatTheme.accent,
    );

    return Semantics(
      liveRegion: true,
      label: widget.labels[_labelIndex],
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            RepaintBoundary(
              child: reduceMotion
                  ? staticGlyph
                  : AnimatedBuilder(
                      animation: _controller,
                      child: staticGlyph,
                      builder: (context, child) {
                        final t = _controller.value;
                        final wave = 0.5 - 0.5 * math.cos(t * 4 * math.pi);
                        final scale = 0.92 + (0.14 * wave);
                        final tilt = math.sin(t * 2 * math.pi) * 0.06;

                        return Transform.rotate(
                          angle: tilt,
                          child: Transform.scale(
                            scale: scale,
                            child: Opacity(
                              opacity: 0.7 + (0.3 * wave),
                              child: child,
                            ),
                          ),
                        );
                      },
                    ),
            ),
            const SizedBox(width: 10),
            AppAnimatedSwitcher(
              duration: AppMotion.fast,
              child: Text(
                widget.labels[_labelIndex],
                key: ValueKey(widget.labels[_labelIndex]),
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: chatTheme.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
