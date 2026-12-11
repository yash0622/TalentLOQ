import 'dart:ui' show lerpDouble;
import 'package:flutter/material.dart';

/// Claude-inspired editorial palette, typography, and layout tokens for AI chat.
@immutable
class ChatTheme extends ThemeExtension<ChatTheme> {
  final Color background;
  final Color userBubble;
  final Color userBubbleText;
  final Color textPrimary;
  final Color textSecondary;
  final Color divider;
  final Color accent;
  final Color composerSurface;
  final Color codeSurface;
  final Color codeHeaderSurface;
  final Color composerShadowColor;
  final double composerShadowBlur;
  final double composerShadowOffsetY;

  const ChatTheme({
    required this.background,
    required this.userBubble,
    required this.userBubbleText,
    required this.textPrimary,
    required this.textSecondary,
    required this.divider,
    required this.accent,
    required this.composerSurface,
    required this.codeSurface,
    required this.codeHeaderSurface,
    required this.composerShadowColor,
    required this.composerShadowBlur,
    required this.composerShadowOffsetY,
  });

  // Shared geometry constants
  static const double maxContentWidth = 720.0;
  static const double phoneHorizontalPadding = 16.0;
  static const double bubbleRadius = 19.0;
  static const double composerRadius = 26.0;
  static const double codeRadius = 12.0;
  static const double assistantParagraphSpacing = 14.0;
  static const double scrollBottomThreshold = 80.0;
  static const EdgeInsets userBubblePadding = EdgeInsets.symmetric(
    horizontal: 14,
    vertical: 10,
  );

  static const ChatTheme light = ChatTheme(
    background: Color(0xFFFFFFFF),
    userBubble: Color(0xFF111111),
    userBubbleText: Color(0xFFFFFFFF),
    textPrimary: Color(0xFF1A1917),
    textSecondary: Color(0xFF6B6963),
    divider: Color(0xFFE5E7EB),
    accent: Color(0xFF00A884),
    composerSurface: Color(0xFFFFFFFF),
    codeSurface: Color(0xFFF6F7F9),
    codeHeaderSurface: Color(0xFFECEFF3),
    composerShadowColor: Color(0x0F000000),
    composerShadowBlur: 20.0,
    composerShadowOffsetY: 4.0,
  );

  static const ChatTheme dark = ChatTheme(
    background: Color(0xFF262624),
    userBubble: Color(0xFF111111),
    userBubbleText: Color(0xFFFFFFFF),
    textPrimary: Color(0xFFECEAE3),
    textSecondary: Color(0xFFA3A096),
    divider: Color(0xFF383834),
    accent: Color(0xFF00A884),
    composerSurface: Color(0xFF30302D),
    codeSurface: Color(0xFF1C1C1A),
    codeHeaderSurface: Color(0xFF2B2B28),
    composerShadowColor: Color(0x28000000),
    composerShadowBlur: 20.0,
    composerShadowOffsetY: 4.0,
  );

  static ChatTheme of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<ChatTheme>() ??
        (theme.brightness == Brightness.dark ? dark : light);
  }

  Color get disabledAccent => accent.withValues(alpha: 0.40);

  BoxShadow get composerShadow => BoxShadow(
        color: composerShadowColor,
        blurRadius: composerShadowBlur,
        offset: Offset(0, composerShadowOffsetY),
      );

  TextStyle get userTextStyle => TextStyle(
        fontSize: 15.5,
        height: 1.45,
        color: textPrimary,
        fontWeight: FontWeight.w400,
      );

  TextStyle get assistantTextStyle => TextStyle(
        fontFamily: 'Newsreader',
        fontSize: 16.5,
        height: 1.6,
        color: textPrimary,
        fontWeight: FontWeight.w400,
      );

  TextStyle get codeTextStyle => TextStyle(
        fontFamily: 'monospace',
        fontFamilyFallback: const ['Consolas', 'Courier New', 'Roboto Mono'],
        fontSize: 13.5,
        height: 1.5,
        color: textPrimary,
      );

  @override
  ChatTheme copyWith({
    Color? background,
    Color? userBubble,
    Color? userBubbleText,
    Color? textPrimary,
    Color? textSecondary,
    Color? divider,
    Color? accent,
    Color? composerSurface,
    Color? codeSurface,
    Color? codeHeaderSurface,
    Color? composerShadowColor,
    double? composerShadowBlur,
    double? composerShadowOffsetY,
  }) {
    return ChatTheme(
      background: background ?? this.background,
      userBubble: userBubble ?? this.userBubble,
      userBubbleText: userBubbleText ?? this.userBubbleText,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      divider: divider ?? this.divider,
      accent: accent ?? this.accent,
      composerSurface: composerSurface ?? this.composerSurface,
      codeSurface: codeSurface ?? this.codeSurface,
      codeHeaderSurface: codeHeaderSurface ?? this.codeHeaderSurface,
      composerShadowColor: composerShadowColor ?? this.composerShadowColor,
      composerShadowBlur: composerShadowBlur ?? this.composerShadowBlur,
      composerShadowOffsetY:
          composerShadowOffsetY ?? this.composerShadowOffsetY,
    );
  }

  @override
  ChatTheme lerp(ThemeExtension<ChatTheme>? other, double t) {
    if (other is! ChatTheme) return this;
    return ChatTheme(
      background: Color.lerp(background, other.background, t) ?? background,
      userBubble: Color.lerp(userBubble, other.userBubble, t) ?? userBubble,
      userBubbleText:
          Color.lerp(userBubbleText, other.userBubbleText, t) ?? userBubbleText,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t) ?? textPrimary,
      textSecondary:
          Color.lerp(textSecondary, other.textSecondary, t) ?? textSecondary,
      divider: Color.lerp(divider, other.divider, t) ?? divider,
      accent: Color.lerp(accent, other.accent, t) ?? accent,
      composerSurface: Color.lerp(composerSurface, other.composerSurface, t) ??
          composerSurface,
      codeSurface: Color.lerp(codeSurface, other.codeSurface, t) ?? codeSurface,
      codeHeaderSurface:
          Color.lerp(codeHeaderSurface, other.codeHeaderSurface, t) ??
              codeHeaderSurface,
      composerShadowColor:
          Color.lerp(composerShadowColor, other.composerShadowColor, t) ??
              composerShadowColor,
      composerShadowBlur:
          lerpDouble(composerShadowBlur, other.composerShadowBlur, t) ??
              composerShadowBlur,
      composerShadowOffsetY:
          lerpDouble(composerShadowOffsetY, other.composerShadowOffsetY, t) ??
              composerShadowOffsetY,
    );
  }
}
