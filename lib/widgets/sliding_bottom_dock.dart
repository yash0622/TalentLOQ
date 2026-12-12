import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/motion/app_motion.dart';
import '../theme/app_colors.dart';

/// Descriptor for a single bottom navigation tab slot.
class DockTabItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;

  const DockTabItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
  });
}

/// Apple iOS-style floating bottom tab bar featuring one shared sliding
/// selection pill behind all tabs with spring-like motion, subtle directional
/// droplet stretch, icon bounce, press scale (0.94), keyboard arrow support,
/// and optional live horizontal swipe tracking via [swipeProgressListenable].
class SlidingBottomDock extends StatefulWidget {
  final List<DockTabItem> items;
  final int currentIndex;
  final ValueChanged<int> onSelect;
  final Color primaryColor;
  final Color activePillBg;
  final Color inactiveColor;
  final bool isDark;
  final ValueListenable<double?>? swipeProgressListenable;

  const SlidingBottomDock({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onSelect,
    required this.primaryColor,
    required this.activePillBg,
    required this.inactiveColor,
    required this.isDark,
    this.swipeProgressListenable,
  });

  @override
  State<SlidingBottomDock> createState() => _SlidingBottomDockState();
}

class _SlidingBottomDockState extends State<SlidingBottomDock>
    with SingleTickerProviderStateMixin {
  static const Curve _springCurve = AppMotion.motionEmphasized;
  static const Duration _pillDuration = AppMotion.dockPill;

  final GlobalKey _rowKey = GlobalKey();
  final FocusNode _dockFocusNode = FocusNode(debugLabel: 'SlidingBottomDock');
  late List<GlobalKey> _tabKeys;
  List<Rect> _tabRects = const [];
  double _lastMeasuredWidth = -1.0;

  late final AnimationController _pillController;
  double _fromLeft = 0.0;
  double _toLeft = 0.0;
  double _fromWidth = 0.0;
  double _toWidth = 0.0;
  double _travelDirection = 0.0;

  @override
  void initState() {
    super.initState();
    _tabKeys = List.generate(widget.items.length, (_) => GlobalKey());
    _pillController = AnimationController(
      vsync: this,
      duration: _pillDuration,
      value: 1.0,
    );
    _scheduleRectMeasurement();
  }

  @override
  void didUpdateWidget(SlidingBottomDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.items.length != oldWidget.items.length) {
      _tabKeys = List.generate(widget.items.length, (_) => GlobalKey());
      _tabRects = const [];
      _scheduleRectMeasurement();
      return;
    }

    if (widget.currentIndex != oldWidget.currentIndex) {
      _animatePillTo(widget.currentIndex);
    } else if (_tabRects.isEmpty) {
      _scheduleRectMeasurement();
    }
  }

  void _scheduleRectMeasurement() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _measureTabRects();
    });
  }

  void _measureTabRects() {
    final rowBox = _rowKey.currentContext?.findRenderObject() as RenderBox?;
    if (rowBox == null || !rowBox.hasSize) return;

    final measured = <Rect>[];
    for (final key in _tabKeys) {
      final box = key.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return;
      final topLeft = box.localToGlobal(Offset.zero, ancestor: rowBox);
      measured.add(topLeft & box.size);
    }

    final changed = measured.length != _tabRects.length ||
        Iterable.generate(measured.length).any(
          (i) =>
              (measured[i].left - _tabRects[i].left).abs() > 0.5 ||
              (measured[i].width - _tabRects[i].width).abs() > 0.5,
        );

    if (changed && mounted) {
      setState(() {
        _tabRects = measured;
        final safeIdx = widget.currentIndex.clamp(0, measured.length - 1);
        final rect = measured[safeIdx];
        if (!_pillController.isAnimating) {
          _fromLeft = rect.left;
          _toLeft = rect.left;
          _fromWidth = rect.width;
          _toWidth = rect.width;
          _pillController.value = 1.0;
        } else {
          _toLeft = rect.left;
          _toWidth = rect.width;
        }
      });
    }
  }

  void _animatePillTo(int targetIndex) {
    if (_tabRects.isEmpty) {
      _scheduleRectMeasurement();
      return;
    }
    final safeIdx = targetIndex.clamp(0, _tabRects.length - 1);
    final targetRect = _tabRects[safeIdx];
    final currentProgress = _springCurve.transform(_pillController.value);
    final currentLeft = _fromLeft + (_toLeft - _fromLeft) * currentProgress;
    final currentWidth = _fromWidth + (_toWidth - _fromWidth) * currentProgress;

    _fromLeft = currentLeft;
    _toLeft = targetRect.left;
    _fromWidth = currentWidth;
    _toWidth = targetRect.width;
    _travelDirection = (_toLeft - _fromLeft).sign;

    if (AppMotion.reduceMotion(context)) {
      _pillController.value = 1.0;
    } else {
      _pillController.forward(from: 0.0);
    }
  }

  void _handleSelect(int index) {
    if (!_dockFocusNode.hasFocus) {
      _dockFocusNode.requestFocus();
    }
    if (index == widget.currentIndex || index < 0 || index >= widget.items.length) {
      return;
    }
    HapticFeedback.lightImpact();
    widget.onSelect(index);
  }

  void _stepTab(int delta) {
    final next = (widget.currentIndex + delta).clamp(0, widget.items.length - 1);
    _handleSelect(next);
  }

  @override
  void dispose() {
    _dockFocusNode.dispose();
    _pillController.dispose();
    super.dispose();
  }

  ({double left, double width, double stretchX, Alignment scaleAlign}) _computePillGeometry(
    double? swipeVirtualIndex,
    bool reduceMotion,
  ) {
    if (_tabRects.isEmpty) {
      return (
        left: 0.0,
        width: 0.0,
        stretchX: 1.0,
        scaleAlign: Alignment.center,
      );
    }

    // Live interactive finger drag tracking takes precedence while swiping
    if (swipeVirtualIndex != null && !reduceMotion) {
      final clamped = swipeVirtualIndex.clamp(0.0, (_tabRects.length - 1).toDouble());
      final lo = clamped.floor();
      final hi = clamped.ceil();
      final frac = clamped - lo;
      final rLo = _tabRects[lo];
      final rHi = _tabRects[hi];
      final left = rLo.left + (rHi.left - rLo.left) * frac;
      final width = rLo.width + (rHi.width - rLo.width) * frac;
      final droplet = 1.0 + (0.14 * math.sin(frac * math.pi));
      final align = frac >= 0.0 ? Alignment.centerLeft : Alignment.centerRight;
      return (left: left, width: width, stretchX: droplet, scaleAlign: align);
    }

    final t = reduceMotion ? 1.0 : _springCurve.transform(_pillController.value);
    final left = _fromLeft + (_toLeft - _fromLeft) * t;
    final width = _fromWidth + (_toWidth - _fromWidth) * t;

    // Liquid droplet stretch (~1.15 peak mid-flight, settles cleanly back to 1.0)
    final isMoving = !reduceMotion && _pillController.isAnimating && (_toLeft - _fromLeft).abs() > 1.0;
    final droplet = isMoving
        ? 1.0 + 0.15 * math.sin(_pillController.value * math.pi)
        : 1.0;
    final align = _travelDirection >= 0
        ? Alignment.centerLeft
        : Alignment.centerRight;

    return (left: left, width: width, stretchX: droplet, scaleAlign: align);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = AppMotion.reduceMotion(context);
    final activeIdx = widget.currentIndex.clamp(0, widget.items.length - 1);

    return RepaintBoundary(
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _stepTab(-1),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () => _stepTab(1),
        },
        child: Focus(
          focusNode: _dockFocusNode,
          child: Semantics(
            container: true,
            explicitChildNodes: true,
            label: 'Bottom navigation tab bar',
            child: NotificationListener<SizeChangedLayoutNotification>(
              onNotification: (_) {
                _scheduleRectMeasurement();
                return false;
              },
              child: SizeChangedLayoutNotifier(
                child: Container(
                  height: 64,
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                  decoration: BoxDecoration(
                    color: widget.isDark
                        ? AppColors.darkSurface.withValues(alpha: 0.96)
                        : AppColors.lightSurface.withValues(alpha: 0.96),
                    borderRadius: BorderRadius.circular(32),
                    border: Border.all(
                      color: widget.isDark
                          ? AppColors.darkOutlineVariant
                          : AppColors.lightOutlineVariant,
                      width: 1.0,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: widget.isDark ? 0.36 : 0.08),
                        blurRadius: 20,
                        offset: const Offset(0, 6),
                        spreadRadius: 0,
                      ),
                    ],
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      if ((constraints.maxWidth - _lastMeasuredWidth).abs() > 0.5 ||
                          _tabRects.isEmpty) {
                        _lastMeasuredWidth = constraints.maxWidth;
                        _scheduleRectMeasurement();
                      }
                      final listenable = widget.swipeProgressListenable != null
                          ? Listenable.merge([
                              _pillController,
                              widget.swipeProgressListenable!,
                            ])
                          : _pillController;

                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          // 1. Single shared sliding selection pill behind icons & labels
                          AnimatedBuilder(
                            animation: listenable,
                            builder: (context, _) {
                              final swipeVal = widget.swipeProgressListenable?.value;
                              final geom = _computePillGeometry(swipeVal, reduceMotion);
                              final fallbackW = constraints.maxWidth / math.max(1, widget.items.length);
                              final fallbackLeft = activeIdx * fallbackW;
                              final left = _tabRects.isEmpty ? fallbackLeft : geom.left;
                              final width = _tabRects.isEmpty ? fallbackW : geom.width;

                              return Align(
                                alignment: Alignment.centerLeft,
                                child: Transform.translate(
                                  offset: Offset(left, 0),
                                  child: Transform.scale(
                                    scaleX: geom.stretchX,
                                    scaleY: 1.0,
                                    alignment: geom.scaleAlign,
                                    child: SizedBox(
                                      width: math.max(0.0, width),
                                      height: double.infinity,
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          color: widget.activePillBg,
                                          borderRadius: BorderRadius.circular(24),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),

                          // 2. Interactive tab slots on top
                          Row(
                            key: _rowKey,
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: List.generate(widget.items.length, (index) {
                              final item = widget.items[index];
                              final isSelected = activeIdx == index;

                              return Expanded(
                                child: _DockTabButton(
                                  key: ValueKey('dock_tab_$index'),
                                  measureKey: _tabKeys[index],
                                  item: item,
                                  isSelected: isSelected,
                                  primaryColor: widget.primaryColor,
                                  inactiveColor: widget.inactiveColor,
                                  reduceMotion: reduceMotion,
                                  onTap: () => _handleSelect(index),
                                ),
                              );
                            }),
                          ),
                        ],
                      );
                    },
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

class _DockTabButton extends StatefulWidget {
  final GlobalKey measureKey;
  final DockTabItem item;
  final bool isSelected;
  final Color primaryColor;
  final Color inactiveColor;
  final bool reduceMotion;
  final VoidCallback onTap;

  const _DockTabButton({
    super.key,
    required this.measureKey,
    required this.item,
    required this.isSelected,
    required this.primaryColor,
    required this.inactiveColor,
    required this.reduceMotion,
    required this.onTap,
  });

  @override
  State<_DockTabButton> createState() => _DockTabButtonState();
}

class _DockTabButtonState extends State<_DockTabButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _bounceController;
  late final Animation<double> _iconScale;
  bool _isPressed = false;

  @override
  void initState() {
    super.initState();
    _bounceController = AnimationController(
      vsync: this,
      duration: AppMotion.iconBounce,
    );
    _iconScale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 1.08)
            .chain(CurveTween(curve: AppMotion.enter)),
        weight: 45,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.08, end: 1.0)
            .chain(CurveTween(curve: AppMotion.spring)),
        weight: 55,
      ),
    ]).animate(_bounceController);
  }

  @override
  void didUpdateWidget(_DockTabButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isSelected && !oldWidget.isSelected && !widget.reduceMotion) {
      _bounceController.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _bounceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final targetColor =
        widget.isSelected ? widget.primaryColor : widget.inactiveColor;
    final pressDuration = widget.reduceMotion ? Duration.zero : AppMotion.instant;
    final colorDuration = widget.reduceMotion
        ? Duration.zero
        : AppMotion.actionFade;

    return Container(
      key: widget.measureKey,
      color: Colors.transparent,
      child: Semantics(
        button: true,
        inMutuallyExclusiveGroup: true,
        selected: widget.isSelected,
        label: '${widget.item.label} tab',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _isPressed = true),
          onTapUp: (_) {
            setState(() => _isPressed = false);
            widget.onTap();
          },
          onTapCancel: () => setState(() => _isPressed = false),
          child: AnimatedScale(
            scale: (_isPressed && !widget.reduceMotion) ? 0.94 : 1.0,
            duration: pressDuration,
            curve: AppMotion.enter,
            child: TweenAnimationBuilder<Color?>(
              tween: ColorTween(end: targetColor),
              duration: colorDuration,
              curve: AppMotion.motionStandard,
              builder: (context, animatedColor, _) {
                final fg = animatedColor ?? targetColor;
                return Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ScaleTransition(
                      scale: _iconScale,
                      child: Icon(
                        widget.isSelected
                            ? widget.item.activeIcon
                            : widget.item.icon,
                        size: 22,
                        color: fg,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight:
                            widget.isSelected ? FontWeight.w700 : FontWeight.w500,
                        color: fg,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
