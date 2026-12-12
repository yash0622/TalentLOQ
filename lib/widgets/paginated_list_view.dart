import 'package:flutter/material.dart';
import '../controllers/paging_controller.dart';
import '../core/motion/app_motion.dart';
import '../theme/app_spacing.dart';
import 'app_ui.dart';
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
    this.padding = const EdgeInsets.fromLTRB(
      AppSpacing.lg,
      AppSpacing.lg,
      AppSpacing.lg,
      AppSpacing.dockClearance,
    ),
    this.separator = const SizedBox(height: AppSpacing.md),
  });

  @override
  State<PaginatedListView<T>> createState() => _PaginatedListViewState<T>();
}

class _PaginatedListViewState<T> extends State<PaginatedListView<T>> {
  bool _shouldStaggerInitial = true;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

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
              separatorBuilder: (_, _) =>
                  widget.separator ?? const SizedBox(height: AppSpacing.md),
              itemBuilder: (ctx, index) => sBuilder != null
                  ? sBuilder(ctx, index)
                  : const ApplicantRowSkeleton(),
            ),
          );
        } else if (widget.controller.items.isEmpty &&
            widget.controller.error != null) {
          content = KeyedSubtree(
            key: const ValueKey('error'),
            child: AppFadeSlideIn(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 40,
                        color: theme.colorScheme.error,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'Failed to load items',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        widget.controller.error ??
                            'Check your connection and try again.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      AppButton.secondary(
                        label: 'Retry',
                        expanded: false,
                        icon: Icons.refresh_rounded,
                        onPressed: widget.controller.retry,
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
                  const EmptyState(
                    icon: Icons.inbox_outlined,
                    message: 'No items found.',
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
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
                  child: Center(
                    child: _buildFooterState(context),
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

  Widget _buildFooterState(BuildContext context) {
    final theme = Theme.of(context);
    final controller = widget.controller;

    if (controller.isFetchingNextPage) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: AppSpacing.sm),
          Text('Loading more...', style: theme.textTheme.bodySmall),
        ],
      );
    }

    if (controller.error != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Could not load more items',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.xs),
          TextButton.icon(
            onPressed: controller.retry,
            icon: const Icon(Icons.refresh_rounded, size: 16),
            label: const Text('Retry'),
          ),
        ],
      );
    }

    if (!controller.hasMore) {
      return Text('End of list', style: theme.textTheme.bodySmall);
    }

    return const SizedBox.shrink();
  }
}
