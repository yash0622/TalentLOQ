import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_highlight/flutter_highlight.dart';
import 'package:flutter_highlight/themes/a11y-dark.dart';
import 'package:flutter_highlight/themes/a11y-light.dart';
import '../../core/motion/app_motion.dart';
import '../../core/theme/chat_theme.dart';

/// Syntax-highlighted fenced code block with language header and 1.5s copy morph.
class CodeBlock extends StatefulWidget {
  final String code;
  final String? language;

  const CodeBlock({
    super.key,
    required this.code,
    this.language,
  });

  @override
  State<CodeBlock> createState() => _CodeBlockState();
}

class _CodeBlockState extends State<CodeBlock> {
  static final Map<String, TextStyle> _lightHighlightTheme = {
    ...a11yLightTheme,
    'root': const TextStyle(
      backgroundColor: Colors.transparent,
      color: Color(0xFF1A1917),
    ),
  };

  static final Map<String, TextStyle> _darkHighlightTheme = {
    ...a11yDarkTheme,
    'root': const TextStyle(
      backgroundColor: Colors.transparent,
      color: Color(0xFFECEAE3),
    ),
  };

  bool _copied = false;
  Timer? _resetTimer;

  void _copyCode() {
    HapticFeedback.lightImpact();
    Clipboard.setData(ClipboardData(text: widget.code));
    _resetTimer?.cancel();
    setState(() => _copied = true);
    _resetTimer = Timer(AppMotion.copyConfirm, () {
      if (mounted) {
        setState(() => _copied = false);
      }
    });
  }

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chatTheme = ChatTheme.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final langLabel =
        (widget.language != null && widget.language!.trim().isNotEmpty)
            ? widget.language!.trim().toLowerCase()
            : 'code';

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: chatTheme.codeSurface,
        borderRadius: BorderRadius.circular(ChatTheme.codeRadius),
        border: Border.all(color: chatTheme.divider, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.only(left: 14, right: 4),
            decoration: BoxDecoration(
              color: chatTheme.codeHeaderSurface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(ChatTheme.codeRadius - 1),
              ),
              border: Border(
                bottom: BorderSide(color: chatTheme.divider, width: 1),
              ),
            ),
            child: Row(
              children: [
                Text(
                  langLabel,
                  style: TextStyle(
                    fontFamily: chatTheme.codeTextStyle.fontFamily,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: chatTheme.textSecondary,
                  ),
                ),
                const Spacer(),
                Semantics(
                  button: true,
                  label: _copied ? 'Copied code' : 'Copy code',
                  child: IconButton(
                    tooltip: _copied ? 'Copied' : 'Copy code',
                    onPressed: _copyCode,
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    icon: AppAnimatedSwitcher(
                      duration: AppMotion.fast,
                      child: _copied
                          ? Icon(
                              Icons.check_rounded,
                              key: const ValueKey('check'),
                              size: 17,
                              color: chatTheme.accent,
                            )
                          : Icon(
                              Icons.copy_rounded,
                              key: const ValueKey('copy'),
                              size: 16,
                              color: chatTheme.textSecondary,
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(14),
            child: HighlightView(
              widget.code.trimRight(),
              language: langLabel == 'code' ? 'plaintext' : langLabel,
              theme: isDark ? _darkHighlightTheme : _lightHighlightTheme,
              textStyle: chatTheme.codeTextStyle,
            ),
          ),
        ],
      ),
    );
  }
}
