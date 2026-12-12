import 'package:flutter/material.dart';
import '../../core/motion/app_motion.dart';
import '../../services/notification_inbox_service.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/skeleton_widgets.dart';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends State<NotificationSettingsScreen> {
  final NotificationInboxService _inboxService = NotificationInboxService.instance;

  bool _isLoading = true;
  String? _errorMessage;
  bool _driveAlerts = true;
  bool _roundResults = true;
  bool _offers = true;
  bool _chatMessages = true;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final prefs = await _inboxService.getPreferences();
      if (mounted) {
        setState(() {
          _driveAlerts = prefs['drive_alerts'] ?? true;
          _roundResults = prefs['round_results'] ?? true;
          _offers = prefs['offers'] ?? true;
          _chatMessages = prefs['chat_messages'] ?? true;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Couldn\'t load notification settings. Try again.';
        });
      }
    }
  }

  Future<void> _togglePreference({
    required bool nextValue,
    required VoidCallback apply,
    required VoidCallback revert,
  }) async {
    setState(apply);
    try {
      await _inboxService.updatePreferences({
        'drive_alerts': _driveAlerts,
        'round_results': _roundResults,
        'offers': _offers,
        'chat_messages': _chatMessages,
      });
    } catch (_) {
      if (mounted) {
        setState(revert);
        AppToast.show(context, 'Couldn\'t save preference. Try again.', isError: true);
      }
    }
  }

  Widget _buildPreferenceTile({
    required BuildContext context,
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: () => onChanged(!value),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title, style: theme.textTheme.titleMedium),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Switch.adaptive(
                value: value,
                onChanged: onChanged,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final rowDivider = const Divider(height: 1, indent: 68, endIndent: AppSpacing.lg);

    return AppScreenScaffold(
      title: 'Notifications',
      useHorizontalPadding: false,
      body: AppAnimatedSwitcher(
        duration: AppMotion.normal,
        child: _isLoading
            ? ListView(
                key: const ValueKey('loading'),
                padding: AppSpacing.screen(context),
                physics: const NeverScrollableScrollPhysics(),
                children: const [
                  SkeletonBox(width: 240, height: 14),
                  SizedBox(height: AppSpacing.lg),
                  ApplicantRowSkeleton(),
                  SizedBox(height: AppSpacing.md),
                  ApplicantRowSkeleton(),
                  SizedBox(height: AppSpacing.md),
                  ApplicantRowSkeleton(),
                ],
              )
            : _errorMessage != null
                ? KeyedSubtree(
                    key: const ValueKey('error'),
                    child: ErrorState(
                      message: _errorMessage!,
                      onRetry: _loadPreferences,
                    ),
                  )
                : ListView(
                    key: const ValueKey('content'),
                    padding: AppSpacing.screen(context),
                    children: [
                      Text(
                        'Choose which alerts are pushed to your device. Updates remain visible in your inbox.',
                        style: theme.textTheme.bodyMedium,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Card(
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            _buildPreferenceTile(
                              context: context,
                              icon: Icons.business_center_rounded,
                              color: theme.colorScheme.primary,
                              title: 'Drive alerts',
                              subtitle: 'New drives and deadline reminders',
                              value: _driveAlerts,
                              onChanged: (val) {
                                final prev = _driveAlerts;
                                _togglePreference(
                                  nextValue: val,
                                  apply: () => _driveAlerts = val,
                                  revert: () => _driveAlerts = prev,
                                );
                              },
                            ),
                            rowDivider,
                            _buildPreferenceTile(
                              context: context,
                              icon: Icons.how_to_reg_rounded,
                              color: semantics.info,
                              title: 'Round updates',
                              subtitle: 'When you advance or get shortlisted',
                              value: _roundResults,
                              onChanged: (val) {
                                final prev = _roundResults;
                                _togglePreference(
                                  nextValue: val,
                                  apply: () => _roundResults = val,
                                  revert: () => _roundResults = prev,
                                );
                              },
                            ),
                            rowDivider,
                            _buildPreferenceTile(
                              context: context,
                              icon: Icons.verified_rounded,
                              color: semantics.success,
                              title: 'Job offers',
                              subtitle: 'New job and internship offers',
                              value: _offers,
                              onChanged: (val) {
                                final prev = _offers;
                                _togglePreference(
                                  nextValue: val,
                                  apply: () => _offers = val,
                                  revert: () => _offers = prev,
                                );
                              },
                            ),
                            rowDivider,
                            _buildPreferenceTile(
                              context: context,
                              icon: Icons.chat_bubble_outline_rounded,
                              color: theme.colorScheme.secondary,
                              title: 'Messages',
                              subtitle: 'New chats from recruiters',
                              value: _chatMessages,
                              onChanged: (val) {
                                final prev = _chatMessages;
                                _togglePreference(
                                  nextValue: val,
                                  apply: () => _chatMessages = val,
                                  revert: () => _chatMessages = prev,
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }
}
