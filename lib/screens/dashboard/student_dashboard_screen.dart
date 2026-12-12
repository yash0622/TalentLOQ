import 'package:flutter/material.dart';
import '../../core/motion/app_motion.dart';
import '../../core/navigation/app_route.dart';
import '../../mock_data/mock_data.dart';
import '../../models/models.dart';
import '../../services/application_visibility_state.dart';
import '../../services/drive_service.dart';
import '../../services/interview_service.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/skeleton_widgets.dart';
import '../jobs/company_detail_screen.dart';

class StudentDashboardScreen extends StatefulWidget {
  final Function(Job) onSelectJob;
  final VoidCallback onViewAllJobs;
  final VoidCallback onViewMessages;
  final VoidCallback? onViewApplications;
  final VoidCallback? onScheduleInterview;

  const StudentDashboardScreen({
    super.key,
    required this.onSelectJob,
    required this.onViewAllJobs,
    required this.onViewMessages,
    this.onViewApplications,
    this.onScheduleInterview,
  });

  @override
  State<StudentDashboardScreen> createState() => _StudentDashboardScreenState();
}

class _StudentDashboardScreenState extends State<StudentDashboardScreen> {
  final DriveService _driveService = DriveService();
  List<Map<String, dynamic>> _recommendedDrives = [];
  List<Map<String, dynamic>> _broadcasts = [];
  bool _isLoadingJobs = true;
  String? _loadError;
  int _appliedCount = 0;
  int _inReviewCount = 0;
  int _interviewsCount = 0;
  Map<String, dynamic>? _upcomingInterview;

  @override
  void initState() {
    super.initState();
    ApplicationVisibilityState.instance.addListener(
      _onApplicationStateChanged,
    );
    _loadBackendDrives();
  }

  void _onApplicationStateChanged() {
    if (mounted) {
      _loadBackendDrives();
    }
  }

  @override
  void dispose() {
    ApplicationVisibilityState.instance.removeListener(
      _onApplicationStateChanged,
    );
    super.dispose();
  }

  Future<void> _loadBackendDrives() async {
    if (mounted) {
      setState(() => _loadError = null);
    }
    try {
      final results = await Future.wait([
        _driveService.getMyApplicationsPaginated(page: 1, limit: 20),
        InterviewService().getMyInterviews(),
        _driveService.getPublishedDrives(),
        _driveService.getBroadcastAnnouncements(),
      ]);

      final dynamic appsResponse = results[0];
      final apps = appsResponse.items;
      final inReview = apps.where((a) {
        final st = (a['status'] ?? '').toString().toLowerCase();
        final outcome =
            (a['final_outcome'] ??
                    (a['status'] is Map ? a['status']['final_outcome'] : ''))
                ?.toString()
                .toLowerCase() ??
            '';
        return st == 'under_review' ||
            st == 'applied' ||
            st == 'in_review' ||
            outcome.contains('progress') ||
            outcome.contains('review') ||
            outcome.contains('pending');
      }).length;

      final interviews = results[1] as List<dynamic>;
      final nextIntv = interviews.isNotEmpty ? interviews.first : null;
      final drives = results[2] as List<dynamic>;
      final announcements = results[3] as List<Map<String, dynamic>>;

      if (mounted) {
        setState(() {
          _appliedCount = appsResponse.totalCount > 0
              ? appsResponse.totalCount
              : apps.length;
          _inReviewCount = inReview;
          _interviewsCount = interviews.length;
          _upcomingInterview = nextIntv;
          _broadcasts = announcements;
          _recommendedDrives = drives
              .cast<Map<String, dynamic>>()
              .where((d) {
                final id = (d['drive_id'] ?? d['listing_id'] ?? '').toString();
                final company = (d['company_name'] ?? d['company'] ?? '')
                    .toString();
                return !ApplicationVisibilityState.instance.isApplied(
                  id,
                  company,
                );
              })
              .take(5)
              .toList();
          _loadError = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loadError =
              'Could not load your dashboard. Check your connection and try again.';
        });
      }
    } finally {
      if (mounted) setState(() => _isLoadingJobs = false);
    }
  }

  InterviewSlot? get _bookedMockSlot {
    for (final slot in MockData.interviewSlots) {
      if (slot.isBooked) return slot;
    }
    return null;
  }

  String _formatCtc(dynamic rawMin, dynamic rawMax) {
    final ctcMin = rawMin != null
        ? (double.tryParse(rawMin.toString()) ?? 6.0)
        : 6.0;
    final ctcMax = rawMax != null
        ? (double.tryParse(rawMax.toString()) ?? 12.0)
        : 12.0;
    final minStr = ctcMin % 1 == 0
        ? ctcMin.toInt().toString()
        : ctcMin.toStringAsFixed(1);
    final maxStr = ctcMax % 1 == 0
        ? ctcMax.toInt().toString()
        : ctcMax.toStringAsFixed(1);
    return '$minStr - $maxStr LPA';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);
    final pad = AppSpacing.horizontal(context);
    final bookedSlot = _bookedMockSlot;
    final hasInterview = _upcomingInterview != null || bookedSlot != null;

    if (!_isLoadingJobs && _loadError != null && _recommendedDrives.isEmpty) {
      return ErrorState(
        message: _loadError!,
        onRetry: () {
          setState(() => _isLoadingJobs = true);
          _loadBackendDrives();
        },
      );
    }

    return RefreshIndicator(
      onRefresh: _loadBackendDrives,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          pad,
          AppSpacing.lg,
          pad,
          AppSpacing.dockClearance,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppAnimatedSwitcher(
              duration: AppMotion.quick,
              child: _isLoadingJobs
                  ? const StatCardSkeleton(key: ValueKey('stats-loading'))
                  : Row(
                      key: const ValueKey('stats-loaded'),
                      children: [
                        _buildStatCard(
                          context: context,
                          title: 'Applications',
                          value: '$_appliedCount',
                          subtitle: '$_inReviewCount in review',
                          icon: Icons.assignment_outlined,
                          color: scheme.primary,
                          onTap:
                              widget.onViewApplications ?? widget.onViewAllJobs,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        _buildStatCard(
                          context: context,
                          title: 'Interviews',
                          value: '$_interviewsCount',
                          subtitle: _interviewsCount > 0 ? 'Scheduled' : 'None',
                          icon: Icons.calendar_today_rounded,
                          color: semantics.success,
                          onTap: () =>
                              _showUpcomingInterviewDetailsSheet(context),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        _buildStatCard(
                          context: context,
                          title: 'Drives',
                          value: '${_recommendedDrives.length}',
                          subtitle: _recommendedDrives.isNotEmpty
                              ? 'Open'
                              : 'None',
                          icon: Icons.bolt_rounded,
                          color: semantics.warning,
                          onTap: widget.onViewAllJobs,
                        ),
                      ],
                    ),
            ),
            const SizedBox(height: AppSpacing.xl),
            if (hasInterview)
              _buildUpcomingInterviewCard(context, bookedSlot)
            else
              AppCard(
                child: Row(
                  children: [
                    Icon(
                      Icons.event_available_rounded,
                      color: scheme.primary,
                      size: 24,
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'No upcoming interviews',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'Scheduled interviews will appear here.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: semantics.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            if (_broadcasts.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xl),
              _buildBroadcastSection(context),
            ],
            const SizedBox(height: AppSpacing.xl),
            SectionHeader(
              title: 'Recommended drives',
              actionLabel: 'See all',
              onAction: widget.onViewAllJobs,
            ),
            const SizedBox(height: AppSpacing.md),
            AppAnimatedSwitcher(
              duration: AppMotion.actionFade,
              child: _isLoadingJobs
                  ? Column(
                      key: const ValueKey('drives-loading'),
                      children: List.generate(
                        3,
                        (_) => const Padding(
                          padding: EdgeInsets.only(bottom: AppSpacing.md),
                          child: DriveCardSkeleton(),
                        ),
                      ),
                    )
                  : _recommendedDrives.isNotEmpty
                  ? Column(
                      key: const ValueKey('drives-loaded'),
                      children: [
                        for (
                          int index = 0;
                          index < _recommendedDrives.length;
                          index++
                        ) ...[
                          if (index > 0) const SizedBox(height: AppSpacing.md),
                          _buildRecommendedDriveCard(
                            context,
                            _recommendedDrives[index],
                            index,
                          ),
                        ],
                      ],
                    )
                  : const AppCard(
                      key: ValueKey('drives-empty'),
                      padding: EdgeInsets.all(AppSpacing.xl),
                      child: EmptyState(
                        icon: Icons.business_center_outlined,
                        message: 'No placement drives yet',
                        subtitle:
                            'Openings from recruiters will appear here once published.',
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUpcomingInterviewCard(
    BuildContext context,
    InterviewSlot? bookedSlot,
  ) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);

    final title =
        (_upcomingInterview?['interview_type'] ??
                bookedSlot?.position ??
                'Scheduled interview')
            .toString();
    final date = (_upcomingInterview?['date'] ?? '').toString();
    final time = (_upcomingInterview?['time'] ?? bookedSlot?.time ?? '')
        .toString();
    final whenText = [date, time].where((s) => s.isNotEmpty).join(' • ');

    return AppCard(
      borderColor: theme.colorScheme.primary.withValues(alpha: 0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.videocam_rounded, color: semantics.success, size: 20),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Upcoming interview',
                  style: theme.textTheme.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              AppStatusBadge(
                label: 'Confirmed',
                foregroundColor: semantics.success,
                backgroundColor: semantics.successBg,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            title,
            style: theme.textTheme.titleSmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (whenText.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                Icon(
                  Icons.access_time_rounded,
                  size: 16,
                  color: semantics.textSecondary,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    whenText,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: semantics.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          AppButton.primary(
            label: 'Join call',
            icon: Icons.video_call_rounded,
            onPressed: widget.onViewMessages,
          ),
        ],
      ),
    );
  }

  Widget _buildRecommendedDriveCard(
    BuildContext context,
    Map<String, dynamic> drive,
    int index,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);

    final title = (drive['interview_job'] ?? drive['drive_title'] ?? 'Role')
        .toString();
    final company = (drive['company_name'] ?? drive['company'] ?? 'Company')
        .toString();
    final jobType = (drive['mode'] ?? 'Full-time')
        .toString()
        .replaceAll('_', ' ')
        .trim();
    final ctcLabel = _formatCtc(drive['ctc_min'], drive['ctc_max']);

    return RepaintBoundary(
      child: AppStaggeredItem(
        index: index,
        child: AppCard(
          key: ValueKey(drive['drive_id'] ?? drive['listing_id'] ?? index),
          onTap: () {
            AppRoute.push(
              context,
              CompanyDetailScreen(
                listingId: (drive['drive_id'] ?? drive['listing_id'])
                    .toString(),
                initialData: drive,
                onNavigateToProfile: () => widget.onViewApplications?.call(),
              ),
            );
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(
                        AppSpacing.cardRadius,
                      ),
                    ),
                    child: Icon(
                      Icons.business_rounded,
                      color: scheme.primary,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.titleMedium,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          company,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: semantics.textSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: semantics.textSecondary,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  AppStatusBadge(
                    label: jobType,
                    foregroundColor: scheme.onSurface,
                    backgroundColor: semantics.mutedSurface,
                  ),
                  AppStatusBadge(
                    label: ctcLabel,
                    foregroundColor: semantics.success,
                    backgroundColor: semantics.successBg,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showUpcomingInterviewDetailsSheet(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final bookedSlot = _bookedMockSlot;

    final roleTitle =
        (_upcomingInterview?['interview_type'] ??
                bookedSlot?.position ??
                'No interview scheduled')
            .toString();
    final company =
        (_upcomingInterview?['company_name'] ?? bookedSlot?.type ?? '')
            .toString();
    final date = (_upcomingInterview?['date'] ?? '').toString();
    final time = (_upcomingInterview?['time'] ?? bookedSlot?.time ?? '')
        .toString();
    final whenText = [date, time].where((s) => s.isNotEmpty).join(' • ');
    final format = (_upcomingInterview?['format'] ?? '').toString();
    final hasAny = _upcomingInterview != null || bookedSlot != null;

    AppRoute.showBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Container(
        padding: const EdgeInsets.all(AppSpacing.xl),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppSpacing.xl),
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Interview details',
                        style: theme.textTheme.headlineMedium,
                      ),
                    ),
                    if (hasAny)
                      AppStatusBadge(
                        label: 'Confirmed',
                        foregroundColor: semantics.success,
                        backgroundColor: semantics.successBg,
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                if (!hasAny)
                  const EmptyState(
                    icon: Icons.event_available_rounded,
                    message: 'No interview scheduled yet',
                    subtitle: 'Scheduled interviews will appear here.',
                  )
                else ...[
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.work_outline_rounded,
                              color: theme.colorScheme.primary,
                              size: 20,
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Text(
                                roleTitle,
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                          ],
                        ),
                        if (company.isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            company,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: semantics.textSecondary,
                            ),
                          ),
                        ],
                        if (whenText.isNotEmpty) ...[
                          const Divider(height: AppSpacing.xl),
                          Row(
                            children: [
                              Icon(
                                Icons.access_time_rounded,
                                color: theme.colorScheme.primary,
                                size: 20,
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: Text(
                                  whenText,
                                  style: theme.textTheme.titleSmall,
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (format.isNotEmpty) ...[
                          const Divider(height: AppSpacing.xl),
                          Row(
                            children: [
                              Icon(
                                Icons.videocam_outlined,
                                color: theme.colorScheme.primary,
                                size: 20,
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: Text(
                                  format,
                                  style: theme.textTheme.bodyMedium,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  AppButton.primary(
                    label: 'Join call',
                    icon: Icons.video_call_rounded,
                    onPressed: () {
                      Navigator.pop(sheetCtx);
                      widget.onViewMessages();
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppButton.secondary(
                    label: 'Message recruiter',
                    icon: Icons.chat_bubble_outline_rounded,
                    onPressed: () {
                      Navigator.pop(sheetCtx);
                      widget.onViewMessages();
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatCard({
    required BuildContext context,
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
    VoidCallback? onTap,
  }) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);

    return Expanded(
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(height: AppSpacing.sm),
            Text(value, style: theme.textTheme.headlineMedium),
            const SizedBox(height: AppSpacing.xs),
            Text(
              title,
              style: theme.textTheme.titleSmall,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: semantics.textSecondary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBroadcastSection(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Announcements'),
        const SizedBox(height: AppSpacing.md),
        ..._broadcasts.take(3).map((b) {
          final title = (b['title'] ?? 'Announcement').toString();
          final content = (b['content'] ?? b['message'] ?? '').toString();
          final date = (b['created_at'] ?? '').toString();
          final dateLabel = date.length > 10 ? date.substring(0, 10) : date;
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: AppCard(
              borderColor: semantics.warning.withValues(alpha: 0.4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: theme.textTheme.titleSmall,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (dateLabel.isNotEmpty) ...[
                        const SizedBox(width: AppSpacing.sm),
                        Text(
                          dateLabel,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: semantics.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (content.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      content,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: semantics.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}
