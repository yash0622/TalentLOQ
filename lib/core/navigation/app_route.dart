import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../motion/app_motion.dart';

/// Platform-adaptive route, dialog, and bottom-sheet transitions governed by [AppMotion].
class AppRoute {
  AppRoute._();

  static final Map<Type, WidgetBuilder> _prefetchedBuilders = {};

  /// Registers a lightweight builder for fast pre-warmed route creation.
  static void registerPrefetch<T extends Widget>(WidgetBuilder builder) {
    _prefetchedBuilders[T] = builder;
  }

  static Route<T> build<T>(BuildContext context, Widget page) {
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.macOS)) {
      return CupertinoPageRoute<T>(builder: (_) => page);
    }

    final dur = AppMotion.duration(context, AppMotion.routePage);
    final revDur = AppMotion.duration(context, AppMotion.normal);

    return PageRouteBuilder<T>(
      transitionDuration: dur,
      reverseTransitionDuration: revDur,
      pageBuilder: (_, _, _) => page,
      transitionsBuilder: (ctx, animation, secondaryAnimation, child) {
        if (dur == Duration.zero) return child;

        final enterCurve = CurvedAnimation(
          parent: animation,
          curve: AppMotion.motionEmphasized,
          reverseCurve: AppMotion.motionExit,
        );
        final exitCurve = CurvedAnimation(
          parent: secondaryAnimation,
          curve: AppMotion.motionEmphasized,
          reverseCurve: AppMotion.motionStandard,
        );

        // Directional slide (~22% forward / exit parallax) + fade on transform & opacity only
        return SlideTransition(
          position: Tween<Offset>(
            begin: Offset.zero,
            end: const Offset(-0.18, 0),
          ).animate(exitCurve),
          child: FadeTransition(
            opacity: enterCurve,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0.22, 0),
                end: Offset.zero,
              ).animate(enterCurve),
              child: child,
            ),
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
        duration: AppMotion.duration(context, AppMotion.base),
        reverseDuration: AppMotion.duration(context, AppMotion.fast),
        curve: AppMotion.motionEmphasized,
        reverseCurve: AppMotion.motionExit,
      ),
      builder: builder,
    );
  }

  static Future<T?> showDialog<T>({
    required BuildContext context,
    required WidgetBuilder builder,
    bool barrierDismissible = true,
  }) {
    final dur = AppMotion.duration(context, AppMotion.quick);
    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      barrierLabel: Localizations.of<MaterialLocalizations>(
            context,
            MaterialLocalizations,
          )?.modalBarrierDismissLabel ??
          'Dismiss',
      barrierColor: Colors.black54,
      transitionDuration: dur,
      pageBuilder: (ctx, _, _) => builder(ctx),
      transitionBuilder: (ctx, animation, _, child) {
        if (dur == Duration.zero) return child;
        final curved = CurvedAnimation(
          parent: animation,
          curve: AppMotion.motionEmphasized,
          reverseCurve: AppMotion.motionExit,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }
}
