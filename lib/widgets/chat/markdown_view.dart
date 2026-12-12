import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/motion/app_motion.dart';
import '../../core/theme/chat_theme.dart';
import 'code_block.dart';
import 'streaming_text.dart';

/// Block-cached Markdown renderer supporting incremental streaming without flicker.
class MarkdownView extends StatelessWidget {
  final String data;
  final bool isStreaming;

  const MarkdownView({
    super.key,
    required this.data,
    this.isStreaming = false,
  });

  @override
  Widget build(BuildContext context) {
    final segments = _splitMarkdownSegments(data);
    if (segments.isEmpty) {
      return const SizedBox.shrink();
    }

    final chatTheme = ChatTheme.of(context);
    final baseStyle = (Theme.of(context).textTheme.bodyLarge ?? const TextStyle())
        .merge(chatTheme.assistantTextStyle);
    final styleSheet = _buildStyleSheet(chatTheme, baseStyle);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: List.generate(segments.length, (index) {
        final segment = segments[index];
        final isLast = index == segments.length - 1;

        final Widget child;
        if (segment.isCode) {
          child = CodeBlock(
            code: segment.content,
            language: segment.language,
          );
        } else if (isStreaming && isLast && !_containsBlockSyntax(segment.content)) {
          // Smooth per-chunk fade-in for actively streaming trailing prose
          child = StreamingText(
            text: segment.content,
            isStreaming: true,
            style: baseStyle,
          );
        } else {
          child = _MemoizedMarkdownSegment(
            data: segment.content,
            styleSheet: styleSheet,
          );
        }

        if (isLast && isStreaming) {
          return RepaintBoundary(
            key: ValueKey('seg-active-$index-${segment.isCode}'),
            child: AnimatedSize(
              duration: AppMotion.duration(context, AppMotion.fast),
              curve: AppMotion.enter,
              alignment: Alignment.topLeft,
              child: child,
            ),
          );
        }

        return RepaintBoundary(
          key: ValueKey('seg-$index-${segment.isCode}-${segment.content.hashCode}'),
          child: child,
        );
      }),
    );
  }

  bool _containsBlockSyntax(String text) {
    return RegExp(
      r'(^#{1,6}\s|^[-*+]\s|^\d+\.\s|^>\s|^\|.*\|$|`[^`]+`|\[[^\]]+\]\([^)]+\)|\*\*|__|~~)',
      multiLine: true,
    ).hasMatch(text);
  }

  MarkdownStyleSheet _buildStyleSheet(ChatTheme chatTheme, TextStyle base) {
    return MarkdownStyleSheet(
      p: base,
      pPadding: const EdgeInsets.only(bottom: 4),
      blockSpacing: ChatTheme.assistantParagraphSpacing,
      h1: base.copyWith(fontSize: 22, fontWeight: FontWeight.w700, height: 1.35),
      h2: base.copyWith(fontSize: 19.5, fontWeight: FontWeight.w700, height: 1.38),
      h3: base.copyWith(fontSize: 17.5, fontWeight: FontWeight.w600, height: 1.4),
      strong: base.copyWith(fontWeight: FontWeight.w700),
      em: base.copyWith(fontStyle: FontStyle.italic),
      a: base.copyWith(
        color: chatTheme.accent,
        decoration: TextDecoration.underline,
        decorationColor: chatTheme.accent.withValues(alpha: 0.6),
      ),
      code: chatTheme.codeTextStyle.copyWith(
        backgroundColor: chatTheme.codeSurface,
        fontSize: 13.5,
      ),
      blockquote: base.copyWith(color: chatTheme.textSecondary),
      blockquotePadding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
      blockquoteDecoration: BoxDecoration(
        border: Border(
          left: BorderSide(color: chatTheme.accent.withValues(alpha: 0.6), width: 3),
        ),
      ),
      listBullet: base.copyWith(color: chatTheme.textSecondary),
      tableHead: base.copyWith(fontSize: 14.5, fontWeight: FontWeight.w700),
      tableBody: base.copyWith(fontSize: 14.5, height: 1.45),
      tableBorder: TableBorder.all(color: chatTheme.divider, width: 1),
      tableHeadAlign: TextAlign.left,
      tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      horizontalRuleDecoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: chatTheme.divider, width: 1),
        ),
      ),
    );
  }
}

class _MemoizedMarkdownSegment extends StatelessWidget {
  final String data;
  final MarkdownStyleSheet styleSheet;

  const _MemoizedMarkdownSegment({
    required this.data,
    required this.styleSheet,
  });

  @override
  Widget build(BuildContext context) {
    return MarkdownBody(
      data: data,
      selectable: true,
      shrinkWrap: true,
      styleSheet: styleSheet,
      onTapLink: (text, href, title) {
        if (href == null || href.isEmpty) return;
        final uri = Uri.tryParse(href);
        if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
          launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      },
    );
  }
}

class _MarkdownSegment {
  final bool isCode;
  final String content;
  final String? language;

  const _MarkdownSegment.markdown(this.content)
      : isCode = false,
        language = null;

  const _MarkdownSegment.code(this.content, this.language) : isCode = true;
}

/// Splits markdown into completed block chunks + fenced code segments (handling unclosed fences).
List<_MarkdownSegment> _splitMarkdownSegments(String raw) {
  final normalized = raw.replaceAll('\r\n', '\n').trimRight();
  if (normalized.isEmpty) return const [];

  final lines = normalized.split('\n');
  final segments = <_MarkdownSegment>[];
  final proseBuf = StringBuffer();
  StringBuffer? codeBuf;
  String? codeLang;

  void flushProseBlocks() {
    final prose = proseBuf.toString().trim();
    proseBuf.clear();
    if (prose.isEmpty) return;
    // Split completed top-level paragraphs on blank lines for memoized caching
    final chunks = prose.split(RegExp(r'\n\s*\n'));
    for (final chunk in chunks) {
      final trimmed = chunk.trim();
      if (trimmed.isNotEmpty) {
        segments.add(_MarkdownSegment.markdown(trimmed));
      }
    }
  }

  for (final line in lines) {
    final trimmed = line.trimLeft();
    if (codeBuf == null) {
      if (trimmed.startsWith('```')) {
        flushProseBlocks();
        codeLang = trimmed.substring(3).trim();
        codeBuf = StringBuffer();
      } else {
        if (proseBuf.isNotEmpty) proseBuf.writeln();
        proseBuf.write(line);
      }
    } else {
      if (trimmed.startsWith('```')) {
        segments.add(_MarkdownSegment.code(codeBuf.toString(), codeLang));
        codeBuf = null;
        codeLang = null;
      } else {
        if (codeBuf.isNotEmpty) codeBuf.writeln();
        codeBuf.write(line);
      }
    }
  }

  if (codeBuf != null) {
    // Handle active unclosed fence smoothly without layout flicker
    segments.add(_MarkdownSegment.code(codeBuf.toString(), codeLang));
  }
  flushProseBlocks();

  return segments;
}
