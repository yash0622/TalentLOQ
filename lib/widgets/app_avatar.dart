import 'package:flutter/material.dart';
import 'cached_app_image.dart';

class AppAvatar extends StatelessWidget {
  final String imageUrl;
  final double radius;
  final String? fallbackText;

  const AppAvatar({
    super.key,
    required this.imageUrl,
    this.radius = 24,
    this.fallbackText,
  });

  @override
  Widget build(BuildContext context) {
    final size = radius * 2;
    return ClipOval(
      child: CachedAppImage(
        imageUrl: imageUrl,
        width: size,
        height: size,
        fit: BoxFit.cover,
        fallbackIcon: Icons.person_rounded,
        fallbackText: fallbackText,
      ),
    );
  }
}
