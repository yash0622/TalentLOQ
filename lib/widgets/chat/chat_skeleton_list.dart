import 'package:flutter/material.dart';
import '../../core/theme/chat_theme.dart';
import '../skeleton_widgets.dart';

/// Message-shaped shimmer placeholder matching final user bubble + serif assistant rows.
class ChatHistorySkeleton extends StatelessWidget {
  const ChatHistorySkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: ChatTheme.maxContentWidth),
        child: ListView(
          padding: const EdgeInsets.all(ChatTheme.phoneHorizontalPadding),
          physics: const NeverScrollableScrollPhysics(),
          children: const [
            AppShimmer(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: SkeletonBox(width: 210, height: 42, borderRadius: 19),
                  ),
                  SizedBox(height: 18),
                  SkeletonBox(width: double.infinity, height: 16),
                  SizedBox(height: 10),
                  SkeletonBox(width: 280, height: 16),
                  SizedBox(height: 10),
                  SkeletonBox(width: 190, height: 16),
                  SizedBox(height: 24),
                  Align(
                    alignment: Alignment.centerRight,
                    child: SkeletonBox(width: 165, height: 42, borderRadius: 19),
                  ),
                  SizedBox(height: 18),
                  SkeletonBox(width: double.infinity, height: 16),
                  SizedBox(height: 10),
                  SkeletonBox(width: 240, height: 16),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
