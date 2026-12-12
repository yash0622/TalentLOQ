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
import 'offer_details_screen.dart';

class MyOffersScreen extends StatefulWidget {
  final bool embedInTab;

  const MyOffersScreen({
    super.key,
    this.embedInTab = false,
  });

  @override
  State<MyOffersScreen> createState() => _MyOffersScreenState();
}

class _MyOffersScreenState extends State<MyOffersScreen> {
  final DriveService _driveService = DriveService();
  late final PagingController<Map<String, dynamic>> _pagingController;

  @override
  void initState() {
    super.initState();
    ApplicationVisibilityState.instance.addListener(_onApplicationRecorded);
    _pagingController = PagingController<Map<String, dynamic>>(
      fetchPage: (page, limit) async {
        final res =
            await _driveService.getMyApplicationsPaginated(page: page, limit: limit);
        final offersOnly = res.items.where((item) {
          final st = item['status'] as Map? ?? {};
          final outcome =
              (st['final_outcome'] ?? 'in_progress').toString().toLowerCase();
          return outcome == 'selected' ||
              outcome == 'offered' ||
              outcome == 'hired' ||
              outcome == 'accepted';
        }).toList();
        return PaginatedResponse<Map<String, dynamic>>(
          items: offersOnly,
          page: res.page,
          limit: res.limit,
          totalCount: offersOnly.length,
          hasMore: res.hasMore,
        );
      },
    );
  }

  void _onApplicationRecorded() {
    if (mounted) _pagingController.refresh();
  }

  void _openOfferDetails(
    Map<String, dynamic> item,
    Map<String, dynamic> drive,
    Map<String, dynamic> st,
  ) {
    final offerDetails =
        Map<String, dynamic>.from(item['offer_details'] as Map? ?? {});
    final studentId = (item['student_id'] ?? '').toString();
    final candidateName = (item['student_name'] ?? 'Candidate').toString();

    AppRoute.push(
      context,
      OfferDetailsScreen(
        drive: drive,
        status: st,
        offerDetails: offerDetails,
        studentId: studentId,
        candidateName: candidateName,
        isRecruiter: false,
        onOfferActionCompleted: () {
          if (mounted) _pagingController.refresh();
        },
      ),
    ).then((_) {
      if (mounted) _pagingController.refresh();
    });
  }

  @override
  void dispose() {
    _pagingController.dispose();
    ApplicationVisibilityState.instance.removeListener(_onApplicationRecorded);
    super.dispose();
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
          return ValueKey('offer_${drive['drive_id'] ?? item.hashCode}');
        },
        skeletonBuilder: (_, _) => const DriveCardSkeleton(),
        emptyWidget: const EmptyState(
          icon: Icons.stars_rounded,
          message: 'No offers yet',
          subtitle: 'Offers from hiring drives appear here once released.',
        ),
        itemBuilder: (context, item, index) {
          final drive = Map<String, dynamic>.from(item['drive'] as Map? ?? {});
          final st = Map<String, dynamic>.from(item['status'] as Map? ?? {});

          final finalOutcome =
              (st['final_outcome'] ?? 'in_progress').toString().toLowerCase();
          final companyName = (drive['company_name'] ?? 'Company').toString();
          final driveTitle =
              (drive['drive_title'] ?? drive['interview_job'] ?? 'Role').toString();
          final driveId =
              (drive['drive_id'] ?? drive['listing_id'] ?? '').toString();
          final ctcMin = drive['ctc_min'] ?? 6.0;
          final ctcMax = drive['ctc_max'] ?? 12.0;
          final empType = (drive['employment_type'] ?? 'full_time')
              .toString()
              .replaceAll('_', ' ');

          return AppCard(
            onTap: driveId.isNotEmpty
                ? () => _openOfferDetails(item, drive, st)
                : null,
            borderColor: semantics.success.withValues(alpha: 0.45),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppStatusBadge(
                  label: finalOutcome == 'accepted'
                      ? 'Offer accepted'
                      : 'Offer received',
                  foregroundColor: semantics.success,
                  backgroundColor: semantics.successBg,
                  icon: Icons.stars_rounded,
                ),
                const SizedBox(height: AppSpacing.md),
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
                    Icon(
                      Icons.chevron_right_rounded,
                      color: theme.colorScheme.outline,
                      size: 20,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Icon(Icons.payments_rounded, size: 16, color: semantics.success),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'CTC: ₹${(ctcMin is num && ctcMin % 1 == 0) ? ctcMin.toInt() : ctcMin} - ₹${(ctcMax is num && ctcMax % 1 == 0) ? ctcMax.toInt() : ctcMax} LPA • $empType',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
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
      title: 'Offers',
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
