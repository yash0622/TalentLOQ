import 'package:flutter/material.dart';
import '../../controllers/paging_controller.dart';
import '../../core/navigation/app_route.dart';
import '../../services/application_visibility_state.dart';
import '../../services/drive_service.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/paginated_list_view.dart';
import '../../widgets/skeleton_widgets.dart';
import '../jobs/company_detail_screen.dart';

class MyApplicationsScreen extends StatefulWidget {
  final bool embedInTab;

  const MyApplicationsScreen({
    super.key,
    this.embedInTab = false,
  });

  @override
  State<MyApplicationsScreen> createState() => _MyApplicationsScreenState();
}

class _MyApplicationsScreenState extends State<MyApplicationsScreen> {
  final DriveService _driveService = DriveService();
  late final PagingController<Map<String, dynamic>> _pagingController;

  @override
  void initState() {
    super.initState();
    ApplicationVisibilityState.instance.addListener(_onApplicationRecorded);
    _pagingController = PagingController<Map<String, dynamic>>(
      fetchPage: (page, limit) =>
          _driveService.getMyApplicationsPaginated(page: page, limit: limit),
    );
  }

  void _onApplicationRecorded() {
    if (mounted) _pagingController.refresh();
  }

  @override
  void dispose() {
    _pagingController.dispose();
    ApplicationVisibilityState.instance.removeListener(_onApplicationRecorded);
    super.dispose();
  }

  String _formatOutcome(String raw) {
    switch (raw.toLowerCase()) {
      case 'selected':
        return 'Selected';
      case 'rejected':
        return 'Not selected';
      case 'offered':
        return 'Offered';
      case 'accepted':
        return 'Accepted';
      default:
        return 'In progress';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);

    final body = RefreshIndicator(
      onRefresh: () => _pagingController.refresh(),
      child: PaginatedListView<Map<String, dynamic>>(
        controller: _pagingController,
        itemKey: (item) {
          final drive = item['drive'] as Map<String, dynamic>? ?? {};
          return ValueKey(drive['drive_id'] ?? item.hashCode);
        },
        skeletonBuilder: (_, _) => const DriveCardSkeleton(),
        emptyWidget: const EmptyState(
          icon: Icons.assignment_turned_in_outlined,
          message: 'No active applications',
          subtitle: 'Apply to a placement drive under Drives to track progress here.',
        ),
        itemBuilder: (context, item, index) {
          final drive = Map<String, dynamic>.from(item['drive'] as Map? ?? {});
          final st = Map<String, dynamic>.from(item['status'] as Map? ?? {});

          final companyName = (drive['company_name'] ?? 'Company').toString();
          final driveTitle =
              (drive['drive_title'] ?? drive['interview_job'] ?? 'Placement drive')
                  .toString();
          final driveId =
              (drive['drive_id'] ?? drive['listing_id'] ?? '').toString();
          final currentRound = (st['current_round'] as num?)?.toInt() ?? 0;
          final finalOutcome =
              (st['final_outcome'] ?? 'in_progress').toString().toLowerCase();
          final selectionRounds = (drive['selection_process'] as List?) ??
              const [
                {'round_number': 1, 'round_name': 'Aptitude'},
                {'round_number': 2, 'round_name': 'Technical'},
                {'round_number': 3, 'round_name': 'HR'},
              ];

          final isSelected = finalOutcome == 'selected' ||
              finalOutcome == 'offered' ||
              finalOutcome == 'accepted';
          final isRejected = finalOutcome == 'rejected';
          final badgeFg = isSelected
              ? semantics.success
              : (isRejected ? semantics.error : theme.colorScheme.primary);
          final badgeBg = isSelected
              ? semantics.successBg
              : (isRejected
                  ? semantics.errorBg
                  : theme.colorScheme.primary.withValues(alpha: 0.12));

          return AppCard(
            onTap: driveId.isNotEmpty
                ? () => AppRoute.push(
                      context,
                      CompanyDetailScreen(
                        listingId: driveId,
                        initialData: drive,
                      ),
                    )
                : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
                      ),
                      child: Icon(
                        Icons.business_rounded,
                        color: theme.colorScheme.primary,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            companyName,
                            style: theme.textTheme.titleMedium,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            driveTitle,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    AppStatusBadge(
                      label: _formatOutcome(finalOutcome),
                      foregroundColor: badgeFg,
                      backgroundColor: badgeBg,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Text('Selection rounds', style: theme.textTheme.labelMedium),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: List.generate(selectionRounds.length, (i) {
                    final rName =
                        (selectionRounds[i] as Map)['round_name'] ?? 'Round ${i + 1}';
                    final isPassedRound = (i + 1) <= currentRound;
                    final isCurrentRound =
                        (i + 1) == (currentRound + 1) &&
                            finalOutcome == 'in_progress';

                    final fg = isPassedRound
                        ? semantics.success
                        : (isCurrentRound
                            ? theme.colorScheme.primary
                            : semantics.textSecondary);
                    final bg = isPassedRound
                        ? semantics.successBg
                        : (isCurrentRound
                            ? theme.colorScheme.primary.withValues(alpha: 0.12)
                            : theme.colorScheme.surfaceContainerLow);

                    return AppStatusBadge(
                      label: '${i + 1}. $rName',
                      foregroundColor: fg,
                      backgroundColor: bg,
                      icon: isPassedRound
                          ? Icons.check_circle_rounded
                          : (isCurrentRound
                              ? Icons.play_circle_fill_rounded
                              : Icons.radio_button_unchecked_rounded),
                    );
                  }),
                ),
              ],
            ),
          );
        },
      ),
    );

    if (widget.embedInTab) {
      return body;
    }

    return AppScreenScaffold(
      title: 'Applications',
      useHorizontalPadding: false,
      actions: [
        IconButton(
          icon: const Icon(Icons.refresh_rounded),
          onPressed: () => _pagingController.refresh(),
          tooltip: 'Refresh',
        ),
      ],
      body: body,
    );
  }
}
