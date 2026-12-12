import 'dart:async';
import 'package:flutter/material.dart';
import '../../controllers/paging_controller.dart';
import '../../core/motion/app_motion.dart';
import '../../core/navigation/app_route.dart';
import '../../services/application_visibility_state.dart';
import '../../services/drive_service.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/paginated_list_view.dart';
import '../../widgets/skeleton_widgets.dart';
import 'company_detail_screen.dart';

class OpportunitiesScreen extends StatefulWidget {
  final double? studentCgpa;
  final bool hasResume;
  final VoidCallback? onNavigateToProfile;
  final bool embedInTab;
  final String initialFilterMode;

  const OpportunitiesScreen({
    super.key,
    this.studentCgpa,
    this.hasResume = true,
    this.onNavigateToProfile,
    this.embedInTab = false,
    this.initialFilterMode = 'all',
  });

  @override
  State<OpportunitiesScreen> createState() => _OpportunitiesScreenState();
}

class _OpportunitiesScreenState extends State<OpportunitiesScreen>
    with AutomaticKeepAliveClientMixin {
  final DriveService _driveService = DriveService();
  final TextEditingController _searchController = TextEditingController();
  late final PagingController<Map<String, dynamic>> _pagingController;

  String _searchQuery = '';
  late String _filterMode;
  Timer? _searchDebounce;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _filterMode = widget.initialFilterMode;
    ApplicationVisibilityState.instance.addListener(_onApplicationRecorded);
    _initPagingController();
    _searchController.addListener(_onSearchChanged);
    _driveService.getMyApplicationsPaginated(page: 1, limit: 100);
  }

  void _initPagingController() {
    _pagingController = PagingController<Map<String, dynamic>>(
      fetchPage: (page, limit) => _filterMode == 'matched'
          ? _driveService.getRecommendedDrivesPaginated(
              page: page,
              limit: limit,
            )
          : _driveService.getPublishedDrivesPaginated(page: page, limit: limit),
    );
  }

  @override
  void didUpdateWidget(covariant OpportunitiesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialFilterMode != widget.initialFilterMode) {
      final oldController = _pagingController;
      setState(() {
        _filterMode = widget.initialFilterMode;
        _initPagingController();
      });
      oldController.dispose();
    }
  }

  void _onApplicationRecorded() {
    if (mounted) {
      _pagingController.refresh();
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _pagingController.dispose();
    ApplicationVisibilityState.instance.removeListener(_onApplicationRecorded);
    super.dispose();
  }

  void _onSearchChanged() {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(AppMotion.searchDebounce, () {
      if (!mounted) return;
      final next = _searchController.text.trim().toLowerCase();
      if (next != _searchQuery) {
        setState(() => _searchQuery = next);
      }
    });
  }

  bool _matchesSearch(Map<String, dynamic> item) {
    if (_searchQuery.isEmpty) return true;
    final name = (item['company_name'] ?? '').toString().toLowerCase();
    final title = (item['drive_title'] ?? item['interview_job'] ?? '')
        .toString()
        .toLowerCase();
    final desc = (item['description'] ?? '').toString().toLowerCase();
    return name.contains(_searchQuery) ||
        title.contains(_searchQuery) ||
        desc.contains(_searchQuery);
  }

  Future<void> _openDetail(Map<String, dynamic> item) async {
    await AppRoute.push(
      context,
      CompanyDetailScreen(
        listingId: (item['listing_id'] ?? item['drive_id'] ?? '').toString(),
        initialData: item,
        studentCgpa: widget.studentCgpa,
        hasResume: widget.hasResume,
        onNavigateToProfile: widget.onNavigateToProfile,
      ),
    );
    if (mounted) {
      _pagingController.refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);
    final hPad = AppSpacing.horizontal(context);

    final body = RefreshIndicator(
      onRefresh: () => _pagingController.refresh(),
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              hPad,
              AppSpacing.lg,
              hPad,
              AppSpacing.sm,
            ),
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: _searchController,
              builder: (_, val, _) => TextField(
                controller: _searchController,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: _filterMode == 'matched'
                      ? 'Search matched drives'
                      : 'Search by company, role, or skill',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: val.text.isNotEmpty
                      ? IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.clear_rounded),
                          onPressed: () {
                            _searchController.clear();
                            _onSearchChanged();
                          },
                        )
                      : null,
                ),
              ),
            ),
          ),
          Expanded(
            child: AnimatedBuilder(
              animation: _pagingController,
              builder: (context, _) {
                final loadedItems = _pagingController.items;
                final noLocalMatch =
                    _searchQuery.isNotEmpty &&
                    !_pagingController.isLoading &&
                    loadedItems.isNotEmpty &&
                    !loadedItems.any(_matchesSearch);

                if (noLocalMatch) {
                  return EmptyState(
                    icon: Icons.search_off_rounded,
                    message: 'No matching drives',
                    subtitle: 'Try a different company, role, or skill.',
                    actionLabel: 'Clear search',
                    onAction: () {
                      _searchController.clear();
                      _onSearchChanged();
                    },
                  );
                }

                return PaginatedListView<Map<String, dynamic>>(
                  controller: _pagingController,
                  itemKey: (item) => ValueKey(
                    item['drive_id'] ?? item['listing_id'] ?? item.hashCode,
                  ),
                  skeletonBuilder: (_, _) => const DriveCardSkeleton(),
                  emptyWidget: EmptyState(
                    icon: Icons.campaign_outlined,
                    message: _filterMode == 'matched'
                        ? 'No matched drives yet'
                        : 'No placement drives yet',
                    subtitle: _filterMode == 'matched'
                        ? 'Upload your resume with skills to see drives tailored to your profile.'
                        : 'Active placement drives will appear here when published.',
                  ),
                  itemBuilder: (context, item, index) {
                    if (!_matchesSearch(item)) {
                      return const SizedBox.shrink();
                    }

                    final companyName = (item['company_name'] ?? 'Company')
                        .toString();
                    final driveTitle =
                        (item['drive_title'] ??
                                item['interview_job'] ??
                                'Placement role')
                            .toString();
                    final empType = (item['employment_type'] ?? 'Full-time')
                        .toString()
                        .replaceAll('_', ' ')
                        .trim();
                    final ctcMin = item['ctc_min'] ?? 6.0;
                    final ctcMax = item['ctc_max'] ?? 12.0;
                    final isEligible = item['is_eligible'] ?? true;
                    final snippet = (item['description'] ?? '').toString();
                    final heroId =
                        (item['listing_id'] ?? item['drive_id'] ?? companyName)
                            .toString();

                    return RepaintBoundary(
                      child: AppCard(
                        onTap: () => _openDetail(item),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                HeroMode(
                                  enabled: !AppMotion.reduceMotion(context),
                                  child: Hero(
                                    tag: 'drive-logo-$heroId',
                                    child: Container(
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
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        companyName,
                                        style: theme.textTheme.titleMedium,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        driveTitle,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(color: scheme.primary),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                AppStatusBadge(
                                  label: isEligible
                                      ? 'Eligible'
                                      : 'Not eligible',
                                  foregroundColor: isEligible
                                      ? semantics.success
                                      : semantics.warning,
                                  backgroundColor: isEligible
                                      ? semantics.successBg
                                      : semantics.warningBg,
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Row(
                              children: [
                                Icon(
                                  Icons.school_rounded,
                                  size: 16,
                                  color: scheme.primary,
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                Expanded(
                                  child: Text(
                                    'Min CGPA ${item['min_cgpa'] ?? item['cgpa_criteria'] ?? 6.0} • ${(item['eligible_courses'] as List?)?.join(', ') ?? 'All courses'}',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: semantics.textSecondary,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            if (item['match_summary'] != null &&
                                item['match_summary']
                                    .toString()
                                    .isNotEmpty) ...[
                              const SizedBox(height: AppSpacing.sm),
                              AppStatusBadge(
                                icon: Icons.auto_awesome_rounded,
                                label: item['match_summary'].toString(),
                                foregroundColor: semantics.success,
                                backgroundColor: semantics.successBg,
                              ),
                            ],
                            if (snippet.isNotEmpty) ...[
                              const SizedBox(height: AppSpacing.md),
                              Text(
                                snippet,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: semantics.textSecondary,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                            const SizedBox(height: AppSpacing.md),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '₹${(ctcMin is num && ctcMin % 1 == 0) ? ctcMin.toInt() : ctcMin} - ₹${(ctcMax is num && ctcMax % 1 == 0) ? ctcMax.toInt() : ctcMax} LPA • $empType',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: semantics.textSecondary,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Text(
                                  'View',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    color: scheme.primary,
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 16,
                                  color: scheme.primary,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );

    if (widget.embedInTab) {
      return body;
    }

    return AppScreenScaffold(
      title: 'Drives',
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
