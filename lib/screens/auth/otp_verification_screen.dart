import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/motion/app_motion.dart';
import '../../services/auth_service.dart';
import '../../theme/app_spacing.dart';
import '../../theme/auth_theme.dart';
import '../../widgets/app_ui.dart';

class OtpVerificationScreen extends StatefulWidget {
  final String tempToken;
  final VoidCallback onVerificationSuccess;
  final VoidCallback onBackToLogin;

  const OtpVerificationScreen({
    super.key,
    required this.tempToken,
    required this.onVerificationSuccess,
    required this.onBackToLogin,
  });

  @override
  State<OtpVerificationScreen> createState() => _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends State<OtpVerificationScreen> {
  final List<TextEditingController> _controllers =
      List.generate(6, (_) => TextEditingController());
  final List<FocusNode> _focusNodes = List.generate(6, (_) => FocusNode());
  final AuthService _authService = AuthService();

  final ValueNotifier<int> _secondsNotifier = ValueNotifier<int>(300);
  bool _isLoading = false;
  int _errorShakeCount = 0;
  String? _errorMessage;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startCountdown();
  }

  void _startCountdown() {
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_secondsNotifier.value > 0) {
        _secondsNotifier.value = _secondsNotifier.value - 1;
      } else {
        timer.cancel();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _secondsNotifier.dispose();
    for (final controller in _controllers) {
      controller.dispose();
    }
    for (final node in _focusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  String get _otpCode => _controllers.map((c) => c.text).join();

  Future<void> _submitOtp() async {
    final otp = _otpCode;
    if (otp.length != 6) {
      setState(() {
        _errorShakeCount++;
        _errorMessage = 'Enter all 6 digits.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final result = await _authService.verifyOtp(
        tempToken: widget.tempToken,
        otp: otp,
      );

      if (result.status == AuthStatus.success) {
        widget.onVerificationSuccess();
      } else if (mounted) {
        setState(() {
          _errorShakeCount++;
          _errorMessage = result.message ?? 'Verification failed. Try again.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorShakeCount++;
          _errorMessage = e.toString().replaceAll('Exception: ', '');
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _handleDigitInput(int index, String val) {
    final digits = val.replaceAll(RegExp(r'\D'), '');
    if (digits.length > 1) {
      // Allow pasting full 6-digit code
      for (int i = 0; i < 6; i++) {
        _controllers[i].text = i < digits.length ? digits[i] : '';
      }
      if (_otpCode.length == 6) {
        FocusScope.of(context).unfocus();
        _submitOtp();
      }
      return;
    }
    if (digits.isNotEmpty && index < 5) {
      _focusNodes[index + 1].requestFocus();
    } else if (val.isEmpty && index > 0) {
      _focusNodes[index - 1].requestFocus();
    }
    if (_otpCode.length == 6) {
      _submitOtp();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final authTheme = AuthTheme.of(context);
    final otpRadius = BorderRadius.circular(AppSpacing.md);

    return AppScreenScaffold(
      title: 'Two-step verification',
      onBack: widget.onBackToLogin,
      scrollable: true,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(height: AppSpacing.md),
              Container(
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  color: authTheme.pillTrackFill,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.mark_email_read_rounded,
                  color: theme.colorScheme.onSurface,
                  size: 36,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text('Enter verification code', style: theme.textTheme.headlineMedium),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'We sent a 6-digit code to your email.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: AppSpacing.md),
              ValueListenableBuilder<int>(
                valueListenable: _secondsNotifier,
                builder: (context, remaining, _) {
                  final minutes = remaining ~/ 60;
                  final seconds = remaining % 60;
                  final timeStr =
                      '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.timer_outlined, size: 16),
                        const SizedBox(width: AppSpacing.xs),
                        Flexible(
                          child: Text(
                            remaining > 0
                                ? 'Expires in $timeStr'
                                : 'Code expired. Go back to request a new one.',
                            style: theme.textTheme.labelMedium,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: AppSpacing.xl),
              AppShakeOnError(
                shakeTrigger: _errorShakeCount,
                child: Row(
                  children: List.generate(6, (index) {
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          right: index == 5 ? 0 : AppSpacing.sm,
                        ),
                        child: Semantics(
                          label: 'Digit ${index + 1} of 6',
                          child: TextField(
                            controller: _controllers[index],
                            focusNode: _focusNodes[index],
                            cursorColor: authTheme.inputFocusedBorder,
                            keyboardType: TextInputType.number,
                            autofillHints: index == 0
                                ? const [AutofillHints.oneTimeCode]
                                : null,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.headlineSmall,
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: authTheme.inputFill,
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: AppSpacing.md,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: otpRadius,
                                borderSide: BorderSide(color: authTheme.cardBorder),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: otpRadius,
                                borderSide: BorderSide(color: authTheme.cardBorder),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: otpRadius,
                                borderSide: BorderSide(
                                  color: authTheme.inputFocusedBorder,
                                  width: 1.5,
                                ),
                              ),
                            ),
                            onChanged: (val) => _handleDigitInput(index, val),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppAnimatedBanner(
                visible: _errorMessage != null,
                child: _errorMessage == null
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                        child: Text(
                          _errorMessage!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.error,
                            fontWeight: FontWeight.w600,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
              ),
              ValueListenableBuilder<int>(
                valueListenable: _secondsNotifier,
                builder: (context, remaining, _) => AppAnimatedButton(
                  minHeight: 52,
                  borderRadius: AppSpacing.md,
                  backgroundColor: remaining == 0
                      ? authTheme.pillTrackFill
                      : authTheme.primaryActionFill,
                  foregroundColor: remaining == 0
                      ? authTheme.helperText
                      : authTheme.primaryActionText,
                  isLoading: _isLoading,
                  onPressed: remaining == 0 ? null : _submitOtp,
                  child: Text(remaining == 0 ? 'Code expired' : 'Verify & log in'),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextButton(
                onPressed: _isLoading ? null : widget.onBackToLogin,
                style: TextButton.styleFrom(
                  minimumSize: const Size(
                    AppSpacing.minTapTarget,
                    AppSpacing.minTapTarget,
                  ),
                  foregroundColor: theme.colorScheme.onSurface,
                ),
                child: Text(
                  'Back to login',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
