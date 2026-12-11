import 'package:flutter/material.dart';
import '../core/motion/app_motion.dart';

/// Directional tab page container synchronized with [SlidingBottomDock].
///
/// - Slides & fades between tabs (~350ms, matching `cubic-bezier(0.32, 0.72, 0, 1)`)
///   using direction derived from `previousIndex` vs `currentIndex`.
/// - Uses `Transform.translate` (~25% viewport width) + `Opacity` only for 60/120fps.
/// - Mounts both outgoing and incoming pages during the transition, unmounting the
///   outgoing visual slot cleanly when finished while preserving state/scroll for
///   visited tabs via `Offstage` + `PageStorageKey`.
/// - Supports optional horizontal swipe between adjacent tabs, publishing a live
///   virtual tab index to [swipeProgressNotifier] so the dock pill tracks the finger.
class SlidingTabView extends StatefulWidget {
  final int currentIndex;
  final int tabCount;
  final IndexedWidgetBuilder tabBuilder;
  final ValueChanged<int> onIndexChanged;
  final ValueNotifier<double?>? swipeProgressNotifier;

  const SlidingTabView({
    super.key,
    required this.currentIndex,
    required this.tabCount,
    required this.tabBuilder,
    required this.onIndexChanged,
    this.swipeProgressNotifier,
  });

  @override
  State<SlidingTabView> createState() => _SlidingTabViewState();
}

class _SlidingTabViewState extends State<SlidingTabView>
    with SingleTickerProviderStateMixin {
  static const Curve _curve = AppMotion.motionEmphasized;
  static const Duration _slideDuration = AppMotion.slow;
  static const Duration _reducedDuration = AppMotion.fast;
  static const double _slideFraction = 0.25;

  late final AnimationController _controller;
  final Set<int> _visitedTabs = <int>{};

  int _outgoingIndex = 0;
  int _activeIndex = 0;
  int _direction = 1; // +1 moving right, -1 moving left

  // Interactive horizontal drag tracking
  bool _isDragging = false;
  double _dragDeltaPx = 0.0;
  double _viewportWidth = 360.0;

  @override
  void initState() {
    super.initState();
    _activeIndex = widget.currentIndex.clamp(0, widget.tabCount - 1);
    _outgoingIndex = _activeIndex;
    _visitedTabs.add(_activeIndex);

    _controller = AnimationController(
      vsync: this,
      duration: _slideDuration,
      value: 1.0,
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() {
            _outgoingIndex = _activeIndex;
          });
        }
      });
  }

  @override
  void didUpdateWidget(SlidingTabView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.currentIndex.clamp(0, widget.tabCount - 1);
    if (next != _activeIndex) {
      _outgoingIndex = _activeIndex;
      _direction = next > _activeIndex ? 1 : -1;
      _activeIndex = next;
      _visitedTabs.add(next);

      final reduceMotion = AppMotion.reduceMotion(context);
      _controller.duration = reduceMotion ? _reducedDuration : _slideDuration;
      _controller.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDragStart(DragStartDetails details) {
    if (AppMotion.reduceMotion(context) || _controller.isAnimating) return;
    setState(() {
      _isDragging = true;
      _dragDeltaPx = 0.0;
    });
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (!_isDragging || AppMotion.reduceMotion(context)) return;
    var nextDelta = _dragDeltaPx + details.delta.dx;
    // Dampen drag beyond first / last tab
    if ((_activeIndex == 0 && nextDelta > 0) ||
        (_activeIndex >= widget.tabCount - 1 && nextDelta < 0)) {
      nextDelta *= 0.25;
    }
    final progress = (-nextDelta / _viewportWidth).clamp(-1.0, 1.0);
    final neighbor = _activeIndex + (nextDelta < 0 ? 1 : -1);
    if (neighbor >= 0 && neighbor < widget.tabCount) {
      _visitedTabs.add(neighbor);
    }
    setState(() => _dragDeltaPx = nextDelta);
    widget.swipeProgressNotifier?.value =
        (_activeIndex + progress).clamp(0.0, (widget.tabCount - 1).toDouble());
  }

  void _onDragEnd(DragEndDetails details) {
    if (!_isDragging) return;
    final velocity = details.primaryVelocity ?? 0.0;
    final progress = -_dragDeltaPx / _viewportWidth;

    int target = _activeIndex;
    if ((progress > 0.25 || velocity < -420) && _activeIndex < widget.tabCount - 1) {
      target = _activeIndex + 1;
    } else if ((progress < -0.25 || velocity > 420) && _activeIndex > 0) {
      target = _activeIndex - 1;
    }

    widget.swipeProgressNotifier?.value = null;
    setState(() {
      _isDragging = false;
      _dragDeltaPx = 0.0;
    });

    if (target != _activeIndex) {
      widget.onIndexChanged(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = AppMotion.reduceMotion(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        _viewportWidth =
            constraints.maxWidth.isFinite && constraints.maxWidth > 0
                ? constraints.maxWidth
                : 360.0;

        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragStart: _onDragStart,
          onHorizontalDragUpdate: _onDragUpdate,
          onHorizontalDragEnd: _onDragEnd,
          onHorizontalDragCancel: () {
            if (_isDragging) {
              widget.swipeProgressNotifier?.value = null;
              setState(() {
                _isDragging = false;
                _dragDeltaPx = 0.0;
              });
            }
          },
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final isAnimating =
                  _controller.isAnimating && _outgoingIndex != _activeIndex;
              final dragRatio =
                  _isDragging ? (-_dragDeltaPx / _viewportWidth) : 0.0;
              final dragTarget = _isDragging && dragRatio.abs() > 0.002
                  ? (_activeIndex + (dragRatio > 0 ? 1 : -1))
                      .clamp(0, widget.tabCount - 1)
                  : _activeIndex;

              return Stack(
                fit: StackFit.expand,
                children: List.generate(widget.tabCount, (index) {
                  if (!_visitedTabs.contains(index)) {
                    return const SizedBox.shrink();
                  }

                  final isActive = index == _activeIndex;
                  final isOutgoing = isAnimating && index == _outgoingIndex;
                  final isDragPartner =
                      _isDragging && index == dragTarget && index != _activeIndex;
                  final isVisible = isActive || isOutgoing || isDragPartner;

                  double dx = 0.0;
                  double opacity = 1.0;

                  if (_isDragging) {
                    if (isActive) {
                      dx = -dragRatio * _viewportWidth * _slideFraction;
                      opacity = (1.0 - dragRatio.abs() * 0.45).clamp(0.55, 1.0);
                    } else if (isDragPartner) {
                      final dir = index > _activeIndex ? 1 : -1;
                      dx = dir *
                          (1.0 - dragRatio.abs()) *
                          _viewportWidth *
                          _slideFraction;
                      opacity = (0.35 + dragRatio.abs() * 0.65).clamp(0.0, 1.0);
                    }
                  } else if (isAnimating) {
                    final t = reduceMotion
                        ? _controller.value
                        : _curve.transform(_controller.value);
                    if (reduceMotion) {
                      dx = 0.0;
                      opacity = isActive ? t : (1.0 - t);
                    } else if (isActive) {
                      dx = _direction * (1.0 - t) * _viewportWidth * _slideFraction;
                      opacity = t.clamp(0.0, 1.0);
                    } else if (isOutgoing) {
                      dx = -_direction * t * _viewportWidth * _slideFraction;
                      opacity = (1.0 - t).clamp(0.0, 1.0);
                    }
                  }

                  return Offstage(
                    offstage: !isVisible,
                    child: TickerMode(
                      enabled: isVisible,
                      child: IgnorePointer(
                        ignoring: !isActive,
                        child: Transform.translate(
                          offset: Offset(dx, 0.0),
                          child: Opacity(
                            opacity: isVisible ? opacity : 1.0,
                            child: RepaintBoundary(
                              child: widget.tabBuilder(context, index),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              );
            },
          ),
        );
      },
    );
  }
}
