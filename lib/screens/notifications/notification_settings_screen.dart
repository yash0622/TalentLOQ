import 'package:flutter/material.dart';
import '../../core/motion/app_motion.dart';
import '../../services/notification_inbox_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/skeleton_widgets.dart';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() => _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends State<NotificationSettingsScreen> {
  final NotificationInboxService _inboxService = NotificationInboxService.instance;

  bool _isLoading = true;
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
  }

  Future<void> _savePreferences() async {
    await _inboxService.updatePreferences({
      'drive_alerts': _driveAlerts,
      'round_results': _roundResults,
      'offers': _offers,
      'chat_messages': _chatMessages,
    });
  }

  Widget _buildPreferenceTile({
    required ThemeData theme,
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return InkWell(
      onTap: () => onChanged(!value),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 68),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 13,
                        height: 1.3,
                        color: theme.hintColor,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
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
    final rowDivider = Divider(
      height: 1,
      indent: 64,
      endIndent: 14,
      color: theme.dividerColor.withValues(alpha: 0.18),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
      ),
      body: AppAnimatedSwitcher(
        duration: AppMotion.normal,
        child: _isLoading
            ? ListView(
                key: const ValueKey('loading'),
                padding: const EdgeInsets.all(16),
                physics: const NeverScrollableScrollPhysics(),
                children: const [
                  SkeletonBox(width: 240, height: 14),
                  SizedBox(height: 16),
                  ApplicantRowSkeleton(),
                  SizedBox(height: 12),
                  ApplicantRowSkeleton(),
                  SizedBox(height: 12),
                  ApplicantRowSkeleton(),
                ],
              )
            : ListView(
                key: const ValueKey('content'),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Choose which push alerts you get. All updates still show in your inbox.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 13,
                        height: 1.4,
                        color: theme.hintColor,
                      ),
                    ),
                  ),
                  Card(
                    elevation: 0,
                    clipBehavior: Clip.antiAlias,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.2)),
                    ),
                    child: Column(
                      children: [
                        _buildPreferenceTile(
                          theme: theme,
                          icon: Icons.business_center_rounded,
                          color: AppColors.lightPrimary,
                          title: 'Drive Alerts',
                          subtitle: 'New drives and deadline reminders',
                          value: _driveAlerts,
                          onChanged: (val) {
                            setState(() => _driveAlerts = val);
                            _savePreferences();
                          },
                        ),
                        rowDivider,
                        _buildPreferenceTile(
                          theme: theme,
                          icon: Icons.how_to_reg_rounded,
                          color: Colors.blue,
                          title: 'Round Updates',
                          subtitle: 'When you advance or get shortlisted',
                          value: _roundResults,
                          onChanged: (val) {
                            setState(() => _roundResults = val);
                            _savePreferences();
                          },
                        ),
                        rowDivider,
                        _buildPreferenceTile(
                          theme: theme,
                          icon: Icons.verified_rounded,
                          color: Colors.green,
                          title: 'Job Offers',
                          subtitle: 'New job and internship offers',
                          value: _offers,
                          onChanged: (val) {
                            setState(() => _offers = val);
                            _savePreferences();
                          },
                        ),
                        rowDivider,
                        _buildPreferenceTile(
                          theme: theme,
                          icon: Icons.chat_bubble_outline_rounded,
                          color: Colors.purple,
                          title: 'Messages',
                          subtitle: 'New chats from recruiters',
                          value: _chatMessages,
                          onChanged: (val) {
                            setState(() => _chatMessages = val);
                            _savePreferences();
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
