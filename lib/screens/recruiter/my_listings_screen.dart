import 'package:flutter/material.dart';
import '../../core/motion/app_motion.dart';
import '../../core/navigation/app_route.dart';
import '../../services/recruiter_service.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/skeleton_widgets.dart';
import 'add_company_form.dart';
import 'applicants_screen.dart';
import 'matching_students_screen.dart';

class MyListingsScreen extends StatefulWidget {
  final VoidCallback? onOpenDrawer;
  const MyListingsScreen({super.key, this.onOpenDrawer});

  @override
  State<MyListingsScreen> createState() => _MyListingsScreenState();
}

class _MyListingsScreenState extends State<MyListingsScreen> {
  final RecruiterService _recruiterService = RecruiterService();
  bool _isLoading = true;
  String? _loadError;
  String? _publishingId;
  List<dynamic> _listings = [];

  @override
  void initState() {
    super.initState();
    _fetchListings();
  }

  Future<void> _fetchListings() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _loadError = null;
      });
    }
    try {
      final results = await _recruiterService.getRecruiterListings();
      if (!mounted) return;
      setState(() {
        _listings = results;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError =
            'Could not load listings. Check your connection and try again.';
      });
    }
  }

  Future<void> _publishListing(String listingId) async {
    setState(() => _publishingId = listingId);
    final success = await _recruiterService.publishCompanyListing(listingId);
    if (!mounted) return;
    setState(() => _publishingId = null);
    if (success) {
      AppToast.show(context, 'Listing published.', isSuccess: true);
      _fetchListings();
    } else {
      AppToast.show(context, 'Could not publish listing.', isError: true);
    }
  }

  void _openForm({Map<String, dynamic>? listing}) {
    AppRoute.push(
      context,
      AddCompanyForm(initialListing: listing, onSuccess: _fetchListings),
    );
  }

  void _openApplicants(Map<String, dynamic> item) {
    final listingId = (item['listing_id'] ?? item['drive_id'] ?? '').toString();
    final companyName = (item['company_name'] ?? 'Company').toString();
    final interviewJob =
        (item['interview_job'] ?? item['drive_title'] ?? 'Role').toString();

    AppRoute.push(
      context,
      ApplicantsScreen(
        listingId: listingId,
        companyName: companyName,
        interviewJob: interviewJob,
      ),
    );
  }

  void _openMatchingStudents(Map<String, dynamic> item) {
    final driveId = (item['drive_id'] ?? item['listing_id'] ?? '').toString();
    final companyName = (item['company_name'] ?? 'Company').toString();
    final driveTitle = (item['drive_title'] ?? item['interview_job'] ?? 'Role')
        .toString();
    final reqSkills = List<String>.from(
      item['extracted_required_skills'] ?? item['required_skills'] ?? [],
    );

    AppRoute.push(
      context,
      MatchingStudentsScreen(
        driveId: driveId,
        companyName: companyName,
        driveTitle: driveTitle,
        requiredSkills: reqSkills,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);
    final hPad = AppSpacing.horizontal(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Listings'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _fetchListings,
            tooltip: 'Refresh',
          ),
          if (widget.onOpenDrawer != null)
            IconButton(
              tooltip: 'Menu',
              icon: const Icon(Icons.menu_rounded),
              onPressed: widget.onOpenDrawer,
            ),
        ],
      ),
      floatingActionButton: Padding(
        padding: EdgeInsets.only(bottom: widget.onOpenDrawer != null ? 72 : 0),
        child: FloatingActionButton.extended(
          onPressed: () => _openForm(),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Post drive'),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _fetchListings,
        child: AppAnimatedSwitcher(
          duration: AppMotion.quick,
          child: _isLoading
              ? ListView.builder(
                  key: const ValueKey('listings-loading'),
                  padding: EdgeInsets.fromLTRB(
                    hPad,
                    AppSpacing.lg,
                    hPad,
                    AppSpacing.dockClearance,
                  ),
                  itemCount: 4,
                  itemBuilder: (_, _) => const Padding(
                    padding: EdgeInsets.only(bottom: AppSpacing.md),
                    child: DriveCardSkeleton(),
                  ),
                )
              : _loadError != null && _listings.isEmpty
              ? ErrorState(
                  key: const ValueKey('listings-error'),
                  message: _loadError!,
                  onRetry: _fetchListings,
                )
              : _listings.isEmpty
              ? SingleChildScrollView(
                  key: const ValueKey('listings-empty'),
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: SizedBox(
                    height: MediaQuery.sizeOf(context).height * 0.65,
                    child: EmptyState(
                      icon: Icons.business_center_outlined,
                      message: 'No listings yet',
                      subtitle:
                          'Create a placement drive to start receiving applications.',
                      actionLabel: 'Post drive',
                      onAction: () => _openForm(),
                    ),
                  ),
                )
              : ListView.separated(
                  key: const ValueKey('listings-list'),
                  padding: EdgeInsets.fromLTRB(
                    hPad,
                    AppSpacing.lg,
                    hPad,
                    AppSpacing.dockClearance,
                  ),
                  itemCount: _listings.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.md),
                  itemBuilder: (context, index) {
                    final item = Map<String, dynamic>.from(
                      _listings[index] as Map,
                    );
                    final statusStr = (item['status'] ?? 'draft')
                        .toString()
                        .toLowerCase();
                    final isPublished = statusStr == 'published';
                    final totalApps = item['applicant_count'] ?? 0;
                    final eligibleApps =
                        item['eligible_applicant_count'] ?? totalApps;
                    final listingId =
                        (item['listing_id'] ?? item['drive_id'] ?? '')
                            .toString();
                    final isPub = _publishingId == listingId;

                    return AppCard(
                      onTap: () => _openForm(listing: item),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      (item['company_name'] ?? 'Company')
                                          .toString(),
                                      style: theme.textTheme.titleMedium,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      (item['interview_job'] ??
                                              item['drive_title'] ??
                                              'Role')
                                          .toString(),
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(color: scheme.primary),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              AppStatusBadge(
                                label: isPublished ? 'Published' : 'Draft',
                                foregroundColor: isPublished
                                    ? semantics.success
                                    : semantics.warning,
                                backgroundColor: isPublished
                                    ? semantics.successBg
                                    : semantics.warningBg,
                              ),
                              IconButton(
                                icon: Icon(
                                  Icons.edit_outlined,
                                  size: 20,
                                  color: semantics.textSecondary,
                                ),
                                onPressed: () => _openForm(listing: item),
                                tooltip: 'Edit listing',
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.sm,
                            children: [
                              AppStatusBadge(
                                icon: Icons.people_rounded,
                                label: '$totalApps applicants',
                                foregroundColor: scheme.primary,
                                backgroundColor: scheme.primaryContainer,
                              ),
                              AppStatusBadge(
                                icon: Icons.check_circle_rounded,
                                label: '$eligibleApps eligible',
                                foregroundColor: semantics.success,
                                backgroundColor: semantics.successBg,
                              ),
                            ],
                          ),
                          const Divider(height: AppSpacing.xl),
                          Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.sm,
                            children: [
                              AppButton.secondary(
                                label: 'Matched',
                                icon: Icons.person_search_rounded,
                                expanded: false,
                                onPressed: () => _openMatchingStudents(item),
                              ),
                              AppButton.secondary(
                                label: 'Applicants',
                                icon: Icons.how_to_reg_rounded,
                                expanded: false,
                                onPressed: () => _openApplicants(item),
                              ),
                              if (!isPublished)
                                AppButton.primary(
                                  label: 'Publish',
                                  icon: Icons.send_rounded,
                                  expanded: false,
                                  isLoading: isPub,
                                  backgroundColor: semantics.success,
                                  onPressed: isPub
                                      ? null
                                      : () => _publishListing(listingId),
                                ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}
