import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/motion/app_motion.dart';
import '../../core/theme/chat_theme.dart';
import 'send_button.dart';

/// Floating Claude-style multi-line composer (1-6 lines AnimatedSize growth),
/// attach/tools actions, animated keyboard inset padding, and focus retention on send.
class Composer extends StatefulWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;
  final String hintText;
  final bool isGenerating;
  final VoidCallback onSend;
  final VoidCallback? onStop;
  final VoidCallback? onAttach;
  final VoidCallback? onTools;
  final bool handleKeyboardInsets;

  const Composer({
    super.key,
    required this.controller,
    this.focusNode,
    this.hintText = 'Reply to assistant...',
    this.isGenerating = false,
    required this.onSend,
    this.onStop,
    this.onAttach,
    this.onTools,
    this.handleKeyboardInsets = true,
  });

  @override
  State<Composer> createState() => _ComposerState();
}

class _ComposerState extends State<Composer> {
  late final FocusNode _focusNode;
  late final bool _ownsFocusNode;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _ownsFocusNode = widget.focusNode == null;
    _focusNode = widget.focusNode ?? FocusNode();
    _hasText = widget.controller.text.trim().isNotEmpty;
    widget.controller.addListener(_onTextChanged);
  }

  @override
  void didUpdateWidget(covariant Composer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onTextChanged);
      widget.controller.addListener(_onTextChanged);
      _hasText = widget.controller.text.trim().isNotEmpty;
    }
  }

  void _onTextChanged() {
    final nextHasText = widget.controller.text.trim().isNotEmpty;
    if (nextHasText != _hasText) {
      setState(() => _hasText = nextHasText);
    }
  }

  void _submit() {
    if (widget.controller.text.trim().isEmpty || widget.isGenerating) return;
    widget.onSend();
    widget.controller.clear();
    _focusNode.requestFocus();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChanged);
    if (_ownsFocusNode) {
      _focusNode.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chatTheme = ChatTheme.of(context);
    final viewInsetsBottom = widget.handleKeyboardInsets
        ? MediaQuery.viewInsetsOf(context).bottom
        : 0.0;

    return AnimatedPadding(
      duration: AppMotion.duration(context, AppMotion.fast),
      curve: AppMotion.enter,
      padding: EdgeInsets.only(bottom: viewInsetsBottom),
      child: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: ChatTheme.maxContentWidth,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                ChatTheme.phoneHorizontalPadding,
                4,
                ChatTheme.phoneHorizontalPadding,
                12,
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: chatTheme.composerSurface,
                  borderRadius: BorderRadius.circular(ChatTheme.composerRadius),
                  border: Border.all(color: chatTheme.divider, width: 1),
                  boxShadow: [chatTheme.composerShadow],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedSize(
                      duration: AppMotion.duration(context, AppMotion.fast),
                      curve: AppMotion.enter,
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
                        child: TextField(
                          controller: widget.controller,
                          focusNode: _focusNode,
                          minLines: 1,
                          maxLines: 6,
                          keyboardType: TextInputType.multiline,
                          textInputAction: TextInputAction.newline,
                          style: chatTheme.userTextStyle,
                          decoration: InputDecoration(
                            hintText: widget.hintText,
                            hintStyle: TextStyle(
                              fontSize: 15,
                              color: chatTheme.textSecondary,
                            ),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            errorBorder: InputBorder.none,
                            disabledBorder: InputBorder.none,
                            filled: false,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 8,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(6, 0, 6, 4),
                      child: Row(
                        children: [
                          if (widget.onAttach != null)
                            _ComposerIconButton(
                              icon: Icons.add_rounded,
                              tooltip: 'Attach or prompts',
                              semanticsLabel: 'Attach or quick prompts',
                              onTap: widget.onAttach!,
                            ),
                          if (widget.onTools != null)
                            _ComposerIconButton(
                              icon: Icons.tune_rounded,
                              tooltip: 'Assistant tools',
                              semanticsLabel: 'Assistant tools',
                              onTap: widget.onTools!,
                            ),
                          const Spacer(),
                          SendButton(
                            hasText: _hasText,
                            isGenerating: widget.isGenerating,
                            onSend: _submit,
                            onStop: widget.onStop,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final String semanticsLabel;
  final VoidCallback onTap;

  const _ComposerIconButton({
    required this.icon,
    required this.tooltip,
    required this.semanticsLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final chatTheme = ChatTheme.of(context);
    return Semantics(
      button: true,
      label: semanticsLabel,
      child: Tooltip(
        message: tooltip,
        child: AppScaleOnTap(
          pressedScale: 0.96,
          onTap: () {
            HapticFeedback.lightImpact();
            onTap();
          },
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: Icon(icon, size: 20, color: chatTheme.textSecondary),
            ),
          ),
        ),
      ),
    );
  }
}
