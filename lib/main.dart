import 'dart:async';
import 'package:flutter/material.dart';
import 'core/motion/app_motion.dart';
import 'navigation/main_navigation_wrapper.dart';
import 'services/notification_service.dart';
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
  ThemeMode _themeMode = ThemeMode.light;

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
    // Pre-cache primary lightweight brand marks used on initial tabs & AI chat
    if (mounted) {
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
      home: MainNavigationWrapper(
        themeMode: _themeMode,
        onToggleTheme: _toggleTheme,
      ),
    );
  }
}