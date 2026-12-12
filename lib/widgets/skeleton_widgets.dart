import 'package:flutter/material.dart';
import '../core/motion/app_motion.dart';
import '../theme/app_spacing.dart';

/// Animated shimmer effect widget.
class AppShimmer extends StatefulWidget {
  final Widget child;

  const AppShimmer({super.key, required this.child});

  @override
  State<AppShimmer> createState() => _AppShimmerState();
}

class _AppShimmerState extends State<AppShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: AppMotion.shimmer);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!AppMotion.allowHeavyEffects(context)) {
      _controller.stop();
      _controller.value = 0.5;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!AppMotion.allowHeavyEffects(context)) {
      return widget.child;
    }

    final scheme = Theme.of(context).colorScheme;
    final baseColor = scheme.surfaceContainerHighest;
    final highlightColor = scheme.surface;

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        child: widget.child,
        builder: (context, child) {
          return ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (bounds) {
              return LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [baseColor, highlightColor, baseColor],
                stops: const [0.0, 0.5, 1.0],
                transform: _SlidingGradientTransform(
                  slidePercent: _controller.value,
                ),
              ).createShader(bounds);
            },
            child: child,
          );
        },
      ),
    );
  }
}

class _SlidingGradientTransform extends GradientTransform {
  final double slidePercent;
  const _SlidingGradientTransform({required this.slidePercent});

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) {
    return Matrix4.translationValues(
      bounds.width * (slidePercent * 2 - 1),
      0,
      0,
    );
  }
}

/// Rectangular block for skeleton UI items.
class SkeletonBox extends StatelessWidget {
  final double? width;
  final double height;
  final double borderRadius;

  const SkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.borderRadius = AppSpacing.chipRadius,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
    );
  }
}

class _SkeletonCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;

  const _SkeletonCard({
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? scheme.surface,
        borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: child,
    );
  }
}

/// Skeleton Card matching the real Drive Card layout.
class DriveCardSkeleton extends StatelessWidget {
  const DriveCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const AppShimmer(
      child: _SkeletonCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SkeletonBox(
                  width: 42,
                  height: 42,
                  borderRadius: AppSpacing.cardRadius,
                ),
                SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBox(width: 140, height: 16),
                      SizedBox(height: 6),
                      SkeletonBox(width: 180, height: 14),
                    ],
                  ),
                ),
                SizedBox(width: AppSpacing.sm),
                SkeletonBox(
                  width: 70,
                  height: 22,
                  borderRadius: AppSpacing.cardRadius,
                ),
              ],
            ),
            SizedBox(height: AppSpacing.md),
            SkeletonBox(width: double.infinity, height: 28),
            SizedBox(height: AppSpacing.sm),
            SkeletonBox(width: double.infinity, height: 12),
            SizedBox(height: 6),
            SkeletonBox(width: 220, height: 12),
            SizedBox(height: AppSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                SkeletonBox(width: 160, height: 14),
                SkeletonBox(width: 90, height: 14),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Skeleton Row matching the real Applicant Card layout.
class ApplicantRowSkeleton extends StatelessWidget {
  const ApplicantRowSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const AppShimmer(
      child: _SkeletonCard(
        padding: EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SkeletonBox(width: 44, height: 44, borderRadius: 22),
                SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBox(width: 130, height: 15),
                      SizedBox(height: 6),
                      SkeletonBox(width: 80, height: 12),
                    ],
                  ),
                ),
                SkeletonBox(
                  width: 75,
                  height: 22,
                  borderRadius: AppSpacing.cardRadius,
                ),
              ],
            ),
            SizedBox(height: AppSpacing.md),
            Divider(height: 1),
            SizedBox(height: AppSpacing.sm),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                SkeletonBox(width: 100, height: 12),
                SkeletonBox(width: 70, height: 24),
                SkeletonBox(width: 100, height: 28),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Skeleton Page layout matching CompanyDetailScreen.
class DriveDetailSkeleton extends StatelessWidget {
  const DriveDetailSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const AppShimmer(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SkeletonCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SkeletonBox(
                        width: 48,
                        height: 48,
                        borderRadius: AppSpacing.cardRadius,
                      ),
                      SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SkeletonBox(width: 160, height: 18),
                            SizedBox(height: 6),
                            SkeletonBox(width: 200, height: 14),
                          ],
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      SkeletonBox(
                        width: 80,
                        height: 24,
                        borderRadius: AppSpacing.cardRadius,
                      ),
                      SizedBox(width: AppSpacing.sm),
                      SkeletonBox(
                        width: 100,
                        height: 24,
                        borderRadius: AppSpacing.cardRadius,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            SizedBox(height: AppSpacing.lg),
            Row(
              children: [
                Expanded(
                  child: SkeletonBox(
                    height: 70,
                    borderRadius: AppSpacing.cardRadius,
                  ),
                ),
                SizedBox(width: AppSpacing.md),
                Expanded(
                  child: SkeletonBox(
                    height: 70,
                    borderRadius: AppSpacing.cardRadius,
                  ),
                ),
              ],
            ),
            SizedBox(height: AppSpacing.lg),
            SkeletonBox(width: 120, height: 16),
            SizedBox(height: AppSpacing.sm),
            SkeletonBox(width: double.infinity, height: 12),
            SizedBox(height: 6),
            SkeletonBox(width: double.infinity, height: 12),
            SizedBox(height: 6),
            SkeletonBox(width: 240, height: 12),
            SizedBox(height: AppSpacing.xl),
            SkeletonBox(width: 140, height: 16),
            SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                SkeletonBox(width: 70, height: 26),
                SizedBox(width: AppSpacing.sm),
                SkeletonBox(width: 90, height: 26),
                SizedBox(width: AppSpacing.sm),
                SkeletonBox(width: 80, height: 26),
              ],
            ),
            SizedBox(height: AppSpacing.xl),
            SkeletonBox(width: 150, height: 16),
            SizedBox(height: AppSpacing.sm),
            SkeletonBox(width: double.infinity, height: 40),
            SizedBox(height: AppSpacing.sm),
            SkeletonBox(width: double.infinity, height: 40),
            SizedBox(height: AppSpacing.xl),
            _SkeletonCard(
              child: Row(
                children: [
                  SkeletonBox(width: 32, height: 32),
                  SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SkeletonBox(width: 150, height: 14),
                        SizedBox(height: 4),
                        SkeletonBox(width: 100, height: 11),
                      ],
                    ),
                  ),
                  SkeletonBox(width: 60, height: 24),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Skeleton for Dashboard Stats Cards.
class StatCardSkeleton extends StatelessWidget {
  const StatCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const AppShimmer(
      child: Row(
        children: [
          Expanded(
            child: SkeletonBox(height: 85, borderRadius: AppSpacing.cardRadius),
          ),
          SizedBox(width: AppSpacing.md),
          Expanded(
            child: SkeletonBox(height: 85, borderRadius: AppSpacing.cardRadius),
          ),
          SizedBox(width: AppSpacing.md),
          Expanded(
            child: SkeletonBox(height: 85, borderRadius: AppSpacing.cardRadius),
          ),
        ],
      ),
    );
  }
}

/// Skeleton Page layout matching ProfileApplicationsScreen.
class ProfileSkeleton extends StatelessWidget {
  const ProfileSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final dividerColor = Theme.of(context).colorScheme.outlineVariant;

    return AppShimmer(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _SkeletonCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonBox(width: 150, height: 18),
                  SizedBox(height: 6),
                  SkeletonBox(width: 220, height: 13),
                  SizedBox(height: 6),
                  SkeletonBox(width: 180, height: 12),
                  SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      SkeletonBox(width: 110, height: 24),
                      SizedBox(width: AppSpacing.sm),
                      SkeletonBox(width: 105, height: 24),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            _SkeletonCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      SkeletonBox(width: 20, height: 20, borderRadius: 4),
                      SizedBox(width: AppSpacing.sm),
                      Expanded(child: SkeletonBox(width: 180, height: 16)),
                      SkeletonBox(width: 20, height: 20, borderRadius: 4),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Divider(height: 1, color: dividerColor),
                  const SizedBox(height: AppSpacing.md),
                  const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SkeletonBox(width: 90, height: 12),
                            SizedBox(height: 6),
                            SkeletonBox(width: 75, height: 14),
                          ],
                        ),
                      ),
                      SizedBox(width: AppSpacing.lg),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SkeletonBox(width: 120, height: 12),
                            SizedBox(height: 6),
                            SkeletonBox(width: 75, height: 14),
                            SizedBox(height: 4),
                            SkeletonBox(width: 95, height: 11),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SkeletonBox(width: 100, height: 12),
                            SizedBox(height: 6),
                            SkeletonBox(width: 60, height: 14),
                            SizedBox(height: 4),
                            SkeletonBox(width: 80, height: 11),
                          ],
                        ),
                      ),
                      SizedBox(width: AppSpacing.lg),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SkeletonBox(width: 95, height: 12),
                            SizedBox(height: 6),
                            SkeletonBox(width: 65, height: 14),
                            SizedBox(height: 4),
                            SkeletonBox(width: 70, height: 11),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Divider(height: 1, color: dividerColor),
                  const SizedBox(height: AppSpacing.md),
                  const Row(
                    children: [
                      SkeletonBox(width: 20, height: 20, borderRadius: 4),
                      SizedBox(width: AppSpacing.sm),
                      SkeletonBox(width: 110, height: 16),
                      SizedBox(width: AppSpacing.sm),
                      SkeletonBox(width: 65, height: 16),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  const Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      SkeletonBox(width: 85, height: 26),
                      SkeletonBox(width: 65, height: 26),
                      SkeletonBox(width: 75, height: 26),
                      SkeletonBox(width: 90, height: 26),
                      SkeletonBox(width: 70, height: 26),
                      SkeletonBox(width: 80, height: 26),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            const _SkeletonCard(
              child: Row(
                children: [
                  SkeletonBox(width: 38, height: 38, borderRadius: 19),
                  SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SkeletonBox(width: 120, height: 14),
                        SizedBox(height: 4),
                        SkeletonBox(width: 150, height: 11),
                      ],
                    ),
                  ),
                  SkeletonBox(width: 24, height: 24, borderRadius: 4),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shimmer skeleton for Document Verification Screen.
class DocumentVerificationSkeleton extends StatelessWidget {
  const DocumentVerificationSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    const slotSkeleton = _SkeletonCard(
      child: Row(
        children: [
          SkeletonBox(width: 38, height: 38),
          SizedBox(width: AppSpacing.md),
          Expanded(child: SkeletonBox(width: 150, height: 16, borderRadius: 4)),
          SizedBox(width: AppSpacing.sm),
          SkeletonBox(width: 38, height: 38),
        ],
      ),
    );

    return AppShimmer(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          const Row(
            children: [
              SkeletonBox(width: 20, height: 20, borderRadius: 4),
              SizedBox(width: AppSpacing.sm),
              SkeletonBox(width: 210, height: 16),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          slotSkeleton,
          const SizedBox(height: AppSpacing.md),
          slotSkeleton,
          const SizedBox(height: AppSpacing.md),
          slotSkeleton,
          const SizedBox(height: AppSpacing.md),
          slotSkeleton,
          const SizedBox(height: AppSpacing.lg),
          _SkeletonCard(
            color: scheme.surfaceContainerLow,
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(width: 160, height: 12),
                SizedBox(height: 6),
                SkeletonBox(width: double.infinity, height: 10),
                SizedBox(height: 4),
                SkeletonBox(width: 220, height: 10),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
