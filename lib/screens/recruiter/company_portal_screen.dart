import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/navigation/app_route.dart';
import '../../mock_data/mock_data.dart';
import '../../models/models.dart';
import '../../services/interview_service.dart';
import '../../services/recruiter_service.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/recruiter_ai_insight_modal.dart';
import '../../widgets/skeleton_widgets.dart';
import 'applicants_screen.dart';
import 'candidate_detail_screen.dart';
import 'matching_students_screen.dart';
import 'offer_setup_modal.dart';

class CompanyPortalScreen extends StatefulWidget {
  final Function(Candidate) onSelectCandidate;
  final VoidCallback onScheduleInterview;

  const CompanyPortalScreen({
    super.key,
    required this.onSelectCandidate,
    required this.onScheduleInterview,
  });

  @override
  State<CompanyPortalScreen> createState() => _CompanyPortalScreenState();
}

class _CompanyPortalScreenState extends State<CompanyPortalScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final RecruiterService _recruiterService = RecruiterService();

  bool _isLoadingListings = true;
  String? _listingsError;
  List<dynamic> _realListings = [];

  bool _isLoadingBroadcasts = true;
  String? _broadcastsError;
  List<Map<String, dynamic>> _broadcasts = [];

  bool _isLoadingValidation = true;
  String? _validationError;
  List<Map<String, dynamic>> _validationApplicants = [];
  List<Map<String, dynamic>> _allValidationApplicants = [];
  String _selectedValidationFilter = 'all';

  bool _isLoadingInterviews = true;
  String? _interviewsError;
  List<Map<String, dynamic>> _scheduledInterviews = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _tabController.addListener(_handleTabChange);
    _fetchListings(showLoader: false);
    _fetchBroadcasts(showLoader: false);
    _fetchValidationApplicants(showLoader: false);
    _fetchScheduledInterviews(showLoader: false);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _handleTabChange() {
    if (_tabController.indexIsChanging) return;
    if (_tabController.index == 1) {
      _fetchValidationApplicants();
    } else if (_tabController.index == 2) {
      _fetchScheduledInterviews();
    } else if (_tabController.index == 3) {
      _fetchBroadcasts();
    }
  }

  Future<void> _fetchListings({bool showLoader = true}) async {
    if (showLoader && mounted) {
      setState(() {
        _isLoadingListings = true;
        _listingsError = null;
      });
    }
    try {
      final list = await _recruiterService.getRecruiterListings();
      if (mounted) {
        setState(() {
          _realListings = list;
          _isLoadingListings = false;
          _listingsError = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoadingListings = false;
          _listingsError = 'Could not load listings. Please try again.';
        });
      }
    }
  }

  Future<void> _fetchBroadcasts({bool showLoader = true}) async {
    if (showLoader && mounted) {
      setState(() {
        _isLoadingBroadcasts = true;
        _broadcastsError = null;
      });
    }
    try {
      final list = await _recruiterService.getAnnouncements();
      if (mounted) {
        setState(() {
          _broadcasts = list;
          _isLoadingBroadcasts = false;
          _broadcastsError = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoadingBroadcasts = false;
          _broadcastsError = 'Could not load announcements.';
        });
      }
    }
  }

  List<Map<String, dynamic>> _filterValidationList(
    List<Map<String, dynamic>> source,
    String filter,
  ) {
    if (filter == 'all') return source;
    return source.where((a) {
      final s = (a['validation_status'] ?? 'pending').toString().toLowerCase();
      if (filter == 'pending') return s == 'pending' || s == 'null' || s.isEmpty;
      return s == filter.toLowerCase();
    }).toList();
  }

  Candidate _applicantToCandidate(Map<String, dynamic> item) {
    final name = (item['name'] ?? item['candidate_name'] ?? 'Candidate')
        .toString();
    final role = (item['drive_title'] ?? item['position'] ?? 'Candidate')
        .toString();
    final studentId = (item['student_id'] ?? item['id'] ?? item['app_id'] ?? '')
        .toString();
    final cgpaVal =
        double.tryParse((item['cgpa'] ?? item['CGPA'] ?? 0.0).toString()) ??
        0.0;
    final matchVal =
        double.tryParse((item['match_score'] ?? 90).toString()) ?? 90.0;
    final skillsList = List<String>.from(item['skills'] ?? const []);
    final resume = (item['resume_link'] ?? '').toString();
    final ugUrl = (item['ug_marksheet_url'] ?? item['ug_document_url'])
        ?.toString();

    return Candidate(
      id: studentId,
      name: name,
      roleTitle: role,
      avatarUrl: '',
      location: (item['company_name'] ?? 'Campus drive').toString(),
      experience: 'Student',
      education: (item['course'] ?? item['education'] ?? '').toString(),
      matchScore: matchVal,
      skills: skillsList,
      bio: 'Candidate for $role at ${item['company_name'] ?? 'Company'}',
      status: (item['final_outcome'] ?? item['status'] ?? 'Under review')
          .toString(),
      validationStatus: (item['validation_status'] ?? 'pending').toString(),
      cgpa: cgpaVal,
      resumeUrl: resume.isNotEmpty ? resume : null,
      ugMarksheetUrl: (ugUrl != null && ugUrl.isNotEmpty) ? ugUrl : null,
    );
  }

  Future<void> _fetchValidationApplicants({bool showLoader = true}) async {
    if (showLoader && mounted) {
      setState(() {
        _isLoadingValidation = true;
        _validationError = null;
      });
    }
    try {
      final list = await _recruiterService.getValidationApplicants();
      if (mounted) {
        setState(() {
          _allValidationApplicants = list;
          _validationApplicants = _filterValidationList(
            list,
            _selectedValidationFilter,
          );
          _isLoadingValidation = false;
          _validationError = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoadingValidation = false;
          _validationError = 'Could not load applicants.';
        });
      }
    }
  }

  Future<void> _fetchScheduledInterviews({bool showLoader = true}) async {
    if (showLoader && mounted) {
      setState(() {
        _isLoadingInterviews = true;
        _interviewsError = null;
      });
    }
    try {
      final list = await InterviewService().getMyInterviews();
      if (mounted) {
        setState(() {
          _scheduledInterviews = list;
          _isLoadingInterviews = false;
          _interviewsError = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoadingInterviews = false;
          _interviewsError = 'Could not load interviews.';
        });
      }
    }
  }

  Future<void> _setValidationStatus(String appId, String newStatus) async {
    final semantics = AppSemanticColors.of(context);
    final errorColor = Theme.of(context).colorScheme.error;

    setState(() {
      for (final a in _allValidationApplicants) {
        if ((a['app_id'] ?? a['id'] ?? '').toString() == appId) {
          a['validation_status'] = newStatus;
        }
      }
      _validationApplicants = _filterValidationList(
        _allValidationApplicants,
        _selectedValidationFilter,
      );
    });

    final ok = await _recruiterService.updateApplicationValidation(
      appId,
      newStatus,
    );
    if (ok) {
      _fetchValidationApplicants();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              newStatus == 'valid'
                  ? 'Candidate marked valid.'
                  : 'Candidate marked not valid.',
            ),
            backgroundColor: newStatus == 'valid'
                ? semantics.success
                : errorColor,
          ),
        );
      }
    } else {
      _fetchValidationApplicants();
    }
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

  String _formatCtcValue(dynamic val) {
    if (val == null) return '';
    final str = val.toString().trim();
    if (str.isEmpty) return '';
    final numVal = double.tryParse(str.replaceAll(RegExp(r'[^0-9.]'), ''));
    if (numVal != null && numVal > 0) {
      if (numVal >= 100000) {
        final lpa = numVal / 100000;
        return '₹${lpa % 1 == 0 ? lpa.toInt() : lpa.toStringAsFixed(1)} LPA';
      }
      return '₹${numVal % 1 == 0 ? numVal.toInt() : numVal.toStringAsFixed(1)} LPA';
    }
    final cleanStr = str.replaceAll('₹', '').trim();
    return cleanStr.contains('LPA') ? '₹$cleanStr' : '₹$cleanStr LPA';
  }

  void _showCompanyDetailsDialog(
    BuildContext context,
    Map<String, dynamic> item,
  ) {
    final currentItem = Map<String, dynamic>.from(item);
    final driveId = (item['drive_id'] ?? item['listing_id'] ?? '').toString();

    AppRoute.showBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (bottomSheetContext) {
        return StatefulBuilder(
          builder: (modalContext, setModalState) {
            final theme = Theme.of(bottomSheetContext);
            final scheme = theme.colorScheme;
            final semantics = AppSemanticColors.of(bottomSheetContext);

            if (driveId.isNotEmpty &&
                ((currentItem['description'] == null ||
                        currentItem['description'].toString().trim().isEmpty) ||
                    (currentItem['required_skills'] == null ||
                        (currentItem['required_skills'] as List).isEmpty))) {
              _recruiterService.getDriveDetail(driveId).then((fullDoc) {
                if (fullDoc != null && modalContext.mounted) {
                  setModalState(() => currentItem.addAll(fullDoc));
                }
              });
            }

            final companyName =
                (currentItem['company_name'] ??
                        currentItem['company'] ??
                        'Company')
                    .toString();
            final jobTitle =
                (currentItem['interview_job'] ??
                        currentItem['drive_title'] ??
                        currentItem['title'] ??
                        'Placement role')
                    .toString();
            final companyEmail =
                (currentItem['company_email'] ?? 'Not specified').toString();
            final location =
                (currentItem['location'] ??
                        currentItem['interview_venue'] ??
                        'On campus')
                    .toString();
            final minCgpa =
                (currentItem['cgpa_criteria'] ??
                        currentItem['min_cgpa'] ??
                        'None')
                    .toString();
            final mode = (currentItem['mode'] ?? 'On campus')
                .toString()
                .replaceAll('_', ' ');
            final empType = (currentItem['employment_type'] ?? 'Full-time')
                .toString()
                .replaceAll('_', ' ');
            final rawDesc =
                (currentItem['description'] ??
                        currentItem['job_description'] ??
                        '')
                    .toString()
                    .trim();
            final description = rawDesc.isNotEmpty
                ? rawDesc
                : 'No description provided.';
            final statusStr = (currentItem['status'] ?? 'published')
                .toString()
                .toLowerCase();
            final reqsList =
                (currentItem['required_skills'] as List?)
                    ?.map((e) => e.toString())
                    .toList() ??
                [];
            final prefList =
                (currentItem['preferred_skills'] as List?)
                    ?.map((e) => e.toString())
                    .toList() ??
                [];

            final rawMin = currentItem['ctc_min'];
            final rawMax = currentItem['ctc_max'];
            final ctcMin = rawMin != null ? _formatCtcValue(rawMin) : null;
            final ctcMax = rawMax != null ? _formatCtcValue(rawMax) : null;
            final stipend = currentItem['stipend'] != null
                ? '₹${currentItem['stipend']}/mo'
                : null;
            final bond =
                (currentItem['bond_details'] ??
                        currentItem['bond_time'] ??
                        'None')
                    .toString();
            final schedule =
                (currentItem['schedule_datetime'] ??
                        currentItem['interview_datetime'] ??
                        'To be announced')
                    .toString();
            final deadline = (currentItem['registration_deadline'] ?? 'Open')
                .toString();

            return Container(
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(20),
                ),
              ),
              child: SafeArea(
                top: false,
                child: DraggableScrollableSheet(
                  initialChildSize: 0.75,
                  minChildSize: 0.4,
                  maxChildSize: 0.92,
                  expand: false,
                  builder: (sheetContext, scrollController) {
                    return Column(
                      children: [
                        const SizedBox(height: AppSpacing.md),
                        Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: scheme.outlineVariant,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xl,
                          ),
                          child: Row(
                            children: [
                              AppAvatar(
                                radius: 22,
                                imageUrl: '',
                                fallbackText: companyName,
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      companyName,
                                      style: theme.textTheme.titleLarge,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      jobTitle,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(color: scheme.primary),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              AppStatusBadge(
                                label: statusStr == 'published'
                                    ? 'Published'
                                    : 'Draft',
                                foregroundColor: statusStr == 'published'
                                    ? semantics.success
                                    : semantics.warning,
                                backgroundColor: statusStr == 'published'
                                    ? semantics.successBg
                                    : semantics.warningBg,
                              ),
                              IconButton(
                                tooltip: 'Close',
                                icon: const Icon(Icons.close_rounded),
                                onPressed: () =>
                                    Navigator.pop(bottomSheetContext),
                              ),
                            ],
                          ),
                        ),
                        Divider(
                          height: AppSpacing.xl,
                          color: scheme.outlineVariant,
                        ),
                        Expanded(
                          child: ListView(
                            controller: scrollController,
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.xl,
                              vertical: AppSpacing.sm,
                            ),
                            children: [
                              AppCard(
                                child: Column(
                                  children: [
                                    _buildDialogInfoRow(
                                      context,
                                      Icons.location_on_outlined,
                                      'Location',
                                      location,
                                    ),
                                    const Divider(height: AppSpacing.lg),
                                    _buildDialogInfoRow(
                                      context,
                                      Icons.email_outlined,
                                      'Contact email',
                                      companyEmail,
                                    ),
                                    const Divider(height: AppSpacing.lg),
                                    _buildDialogInfoRow(
                                      context,
                                      Icons.school_outlined,
                                      'Minimum CGPA',
                                      minCgpa,
                                    ),
                                    const Divider(height: AppSpacing.lg),
                                    _buildDialogInfoRow(
                                      context,
                                      Icons.work_outline,
                                      'Mode & type',
                                      '$mode • $empType',
                                    ),
                                    if (ctcMin != null ||
                                        ctcMax != null ||
                                        stipend != null) ...[
                                      const Divider(height: AppSpacing.lg),
                                      _buildDialogInfoRow(
                                        context,
                                        Icons.payments_outlined,
                                        'Compensation',
                                        ctcMax != null
                                            ? '$ctcMin - $ctcMax'
                                            : (stipend ?? ctcMin ?? ''),
                                      ),
                                    ],
                                    const Divider(height: AppSpacing.lg),
                                    _buildDialogInfoRow(
                                      context,
                                      Icons.calendar_month_outlined,
                                      'Schedule',
                                      schedule,
                                    ),
                                    const Divider(height: AppSpacing.lg),
                                    _buildDialogInfoRow(
                                      context,
                                      Icons.timer_outlined,
                                      'Deadline',
                                      deadline,
                                    ),
                                    if (bond != 'None' && bond.isNotEmpty) ...[
                                      const Divider(height: AppSpacing.lg),
                                      _buildDialogInfoRow(
                                        context,
                                        Icons.verified_user_outlined,
                                        'Service bond',
                                        bond,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(height: AppSpacing.lg),
                              const SectionHeader(title: 'Description'),
                              const SizedBox(height: AppSpacing.sm),
                              AppCard(
                                color: scheme.surfaceContainerLow,
                                child: Text(
                                  description,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: semantics.textSecondary,
                                  ),
                                ),
                              ),
                              if (reqsList.isNotEmpty) ...[
                                const SizedBox(height: AppSpacing.lg),
                                const SectionHeader(title: 'Required skills'),
                                const SizedBox(height: AppSpacing.sm),
                                Wrap(
                                  spacing: AppSpacing.sm,
                                  runSpacing: AppSpacing.sm,
                                  children: reqsList
                                      .map((skill) => Chip(label: Text(skill)))
                                      .toList(),
                                ),
                              ],
                              if (prefList.isNotEmpty) ...[
                                const SizedBox(height: AppSpacing.lg),
                                const SectionHeader(title: 'Preferred skills'),
                                const SizedBox(height: AppSpacing.sm),
                                Wrap(
                                  spacing: AppSpacing.sm,
                                  runSpacing: AppSpacing.sm,
                                  children: prefList
                                      .map((skill) => Chip(label: Text(skill)))
                                      .toList(),
                                ),
                              ],
                              const SizedBox(height: AppSpacing.xl),
                              AppButton.primary(
                                label: 'View applicants',
                                icon: Icons.people_alt_rounded,
                                onPressed: () {
                                  Navigator.pop(bottomSheetContext);
                                  _openApplicants(currentItem);
                                },
                              ),
                              const SizedBox(height: AppSpacing.xl),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildDialogInfoRow(
    BuildContext context,
    IconData icon,
    String label,
    String value,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: scheme.primary),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: semantics.textSecondary,
                ),
              ),
              const SizedBox(height: 2),
              Text(value, style: theme.textTheme.titleSmall),
            ],
          ),
        ),
      ],
    );
  }

  void _showPostAnnouncementModal() {
    final titleCtrl = TextEditingController();
    final contentCtrl = TextEditingController();
    final semantics = AppSemanticColors.of(context);
    final errorColor = Theme.of(context).colorScheme.error;

    AppRoute.showBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (modalContext) {
        final theme = Theme.of(modalContext);
        return SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.xl,
              AppSpacing.xl,
              MediaQuery.of(modalContext).viewInsets.bottom + AppSpacing.xl,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('New announcement', style: theme.textTheme.titleLarge),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Visible to all students on their dashboard.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: semantics.textSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                AppTextField(controller: titleCtrl, label: 'Title'),
                const SizedBox(height: AppSpacing.md),
                AppTextField(
                  controller: contentCtrl,
                  maxLines: 3,
                  label: 'Message',
                ),
                const SizedBox(height: AppSpacing.lg),
                AppButton.primary(
                  label: 'Publish announcement',
                  icon: Icons.campaign_rounded,
                  onPressed: () async {
                    if (titleCtrl.text.trim().isEmpty) return;

                    final ann = Announcement(
                      id: 'ann-${DateTime.now().millisecondsSinceEpoch}',
                      title: titleCtrl.text.trim(),
                      content: contentCtrl.text.trim(),
                      author: 'Placement officer',
                      createdAt: 'Just now',
                    );

                    setState(() => MockData.announcements.insert(0, ann));

                    final success = await _recruiterService.postAnnouncement(
                      titleCtrl.text.trim(),
                      contentCtrl.text.trim(),
                    );
                    if (success) {
                      _fetchBroadcasts();
                    }

                    if (!modalContext.mounted) return;
                    Navigator.pop(modalContext);
                    ScaffoldMessenger.of(modalContext).showSnackBar(
                      SnackBar(
                        content: Text(
                          success
                              ? 'Announcement published.'
                              : 'Could not publish announcement.',
                        ),
                        backgroundColor: success
                            ? semantics.success
                            : errorColor,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    ).whenComplete(() {
      titleCtrl.dispose();
      contentCtrl.dispose();
    });
  }

  void showLogOutcomeModal(InterviewSlot slot) {
    var selectedOutcome = 'passed';
    final feedbackCtrl = TextEditingController();
    final semantics = AppSemanticColors.of(context);

    AppRoute.showBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (modalContext) {
        return StatefulBuilder(
          builder: (modalContext, setModalState) {
            final theme = Theme.of(modalContext);
            return SafeArea(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  AppSpacing.xl,
                  AppSpacing.xl,
                  MediaQuery.of(modalContext).viewInsets.bottom + AppSpacing.xl,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Log outcome for ${slot.candidateName}',
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      '${slot.position} • ${slot.type}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: semantics.textSecondary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    DropdownButtonFormField<String>(
                      initialValue: selectedOutcome,
                      decoration: const InputDecoration(labelText: 'Outcome'),
                      items: const [
                        DropdownMenuItem(
                          value: 'passed',
                          child: Text('Passed — Recommend offer'),
                        ),
                        DropdownMenuItem(
                          value: 'next_round',
                          child: Text('Advance to next round'),
                        ),
                        DropdownMenuItem(
                          value: 'failed',
                          child: Text('Not selected'),
                        ),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setModalState(() => selectedOutcome = val);
                        }
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppTextField(
                      controller: feedbackCtrl,
                      maxLines: 2,
                      label: 'Notes (optional)',
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    AppButton.primary(
                      label: 'Save outcome',
                      icon: Icons.task_alt_rounded,
                      onPressed: () async {
                        setState(() {
                          final idx = MockData.interviewSlots.indexWhere(
                            (s) => s.id == slot.id,
                          );
                          if (idx != -1) {
                            MockData.interviewSlots[idx] = InterviewSlot(
                              id: slot.id,
                              date: slot.date,
                              time: slot.time,
                              candidateName: slot.candidateName,
                              position: slot.position,
                              type: slot.type,
                              isBooked: slot.isBooked,
                              status: selectedOutcome,
                              feedback: feedbackCtrl.text.trim(),
                            );
                          }
                        });

                        await _recruiterService.logInterviewOutcome(
                          slot.id,
                          selectedOutcome,
                          feedbackCtrl.text.trim(),
                        );

                        if (!modalContext.mounted) return;
                        Navigator.pop(modalContext);
                        ScaffoldMessenger.of(modalContext).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Outcome saved for ${slot.candidateName}.',
                            ),
                            backgroundColor: selectedOutcome == 'passed'
                                ? semantics.success
                                : semantics.warning,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(feedbackCtrl.dispose);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final headerBg = theme.appBarTheme.backgroundColor ?? scheme.surface;

    return Column(
      children: [
        Container(
          decoration: BoxDecoration(
            color: headerBg,
            border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
          ),
          child: TabBar(
            controller: _tabController,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            indicatorSize: TabBarIndicatorSize.label,
            dividerColor: Colors.transparent,
            tabs: const [
              Tab(
                icon: Icon(Icons.work_outline_rounded, size: 20),
                text: 'Listings',
              ),
              Tab(
                icon: Icon(Icons.how_to_reg_rounded, size: 20),
                text: 'Validation',
              ),
              Tab(
                icon: Icon(Icons.calendar_month_rounded, size: 20),
                text: 'Interviews',
              ),
              Tab(
                icon: Icon(Icons.campaign_outlined, size: 20),
                text: 'Broadcasts',
              ),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildJobPostingsTab(context),
              _buildValidationDashboardTab(context),
              _buildInterviewSchedulingTab(context),
              _buildBroadcastsAndTicketsTab(context),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildJobPostingsTab(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final hPad = AppSpacing.horizontal(context);

    return RefreshIndicator(
      onRefresh: _fetchListings,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          hPad,
          AppSpacing.lg,
          hPad,
          AppSpacing.dockClearance,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_isLoadingListings)
              Column(
                children: List.generate(
                  3,
                  (_) => const Padding(
                    padding: EdgeInsets.only(bottom: AppSpacing.md),
                    child: DriveCardSkeleton(),
                  ),
                ),
              )
            else if (_listingsError != null && _realListings.isEmpty)
              ErrorState(message: _listingsError!, onRetry: _fetchListings)
            else if (_realListings.isEmpty)
              const AppCard(
                padding: EdgeInsets.all(AppSpacing.xl),
                child: EmptyState(
                  icon: Icons.business_center_outlined,
                  message: 'No job listings yet',
                  subtitle: 'Publish a drive from Listings to manage it here.',
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _realListings.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(height: AppSpacing.md),
                itemBuilder: (context, index) {
                  final item = Map<String, dynamic>.from(
                    _realListings[index] as Map,
                  );
                  final companyName = (item['company_name'] ?? 'Company')
                      .toString();
                  final title =
                      (item['interview_job'] ??
                              item['drive_title'] ??
                              item['title'] ??
                              'Placement role')
                          .toString();
                  final location =
                      (item['location'] ??
                              item['interview_venue'] ??
                              'On campus')
                          .toString();
                  final rawStatus = (item['status'] ?? 'published')
                      .toString()
                      .toLowerCase();
                  final isPublished =
                      rawStatus == 'published' || rawStatus == 'active';

                  return AppCard(
                    onTap: () => _showCompanyDetailsDialog(context, item),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                title,
                                style: theme.textTheme.titleMedium,
                                overflow: TextOverflow.ellipsis,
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
                          ],
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          '$companyName • $location',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: semantics.textSecondary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Row(
                          children: [
                            Expanded(
                              child: AppButton.secondary(
                                label: 'Matched',
                                icon: Icons.person_search_rounded,
                                onPressed: () => _openMatchingStudents(item),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: AppButton.primary(
                                label: 'Applicants',
                                icon: Icons.people_rounded,
                                onPressed: () => _openApplicants(item),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildValidationDashboardTab(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final hPad = AppSpacing.horizontal(context);

    final allCount = _allValidationApplicants.length;
    final pendingCount = _allValidationApplicants.where((a) {
      final s = (a['validation_status'] ?? 'pending').toString().toLowerCase();
      return s == 'pending' || s == 'null' || s.isEmpty;
    }).length;
    final validCount = _allValidationApplicants.where((a) {
      return (a['validation_status'] ?? '').toString().toLowerCase() ==
          'valid';
    }).length;
    final notValidCount = _allValidationApplicants.where((a) {
      return (a['validation_status'] ?? '').toString().toLowerCase() ==
          'not_valid';
    }).length;

    final displayedList = _validationApplicants;

    return RefreshIndicator(
      onRefresh: _fetchValidationApplicants,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          hPad,
          AppSpacing.lg,
          hPad,
          AppSpacing.dockClearance,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeader(title: 'Candidate validation'),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Review eligibility and document checks.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: semantics.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildFilterChip(context, 'all', 'All', allCount),
                  const SizedBox(width: AppSpacing.sm),
                  _buildFilterChip(context, 'pending', 'Pending', pendingCount),
                  const SizedBox(width: AppSpacing.sm),
                  _buildFilterChip(context, 'valid', 'Valid', validCount),
                  const SizedBox(width: AppSpacing.sm),
                  _buildFilterChip(
                    context,
                    'not_valid',
                    'Invalid',
                    notValidCount,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            if (_isLoadingValidation)
              Column(
                children: List.generate(
                  3,
                  (_) => const Padding(
                    padding: EdgeInsets.only(bottom: AppSpacing.md),
                    child: DriveCardSkeleton(),
                  ),
                ),
              )
            else if (_validationError != null && displayedList.isEmpty)
              ErrorState(
                message: _validationError!,
                onRetry: _fetchValidationApplicants,
              )
            else if (displayedList.isEmpty)
              AppCard(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: EmptyState(
                  icon: Icons.how_to_reg_outlined,
                  message: _selectedValidationFilter == 'all'
                      ? 'No applications yet'
                      : 'No ${_selectedValidationFilter.replaceAll('_', ' ')} candidates',
                  subtitle:
                      'Student applications will appear here for verification.',
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: displayedList.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(height: AppSpacing.md),
                itemBuilder: (context, index) => _buildValidationCandidateCard(
                  context,
                  displayedList[index],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip(
    BuildContext context,
    String key,
    String label,
    int count,
  ) {
    final isSelected = _selectedValidationFilter == key;
    return FilterChip(
      selected: isSelected,
      showCheckmark: false,
      label: Text('$label ($count)'),
      onSelected: (_) {
        HapticFeedback.lightImpact();
        setState(() {
          _selectedValidationFilter = key;
          _validationApplicants = _filterValidationList(
            _allValidationApplicants,
            key,
          );
        });
      },
    );
  }

  Widget _buildValidationCandidateCard(
    BuildContext context,
    Map<String, dynamic> item,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);

    final appId = (item['app_id'] ?? item['id'] ?? '').toString();
    final studentId = (item['student_id'] ?? '').toString();
    final driveId = (item['drive_id'] ?? '').toString();
    final candidateName =
        (item['name'] ?? item['candidate_name'] ?? 'Candidate').toString();
    final companyName = (item['company_name'] ?? 'Company').toString();
    final driveTitle = (item['drive_title'] ?? 'Role').toString();
    final course = (item['course'] ?? item['education'] ?? '').toString();
    final cgpa = (item['cgpa'] ?? item['CGPA'] ?? '--').toString();
    final vStatus = (item['validation_status'] ?? 'pending')
        .toString()
        .toLowerCase();
    final currentRound = item['current_round'] ?? 1;
    final finalOutcome = (item['final_outcome'] ?? '').toString().toLowerCase();
    final skills =
        (item['skills'] as List?)?.map((e) => e.toString()).toList() ?? [];

    final Color statusBg;
    final Color statusFg;
    final IconData statusIcon;
    final String statusLabel;

    if (vStatus == 'valid') {
      statusBg = semantics.successBg;
      statusFg = semantics.success;
      statusIcon = Icons.verified_rounded;
      statusLabel = 'Validated';
    } else if (vStatus == 'not_valid') {
      statusBg = semantics.errorBg;
      statusFg = scheme.error;
      statusIcon = Icons.cancel_rounded;
      statusLabel = 'Not valid';
    } else {
      statusBg = semantics.warningBg;
      statusFg = semantics.warning;
      statusIcon = Icons.hourglass_top_rounded;
      statusLabel = 'Pending';
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppAvatar(imageUrl: '', fallbackText: candidateName, radius: 20),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      candidateName,
                      style: theme.textTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '$companyName • $driveTitle',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: semantics.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (course.isNotEmpty)
                      Text(
                        course,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: semantics.textSecondary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              AppStatusBadge(
                label: 'CGPA $cgpa',
                foregroundColor: scheme.primary,
                backgroundColor: scheme.primaryContainer,
              ),
              AppStatusBadge(
                icon: statusIcon,
                label: statusLabel,
                foregroundColor: statusFg,
                backgroundColor: statusBg,
              ),
              AppStatusBadge(
                label: 'Round $currentRound',
                foregroundColor: scheme.onSurface,
                backgroundColor: semantics.mutedSurface,
              ),
              if (finalOutcome == 'selected')
                AppStatusBadge(
                  icon: Icons.workspace_premium_rounded,
                  label: 'Selected',
                  foregroundColor: semantics.success,
                  backgroundColor: semantics.successBg,
                ),
            ],
          ),
          if (skills.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: skills.take(3).map((skill) {
                return Chip(label: Text(skill));
              }).toList(),
            ),
          ],
          const Divider(height: AppSpacing.xl),
          if (vStatus == 'pending')
            Row(
              children: [
                Expanded(
                  child: AppButton.secondary(
                    label: 'Not valid',
                    icon: Icons.close_rounded,
                    foregroundColor: scheme.error,
                    onPressed: () => _setValidationStatus(appId, 'not_valid'),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: AppButton.primary(
                    label: 'Mark valid',
                    icon: Icons.check_rounded,
                    backgroundColor: semantics.success,
                    onPressed: () => _setValidationStatus(appId, 'valid'),
                  ),
                ),
              ],
            )
          else
            Row(
              children: [
                AppStatusBadge(
                  icon: vStatus == 'valid'
                      ? Icons.check_circle_rounded
                      : Icons.cancel_rounded,
                  label: vStatus == 'valid' ? 'Valid for drive' : 'Not valid',
                  foregroundColor: vStatus == 'valid'
                      ? semantics.success
                      : scheme.error,
                  backgroundColor: vStatus == 'valid'
                      ? semantics.successBg
                      : semantics.errorBg,
                ),
                const Spacer(),
                AppButton.text(
                  label: vStatus == 'valid' ? 'Mark invalid' : 'Re-validate',
                  onPressed: () => _setValidationStatus(
                    appId,
                    vStatus == 'valid' ? 'not_valid' : 'valid',
                  ),
                ),
              ],
            ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              AppButton.text(
                label: 'Profile',
                icon: Icons.person_outline_rounded,
                onPressed: () {
                  final candidate = _applicantToCandidate(item);
                  AppRoute.push(
                    context,
                    CandidateDetailScreen(
                      candidate: candidate,
                      onBack: () => Navigator.pop(context),
                      onScheduleInterview: widget.onScheduleInterview,
                      onSendMessage: () {},
                    ),
                  );
                },
              ),
              AppButton.text(
                label: 'Screening',
                icon: Icons.psychology_outlined,
                onPressed: () {
                  RecruiterAIInsightModal.show(
                    context,
                    driveId: driveId,
                    studentId: studentId,
                    studentName: candidateName,
                    jobTitle: driveTitle,
                  );
                },
              ),
              AppButton.text(
                label: 'Setup offer',
                icon: Icons.card_giftcard_rounded,
                onPressed: () {
                  OfferSetupModal.show(
                    context,
                    driveId: driveId,
                    studentId: studentId,
                    candidateName: candidateName,
                    companyName: companyName,
                    roleTitle: driveTitle,
                    initialOfferData:
                        item['offer_details'] as Map<String, dynamic>?,
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInterviewSchedulingTab(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);
    final hPad = AppSpacing.horizontal(context);

    final allSlots = <InterviewSlot>[];
    for (final m in _scheduledInterviews) {
      allSlots.add(
        InterviewSlot(
          id: (m['interview_id'] ?? m['id'] ?? m['_id'] ?? '').toString(),
          date: (m['date'] ?? 'Upcoming').toString(),
          time: (m['time'] ?? m['time_slot'] ?? 'TBD').toString(),
          candidateName: (m['candidate_name'] ?? 'Candidate').toString(),
          position: (m['interview_type'] ?? m['position'] ?? 'Interview')
              .toString(),
          type: (m['interview_type'] ?? 'Technical').toString(),
          isBooked: true,
          status: (m['status'] ?? 'scheduled').toString(),
          feedback: (m['feedback'] ?? '').toString(),
        ),
      );
    }
    for (final s in MockData.interviewSlots) {
      if (!allSlots.any((x) => x.id == s.id)) {
        allSlots.add(s);
      }
    }

    return RefreshIndicator(
      onRefresh: _fetchScheduledInterviews,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          hPad,
          AppSpacing.lg,
          hPad,
          AppSpacing.dockClearance,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(
              title: 'Scheduled interviews',
              actionLabel: 'Schedule',
              onAction: widget.onScheduleInterview,
            ),
            const SizedBox(height: AppSpacing.md),
            if (_isLoadingInterviews)
              Column(
                children: List.generate(
                  2,
                  (_) => const Padding(
                    padding: EdgeInsets.only(bottom: AppSpacing.md),
                    child: DriveCardSkeleton(),
                  ),
                ),
              )
            else if (_interviewsError != null && allSlots.isEmpty)
              ErrorState(
                message: _interviewsError!,
                onRetry: _fetchScheduledInterviews,
              )
            else if (allSlots.isEmpty)
              const AppCard(
                padding: EdgeInsets.all(AppSpacing.xl),
                child: EmptyState(
                  icon: Icons.calendar_month_outlined,
                  message: 'No interviews scheduled yet',
                  subtitle:
                      'Select a validated candidate to schedule an interview.',
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: allSlots.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(height: AppSpacing.md),
                itemBuilder: (context, index) {
                  final slot = allSlots[index];
                  final isPassed = slot.status == 'passed';
                  final isFailed = slot.status == 'failed';

                  final Color statusFg = isPassed
                      ? semantics.success
                      : (isFailed ? scheme.error : semantics.warning);
                  final Color statusBg = isPassed
                      ? semantics.successBg
                      : (isFailed ? semantics.errorBg : semantics.warningBg);

                  return AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                slot.candidateName,
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                            AppStatusBadge(
                              label: slot.status,
                              foregroundColor: statusFg,
                              backgroundColor: statusBg,
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          '${slot.position} • ${slot.type}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: semantics.textSecondary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Row(
                          children: [
                            Icon(
                              Icons.calendar_today_rounded,
                              size: 16,
                              color: semantics.textSecondary,
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Text(slot.date, style: theme.textTheme.bodySmall),
                            const SizedBox(width: AppSpacing.lg),
                            Icon(
                              Icons.access_time_rounded,
                              size: 16,
                              color: semantics.textSecondary,
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Text(slot.time, style: theme.textTheme.bodySmall),
                          ],
                        ),
                        if (slot.feedback.isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            'Note: ${slot.feedback}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: semantics.textSecondary,
                            ),
                          ),
                        ],
                        const SizedBox(height: AppSpacing.md),
                        AppButton.secondary(
                          label: 'Log outcome',
                          icon: Icons.rate_review_outlined,
                          onPressed: () => showLogOutcomeModal(slot),
                        ),
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBroadcastsAndTicketsTab(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final hPad = AppSpacing.horizontal(context);

    return RefreshIndicator(
      onRefresh: _fetchBroadcasts,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          hPad,
          AppSpacing.lg,
          hPad,
          AppSpacing.dockClearance,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(
              title: 'Announcements',
              actionLabel: 'New',
              onAction: _showPostAnnouncementModal,
            ),
            const SizedBox(height: AppSpacing.md),
            if (_isLoadingBroadcasts)
              const Column(
                children: [
                  DriveCardSkeleton(),
                  SizedBox(height: AppSpacing.md),
                  DriveCardSkeleton(),
                ],
              )
            else if (_broadcastsError != null && _broadcasts.isEmpty)
              ErrorState(
                message: _broadcastsError!,
                onRetry: _fetchBroadcasts,
              )
            else if (_broadcasts.isEmpty)
              AppCard(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: EmptyState(
                  icon: Icons.campaign_outlined,
                  message: 'No announcements yet',
                  subtitle: 'Published notices appear on student dashboards.',
                  actionLabel: 'New announcement',
                  onAction: _showPostAnnouncementModal,
                ),
              )
            else
              ..._broadcasts.map((b) {
                final title = (b['title'] ?? 'Announcement').toString();
                final content = (b['content'] ?? b['message'] ?? '').toString();
                final dateStr = (b['created_at'] ?? '').toString();
                final displayDate = dateStr.length > 10
                    ? dateStr.substring(0, 10)
                    : dateStr;
                return Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.md),
                  child: AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.campaign_rounded,
                              color: semantics.warning,
                              size: 20,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                title,
                                style: theme.textTheme.titleSmall,
                              ),
                            ),
                            if (displayDate.isNotEmpty)
                              Text(
                                displayDate,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: semantics.textSecondary,
                                ),
                              ),
                          ],
                        ),
                        if (content.isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.sm),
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
            const SizedBox(height: AppSpacing.xl),
            const SectionHeader(title: 'Support tickets'),
            const SizedBox(height: AppSpacing.md),
            const AppCard(
              padding: EdgeInsets.all(AppSpacing.xl),
              child: EmptyState(
                icon: Icons.support_agent_rounded,
                message: 'No open support tickets',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
