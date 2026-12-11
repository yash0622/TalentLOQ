import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../core/motion/app_motion.dart';
import '../theme/app_colors.dart';
import 'skeleton_widgets.dart';

/// Performance-optimized cached network image with bounded decode size and fade-in.
class CachedAppImage extends StatelessWidget {
  final String imageUrl;
  final double? width;
  final double? height;
  final BoxFit fit;
  final double borderRadius;
  final IconData fallbackIcon;
  final String? fallbackText;

  const CachedAppImage({
    super.key,
    required this.imageUrl,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius = 0,
    this.fallbackIcon = Icons.business_rounded,
    this.fallbackText,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (imageUrl.isEmpty || !imageUrl.startsWith('http')) {
      return _buildFallback(isDark);
    }

    final dpr = MediaQuery.devicePixelRatioOf(context);
    final memW = (width != null && width!.isFinite && width! > 0)
        ? (width! * dpr).round()
        : null;
    final memH = (height != null && height!.isFinite && height! > 0)
        ? (height! * dpr).round()
        : null;

    final imageWidget = CachedNetworkImage(
      imageUrl: imageUrl,
      width: width,
      height: height,
      fit: fit,
      memCacheWidth: memW,
      memCacheHeight: memH,
      fadeInDuration: AppMotion.duration(context, AppMotion.normal),
      fadeOutDuration: AppMotion.duration(context, AppMotion.fast),
      fadeInCurve: AppMotion.enter,
      placeholder: (context, url) => SkeletonBox(
        width: width,
        height: height ?? 40,
        borderRadius: borderRadius,
      ),
      errorWidget: (context, url, error) => _buildFallback(isDark),
    );

    if (borderRadius > 0) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: imageWidget,
      );
    }

    return imageWidget;
  }

  Widget _buildFallback(bool isDark) {
    final text = fallbackText?.trim();
    final hasText = text != null && text.isNotEmpty;

    String? initial;
    if (hasText) {
      final clean = text.replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '').trim();
      if (clean.isNotEmpty) {
        initial = clean.characters.first.toUpperCase();
      } else if (text.characters.isNotEmpty) {
        initial = text.characters.first;
      }
    }

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurfaceContainerHigh : AppColors.lightSurfaceContainer,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: Center(
        child: initial != null && initial.isNotEmpty
            ? Text(
                initial,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: (height ?? 40) * 0.4,
                  color: isDark ? AppColors.darkPrimary : AppColors.lightPrimary,
                ),
              )
            : Icon(
                fallbackIcon,
                size: (height ?? 40) * 0.5,
                color: isDark ? AppColors.darkPrimary : AppColors.lightPrimary,
              ),
      ),
    );
  }
}
