import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/motion/app_motion.dart';
import '../../core/theme/chat_theme.dart';

/// Claude-inspired terracotta brand glyph with single-controller rotation + pulse.
class ChatBrandGlyph extends StatelessWidget {
  final double size;
  final Color? color;

  const ChatBrandGlyph({
    super.key,
    this.size = 20,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final resolvedColor = color ?? ChatTheme.of(context).accent;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _BrandSparkPainter(color: resolvedColor),
      ),
    );
  }
}

class _BrandSparkPainter extends CustomPainter {
  final Color color;

  const _BrandSparkPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.shortestSide * 0.45;
    final paint = Paint()
      ..color = color
      ..strokeCap = StrokeCap.round
      ..strokeWidth = (size.shortestSide * 0.11).clamp(1.6, 3.2);

    const rays = 8;
    for (var i = 0; i < rays; i++) {
      final angle = (i * math.pi) / (rays / 2);
      final inner = size.shortestSide * 0.12;
      final p1 = Offset(
        center.dx + math.cos(angle) * inner,
        center.dy + math.sin(angle) * inner,
      );
      final p2 = Offset(
        center.dx + math.cos(angle) * radius,
        center.dy + math.sin(angle) * radius,
      );
      canvas.drawLine(p1, p2, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _BrandSparkPainter oldDelegate) =>
      oldDelegate.color != color;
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
      _labelTimer = Timer.periodic(const Duration(milliseconds: 2000), (_) {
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
                        // Two 1.2s easeInOut-like pulse waves per 2.4s rotation turn
                        final wave = 0.5 - 0.5 * math.cos(t * 4 * math.pi);
                        final scale = 0.9 + (0.2 * wave);
                        final angle = t * 2 * math.pi;

                        return Transform.rotate(
                          angle: angle,
                          child: Transform.scale(
                            scale: scale,
                            child: Opacity(
                              opacity: 0.6 + (0.4 * wave),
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
