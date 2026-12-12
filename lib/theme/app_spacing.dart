import 'package:flutter/material.dart';

/// Centralized 4px spacing scale, layout constants, and radii.
/// All UI margins and paddings should reference tokens from {4, 8, 12, 16, 24, 32}.
class AppSpacing {
  AppSpacing._();

  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 24.0;
  static const double xxl = 32.0;

  static const double sectionGap = xl;
  static const double itemGap = md;
  static const double cardRadius = 12.0;
  static const double chipRadius = 8.0;
  static const double minTapTarget = 48.0;

  /// Bottom scroll clearance so content clears the floating dock cleanly.
  static const double dockClearance = 104.0;

  static bool isTablet(BuildContext context) =>
      MediaQuery.sizeOf(context).shortestSide >= 600;

  static double horizontal(BuildContext context) =>
      isTablet(context) ? 20.0 : lg;

  static EdgeInsets screen(BuildContext context) => EdgeInsets.symmetric(
        horizontal: horizontal(context),
        vertical: lg,
      );

  static EdgeInsets listWithDock(BuildContext context) => EdgeInsets.fromLTRB(
        horizontal(context),
        lg,
        horizontal(context),
        dockClearance,
      );
}
