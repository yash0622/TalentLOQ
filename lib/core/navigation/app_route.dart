import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../motion/app_motion.dart';

/// Platform-adaptive route and modal transitions governed by [AppMotion].
class AppRoute {
  AppRoute._();

  static Route<T> build<T>(BuildContext context, Widget page) {
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.macOS)) {
      return CupertinoPageRoute<T>(builder: (_) => page);
    }

    final dur = AppMotion.duration(context, AppMotion.page);
    return PageRouteBuilder<T>(
      transitionDuration: dur,
      reverseTransitionDuration: AppMotion.duration(context, AppMotion.normal),
      pageBuilder: (_, _, _) => page,
      transitionsBuilder: (ctx, animation, secondaryAnimation, child) {
        if (dur == Duration.zero) return child;
        final curved = CurvedAnimation(
          parent: animation,
          curve: AppMotion.enter,
          reverseCurve: AppMotion.exit,
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0.05, 0),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  static Future<T?> push<T>(BuildContext context, Widget page) {
    return Navigator.of(context).push<T>(build<T>(context, page));
  }

  static Future<T?> showBottomSheet<T>({
    required BuildContext context,
    required WidgetBuilder builder,
    bool isScrollControlled = true,
    bool enableDrag = true,
    Color? backgroundColor,
    ShapeBorder? shape,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: isScrollControlled,
      enableDrag: enableDrag,
      backgroundColor: backgroundColor,
      shape: shape,
      sheetAnimationStyle: AnimationStyle(
        duration: AppMotion.duration(context, AppMotion.normal),
        reverseDuration: AppMotion.duration(context, AppMotion.fast),
        curve: AppMotion.enter,
        reverseCurve: AppMotion.exit,
      ),
      builder: builder,
    );
  }
}
