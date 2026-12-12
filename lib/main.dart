import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core/motion/app_motion.dart';
import 'navigation/main_navigation_wrapper.dart';
import 'services/notification_service.dart';
import 'theme/app_colors.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const TalentLOQApp());

  // Initialize Firebase and Notification Services without blocking first-frame startup
  unawaited(
    NotificationService.instance.initialize().catchError((Object e) {
      debugPrint('NotificationService init error: $e');
    }),
  );
}

class TalentLOQApp extends StatefulWidget {
  const TalentLOQApp({super.key});

  @override
  State<TalentLOQApp> createState() => _TalentLOQAppState();
}

class _TalentLOQAppState extends State<TalentLOQApp> {
  ThemeMode _themeMode = ThemeMode.system;

  void _toggleTheme(ThemeMode newMode) {
    setState(() {
      _themeMode = newMode;
    });
  }

  @override
  void initState() {
    super.initState();
    // Defer non-critical initialization until after the first frame renders
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _deferredInit();
    });
  }

  /// Non-critical initialization deferred until after the first frame renders.
  void _deferredInit() {
    // Pre-cache primary lightweight brand marks used on auth, initial tabs, and AI chat
    if (mounted) {
      precacheImage(const AssetImage('assets/logo/talentloq_icon_light.png'), context);
      precacheImage(const AssetImage('assets/logo/talentloq_icon_only.png'), context);
      precacheImage(const AssetImage('assets/logo/talentloq_agent_icon.png'), context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final platformReduced =
        WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations;

    return MaterialApp(
      navigatorKey: NotificationService.navigatorKey,
      title: 'TalentLOQ',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: _themeMode,
      themeAnimationDuration: platformReduced ? Duration.zero : AppMotion.normal,
      themeAnimationCurve: AppMotion.motionStandard,
      home: Builder(
        builder: (context) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          final navBg = isDark ? AppColors.darkBackground : AppColors.lightBackground;
          final overlayStyle = isDark
              ? SystemUiOverlayStyle.light.copyWith(
                  statusBarColor: Colors.transparent,
                  statusBarIconBrightness: Brightness.light,
                  statusBarBrightness: Brightness.dark,
                  systemNavigationBarColor: navBg,
                  systemNavigationBarIconBrightness: Brightness.light,
                )
              : SystemUiOverlayStyle.dark.copyWith(
                  statusBarColor: Colors.transparent,
                  statusBarIconBrightness: Brightness.dark,
                  statusBarBrightness: Brightness.light,
                  systemNavigationBarColor: navBg,
                  systemNavigationBarIconBrightness: Brightness.dark,
                );
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: overlayStyle,
            child: MainNavigationWrapper(
              themeMode: _themeMode,
              onToggleTheme: _toggleTheme,
            ),
          );
        },
      ),
    );
  }
}