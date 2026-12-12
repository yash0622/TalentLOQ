import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'device_tier.dart';

/// Central motion tokens, reduced-motion & low-end device helpers, and reusable components.
class AppMotion {
  AppMotion._();

  // Interactive & transition duration tokens
  static const Duration instant = Duration(milliseconds: 100);
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration quick = Duration(milliseconds: 180);
  static const Duration actionFade = Duration(milliseconds: 200);
  static const Duration entry = Duration(milliseconds: 220);
  static const Duration normal = Duration(milliseconds: 250);
  static const Duration base = Duration(milliseconds: 280);
  static const Duration scrollToBottom = Duration(milliseconds: 300);
  static const Duration routePage = Duration(milliseconds: 320);
  static const Duration slow = Duration(milliseconds: 350);
  static const Duration dockPill = Duration(milliseconds: 380);
  static const Duration page = Duration(milliseconds: 400);
  static const Duration slowBase = Duration(milliseconds: 420);
  static const Duration authSwitch = Duration(milliseconds: 350);
  static const Duration authColorFade = Duration(milliseconds: 200);
  static const Duration authTransitionMin = Duration(milliseconds: 600);

  // Micro-timing, skeleton & loop durations
  static const Duration streamFlush = Duration(milliseconds: 40);
  static const Duration wordTick = Duration(milliseconds: 22);
  static const Duration staggerStep = Duration(milliseconds: 35);
  static const Duration scrollThrottle = Duration(milliseconds: 90);
  static const Duration searchDebounce = Duration(milliseconds: 220);
  static const Duration skeletonShowDelay = Duration(milliseconds: 150);
  static const Duration skeletonMinVisible = Duration(milliseconds: 300);
  static const Duration shake = Duration(milliseconds: 300);
  static const Duration streamingChunk = Duration(milliseconds: 170);
  static const Duration iconBounce = Duration(milliseconds: 240);
  static const Duration copyConfirm = Duration(milliseconds: 1500);
  static const Duration toastHold = Duration(milliseconds: 2000);
  static const Duration snackShort = Duration(milliseconds: 1500);
  static const Duration snackMedium = Duration(seconds: 2);
  static const Duration snackLong = Duration(seconds: 3);
  static const Duration thinkingLabelCycle = Duration(milliseconds: 2000);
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
  static const Curve motionStandard = Cubic(0.2, 0.0, 0.0, 1.0);
  static const Curve motionEmphasized = Cubic(0.32, 0.72, 0.0, 1.0);
  static const Curve motionExit = Cubic(0.4, 0.0, 1.0, 1.0);
  static const Curve spring = Curves.easeOutBack;

  // Spring physics presets for physical movement
  static const SpringDescription springSnappy = SpringDescription(
    mass: 1.0,
    stiffness: 300.0,
    damping: 28.0,
  );
  static const SpringDescription springGentle = SpringDescription(
    mass: 1.0,
    stiffness: 220.0,
    damping: 26.0,
  );

  static final bool _hardwareLowEnd = isLowEndHardware();

  @visibleForTesting
  static bool? debugForceLowEnd;

  /// Returns true when the platform or accessibility settings request reduced motion.
  static bool reduceMotion(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// Detects low-end hardware / data-saver devices for lightweight GPU animation tier.
  static bool isLowEnd(BuildContext context) {
    if (debugForceLowEnd != null) return debugForceLowEnd!;
    final size = MediaQuery.maybeSizeOf(context);
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2.0;
    return _hardwareLowEnd ||
        (size != null && size.shortestSide < 340 && dpr <= 2.0);
  }

  /// Whether multi-layer blur/BackdropFilter/mesh shaders should be enabled.
  static bool allowHeavyEffects(BuildContext context) =>
      !reduceMotion(context) && !isLowEnd(context);

  /// Returns [Duration.zero] when reduced motion is active, otherwise [base].
  static Duration duration(BuildContext context, Duration base) =>
      reduceMotion(context) ? Duration.zero : base;

  /// Like [duration], additionally shortening non-essential motion on low-end devices.
  static Duration tierDuration(BuildContext context, Duration base) {
    if (reduceMotion(context)) return Duration.zero;
    if (isLowEnd(context) && base > instant) {
      final ms = math.min(base.inMilliseconds, 240);
      return Duration(milliseconds: (ms * 0.75).round());
    }
    return base;
  }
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
  Timer? _delayTimer;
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
    final dur = AppMotion.duration(context, widget.duration);
    _controller.duration = dur;
    if (dur == Duration.zero) {
      _controller.value = 1.0;
    } else if (widget.delay > Duration.zero && !AppMotion.isLowEnd(context)) {
      _delayTimer = Timer(widget.delay, () {
        if (mounted) _controller.forward();
      });
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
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

/// Tactile press scale (0.96 in 100ms), desktop hover feedback, focus ring, and optional haptics.
class AppScaleOnTap extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double pressedScale;
  final double? minHeight;
  final bool enableHaptics;

  const AppScaleOnTap({
    super.key,
    required this.child,
    this.onTap,
    this.pressedScale = 0.96,
    this.minHeight,
    this.enableHaptics = false,
  });

  @override
  State<AppScaleOnTap> createState() => _AppScaleOnTapState();
}

class _AppScaleOnTapState extends State<AppScaleOnTap> {
  bool _pressed = false;
  bool _hovered = false;
  bool _focused = false;

  void _setPressed(bool value) {
    if (_pressed != value && widget.onTap != null) {
      setState(() => _pressed = value);
    }
  }

  void _activate() {
    final cb = widget.onTap;
    if (cb == null) return;
    if (widget.enableHaptics) {
      HapticFeedback.lightImpact();
    }
    cb();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = AppMotion.reduceMotion(context);
    final enabled = widget.onTap != null;
    final scale = reduce || !enabled
        ? 1.0
        : (_pressed ? widget.pressedScale : (_hovered ? 1.01 : 1.0));

    Widget content = widget.child;
    if (widget.minHeight != null) {
      content = ConstrainedBox(
        constraints: BoxConstraints(minHeight: widget.minHeight!),
        child: content,
      );
    }

    if (_focused) {
      content = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.7),
            width: 1.5,
          ),
        ),
        child: content,
      );
    }

    return FocusableActionDetector(
      enabled: enabled,
      mouseCursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onShowHoverHighlight: (v) {
        if (_hovered != v) setState(() => _hovered = v);
      },
      onShowFocusHighlight: (v) {
        if (_focused != v) setState(() => _focused = v);
      },
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            _activate();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => _setPressed(true) : null,
        onTapUp: enabled ? (_) => _setPressed(false) : null,
        onTapCancel: enabled ? () => _setPressed(false) : null,
        onTap: enabled ? _activate : null,
        child: AnimatedScale(
          scale: scale,
          duration: AppMotion.duration(context, AppMotion.instant),
          curve: AppMotion.motionStandard,
          child: content,
        ),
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
    if (!animate ||
        index >= maxStaggeredItems ||
        AppMotion.reduceMotion(context) ||
        AppMotion.isLowEnd(context)) {
      return child;
    }
    return AppFadeSlideIn(
      delay: Duration(milliseconds: index * AppMotion.staggerStep.inMilliseconds),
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

/// Cross-fades a button label with an inline spinner (or optional check icon) while keeping width stable.
class AppLoadingSwitcher extends StatelessWidget {
  final bool isLoading;
  final bool isSuccess;
  final Widget child;
  final Color? spinnerColor;
  final double spinnerSize;

  const AppLoadingSwitcher({
    super.key,
    required this.isLoading,
    this.isSuccess = false,
    required this.child,
    this.spinnerColor,
    this.spinnerSize = 18,
  });

  @override
  Widget build(BuildContext context) {
    final resolvedSpinnerColor =
        spinnerColor ?? Theme.of(context).colorScheme.onPrimary;
    return AppAnimatedSwitcher(
      duration: AppMotion.fast,
      child: isLoading
          ? SizedBox(
              key: const ValueKey('loading'),
              width: spinnerSize,
              height: spinnerSize,
              child: CircularProgressIndicator(
                color: resolvedSpinnerColor,
                strokeWidth: 2,
              ),
            )
          : isSuccess
              ? Icon(
                  Icons.check_rounded,
                  key: const ValueKey('success'),
                  size: spinnerSize + 2,
                  color: resolvedSpinnerColor,
                )
              : KeyedSubtree(
                  key: const ValueKey('idle'),
                  child: child,
                ),
    );
  }
}

/// Reusable CTA button with press scale (0.96), loading spinner, optional success check, >=46dp target.
class AppAnimatedButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final Widget child;
  final bool isLoading;
  final bool isSuccess;
  final bool outlined;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final double minHeight;
  final double borderRadius;

  const AppAnimatedButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.isLoading = false,
    this.isSuccess = false,
    this.outlined = false,
    this.backgroundColor,
    this.foregroundColor,
    this.minHeight = 48,
    this.borderRadius = 12,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !isLoading && !isSuccess;
    final scheme = Theme.of(context).colorScheme;
    final fg = foregroundColor ??
        (outlined ? scheme.primary : scheme.onPrimary);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(borderRadius),
    );

    final inner = AppLoadingSwitcher(
      isLoading: isLoading,
      isSuccess: isSuccess,
      spinnerColor: fg,
      child: child,
    );

    final button = outlined
        ? OutlinedButton(
            onPressed: enabled ? onPressed : null,
            style: OutlinedButton.styleFrom(
              minimumSize: Size(double.infinity, minHeight),
              foregroundColor: fg,
              shape: shape,
            ),
            child: inner,
          )
        : ElevatedButton(
            onPressed: enabled ? onPressed : null,
            style: ElevatedButton.styleFrom(
              minimumSize: Size(double.infinity, minHeight),
              backgroundColor: backgroundColor,
              foregroundColor: fg,
              shape: shape,
            ),
            child: inner,
          );

    return AppScaleOnTap(
      pressedScale: 0.96,
      enableHaptics: true,
      onTap: enabled ? () {} : null,
      child: button,
    );
  }
}

/// Gentle horizontal shake (~300ms) triggered whenever [shakeTrigger] increments.
class AppShakeOnError extends StatefulWidget {
  final int shakeTrigger;
  final Widget child;
  final double amplitude;

  const AppShakeOnError({
    super.key,
    required this.shakeTrigger,
    required this.child,
    this.amplitude = 7.0,
  });

  @override
  State<AppShakeOnError> createState() => _AppShakeOnErrorState();
}

class _AppShakeOnErrorState extends State<AppShakeOnError>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: AppMotion.shake);
  }

  @override
  void didUpdateWidget(AppShakeOnError oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.shakeTrigger != oldWidget.shakeTrigger && widget.shakeTrigger > 0) {
      if (!AppMotion.reduceMotion(context)) {
        _controller.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        if (!_controller.isAnimating) return child!;
        final p = _controller.value;
        final dx = math.sin(p * math.pi * 5) * (1.0 - p) * widget.amplitude;
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
    );
  }
}

/// Thin 2.5dp top-of-page progress indicator fading cleanly when loading starts/stops.
class AppTopProgressBar extends StatelessWidget {
  final bool visible;
  final Color? color;

  const AppTopProgressBar({
    super.key,
    required this.visible,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: visible ? 1.0 : 0.0,
      duration: AppMotion.duration(context, AppMotion.fast),
      child: IgnorePointer(
        child: SizedBox(
          height: 2.5,
          child: visible
              ? LinearProgressIndicator(
                  minHeight: 2.5,
                  color: color ?? Theme.of(context).colorScheme.primary,
                  backgroundColor: Colors.transparent,
                )
              : const SizedBox.shrink(),
        ),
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

/// Delays skeleton reveal until 150ms and holds visible >=300ms to prevent flicker.
class AppSkeletonGate {
  final Duration showDelay;
  final Duration minVisible;
  Timer? _delayTimer;
  Timer? _hideTimer;
  DateTime? _shownAt;

  AppSkeletonGate({
    this.showDelay = AppMotion.skeletonShowDelay,
    this.minVisible = AppMotion.skeletonMinVisible,
  });

  void begin({required VoidCallback onShowSkeleton}) {
    _hideTimer?.cancel();
    _delayTimer?.cancel();
    _shownAt = null;
    _delayTimer = Timer(showDelay, () {
      _shownAt = DateTime.now();
      onShowSkeleton();
    });
  }

  void complete({required VoidCallback onHideSkeleton}) {
    _delayTimer?.cancel();
    final shownAt = _shownAt;
    if (shownAt == null) {
      onHideSkeleton();
      return;
    }
    final elapsed = DateTime.now().difference(shownAt);
    final remaining = minVisible - elapsed;
    if (remaining <= Duration.zero) {
      onHideSkeleton();
    } else {
      _hideTimer?.cancel();
      _hideTimer = Timer(remaining, onHideSkeleton);
    }
  }

  void dispose() {
    _delayTimer?.cancel();
    _hideTimer?.cancel();
  }
}

/// Clean GPU-composited toast notification via ScaffoldMessenger respecting reduceMotion.
class AppToast {
  AppToast._();

  static void show(
    BuildContext context,
    String message, {
    bool isError = false,
    bool isSuccess = false,
    Duration? duration,
  }) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Semantics(liveRegion: true, child: Text(message)),
        behavior: SnackBarBehavior.floating,
        duration: duration ?? AppMotion.toastHold,
        backgroundColor: isError
            ? const Color(0xFFDC2626)
            : (isSuccess ? const Color(0xFF16A34A) : null),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
