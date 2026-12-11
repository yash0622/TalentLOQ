import 'package:flutter/material.dart';
import '../controllers/paging_controller.dart';
import '../core/motion/app_motion.dart';
import '../theme/app_colors.dart';
import 'skeleton_widgets.dart';

typedef ItemWidgetBuilder<T> = Widget Function(BuildContext context, T item, int index);
typedef ItemKeyExtractor<T> = Key Function(T item);

class PaginatedListView<T> extends StatefulWidget {
  final PagingController<T> controller;
  final ItemWidgetBuilder<T> itemBuilder;
  final ItemKeyExtractor<T> itemKey;
  final Widget? emptyWidget;
  final IndexedWidgetBuilder? skeletonBuilder;
  final EdgeInsetsGeometry padding;
  final Widget? separator;

  const PaginatedListView({
    super.key,
    required this.controller,
    required this.itemBuilder,
    required this.itemKey,
    this.emptyWidget,
    this.skeletonBuilder,
    this.padding = const EdgeInsets.fromLTRB(16, 16, 16, 120),
    this.separator = const SizedBox(height: 12),
  });

  @override
  State<PaginatedListView<T>> createState() => _PaginatedListViewState<T>();
}

class _PaginatedListViewState<T> extends State<PaginatedListView<T>> {
  bool _shouldStaggerInitial = true;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final Widget content;
        if (widget.controller.isLoading) {
          final sBuilder = widget.skeletonBuilder;
          content = KeyedSubtree(
            key: const ValueKey('loading'),
            child: ListView.separated(
              padding: widget.padding,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: 4,
              separatorBuilder: (_, _) => widget.separator ?? const SizedBox(height: 12),
              itemBuilder: (ctx, index) => sBuilder != null
                  ? sBuilder(ctx, index)
                  : const ApplicantRowSkeleton(),
            ),
          );
        } else if (widget.controller.items.isEmpty && widget.controller.error != null) {
          content = KeyedSubtree(
            key: const ValueKey('error'),
            child: AppFadeSlideIn(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline_rounded, size: 48, color: AppColors.error),
                      const SizedBox(height: 12),
                      const Text(
                        'Failed to load items',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        widget.controller.error ?? 'An unexpected error occurred.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 12, color: AppColors.lightTextSecondary),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: widget.controller.retry,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        } else if (widget.controller.items.isEmpty) {
          content = KeyedSubtree(
            key: const ValueKey('empty'),
            child: AppFadeSlideIn(
              child: widget.emptyWidget ??
                  const Center(
                    child: Text('No items found.'),
                  ),
            ),
          );
        } else {
          final staggerThisBuild = _shouldStaggerInitial;
          if (_shouldStaggerInitial) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _shouldStaggerInitial) {
                _shouldStaggerInitial = false;
              }
            });
          }

          final itemsCount = widget.controller.items.length;
          final hasFooter = widget.controller.isFetchingNextPage ||
              widget.controller.error != null ||
              (!widget.controller.hasMore && itemsCount > 0);

          final totalListItems = itemsCount + (hasFooter ? 1 : 0);

          content = KeyedSubtree(
            key: const ValueKey('list'),
            child: ListView.builder(
              controller: widget.controller.scrollController,
              padding: widget.padding,
              itemCount: totalListItems,
              itemBuilder: (context, index) {
                if (index < itemsCount) {
                  final item = widget.controller.items[index];
                  final childWidget = widget.itemBuilder(context, item, index);
                  final keyedWidget = KeyedSubtree(
                    key: widget.itemKey(item),
                    child: AppStaggeredItem(
                      index: index,
                      animate: staggerThisBuild,
                      child: childWidget,
                    ),
                  );

                  if (widget.separator != null && index < itemsCount - 1) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        keyedWidget,
                        widget.separator!,
                      ],
                    );
                  }
                  return keyedWidget;
                }

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Center(
                    child: _buildFooterState(context, isDark),
                  ),
                );
              },
            ),
          );
        }

        return AppAnimatedSwitcher(
          duration: AppMotion.normal,
          child: content,
        );
      },
    );
  }

  Widget _buildFooterState(BuildContext context, bool isDark) {
    final controller = widget.controller;
    if (controller.isFetchingNextPage) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
          const SizedBox(width: 10),
          Text(
            'Loading more...',
            style: TextStyle(
              fontSize: 13,
              color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
            ),
          ),
        ],
      );
    }

    if (controller.error != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Could not load more items',
            style: TextStyle(
              fontSize: 13,
              color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
            ),
          ),
          const SizedBox(height: 6),
          TextButton.icon(
            onPressed: controller.retry,
            icon: const Icon(Icons.refresh_rounded, size: 16),
            label: const Text('Tap to Retry', style: TextStyle(fontSize: 13)),
          ),
        ],
      );
    }

    if (!controller.hasMore) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: (isDark ? AppColors.darkSurface : AppColors.lightSurfaceContainer).withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          '• End of List (No more items) •',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }
}
