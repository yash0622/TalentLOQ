import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Central motion tokens, reduced-motion helpers, and lightweight animation wrappers.
class AppMotion {
  AppMotion._();

  // Interactive & transition duration tokens (all <= 400ms for responsive UX)
  static const Duration instant = Duration(milliseconds: 100);
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration actionFade = Duration(milliseconds: 200);
  static const Duration entry = Duration(milliseconds: 220);
  static const Duration normal = Duration(milliseconds: 250);
  static const Duration scrollToBottom = Duration(milliseconds: 300);
  static const Duration slow = Duration(milliseconds: 350);
  static const Duration page = Duration(milliseconds: 400);

  // Chat micro-timing & ambient loop durations
  static const Duration streamFlush = Duration(milliseconds: 40);
  static const Duration staggerStep = Duration(milliseconds: 40);
  static const Duration copyConfirm = Duration(milliseconds: 1500);
  static const Duration typingDots = Duration(milliseconds: 1100);
  static const Duration thinkingPulse = Duration(milliseconds: 1200);
  static const Duration scanPulse = Duration(milliseconds: 1200);
  static const Duration shimmer = Duration(milliseconds: 1500);
  static const Duration scanSweep = Duration(milliseconds: 1800);
  static const Duration orbPulse = Duration(milliseconds: 2400);
  static const Duration thinkingRotate = Duration(milliseconds: 2400);
  static const Duration orbAmbient = Duration(milliseconds: 2800);
  static const Duration orbRotate = Duration(seconds: 12);

  // Curve tokens
  static const Curve enter = Curves.easeOutCubic;
  static const Curve exit = Curves.easeInCubic;
  static const Curve standard = Curves.easeInOutCubic;
  static const Curve emphasized = Cubic(0.2, 0.0, 0.0, 1.0);
  static const Curve spring = Curves.easeOutBack;

  /// Returns true when the platform or accessibility settings request reduced motion.
  static bool reduceMotion(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// Returns [Duration.zero] when reduced motion is active, otherwise [base].
  static Duration duration(BuildContext context, Duration base) =>
      reduceMotion(context) ? Duration.zero : base;
}

/// Fade + subtle vertical slide entrance respecting reduced motion.
class AppFadeSlideIn extends StatefulWidget {
  final Widget child;
  final Duration duration;
  final Duration delay;
  final Offset beginOffset;

  const AppFadeSlideIn({
    super.key,
    required this.child,
    this.duration = AppMotion.normal,
    this.delay = Duration.zero,
    this.beginOffset = const Offset(0, 0.04),
  });

  @override
  State<AppFadeSlideIn> createState() => _AppFadeSlideInState();
}

class _AppFadeSlideInState extends State<AppFadeSlideIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<Offset> _offset;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
    final curved = CurvedAnimation(parent: _controller, curve: AppMotion.enter);
    _opacity = curved;
    _offset = Tween<Offset>(begin: widget.beginOffset, end: Offset.zero)
        .animate(curved);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (AppMotion.reduceMotion(context)) {
      _controller.value = 1.0;
    } else if (widget.delay > Duration.zero) {
      Future<void>.delayed(widget.delay, () {
        if (mounted) _controller.forward();
      });
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduceMotion(context)) {
      return widget.child;
    }
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(position: _offset, child: widget.child),
    );
  }
}

/// Tactile press scale feedback (0.97 within 100ms) with optional light haptic impact.
class AppScaleOnTap extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double pressedScale;
  final bool enableHaptics;

  const AppScaleOnTap({
    super.key,
    required this.child,
    this.onTap,
    this.pressedScale = 0.97,
    this.enableHaptics = false,
  });

  @override
  State<AppScaleOnTap> createState() => _AppScaleOnTapState();
}

class _AppScaleOnTapState extends State<AppScaleOnTap> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value && widget.onTap != null) {
      setState(() => _pressed = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scale = (_pressed && !AppMotion.reduceMotion(context))
        ? widget.pressedScale
        : 1.0;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(true),
      onTapUp: (_) => _setPressed(false),
      onTapCancel: () => _setPressed(false),
      onTap: widget.onTap == null
          ? null
          : () {
              if (widget.enableHaptics) {
                HapticFeedback.lightImpact();
              }
              widget.onTap!();
            },
      child: AnimatedScale(
        scale: scale,
        duration: AppMotion.duration(context, AppMotion.instant),
        curve: AppMotion.standard,
        child: widget.child,
      ),
    );
  }
}

/// First-load staggered item wrapper (35ms step, capped at 8 items).
class AppStaggeredItem extends StatelessWidget {
  final int index;
  final Widget child;
  final bool animate;
  final int maxStaggeredItems;

  const AppStaggeredItem({
    super.key,
    required this.index,
    required this.child,
    this.animate = true,
    this.maxStaggeredItems = 8,
  });

  @override
  Widget build(BuildContext context) {
    if (!animate || index >= maxStaggeredItems || AppMotion.reduceMotion(context)) {
      return child;
    }
    return AppFadeSlideIn(
      delay: Duration(milliseconds: index * 35),
      duration: AppMotion.normal,
      child: child,
    );
  }
}

/// Consistent AnimatedSwitcher wrapper respecting reduced motion.
class AppAnimatedSwitcher extends StatelessWidget {
  final Widget child;
  final Duration duration;

  const AppAnimatedSwitcher({
    super.key,
    required this.child,
    this.duration = AppMotion.normal,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: AppMotion.duration(context, duration),
      switchInCurve: AppMotion.enter,
      switchOutCurve: AppMotion.exit,
      child: child,
    );
  }
}

/// Cross-fades a button label with an inline spinner while keeping width stable.
class AppLoadingSwitcher extends StatelessWidget {
  final bool isLoading;
  final Widget child;
  final Color spinnerColor;
  final double spinnerSize;

  const AppLoadingSwitcher({
    super.key,
    required this.isLoading,
    required this.child,
    this.spinnerColor = Colors.white,
    this.spinnerSize = 18,
  });

  @override
  Widget build(BuildContext context) {
    return AppAnimatedSwitcher(
      duration: AppMotion.fast,
      child: isLoading
          ? SizedBox(
              key: const ValueKey('loading'),
              width: spinnerSize,
              height: spinnerSize,
              child: CircularProgressIndicator(
                color: spinnerColor,
                strokeWidth: 2,
              ),
            )
          : KeyedSubtree(
              key: const ValueKey('idle'),
              child: child,
            ),
    );
  }
}

/// Smoothly expands/collapses validation or status banners without layout jumps.
class AppAnimatedBanner extends StatelessWidget {
  final bool visible;
  final Widget child;

  const AppAnimatedBanner({
    super.key,
    required this.visible,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: AppMotion.duration(context, AppMotion.fast),
      curve: AppMotion.enter,
      alignment: Alignment.topCenter,
      child: AppAnimatedSwitcher(
        duration: AppMotion.fast,
        child: visible
            ? child
            : const SizedBox(key: ValueKey('empty'), width: double.infinity),
      ),
    );
  }
}
