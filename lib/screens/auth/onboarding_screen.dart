import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/auth/role_resolver.dart';
import '../../core/motion/app_motion.dart';
import '../../core/navigation/app_route.dart';
import '../../services/auth_service.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../theme/auth_theme.dart';
import '../../utils/validators.dart';
import '../../widgets/auth/auth_mode_switch.dart';
import 'otp_verification_screen.dart';

InputDecoration _authFieldDecoration({
  required BuildContext context,
  required String hint,
  required IconData icon,
  Widget? suffixIcon,
}) {
  final theme = Theme.of(context);
  final authTheme = AuthTheme.of(context);
  final fieldRadius = BorderRadius.circular(AppSpacing.md);
  final enabledBorder = OutlineInputBorder(
    borderRadius: fieldRadius,
    borderSide: BorderSide(color: authTheme.inputBorder),
  );
  final errorBorder = OutlineInputBorder(
    borderRadius: fieldRadius,
    borderSide: BorderSide(color: theme.colorScheme.error, width: 1.2),
  );

  return InputDecoration(
    hintText: hint,
    hintStyle: theme.textTheme.bodyMedium?.copyWith(
      color: authTheme.helperText,
    ),
    prefixIcon: Icon(icon, size: 20, color: authTheme.iconMuted),
    prefixIconConstraints: const BoxConstraints(
      minWidth: AppSpacing.minTapTarget,
      minHeight: 52,
    ),
    suffixIcon: suffixIcon,
    filled: true,
    fillColor: authTheme.inputFill,
    constraints: const BoxConstraints(minHeight: 52),
    contentPadding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.md,
      vertical: AppSpacing.lg,
    ),
    isDense: false,
    counterText: '',
    errorMaxLines: 2,
    errorStyle: theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.error,
    ),
    border: enabledBorder,
    enabledBorder: enabledBorder,
    disabledBorder: enabledBorder,
    focusedBorder: OutlineInputBorder(
      borderRadius: fieldRadius,
      borderSide: BorderSide(color: authTheme.inputFocusedBorder, width: 1.4),
    ),
    errorBorder: errorBorder,
    focusedErrorBorder: errorBorder,
  );
}

class OnboardingScreen extends StatefulWidget {
  final VoidCallback onLoginComplete;

  const OnboardingScreen({super.key, required this.onLoginComplete});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  bool _isSignUp = false;
  int _transitionDirection = 1; // 1: forward to Sign up, -1: back to Login
  bool _isLoading = false;
  bool _obscurePassword = true;
  int _errorShakeCount = 0;
  String? _errorMessage;
  bool _errorRetryable = false;
  String? _successMessage;
  DateTime? _lastBackPressTime;

  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  final _fullNameFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();

  final AuthService _authService = AuthService();

  @override
  void dispose() {
    _fullNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _fullNameFocus.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  void _switchMode(bool signUp) {
    if (_isLoading || _isSignUp == signUp) return;
    final email = _emailController.text;
    final fullName = _fullNameController.text;
    final password = _passwordController.text;
    _formKey.currentState?.reset();
    _emailController.text = email;
    _fullNameController.text = fullName;
    _passwordController.text = password;
    setState(() {
      _transitionDirection = signUp ? 1 : -1;
      _isSignUp = signUp;
      _errorMessage = null;
      _errorRetryable = false;
      _successMessage = null;
    });
  }

  void _showForgotPasswordSheet() {
    if (_isLoading) return;
    AppRoute.showBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppSpacing.lg),
        ),
      ),
      builder: (ctx) => _ForgotPasswordSheet(
        initialEmail: _emailController.text,
        authService: _authService,
        onSuccess: (email) {
          setState(() {
            _successMessage =
                'Password reset successfully. Sign in with your new password.';
            _emailController.text = email;
            _passwordController.clear();
          });
        },
      ),
    );
  }

  Future<void> _handleAuthSubmit() async {
    if (_isLoading) return;
    final isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) {
      setState(() => _errorShakeCount++);
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _errorRetryable = false;
      _successMessage = null;
    });

    final email = RoleResolver.normalizeEmail(_emailController.text);
    final password = _passwordController.text.trim();

    try {
      if (_isSignUp) {
        final fullName = _fullNameController.text.trim();
        final registered = await _authService.register(
          fullName: fullName,
          email: email,
          password: password,
        );

        if (registered && mounted) {
          _passwordController.clear();
          setState(() {
            _transitionDirection = -1;
            _isSignUp = false;
            _successMessage =
                'Account created. Sign in with your email and password.';
            _errorMessage = null;
            _errorRetryable = false;
          });
        }
      } else {
        final result = await _authService.login(
          email: email,
          password: password,
        );

        if (!mounted) return;
        if (result.status == AuthStatus.otpRequired &&
            result.tempToken != null) {
          await AppRoute.push(
            context,
            OtpVerificationScreen(
              tempToken: result.tempToken!,
              onVerificationSuccess: () {
                Navigator.of(context).pop();
                widget.onLoginComplete();
              },
              onBackToLogin: () => Navigator.of(context).pop(),
            ),
          );
        } else if (result.status == AuthStatus.untrustedDeviceBlocked) {
          setState(() {
            _errorShakeCount++;
            _errorMessage =
                result.message ??
                'Unrecognized device. Check your email for a verification link.';
            _errorRetryable = false;
          });
        } else if (result.status == AuthStatus.success) {
          TextInput.finishAutofillContext();
          widget.onLoginComplete();
        } else {
          setState(() {
            _errorShakeCount++;
            _errorMessage = result.message ?? 'Authentication failed.';
            _errorRetryable = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorShakeCount++;
          if (e is AuthException) {
            _errorMessage = e.message;
            _errorRetryable = e.isRetryable;
          } else {
            _errorMessage = e.toString().replaceAll('Exception: ', '');
            _errorRetryable = false;
          }
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  InputDecoration _fieldDecoration({
    required BuildContext context,
    required String hint,
    required IconData icon,
    Widget? suffixIcon,
  }) =>
      _authFieldDecoration(
        context: context,
        hint: hint,
        icon: icon,
        suffixIcon: suffixIcon,
      );

  Widget _buildPasswordField(BuildContext context, {required bool isSignUp}) {
    final theme = Theme.of(context);
    final authTheme = AuthTheme.of(context);

    return TextFormField(
      key: ValueKey('password_${isSignUp ? 'signup' : 'login'}'),
      controller: _passwordController,
      focusNode: _passwordFocus,
      enabled: !_isLoading,
      obscureText: _obscurePassword,
      textInputAction: TextInputAction.done,
      autofillHints: isSignUp
          ? const [AutofillHints.newPassword]
          : const [AutofillHints.password],
      onFieldSubmitted: (_) => _handleAuthSubmit(),
      validator: isSignUp
          ? Validators.validatePassword
          : (v) => Validators.validateRequired(v, 'Password'),
      style: theme.textTheme.bodyLarge?.copyWith(
        color: theme.colorScheme.onSurface,
      ),
      decoration: _fieldDecoration(
        context: context,
        hint: 'Password',
        icon: Icons.lock_outline_rounded,
        suffixIcon: IconButton(
          tooltip: _obscurePassword ? 'Show password' : 'Hide password',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: Icon(
            _obscurePassword
                ? Icons.visibility_off_outlined
                : Icons.visibility_outlined,
            size: 20,
            color: authTheme.iconMuted,
          ),
          onPressed: _isLoading
              ? null
              : () => setState(() => _obscurePassword = !_obscurePassword),
        ),
      ),
    );
  }

  Widget _buildEmailField(BuildContext context, {required bool isSignUp}) {
    final theme = Theme.of(context);

    return TextFormField(
      key: const ValueKey('auth_email_field'),
      controller: _emailController,
      focusNode: _emailFocus,
      enabled: !_isLoading,
      keyboardType: TextInputType.emailAddress,
      textInputAction: TextInputAction.next,
      autofillHints: const [AutofillHints.email, AutofillHints.username],
      onFieldSubmitted: (_) =>
          FocusScope.of(context).requestFocus(_passwordFocus),
      validator: (v) {
        if (!isSignUp) {
          return Validators.validateEmail(v);
        }
        final clean = RoleResolver.normalizeEmail(v ?? '');
        if (RoleResolver.isReservedRecruiterEmail(clean)) {
          return 'Recruiter accounts cannot self-register. Switch to Login.';
        }
        return Validators.validateStudentEmail(v);
      },
      style: theme.textTheme.bodyLarge?.copyWith(
        color: theme.colorScheme.onSurface,
      ),
      decoration: _fieldDecoration(
        context: context,
        hint: 'Email',
        icon: Icons.mail_outline_rounded,
      ),
    );
  }

  Widget _buildPasswordStrengthIndicator(BuildContext context) {
    final theme = Theme.of(context);
    final authTheme = AuthTheme.of(context);
    final semantics = AppSemanticColors.of(context);

    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _passwordController,
      builder: (context, value, _) {
        final pwd = value.text;
        if (pwd.isEmpty) return const SizedBox.shrink();

        final score = Validators.getPasswordStrengthScore(pwd);
        Color color = theme.colorScheme.error;
        String label = 'Weak';
        if (score == 2) {
          color = semantics.warning;
          label = 'Fair';
        } else if (score == 3) {
          color = theme.colorScheme.onSurface;
          label = 'Good';
        } else if (score >= 4) {
          color = semantics.success;
          label = 'Strong';
        }

        return Padding(
          padding: const EdgeInsets.only(top: AppSpacing.md),
          child: Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppSpacing.xs),
                  child: LinearProgressIndicator(
                    value: (score + 1) / 5.0,
                    color: color,
                    backgroundColor: authTheme.pillTrackFill,
                    minHeight: AppSpacing.xs,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFormFields(BuildContext context, {required bool isSignUp}) {
    final theme = Theme.of(context);

    return Column(
      key: ValueKey(isSignUp ? 'signup_form' : 'login_form'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isSignUp) ...[
          TextFormField(
            key: const ValueKey('signup_full_name_field'),
            controller: _fullNameController,
            focusNode: _fullNameFocus,
            enabled: !_isLoading,
            keyboardType: TextInputType.name,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.name],
            onFieldSubmitted: (_) =>
                FocusScope.of(context).requestFocus(_emailFocus),
            validator: Validators.validateFullName,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurface,
            ),
            decoration: _fieldDecoration(
              context: context,
              hint: 'Full name',
              icon: Icons.person_outline_rounded,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        _buildEmailField(context, isSignUp: isSignUp),
        const SizedBox(height: AppSpacing.md),
        _buildPasswordField(context, isSignUp: isSignUp),
        if (isSignUp) _buildPasswordStrengthIndicator(context),
        if (!isSignUp) ...[
          const SizedBox(height: AppSpacing.xs),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _isLoading ? null : _showForgotPasswordSheet,
              style: TextButton.styleFrom(
                minimumSize: const Size(
                  AppSpacing.minTapTarget,
                  AppSpacing.minTapTarget,
                ),
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                foregroundColor: theme.colorScheme.onSurface,
              ),
              child: Text(
                'Forgot password?',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildBanners(BuildContext context) {
    final theme = Theme.of(context);
    final authTheme = AuthTheme.of(context);
    final semantics = AppSemanticColors.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppAnimatedBanner(
          visible: _successMessage != null,
          child: _successMessage == null
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.md),
                  child: Semantics(
                    liveRegion: true,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.md,
                      ),
                      decoration: BoxDecoration(
                        color: authTheme.bannerSuccessBg,
                        borderRadius: BorderRadius.circular(AppSpacing.md),
                        border: Border.all(color: authTheme.bannerSuccessBorder),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.check_circle_rounded,
                            color: semantics.success,
                            size: 18,
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Text(
                              _successMessage!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: semantics.success,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
        AppAnimatedBanner(
          visible: _errorMessage != null,
          child: _errorMessage == null
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.md),
                  child: Semantics(
                    liveRegion: true,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.md,
                      ),
                      decoration: BoxDecoration(
                        color: authTheme.bannerErrorBg,
                        borderRadius: BorderRadius.circular(AppSpacing.md),
                        border: Border.all(color: authTheme.bannerErrorBorder),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            color: theme.colorScheme.error,
                            size: 18,
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.error,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (_errorRetryable)
                            TextButton(
                              onPressed: _isLoading ? null : _handleAuthSubmit,
                              style: TextButton.styleFrom(
                                minimumSize: const Size(
                                  AppSpacing.minTapTarget,
                                  AppSpacing.minTapTarget,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.sm,
                                ),
                                foregroundColor: theme.colorScheme.error,
                              ),
                              child: Text(
                                'Retry',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: theme.colorScheme.error,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildPrimaryButton(BuildContext context) {
    final theme = Theme.of(context);
    final authTheme = AuthTheme.of(context);
    final label = _isSignUp ? 'Sign up' : 'Login';

    return Semantics(
      button: true,
      enabled: !_isLoading,
      label: label,
      child: AppScaleOnTap(
        pressedScale: 0.96,
        enableHaptics: true,
        onTap: _isLoading ? null : _handleAuthSubmit,
        child: Container(
          height: 52,
          width: double.infinity,
          decoration: BoxDecoration(
            color: authTheme.primaryActionFill,
            borderRadius: BorderRadius.circular(AppSpacing.md),
            border: theme.brightness == Brightness.dark
                ? Border.all(color: authTheme.inputBorder)
                : null,
          ),
          child: Center(
            child: AppLoadingSwitcher(
              isLoading: _isLoading,
              spinnerSize: 20,
              spinnerColor: authTheme.primaryActionText,
              child: Text(
                label,
                key: ValueKey('cta_$_isSignUp'),
                style: theme.textTheme.labelLarge?.copyWith(
                  color: authTheme.primaryActionText,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final authTheme = AuthTheme.of(context);
    final reduce = AppMotion.reduceMotion(context);
    final switchDuration = reduce ? AppMotion.fast : AppMotion.authSwitch;
    final fadeDuration = reduce ? AppMotion.fast : AppMotion.authColorFade;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_isSignUp) {
          _switchMode(false);
          return;
        }
        final now = DateTime.now();
        if (_lastBackPressTime == null ||
            now.difference(_lastBackPressTime!) > AppMotion.snackMedium) {
          _lastBackPressTime = now;
          AppToast.show(
            context,
            'Press back again to exit TalentLOQ',
            duration: AppMotion.snackMedium,
          );
        } else {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        backgroundColor: authTheme.pageBackground,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xl,
                vertical: AppSpacing.lg,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Hero(
                        tag: 'talentloq-auth-logo',
                        child: Container(
                          width: 88,
                          height: 88,
                          padding: EdgeInsets.all(
                            theme.brightness == Brightness.dark
                                ? AppSpacing.md
                                : AppSpacing.sm,
                          ),
                          decoration: BoxDecoration(
                            color: authTheme.surfaceTint,
                            borderRadius: BorderRadius.circular(AppSpacing.xl),
                          ),
                          child: Image.asset(
                            theme.brightness == Brightness.dark
                                ? 'assets/logo/talentloq_icon_only.png'
                                : 'assets/logo/talentloq_icon_light.png',
                            fit: BoxFit.contain,
                            errorBuilder: (context, error, stackTrace) => Icon(
                              Icons.insights_rounded,
                              size: 40,
                              color: authTheme.primaryActionFill,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    AuthModeSwitch(
                      isSignUp: _isSignUp,
                      enabled: !_isLoading,
                      onChanged: _switchMode,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    RepaintBoundary(
                      child: AnimatedSwitcher(
                        duration: fadeDuration,
                        switchInCurve: AppMotion.motionStandard,
                        switchOutCurve: AppMotion.motionExit,
                        child: Text(
                          _isSignUp
                              ? 'Create an account to get started.'
                              : 'Sign in to continue.',
                          key: ValueKey('desc_$_isSignUp'),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: authTheme.descriptionText,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    AppShakeOnError(
                      shakeTrigger: _errorShakeCount,
                      child: Form(
                        key: _formKey,
                        child: AutofillGroup(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Container(
                                key: const ValueKey('auth_form_card'),
                                padding: const EdgeInsets.all(AppSpacing.lg),
                                decoration: BoxDecoration(
                                  color: authTheme.cardBackground,
                                  borderRadius:
                                      BorderRadius.circular(AppSpacing.lg),
                                  border: Border.all(
                                    color: authTheme.cardBorder,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: authTheme.cardShadow,
                                      blurRadius: AppSpacing.lg,
                                      offset: const Offset(0, AppSpacing.xs),
                                    ),
                                  ],
                                ),
                                child: RepaintBoundary(
                                  child: Builder(
                                    builder: (context) {
                                      final switcher = AnimatedSwitcher(
                                        duration: switchDuration,
                                        switchInCurve:
                                            AppMotion.motionEmphasized,
                                        switchOutCurve: AppMotion.motionExit,
                                        layoutBuilder:
                                            (currentChild, previousChildren) =>
                                                Stack(
                                          alignment: Alignment.topCenter,
                                          children: <Widget>[
                                            ...previousChildren,
                                            ?currentChild,
                                          ],
                                        ),
                                        transitionBuilder: (child, animation) {
                                          if (reduce) {
                                            return FadeTransition(
                                              opacity: animation,
                                              child: child,
                                            );
                                          }
                                          final isIncoming = child.key ==
                                              ValueKey(
                                                _isSignUp
                                                    ? 'signup_form'
                                                    : 'login_form',
                                              );
                                          final beginOffset = isIncoming
                                              ? Offset(
                                                  0.25 * _transitionDirection,
                                                  0,
                                                )
                                              : Offset(
                                                  -0.25 * _transitionDirection,
                                                  0,
                                                );
                                          return FadeTransition(
                                            opacity: animation,
                                            child: SlideTransition(
                                              position: Tween<Offset>(
                                                begin: beginOffset,
                                                end: Offset.zero,
                                              ).animate(animation),
                                              child: child,
                                            ),
                                          );
                                        },
                                        child: _buildFormFields(
                                          context,
                                          isSignUp: _isSignUp,
                                        ),
                                      );
                                      return reduce
                                          ? switcher
                                          : AnimatedSize(
                                              duration: AppMotion.authSwitch,
                                              curve: AppMotion.motionEmphasized,
                                              alignment: Alignment.topCenter,
                                              child: switcher,
                                            );
                                    },
                                  ),
                                ),
                              ),
                              const SizedBox(height: AppSpacing.lg),
                              _buildBanners(context),
                              _buildPrimaryButton(context),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Center(
                      child: TextButton(
                        onPressed:
                            _isLoading ? null : () => _switchMode(!_isSignUp),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(
                            AppSpacing.minTapTarget,
                            AppSpacing.minTapTarget,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                          ),
                          foregroundColor: theme.colorScheme.onSurface,
                        ),
                        child: Text.rich(
                          TextSpan(
                            text: _isSignUp
                                ? 'Already have an account? '
                                : "Don't have an account? ",
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: authTheme.helperText,
                            ),
                            children: [
                              TextSpan(
                                text: _isSignUp ? 'Login' : 'Sign up',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurface,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ForgotPasswordSheet extends StatefulWidget {
  final String initialEmail;
  final AuthService authService;
  final ValueChanged<String> onSuccess;

  const _ForgotPasswordSheet({
    required this.initialEmail,
    required this.authService,
    required this.onSuccess,
  });

  @override
  State<_ForgotPasswordSheet> createState() => _ForgotPasswordSheetState();
}

class _ForgotPasswordSheetState extends State<_ForgotPasswordSheet> {
  final _emailCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _newPasswordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();

  int _step = 1;
  bool _isLoading = false;
  bool _obscurePass = true;
  bool _obscureConfirm = true;
  String? _error;
  String? _info;

  @override
  void initState() {
    super.initState();
    _emailCtrl.text = widget.initialEmail.trim();
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _otpCtrl.dispose();
    _newPasswordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    super.dispose();
  }

  InputDecoration _sheetInputDecoration(
    BuildContext context, {
    required String hint,
    required IconData icon,
    Widget? suffixIcon,
  }) =>
      _authFieldDecoration(
        context: context,
        hint: hint,
        icon: icon,
        suffixIcon: suffixIcon,
      );

  Future<void> _handleSendOtp() async {
    final email = _emailCtrl.text.trim();
    final emailError = Validators.validateEmail(email);
    if (emailError != null) {
      setState(() => _error = emailError);
      return;
    }
    setState(() {
      _isLoading = true;
      _error = null;
      _info = null;
    });

    try {
      final res = await widget.authService.forgotPassword(email);
      if (mounted) {
        setState(() {
          _isLoading = false;
          _step = 2;
          final devOtp = res['dev_otp'];
          _info = devOtp != null
              ? 'Verification code sent. Dev code: $devOtp'
              : 'Verification code sent to $email.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  Future<void> _handleResetPassword() async {
    final email = _emailCtrl.text.trim();
    final otp = _otpCtrl.text.trim();
    final newPass = _newPasswordCtrl.text.trim();
    final confirmPass = _confirmPasswordCtrl.text.trim();

    if (otp.length != 6) {
      setState(() => _error = 'Please enter the 6-digit verification code.');
      return;
    }
    final pwdError = Validators.validatePassword(newPass);
    if (pwdError != null) {
      setState(() => _error = pwdError);
      return;
    }
    if (newPass != confirmPass) {
      setState(() => _error = 'Passwords do not match.');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      await widget.authService.resetPassword(
        email: email,
        otp: otp,
        newPassword: newPass,
      );
      if (mounted) {
        Navigator.pop(context);
        widget.onSuccess(email);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final authTheme = AuthTheme.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return AnimatedPadding(
      duration: AppMotion.duration(context, AppMotion.fast),
      curve: AppMotion.enter,
      padding: EdgeInsets.only(
        left: AppSpacing.xl,
        right: AppSpacing.xl,
        top: AppSpacing.lg,
        bottom: bottomInset + AppSpacing.xl,
      ),
      child: SingleChildScrollView(
        child: AnimatedSize(
          duration: AppMotion.duration(context, AppMotion.fast),
          curve: AppMotion.enter,
          alignment: Alignment.topCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: AppSpacing.xs,
                decoration: BoxDecoration(
                  color: authTheme.pillTrackFill,
                  borderRadius: BorderRadius.circular(AppSpacing.xs),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _step == 1 ? 'Forgot password' : 'Reset password',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  constraints: const BoxConstraints(
                    minWidth: AppSpacing.minTapTarget,
                    minHeight: AppSpacing.minTapTarget,
                  ),
                  onPressed: _isLoading ? null : () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            ),
            Text(
              _step == 1
                  ? 'Enter your email address to receive a 6-digit code.'
                  : 'Enter the 6-digit code and choose a new password.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: authTheme.helperText,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            AppAnimatedBanner(
              visible: _error != null,
              child: _error == null
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.md),
                      child: Container(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        decoration: BoxDecoration(
                          color: authTheme.bannerErrorBg,
                          borderRadius: BorderRadius.circular(AppSpacing.md),
                          border: Border.all(color: authTheme.bannerErrorBorder),
                        ),
                        child: Text(
                          _error!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.error,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
            ),
            AppAnimatedBanner(
              visible: _info != null,
              child: _info == null
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.md),
                      child: Container(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        decoration: BoxDecoration(
                          color: authTheme.bannerSuccessBg,
                          borderRadius: BorderRadius.circular(AppSpacing.md),
                          border:
                              Border.all(color: authTheme.bannerSuccessBorder),
                        ),
                        child: Text(
                          _info!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppSemanticColors.of(context).success,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
            ),
            if (_step == 1) ...[
              TextField(
                controller: _emailCtrl,
                enabled: !_isLoading,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _handleSendOtp(),
                decoration: _sheetInputDecoration(
                  context,
                  hint: 'Email',
                  icon: Icons.mail_outline_rounded,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppAnimatedButton(
                minHeight: 52,
                backgroundColor: authTheme.primaryActionFill,
                foregroundColor: authTheme.primaryActionText,
                isLoading: _isLoading,
                onPressed: _isLoading ? null : _handleSendOtp,
                child: const Text('Send verification code'),
              ),
            ] else ...[
              TextField(
                controller: _otpCtrl,
                enabled: !_isLoading,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                maxLength: 6,
                decoration: _sheetInputDecoration(
                  context,
                  hint: '6-digit code',
                  icon: Icons.pin_outlined,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _newPasswordCtrl,
                enabled: !_isLoading,
                obscureText: _obscurePass,
                textInputAction: TextInputAction.next,
                decoration: _sheetInputDecoration(
                  context,
                  hint: 'New password',
                  icon: Icons.lock_outline_rounded,
                  suffixIcon: IconButton(
                    tooltip: _obscurePass ? 'Show password' : 'Hide password',
                    constraints: const BoxConstraints(
                      minWidth: AppSpacing.minTapTarget,
                      minHeight: AppSpacing.minTapTarget,
                    ),
                    icon: Icon(
                      _obscurePass
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 20,
                    ),
                    onPressed: () =>
                        setState(() => _obscurePass = !_obscurePass),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _confirmPasswordCtrl,
                enabled: !_isLoading,
                obscureText: _obscureConfirm,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _handleResetPassword(),
                decoration: _sheetInputDecoration(
                  context,
                  hint: 'Confirm new password',
                  icon: Icons.lock_outline_rounded,
                  suffixIcon: IconButton(
                    tooltip:
                        _obscureConfirm ? 'Show password' : 'Hide password',
                    constraints: const BoxConstraints(
                      minWidth: AppSpacing.minTapTarget,
                      minHeight: AppSpacing.minTapTarget,
                    ),
                    icon: Icon(
                      _obscureConfirm
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 20,
                    ),
                    onPressed: () =>
                        setState(() => _obscureConfirm = !_obscureConfirm),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppAnimatedButton(
                minHeight: 52,
                backgroundColor: authTheme.primaryActionFill,
                foregroundColor: authTheme.primaryActionText,
                isLoading: _isLoading,
                onPressed: _isLoading ? null : _handleResetPassword,
                child: const Text('Reset password'),
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(
                        AppSpacing.minTapTarget,
                        AppSpacing.minTapTarget,
                      ),
                      foregroundColor: theme.colorScheme.onSurface,
                    ),
                    onPressed: _isLoading
                        ? null
                        : () => setState(() {
                              _step = 1;
                              _error = null;
                              _info = null;
                            }),
                    child: const Text('Change email'),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(
                        AppSpacing.minTapTarget,
                        AppSpacing.minTapTarget,
                      ),
                      foregroundColor: theme.colorScheme.onSurface,
                    ),
                    onPressed: _isLoading ? null : _handleSendOtp,
                    child: const Text('Resend code'),
                  ),
                ],
              ),
            ],
          ],
        ),
        ),
      ),
    );
  }
}
