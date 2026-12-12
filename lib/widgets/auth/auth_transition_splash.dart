import 'package:flutter/material.dart';
import '../../core/motion/app_motion.dart';
import '../../theme/auth_theme.dart';

/// Clean minimal splash shown during app auth bootstrap and post-login transition.
class AuthTransitionSplash extends StatefulWidget {
  const AuthTransitionSplash({super.key});

  @override
  State<AuthTransitionSplash> createState() => _AuthTransitionSplashState();
}

class _AuthTransitionSplashState extends State<AuthTransitionSplash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;
  late final Animation<double> _opacity;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppMotion.slow,
    );
    final curved = CurvedAnimation(
      parent: _controller,
      curve: AppMotion.motionEmphasized,
    );
    _scale = Tween<double>(begin: 0.9, end: 1.0).animate(curved);
    _opacity = curved;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (AppMotion.reduceMotion(context)) {
      _controller.value = 1.0;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final authTheme = AuthTheme.of(context);
    final reduce = AppMotion.reduceMotion(context);

    final logo = Semantics(
      label: 'TalentLOQ loading',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(
            isDark
                ? 'assets/logo/talentloq_icon_only.png'
                : 'assets/logo/talentloq_icon_light.png',
            width: 80,
            height: 80,
            errorBuilder: (context, error, stackTrace) => Icon(
              Icons.insights_rounded,
              size: 56,
              color: authTheme.primaryActionFill,
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: 120,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                minHeight: 3,
                color: authTheme.primaryActionFill,
                backgroundColor: authTheme.pillTrackFill,
              ),
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: authTheme.pageBackground,
      body: SafeArea(
        child: Center(
          child: RepaintBoundary(
            child: reduce
                ? logo
                : FadeTransition(
                    opacity: _opacity,
                    child: ScaleTransition(
                      scale: _scale,
                      child: logo,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
