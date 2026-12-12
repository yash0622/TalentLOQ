import 'package:flutter/material.dart';

/// Design tokens for the minimal monochrome Auth UI, registered on [ThemeData.extensions].
@immutable
class AuthTheme extends ThemeExtension<AuthTheme> {
  final Color pageBackground;
  final Color cardBackground;
  final Color cardBorder;
  final Color cardShadow;
  final Color surfaceTint;
  final Color pillTrackFill;
  final Color primaryActionFill;
  final Color primaryActionText;
  final Color inputFill;
  final Color inputBorder;
  final Color inputFocusedBorder;
  final Color iconMuted;
  final Color helperText;
  final Color descriptionText;
  final Color pillInactiveText;
  final Color bannerErrorBg;
  final Color bannerErrorBorder;
  final Color bannerSuccessBg;
  final Color bannerSuccessBorder;

  const AuthTheme({
    required this.pageBackground,
    required this.cardBackground,
    required this.cardBorder,
    required this.cardShadow,
    required this.surfaceTint,
    required this.pillTrackFill,
    required this.primaryActionFill,
    required this.primaryActionText,
    required this.inputFill,
    required this.inputBorder,
    required this.inputFocusedBorder,
    required this.iconMuted,
    required this.helperText,
    required this.descriptionText,
    required this.pillInactiveText,
    required this.bannerErrorBg,
    required this.bannerErrorBorder,
    required this.bannerSuccessBg,
    required this.bannerSuccessBorder,
  });

  static const AuthTheme light = AuthTheme(
    pageBackground: Color(0xFFFFFFFF),
    cardBackground: Color(0xFFFFFFFF),
    cardBorder: Color(0xFFE5E7EB),
    cardShadow: Color(0x0A000000),
    surfaceTint: Color(0xFFF8FAFC),
    pillTrackFill: Color(0xFFF3F4F6),
    primaryActionFill: Color(0xFF0A0A0A),
    primaryActionText: Color(0xFFFFFFFF),
    inputFill: Color(0xFFF3F4F6),
    inputBorder: Color(0x00000000),
    inputFocusedBorder: Color(0xFF111827),
    iconMuted: Color(0xFF6B7280),
    helperText: Color(0xFF4B5563),
    descriptionText: Color(0xFF374151),
    pillInactiveText: Color(0xFF4B5563),
    bannerErrorBg: Color(0xFFFEF2F2),
    bannerErrorBorder: Color(0xFFFECACA),
    bannerSuccessBg: Color(0xFFF0FDF4),
    bannerSuccessBorder: Color(0xFFBBF7D0),
  );

  static const AuthTheme dark = AuthTheme(
    pageBackground: Color(0xFF262624),
    cardBackground: Color(0xFF30302D),
    cardBorder: Color(0xFF383834),
    cardShadow: Color(0x00000000),
    surfaceTint: Color(0xFF2B2B28),
    pillTrackFill: Color(0xFF1C1C1A),
    primaryActionFill: Color(0xFFECEAE3),
    primaryActionText: Color(0xFF111111),
    inputFill: Color(0xFF1C1C1A),
    inputBorder: Color(0xFF383834),
    inputFocusedBorder: Color(0xFFECEAE3),
    iconMuted: Color(0xFFA3A096),
    helperText: Color(0xFFA3A096),
    descriptionText: Color(0xFFECEAE3),
    pillInactiveText: Color(0xFFA3A096),
    bannerErrorBg: Color(0xFF2B1416),
    bannerErrorBorder: Color(0xFF7F1D1D),
    bannerSuccessBg: Color(0xFF0F291A),
    bannerSuccessBorder: Color(0xFF14532D),
  );

  static AuthTheme of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<AuthTheme>() ??
        (theme.brightness == Brightness.dark ? dark : light);
  }

  @override
  AuthTheme copyWith({
    Color? pageBackground,
    Color? cardBackground,
    Color? cardBorder,
    Color? cardShadow,
    Color? surfaceTint,
    Color? pillTrackFill,
    Color? primaryActionFill,
    Color? primaryActionText,
    Color? inputFill,
    Color? inputBorder,
    Color? inputFocusedBorder,
    Color? iconMuted,
    Color? helperText,
    Color? descriptionText,
    Color? pillInactiveText,
    Color? bannerErrorBg,
    Color? bannerErrorBorder,
    Color? bannerSuccessBg,
    Color? bannerSuccessBorder,
  }) {
    return AuthTheme(
      pageBackground: pageBackground ?? this.pageBackground,
      cardBackground: cardBackground ?? this.cardBackground,
      cardBorder: cardBorder ?? this.cardBorder,
      cardShadow: cardShadow ?? this.cardShadow,
      surfaceTint: surfaceTint ?? this.surfaceTint,
      pillTrackFill: pillTrackFill ?? this.pillTrackFill,
      primaryActionFill: primaryActionFill ?? this.primaryActionFill,
      primaryActionText: primaryActionText ?? this.primaryActionText,
      inputFill: inputFill ?? this.inputFill,
      inputBorder: inputBorder ?? this.inputBorder,
      inputFocusedBorder: inputFocusedBorder ?? this.inputFocusedBorder,
      iconMuted: iconMuted ?? this.iconMuted,
      helperText: helperText ?? this.helperText,
      descriptionText: descriptionText ?? this.descriptionText,
      pillInactiveText: pillInactiveText ?? this.pillInactiveText,
      bannerErrorBg: bannerErrorBg ?? this.bannerErrorBg,
      bannerErrorBorder: bannerErrorBorder ?? this.bannerErrorBorder,
      bannerSuccessBg: bannerSuccessBg ?? this.bannerSuccessBg,
      bannerSuccessBorder: bannerSuccessBorder ?? this.bannerSuccessBorder,
    );
  }

  @override
  AuthTheme lerp(covariant ThemeExtension<AuthTheme>? other, double t) {
    if (other is! AuthTheme) return this;
    return AuthTheme(
      pageBackground: Color.lerp(pageBackground, other.pageBackground, t)!,
      cardBackground: Color.lerp(cardBackground, other.cardBackground, t)!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
      cardShadow: Color.lerp(cardShadow, other.cardShadow, t)!,
      surfaceTint: Color.lerp(surfaceTint, other.surfaceTint, t)!,
      pillTrackFill: Color.lerp(pillTrackFill, other.pillTrackFill, t)!,
      primaryActionFill:
          Color.lerp(primaryActionFill, other.primaryActionFill, t)!,
      primaryActionText:
          Color.lerp(primaryActionText, other.primaryActionText, t)!,
      inputFill: Color.lerp(inputFill, other.inputFill, t)!,
      inputBorder: Color.lerp(inputBorder, other.inputBorder, t)!,
      inputFocusedBorder:
          Color.lerp(inputFocusedBorder, other.inputFocusedBorder, t)!,
      iconMuted: Color.lerp(iconMuted, other.iconMuted, t)!,
      helperText: Color.lerp(helperText, other.helperText, t)!,
      descriptionText: Color.lerp(descriptionText, other.descriptionText, t)!,
      pillInactiveText: Color.lerp(pillInactiveText, other.pillInactiveText, t)!,
      bannerErrorBg: Color.lerp(bannerErrorBg, other.bannerErrorBg, t)!,
      bannerErrorBorder:
          Color.lerp(bannerErrorBorder, other.bannerErrorBorder, t)!,
      bannerSuccessBg: Color.lerp(bannerSuccessBg, other.bannerSuccessBg, t)!,
      bannerSuccessBorder:
          Color.lerp(bannerSuccessBorder, other.bannerSuccessBorder, t)!,
    );
  }
}
