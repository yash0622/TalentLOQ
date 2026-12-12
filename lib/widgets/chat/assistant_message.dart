import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/motion/app_motion.dart';
import '../../core/theme/chat_theme.dart';
import 'markdown_view.dart';
import 'thinking_indicator.dart';

enum MessageFeedback { none, thumbsUp, thumbsDown }

/// Claude-style bubbleless assistant response with serif markdown, inline error,
/// portal card slot, and 200ms fade-in completion action row.
class AssistantMessage extends StatefulWidget {
  final String text;
  final bool isThinking;
  final bool isStreaming;
  final String? errorText;
  final VoidCallback? onRetry;
  final VoidCallback? onRegenerate;
  final ValueChanged<MessageFeedback>? onFeedbackChanged;
  final Widget? extraContent;

  const AssistantMessage({
    super.key,
    required this.text,
    this.isThinking = false,
    this.isStreaming = false,
    this.errorText,
    this.onRetry,
    this.onRegenerate,
    this.onFeedbackChanged,
    this.extraContent,
  });

  @override
  State<AssistantMessage> createState() => _AssistantMessageState();
}

class _AssistantMessageState extends State<AssistantMessage> {
  bool _copied = false;
  MessageFeedback _feedback = MessageFeedback.none;
  Timer? _copyTimer;

  void _copyMessage() {
    HapticFeedback.lightImpact();
    Clipboard.setData(ClipboardData(text: widget.text));
    _copyTimer?.cancel();
    setState(() => _copied = true);
    _copyTimer = Timer(AppMotion.copyConfirm, () {
      if (mounted) setState(() => _copied = false);
    });
  }

  void _setFeedback(MessageFeedback next) {
    HapticFeedback.lightImpact();
    final updated = _feedback == next ? MessageFeedback.none : next;
    setState(() => _feedback = updated);
    widget.onFeedbackChanged?.call(updated);
  }

  @override
  void dispose() {
    _copyTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chatTheme = ChatTheme.of(context);
    final showActions = !widget.isStreaming &&
        !widget.isThinking &&
        widget.errorText == null &&
        widget.text.trim().isNotEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.isThinking && widget.text.isEmpty)
            const ThinkingIndicator()
          else ...[
            if (widget.text.trim().isNotEmpty)
              MarkdownView(
                data: widget.text,
                isStreaming: widget.isStreaming,
              ),
            if (widget.isStreaming &&
                widget.text.trim().isNotEmpty &&
                !AppMotion.reduceMotion(context))
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: ChatBrandGlyph(size: 14, color: chatTheme.accent),
                ),
              ),
          ],
          if (widget.extraContent != null) ...[
            const SizedBox(height: 12),
            widget.extraContent!,
          ],
          if (widget.errorText != null)
            AppFadeSlideIn(
              duration: AppMotion.actionFade,
              child: Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.error.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.error.withValues(alpha: 0.28),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      size: 18,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        widget.errorText!,
                        style: TextStyle(
                          fontSize: 13,
                          color: chatTheme.textPrimary,
                        ),
                      ),
                    ),
                    if (widget.onRetry != null)
                      TextButton.icon(
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          widget.onRetry!();
                        },
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          foregroundColor: chatTheme.accent,
                        ),
                        icon: const Icon(Icons.refresh_rounded, size: 17),
                        label: const Text('Retry'),
                      ),
                  ],
                ),
              ),
            ),
          AnimatedOpacity(
            opacity: showActions ? 1.0 : 0.0,
            duration: AppMotion.duration(context, AppMotion.actionFade),
            curve: AppMotion.enter,
            child: IgnorePointer(
              ignoring: !showActions,
              child: showActions
                  ? Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(
                        children: [
                          _ActionIcon(
                            tooltip: _copied ? 'Copied' : 'Copy response',
                            semanticsLabel:
                                _copied ? 'Copied response' : 'Copy response',
                            icon: _copied
                                ? Icons.check_rounded
                                : Icons.copy_rounded,
                            color: _copied
                                ? chatTheme.accent
                                : chatTheme.textSecondary,
                            onTap: _copyMessage,
                          ),
                          if (widget.onRegenerate != null)
                            _ActionIcon(
                              tooltip: 'Regenerate',
                              semanticsLabel: 'Regenerate response',
                              icon: Icons.refresh_rounded,
                              color: chatTheme.textSecondary,
                              onTap: () {
                                HapticFeedback.lightImpact();
                                widget.onRegenerate!();
                              },
                            ),
                          _ActionIcon(
                            tooltip: 'Helpful',
                            semanticsLabel: 'Thumbs up',
                            icon: _feedback == MessageFeedback.thumbsUp
                                ? Icons.thumb_up_rounded
                                : Icons.thumb_up_outlined,
                            color: _feedback == MessageFeedback.thumbsUp
                                ? chatTheme.accent
                                : chatTheme.textSecondary,
                            onTap: () => _setFeedback(MessageFeedback.thumbsUp),
                          ),
                          _ActionIcon(
                            tooltip: 'Not helpful',
                            semanticsLabel: 'Thumbs down',
                            icon: _feedback == MessageFeedback.thumbsDown
                                ? Icons.thumb_down_rounded
                                : Icons.thumb_down_outlined,
                            color: _feedback == MessageFeedback.thumbsDown
                                ? chatTheme.accent
                                : chatTheme.textSecondary,
                            onTap: () =>
                                _setFeedback(MessageFeedback.thumbsDown),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionIcon extends StatelessWidget {
  final String tooltip;
  final String semanticsLabel;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _ActionIcon({
    required this.tooltip,
    required this.semanticsLabel,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticsLabel,
      child: Tooltip(
        message: tooltip,
        child: AppScaleOnTap(
          pressedScale: 0.96,
          onTap: onTap,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: Icon(icon, size: 17, color: color),
            ),
          ),
        ),
      ),
    );
  }
}
