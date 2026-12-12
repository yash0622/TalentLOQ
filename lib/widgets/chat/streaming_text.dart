import 'package:flutter/material.dart';
import '../../core/motion/app_motion.dart';
import '../../core/theme/chat_theme.dart';
import 'thinking_indicator.dart';

/// Displays incrementally flushed streamed text with a soft fade-in on new chunks
/// and a terracotta trailing spark/cursor while active.
class StreamingText extends StatefulWidget {
  final String text;
  final bool isStreaming;
  final TextStyle? style;

  const StreamingText({
    super.key,
    required this.text,
    required this.isStreaming,
    this.style,
  });

  @override
  State<StreamingText> createState() => _StreamingTextState();
}

class _StreamingTextState extends State<StreamingText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _chunkController;
  String _stablePrefix = '';
  String _incomingChunk = '';

  @override
  void initState() {
    super.initState();
    _chunkController = AnimationController(
      vsync: this,
      duration: AppMotion.streamingChunk,
    );
    _stablePrefix = widget.text;
    _chunkController.value = 1.0;
  }

  @override
  void didUpdateWidget(covariant StreamingText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.text == oldWidget.text) return;

    if (widget.text.startsWith(oldWidget.text) &&
        widget.text.length > oldWidget.text.length &&
        widget.isStreaming &&
        !AppMotion.reduceMotion(context)) {
      _stablePrefix = oldWidget.text;
      _incomingChunk = widget.text.substring(oldWidget.text.length);
      _chunkController.forward(from: 0.0);
    } else {
      _stablePrefix = widget.text;
      _incomingChunk = '';
      _chunkController.value = 1.0;
    }
  }

  @override
  void dispose() {
    _chunkController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chatTheme = ChatTheme.of(context);
    final resolvedStyle = widget.style ??
        (Theme.of(context).textTheme.bodyLarge ?? const TextStyle())
            .merge(chatTheme.assistantTextStyle);
    final reduceMotion = AppMotion.reduceMotion(context);

    final cursorWidget = AnimatedOpacity(
      opacity: widget.isStreaming ? 1.0 : 0.0,
      duration: AppMotion.duration(context, AppMotion.fast),
      child: widget.isStreaming
          ? Padding(
              padding: const EdgeInsets.only(left: 4),
              child: ChatBrandGlyph(size: 13, color: chatTheme.accent),
            )
          : const SizedBox.shrink(),
    );

    if (reduceMotion || _incomingChunk.isEmpty) {
      return SelectableText.rich(
        TextSpan(
          style: resolvedStyle,
          children: [
            TextSpan(text: widget.text),
            if (widget.isStreaming)
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: cursorWidget,
              ),
          ],
        ),
      );
    }

    return AnimatedBuilder(
      animation: _chunkController,
      builder: (context, _) {
        final alpha = CurvedAnimation(
          parent: _chunkController,
          curve: AppMotion.enter,
        ).value;
        final chunkColor =
            (resolvedStyle.color ?? chatTheme.textPrimary).withValues(alpha: alpha);

        return Text.rich(
          TextSpan(
            style: resolvedStyle,
            children: [
              TextSpan(text: _stablePrefix),
              TextSpan(
                text: _incomingChunk,
                style: resolvedStyle.copyWith(color: chunkColor),
              ),
              if (widget.isStreaming)
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: cursorWidget,
                ),
            ],
          ),
        );
      },
    );
  }
}
