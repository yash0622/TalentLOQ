import 'package:flutter/material.dart';
import '../../core/motion/app_motion.dart';
import '../../core/navigation/app_route.dart';
import '../../services/recruiter_service.dart';
import '../../theme/app_colors.dart';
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
  String? _publishingId;
  List<dynamic> _listings = [];

  @override
  void initState() {
    super.initState();
    _fetchListings();
  }

  Future<void> _fetchListings() async {
    if (mounted) setState(() => _isLoading = true);
    final results = await _recruiterService.getRecruiterListings();
    if (!mounted) return;
    setState(() {
      _listings = results;
      _isLoading = false;
    });
  }

  Future<void> _publishListing(String listingId) async {
    setState(() => _publishingId = listingId);
    final success = await _recruiterService.publishCompanyListing(listingId);
    if (!mounted) return;
    setState(() => _publishingId = null);
    if (success) {
      AppToast.show(context, 'Company listing published!', isSuccess: true);
      _fetchListings();
    } else {
      AppToast.show(context, 'Could not publish listing.', isError: true);
    }
  }

  void _openForm({Map<String, dynamic>? listing}) {
    AppRoute.push(
      context,
      AddCompanyForm(
        initialListing: listing,
        onSuccess: _fetchListings,
      ),
    );
  }

  void _openApplicants(Map<String, dynamic> item) {
    final listingId = (item['listing_id'] ?? item['drive_id'] ?? '').toString();
    final companyName = (item['company_name'] ?? 'Company').toString();
    final interviewJob = (item['interview_job'] ?? item['drive_title'] ?? 'Role').toString();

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
    final driveTitle = (item['drive_title'] ?? item['interview_job'] ?? 'Role').toString();
    final reqSkills = List<String>.from(item['extracted_required_skills'] ?? item['required_skills'] ?? []);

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
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Post Listings'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _fetchListings,
            tooltip: 'Refresh',
          ),
          if (widget.onOpenDrawer != null)
            IconButton(
              tooltip: 'Settings & Menu',
              icon: const Icon(Icons.menu_rounded, size: 24),
              onPressed: widget.onOpenDrawer,
            ),
          const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: Container(
        margin: const EdgeInsets.only(bottom: 72),
        child: FloatingActionButton.extended(
          onPressed: () => _openForm(),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Post New Listing'),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _fetchListings,
        child: AppAnimatedSwitcher(
          duration: AppMotion.quick,
          child: _isLoading
              ? ListView.builder(
                  key: const ValueKey('listings-loading'),
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                itemCount: 4,
                itemBuilder: (_, index) => const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: DriveCardSkeleton(),
                ),
              )
            : _listings.isEmpty
                ? Center(
                    key: const ValueKey('listings-empty'),
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.business_center_outlined, size: 54, color: AppColors.lightTextSecondary),
                          const SizedBox(height: 12),
                          const Text(
                            'No Company Listings Found',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Tap the button below to post your first company placement listing.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, color: AppColors.lightTextSecondary),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton.icon(
                            onPressed: () => _openForm(),
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: const Text('Post Company Listing'),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    key: const ValueKey('listings-list'),
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                    itemCount: _listings.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final item = Map<String, dynamic>.from(_listings[index] as Map);
                      final statusStr = (item['status'] ?? 'draft').toString().toLowerCase();
                      final isPublished = statusStr == 'published';
                      final totalApps = item['applicant_count'] ?? 0;
                      final eligibleApps = item['eligible_applicant_count'] ?? totalApps;

                      return Card(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(
                            color: isDark ? AppColors.darkOutlineVariant : AppColors.lightOutlineVariant,
                          ),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => _openForm(listing: item),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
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
                                            item['company_name'] ?? 'Company Name',
                                            style: theme.textTheme.titleMedium?.copyWith(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 16,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            item['interview_job'] ?? item['drive_title'] ?? 'Role Title',
                                            style: theme.textTheme.bodyMedium?.copyWith(
                                              color: isDark ? AppColors.darkPrimary : AppColors.lightPrimary,
                                              fontWeight: FontWeight.w600,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),

                                    // Status Badge and Edit Action
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: isPublished
                                                ? AppColors.successLightBg
                                                : AppColors.warning.withValues(alpha: 0.15),
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          child: Text(
                                            statusStr.toUpperCase(),
                                            style: TextStyle(
                                              color: isPublished ? AppColors.success : AppColors.warning,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 10,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        IconButton(
                                          padding: EdgeInsets.zero,
                                          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                                          icon: Icon(
                                            Icons.edit_outlined,
                                            size: 18,
                                            color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                                          ),
                                          onPressed: () => _openForm(listing: item),
                                          tooltip: 'Edit Listing',
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),

                                // Applicant Counts Row
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: AppColors.primaryLightBg,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Icons.people_rounded, size: 14, color: AppColors.lightPrimary),
                                          const SizedBox(width: 4),
                                          Text('Applicants: $totalApps', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.lightPrimary)),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: AppColors.successLightBg,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Icons.check_circle_rounded, size: 14, color: AppColors.success),
                                          const SizedBox(width: 4),
                                          Text('Eligible: $eligibleApps', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.success)),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                const Divider(height: 1),
                                const SizedBox(height: 10),

                                // Action Buttons
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        onPressed: () => _openMatchingStudents(item),
                                        style: OutlinedButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                                        ),
                                        icon: const Icon(Icons.person_search_rounded, size: 16),
                                        label: const Text(
                                          'Matching',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontSize: 12.5),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        onPressed: () => _openApplicants(item),
                                        style: OutlinedButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                                        ),
                                        icon: const Icon(Icons.how_to_reg_rounded, size: 16),
                                        label: const Text(
                                          'Applicants',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontSize: 12.5),
                                        ),
                                      ),
                                    ),
                                      if (!isPublished) ...[
                                        const SizedBox(width: 8),
                                        Builder(
                                          builder: (_) {
                                            final id = (item['listing_id'] ?? item['drive_id']).toString();
                                            final isPub = _publishingId == id;
                                            return AppScaleOnTap(
                                              enableHaptics: true,
                                              onTap: isPub ? null : () => _publishListing(id),
                                              child: ElevatedButton.icon(
                                                onPressed: isPub ? null : () => _publishListing(id),
                                                style: ElevatedButton.styleFrom(
                                                  minimumSize: const Size(86, 44),
                                                  backgroundColor: AppColors.success,
                                                  foregroundColor: Colors.white,
                                                  padding: const EdgeInsets.symmetric(horizontal: 12),
                                                ),
                                                icon: isPub
                                                    ? const SizedBox.shrink()
                                                    : const Icon(Icons.send_rounded, size: 14),
                                                label: AppLoadingSwitcher(
                                                  isLoading: isPub,
                                                  spinnerSize: 16,
                                                  child: const Text('Publish', style: TextStyle(fontSize: 12)),
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
        ),
      ),
    );
  }
}
