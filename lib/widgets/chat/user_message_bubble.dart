import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/motion/app_motion.dart';
import '../../core/navigation/app_route.dart';
import '../../core/theme/chat_theme.dart';

/// Right-aligned warm-fill user bubble with one-shot send entry animation,
/// SelectableText, and Copy/Edit/Retry long-press menu.
class UserMessageBubble extends StatefulWidget {
  final String messageId;
  final String text;
  final bool animateEntry;
  final VoidCallback? onEntryAnimated;
  final ValueChanged<String>? onEdit;
  final ValueChanged<String>? onRetry;

  const UserMessageBubble({
    super.key,
    required this.messageId,
    required this.text,
    this.animateEntry = false,
    this.onEntryAnimated,
    this.onEdit,
    this.onRetry,
  });

  @override
  State<UserMessageBubble> createState() => _UserMessageBubbleState();
}

class _UserMessageBubbleState extends State<UserMessageBubble>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  Animation<double>? _fade;
  Animation<Offset>? _slide;
  Animation<double>? _scale;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;

    if (widget.animateEntry && !AppMotion.reduceMotion(context)) {
      final ctrl = AnimationController(
        vsync: this,
        duration: AppMotion.entry,
      );
      final curved = CurvedAnimation(parent: ctrl, curve: AppMotion.enter);
      _controller = ctrl;
      _fade = curved;
      _slide = Tween<Offset>(
        begin: const Offset(0, 0.15),
        end: Offset.zero,
      ).animate(curved);
      _scale = Tween<double>(begin: 0.98, end: 1.0).animate(curved);

      ctrl.forward().whenComplete(() {
        widget.onEntryAnimated?.call();
      });
    } else if (widget.animateEntry) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.onEntryAnimated?.call();
      });
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _showContextMenu(BuildContext context) {
    HapticFeedback.lightImpact();
    final chatTheme = ChatTheme.of(context);
    AppRoute.showBottomSheet<void>(
      context: context,
      backgroundColor: chatTheme.composerSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: chatTheme.divider,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            ListTile(
              minTileHeight: 48,
              leading: Icon(Icons.copy_rounded, color: chatTheme.textPrimary),
              title: Text('Copy', style: TextStyle(color: chatTheme.textPrimary)),
              onTap: () {
                Clipboard.setData(ClipboardData(text: widget.text));
                Navigator.pop(sheetCtx);
              },
            ),
            if (widget.onEdit != null)
              ListTile(
                minTileHeight: 48,
                leading: Icon(Icons.edit_outlined, color: chatTheme.textPrimary),
                title: Text('Edit', style: TextStyle(color: chatTheme.textPrimary)),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  widget.onEdit!(widget.text);
                },
              ),
            if (widget.onRetry != null)
              ListTile(
                minTileHeight: 48,
                leading: Icon(Icons.refresh_rounded, color: chatTheme.accent),
                title: Text('Retry', style: TextStyle(color: chatTheme.textPrimary)),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  widget.onRetry!(widget.text);
                },
              ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chatTheme = ChatTheme.of(context);

    final bubble = Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxBubbleWidth = constraints.maxWidth.isFinite
              ? constraints.maxWidth * 0.85
              : 320.0;
          return Align(
            alignment: Alignment.centerRight,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxBubbleWidth),
              child: GestureDetector(
                onLongPress: () => _showContextMenu(context),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: chatTheme.userBubble,
                    borderRadius: BorderRadius.circular(ChatTheme.bubbleRadius),
                  ),
                  child: Padding(
                    padding: ChatTheme.userBubblePadding,
                    child: SelectableText(
                      widget.text,
                      style: chatTheme.userTextStyle.copyWith(
                        color: chatTheme.userBubbleText,
                      ),
                      contextMenuBuilder: (ctx, editableTextState) {
                        final items = <ContextMenuButtonItem>[
                          ...editableTextState.contextMenuButtonItems,
                          if (widget.onEdit != null)
                            ContextMenuButtonItem(
                              label: 'Edit',
                              onPressed: () {
                                ContextMenuController.removeAny();
                                widget.onEdit!(widget.text);
                              },
                            ),
                          if (widget.onRetry != null)
                            ContextMenuButtonItem(
                              label: 'Retry',
                              onPressed: () {
                                ContextMenuController.removeAny();
                                widget.onRetry!(widget.text);
                              },
                            ),
                        ];
                        return AdaptiveTextSelectionToolbar.buttonItems(
                          anchors: editableTextState.contextMenuAnchors,
                          buttonItems: items,
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );

    final controller = _controller;
    if (controller == null || _fade == null || _slide == null || _scale == null) {
      return bubble;
    }

    return FadeTransition(
      opacity: _fade!,
      child: SlideTransition(
        position: _slide!,
        child: ScaleTransition(
          scale: _scale!,
          child: bubble,
        ),
      ),
    );
  }
}
