import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import '../core/motion/app_motion.dart';

/// Color tokens for the per-tile mesh gradient in [ProcessingTile].
@immutable
class ProcessingTileColors {
  final Color blue;
  final Color violet;
  final Color pink;
  final Color teal;
  final Color shimmer;
  final Color labelColor;

  const ProcessingTileColors({
    required this.blue,
    required this.violet,
    required this.pink,
    required this.teal,
    required this.shimmer,
    required this.labelColor,
  });

  static const ProcessingTileColors light = ProcessingTileColors(
    blue: Color(0xAD4285F4), // ~68%
    violet: Color(0xA88B5CF6), // ~66%
    pink: Color(0xA3EC4899), // ~64%
    teal: Color(0xA822D3EE), // ~66%
    shimmer: Color(0x52FFFFFF),
    labelColor: Color(0xD91E293B),
  );

  static const ProcessingTileColors dark = ProcessingTileColors(
    blue: Color(0xB34285F4), // ~70%
    violet: Color(0xAD8B5CF6), // ~68%
    pink: Color(0xA8EC4899), // ~66%
    teal: Color(0xAD22D3EE), // ~68%
    shimmer: Color(0x3DFFFFFF),
    labelColor: Color(0xE6E2E8F0),
  );
}

/// Reusable per-tile generating wrapper inspired by Google Photos / Gemini.
///
/// Wraps any card/tile cleanly within its fixed bounds and border radius without
/// layout jumps: blurs, desaturates, and dims underlying content while running
/// drifting mesh-gradient blobs, a diagonal shimmer sweep, and a breathing pulse,
/// then smoothly "develops" content back to sharp 1.0 scale over ~400ms on completion.
class ProcessingTile extends StatefulWidget {
  final bool isProcessing;
  final String? statusLabel;
  final double borderRadius;
  final Widget child;

  const ProcessingTile({
    super.key,
    required this.isProcessing,
    required this.child,
    this.statusLabel = 'Verifying criteria',
    this.borderRadius = 14,
  });

  @override
  State<ProcessingTile> createState() => _ProcessingTileState();
}

class _ProcessingTileState extends State<ProcessingTile>
    with TickerProviderStateMixin {
  static const Duration _transitionDuration = AppMotion.page;

  // One master loop controller driving smooth multi-period transforms + shimmer
  late final AnimationController _ambientController;
  // Controls develop fade + blur(10 -> 0) + scale(1.02 -> 1.0)
  late final AnimationController _developController;
  late final Animation<double> _developCurve;

  @override
  void initState() {
    super.initState();
    _ambientController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 24),
    );
    _developController = AnimationController(
      vsync: this,
      duration: _transitionDuration,
      value: widget.isProcessing ? 1.0 : 0.0,
    );
    _developCurve = CurvedAnimation(
      parent: _developController,
      curve: AppMotion.enter,
      reverseCurve: AppMotion.enter,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = AppMotion.reduceMotion(context);
    if (widget.isProcessing && !reduceMotion && !_ambientController.isAnimating) {
      _ambientController.repeat();
    } else if ((!widget.isProcessing || reduceMotion) && _ambientController.isAnimating) {
      _ambientController.stop();
    }
  }

  @override
  void didUpdateWidget(ProcessingTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    final reduceMotion = AppMotion.reduceMotion(context);
    if (widget.isProcessing && !oldWidget.isProcessing) {
      if (reduceMotion) {
        _developController.value = 1.0;
      } else {
        _developController.forward();
      }
      if (!reduceMotion && !_ambientController.isAnimating) {
        _ambientController.repeat();
      } else if (reduceMotion && _ambientController.isAnimating) {
        _ambientController.stop();
      }
    } else if (!widget.isProcessing && oldWidget.isProcessing) {
      if (reduceMotion) {
        _developController.value = 0.0;
        _ambientController.stop();
      } else {
        _developController.reverse().then((_) {
          if (mounted && !widget.isProcessing && _ambientController.isAnimating) {
            _ambientController.stop();
          }
        });
      }
    }
  }

  @override
  void dispose() {
    _ambientController.dispose();
    _developController.dispose();
    super.dispose();
  }

  // Standard Rec.709 desaturation matrix interpolated by amount in [0, 1].
  ColorFilter _desaturateAndDimFilter(double t, bool isDark) {
    final s = 1.0 - (0.78 * t);
    const rw = 0.2126;
    const gw = 0.7152;
    const bw = 0.0722;
    final inv = 1.0 - s;
    final dim = 1.0 - (0.28 * t);
    final bias = isDark ? -14.0 * t : -8.0 * t;

    return ColorFilter.matrix(<double>[
      (rw * inv + s) * dim, gw * inv * dim, bw * inv * dim, 0, bias,
      rw * inv * dim, (gw * inv + s) * dim, bw * inv * dim, 0, bias,
      rw * inv * dim, gw * inv * dim, (bw * inv + s) * dim, 0, bias,
      0, 0, 0, 1, 0,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark ? ProcessingTileColors.dark : ProcessingTileColors.light;
    final reduceMotion = AppMotion.reduceMotion(context);
    final allowBlur = AppMotion.allowHeavyEffects(context);
    final liveLabel = (widget.statusLabel ?? '').trim();
    final radius = BorderRadius.circular(widget.borderRadius);

    return ClipRRect(
      borderRadius: radius,
      child: AnimatedBuilder(
        animation: _developCurve,
        builder: (context, staticChild) {
          final t = _developCurve.value;
          final contentBlur = allowBlur ? 10.0 * t : 0.0;
          final contentScale = reduceMotion ? 1.0 : 1.0 + (0.02 * t);

          Widget processedChild = staticChild!;
          if (t > 0.005) {
            processedChild = Transform.scale(
              scale: contentScale,
              alignment: Alignment.center,
              child: Opacity(
                opacity: 1.0 - (0.35 * t),
                child: ColorFiltered(
                  colorFilter: _desaturateAndDimFilter(t, isDark),
                  child: contentBlur > 0.08
                      ? ImageFiltered(
                          imageFilter: ImageFilter.blur(
                            sigmaX: contentBlur,
                            sigmaY: contentBlur,
                            tileMode: TileMode.clamp,
                          ),
                          child: staticChild,
                        )
                      : staticChild,
                ),
              ),
            );
          }

          return Stack(
            fit: StackFit.passthrough,
            children: [
              processedChild,
              if (widget.isProcessing)
                Positioned.fill(
                  child: IgnorePointer(
                    child: Semantics(
                      liveRegion: true,
                      container: true,
                      label: liveLabel.isNotEmpty
                          ? liveLabel
                          : 'Verifying criteria',
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              if (t > 0.005)
                Positioned.fill(
                  child: IgnorePointer(
                    child: RepaintBoundary(
                      child: Opacity(
                        opacity: t,
                        child: AnimatedBuilder(
                          animation: _ambientController,
                          builder: (context, _) => _ProcessingMeshOverlay(
                            progress: _ambientController.value,
                            palette: palette,
                            reduceMotion: reduceMotion,
                            allowHeavyBlur: allowBlur,
                            statusLabel: widget.isProcessing ? liveLabel : null,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
        child: widget.child,
      ),
    );
  }
}

class _ProcessingMeshOverlay extends StatelessWidget {
  final double progress;
  final ProcessingTileColors palette;
  final bool reduceMotion;
  final bool allowHeavyBlur;
  final String? statusLabel;

  const _ProcessingMeshOverlay({
    required this.progress,
    required this.palette,
    required this.reduceMotion,
    required this.allowHeavyBlur,
    this.statusLabel,
  });

  @override
  Widget build(BuildContext context) {
    final twoPi = math.pi * 2.0;
    // Breathing opacity pulse ~2.4s (10 cycles / 24s master controller)
    final breathPhase = 0.5 - 0.5 * math.cos(progress * twoPi * 10.0);
    final overlayOpacity = 0.75 + (0.25 * breathPhase);

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth.isFinite ? constraints.maxWidth : 320.0;
        final h = constraints.maxHeight.isFinite ? constraints.maxHeight : 140.0;

        // Distinct slow alternating blob drift speeds (1–3 cycles across 24s -> 8s–14s periods)
        final dx1 = reduceMotion ? 0.0 : math.sin(progress * twoPi * 2.0) * (w * 0.22);
        final dy1 = reduceMotion ? 0.0 : math.cos(progress * twoPi * 3.0) * (h * 0.24);
        final sc1 = reduceMotion ? 1.0 : 1.0 + 0.14 * math.sin(progress * twoPi * 2.0);

        final dx2 = reduceMotion ? 0.0 : math.cos(progress * twoPi * 3.0) * (w * 0.24);
        final dy2 = reduceMotion ? 0.0 : math.sin(progress * twoPi * 2.0) * (h * 0.20);
        final sc2 = reduceMotion ? 1.0 : 1.0 + 0.12 * math.cos(progress * twoPi * 2.0);

        final dx3 = reduceMotion ? 0.0 : math.sin(progress * twoPi * 1.7 + 1.1) * (w * 0.20);
        final dy3 = reduceMotion ? 0.0 : math.cos(progress * twoPi * 2.3 + 0.4) * (h * 0.22);

        final dx4 = reduceMotion ? 0.0 : math.cos(progress * twoPi * 2.1 + 2.0) * (w * 0.18);
        final dy4 = reduceMotion ? 0.0 : math.sin(progress * twoPi * 2.7 + 1.5) * (h * 0.18);

        // Diagonal shimmer sweep ~1.8s (13 cycles / 24s master controller)
        final shimmerCycle = (progress * 13.0) % 1.0;
        final shimmerX = (shimmerCycle * 2.2 - 0.6) * w;

        return Opacity(
          opacity: overlayOpacity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Static subtle gradient fallback under blur / reduced motion
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      palette.blue.withValues(alpha: 0.22),
                      palette.violet.withValues(alpha: 0.18),
                      palette.teal.withValues(alpha: 0.22),
                    ],
                  ),
                ),
              ),

              // Hazy 4-blob radial mesh gradient layer (skipped on low-end / reduce-motion)
              if (allowHeavyBlur)
                ImageFiltered(
                  imageFilter: ImageFilter.blur(
                    sigmaX: 28,
                    sigmaY: 28,
                    tileMode: TileMode.decal,
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _BlobLayer(
                        alignment: const Alignment(-0.55, -0.45),
                        offset: Offset(dx1, dy1),
                        scale: sc1,
                        size: math.max(w * 0.72, 140),
                        color: palette.blue,
                      ),
                      _BlobLayer(
                        alignment: const Alignment(0.55, -0.35),
                        offset: Offset(dx2, dy2),
                        scale: sc2,
                        size: math.max(w * 0.68, 130),
                        color: palette.violet,
                      ),
                      _BlobLayer(
                        alignment: const Alignment(-0.35, 0.55),
                        offset: Offset(dx3, dy3),
                        scale: 1.0,
                        size: math.max(w * 0.64, 125),
                        color: palette.pink,
                      ),
                      _BlobLayer(
                        alignment: const Alignment(0.50, 0.50),
                        offset: Offset(dx4, dy4),
                        scale: 1.0,
                        size: math.max(w * 0.66, 130),
                        color: palette.teal,
                      ),
                    ],
                  ),
                ),

              // Diagonal ~20deg shimmer band sweeping every ~1.8s (omitted on reduce-motion)
              if (!reduceMotion)
                Positioned(
                  top: -h * 0.4,
                  bottom: -h * 0.4,
                  left: 0,
                  width: math.max(w * 0.34, 88),
                  child: Transform.translate(
                    offset: Offset(shimmerX, 0),
                    child: Transform.rotate(
                      angle: 20 * math.pi / 180,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                            colors: [
                              palette.shimmer.withValues(alpha: 0.0),
                              palette.shimmer,
                              palette.shimmer.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              // Subtle top-right sparkle accent
              Positioned(
                top: 10,
                right: 10,
                child: Icon(
                  Icons.auto_awesome_rounded,
                  size: 14,
                  color: palette.labelColor.withValues(alpha: 0.65),
                ),
              ),

              // Optional muted status label pinned bottom-left (no centered pill)
              if (statusLabel != null && statusLabel!.isNotEmpty)
                Positioned(
                  left: 12,
                  bottom: 8,
                  right: 32,
                  child: ExcludeSemantics(
                    child: Text(
                      statusLabel!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.15,
                        color: palette.labelColor.withValues(alpha: 0.78),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _BlobLayer extends StatelessWidget {
  final Alignment alignment;
  final Offset offset;
  final double scale;
  final double size;
  final Color color;

  const _BlobLayer({
    required this.alignment,
    required this.offset,
    required this.scale,
    required this.size,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignment,
      child: Transform.translate(
        offset: offset,
        child: Transform.scale(
          scale: scale,
          child: SizedBox(
            width: size,
            height: size,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    color,
                    color.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
