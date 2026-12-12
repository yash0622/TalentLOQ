import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../core/motion/app_motion.dart';
import '../../core/theme/chat_theme.dart';
import 'scroll_to_bottom_button.dart';

/// Centered editorial message list with per-item RepaintBoundary + ValueKey,
/// 80dp proximity auto-pin while streaming, and floating ScrollToBottomButton.
class MessageList<T> extends StatefulWidget {
  final List<T> items;
  final String Function(T item) itemId;
  final Widget Function(BuildContext context, T item, int index) itemBuilder;
  final Widget? activeFooter;
  final ScrollController? controller;
  final ValueListenable<String>? streamingTextListenable;
  final EdgeInsetsGeometry padding;

  const MessageList({
    super.key,
    required this.items,
    required this.itemId,
    required this.itemBuilder,
    this.activeFooter,
    this.controller,
    this.streamingTextListenable,
    this.padding = const EdgeInsets.fromLTRB(
      ChatTheme.phoneHorizontalPadding,
      16,
      ChatTheme.phoneHorizontalPadding,
      80,
    ),
  });

  @override
  State<MessageList<T>> createState() => MessageListState<T>();
}

class MessageListState<T> extends State<MessageList<T>> {
  late final ScrollController _scrollController;
  late final bool _ownsController;
  bool _showScrollButton = false;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _scrollController = widget.controller ?? ScrollController();
    _scrollController.addListener(_handleScrollChanged);
    widget.streamingTextListenable?.addListener(_handleStreamChunk);
  }

  @override
  void didUpdateWidget(covariant MessageList<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.streamingTextListenable != widget.streamingTextListenable) {
      oldWidget.streamingTextListenable?.removeListener(_handleStreamChunk);
      widget.streamingTextListenable?.addListener(_handleStreamChunk);
    }
  }

  bool get _isNearBottom {
    if (!_scrollController.hasClients) return true;
    final pos = _scrollController.position;
    return (pos.maxScrollExtent - pos.pixels) <= ChatTheme.scrollBottomThreshold;
  }

  void _handleScrollChanged() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    final awayFromBottom =
        (pos.maxScrollExtent - pos.pixels) > ChatTheme.scrollBottomThreshold;
    if (awayFromBottom != _showScrollButton && mounted) {
      setState(() => _showScrollButton = awayFromBottom);
    }
  }

  void _handleStreamChunk() {
    if (!_isNearBottom) return;
    scrollToBottom(animated: false);
  }

  /// Scrolls smoothly on send/tap (`300ms`, `easeOutCubic`), or jumps when requested.
  void scrollToBottom({bool animated = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final target = _scrollController.position.maxScrollExtent;
      final dur = animated
          ? AppMotion.duration(context, AppMotion.scrollToBottom)
          : Duration.zero;
      if (dur == Duration.zero) {
        _scrollController.jumpTo(target);
      } else {
        _scrollController.animateTo(
          target,
          duration: dur,
          curve: AppMotion.enter,
        );
      }
    });
  }

  @override
  void dispose() {
    widget.streamingTextListenable?.removeListener(_handleStreamChunk);
    _scrollController.removeListener(_handleScrollChanged);
    if (_ownsController) {
      _scrollController.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasFooter = widget.activeFooter != null;
    final totalCount = widget.items.length + (hasFooter ? 1 : 0);

    return Stack(
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: ChatTheme.maxContentWidth,
            ),
            child: ListView.builder(
              controller: _scrollController,
              padding: widget.padding,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              itemCount: totalCount,
              itemBuilder: (context, index) {
                if (index < widget.items.length) {
                  final item = widget.items[index];
                  return RepaintBoundary(
                    key: ValueKey(widget.itemId(item)),
                    child: widget.itemBuilder(context, item, index),
                  );
                }
                return RepaintBoundary(
                  key: const ValueKey('__active_assistant_footer__'),
                  child: widget.activeFooter!,
                );
              },
            ),
          ),
        ),
        Positioned(
          right: 16,
          bottom: 14,
          child: ScrollToBottomButton(
            visible: _showScrollButton,
            onTap: () => scrollToBottom(animated: true),
          ),
        ),
      ],
    );
  }
}
