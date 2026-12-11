import 'package:flutter/material.dart';
import '../../core/motion/app_motion.dart';
import '../../core/navigation/app_route.dart';
import '../../services/drive_service.dart';
import '../../services/application_visibility_state.dart';
import '../../services/token_storage_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/pdf_viewer_widget.dart';
import '../../widgets/skeleton_widgets.dart';

class CompanyDetailScreen extends StatefulWidget {
  final String listingId;
  final Map<String, dynamic>? initialData;
  final double? studentCgpa;
  final bool hasResume;
  final VoidCallback? onNavigateToProfile;

  const CompanyDetailScreen({
    super.key,
    required this.listingId,
    this.initialData,
    this.studentCgpa,
    this.hasResume = true,
    this.onNavigateToProfile,
  });

  @override
  State<CompanyDetailScreen> createState() => _CompanyDetailScreenState();
}

class _CompanyDetailScreenState extends State<CompanyDetailScreen> {
  final DriveService _driveService = DriveService();

  bool _isLoading = true;
  Map<String, dynamic>? _detail;
  bool _hasApplied = false;
  bool _isApplying = false;
  Map<String, dynamic>? _atsAnalysis;
  bool _isLoadingAts = false;
  double? _studentCgpa;

  @override
  void initState() {
    super.initState();
    if (widget.initialData != null) {
      _detail = widget.initialData;
      _isLoading = false;
    }
    _loadStudentCgpa();
    _fetchDetail();
    _checkMyStatus();
    _fetchAtsCheck();
  }

  Future<void> _loadStudentCgpa() async {
    try {
      final profile = await TokenStorageService().getStudentProfile();
      final cg = (profile['cgpa'] as num?)?.toDouble();
      if (cg != null && cg > 0.0 && mounted) {
        setState(() => _studentCgpa = cg);
      }
    } catch (_) {}
  }

  double get _effectiveCgpa {
    final detailCgpa = (_detail?['student_cgpa'] as num?)?.toDouble();
    if (detailCgpa != null && detailCgpa > 0.0) return detailCgpa;
    if (_studentCgpa != null && _studentCgpa! > 0.0) return _studentCgpa!;
    if (widget.studentCgpa != null && widget.studentCgpa! > 0.0) return widget.studentCgpa!;
    return 0.0;
  }

  Future<void> _fetchAtsCheck() async {
    setState(() => _isLoadingAts = true);
    final res = await _driveService.getDriveAtsCheck(widget.listingId);
    if (mounted) {
      setState(() {
        _atsAnalysis = res;
        _isLoadingAts = false;
      });
    }
  }

  Future<void> _fetchDetail() async {
    final res = await _driveService.getDriveDetail(widget.listingId);
    if (mounted && res != null) {
      setState(() {
        _detail = res;
        _hasApplied =
            res['has_applied'] == true ||
            ApplicationVisibilityState.instance.isApplied(widget.listingId);
        _isLoading = false;
      });
    } else {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _checkMyStatus() async {
    final statusMap = await _driveService.getMyDriveStatus(widget.listingId);
    if (mounted && statusMap['applied'] == true) {
      setState(() => _hasApplied = true);
    }
  }

  Future<void> _handleApply() async {
    final isEligible = _detail?['is_eligible'] ?? true;

    // 1. Resume Check
    if (!widget.hasResume) {
      final shouldRedirect = await AppRoute.showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: AppColors.warning),
              SizedBox(width: 8),
              Text('Resume Required'),
            ],
          ),
          content: const Text(
            'No uploaded resume found in your student profile. Please upload a resume first to apply.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Go to Resume Upload'),
            ),
          ],
        ),
      );

      if (shouldRedirect == true) {
        if (mounted) {
          widget.onNavigateToProfile?.call();
          Navigator.maybePop(context);
        }
      }
      return;
    }

    // 2. Non-blocking Eligibility Warning Dialog
    if (!isEligible) {
      final confirmed = await AppRoute.showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.error_outline_rounded, color: AppColors.warning),
              SizedBox(width: 8),
              Text('Eligibility Warning'),
            ],
          ),
          content: Text(
            'You do not meet all eligibility criteria for this posting.\n\n'
            '• Min CGPA Cutoff: ${(_detail?['cgpa_criteria'] ?? _detail?['min_cgpa'] ?? 6.0)}\n'
            '• Your CGPA: ${_effectiveCgpa > 0.0 ? _effectiveCgpa.toStringAsFixed(2) : "N/A"}\n\n'
            'Your application will record an eligibility flag. Apply anyway?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.warning,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Apply Anyway'),
            ),
          ],
        ),
      );

      if (confirmed != true) return;
    }

    // 3. Submit Application
    setState(() => _isApplying = true);

    final res = await _driveService.applyToDrive(widget.listingId);

    if (!mounted) return;
    setState(() => _isApplying = false);

    if (res['success'] == true) {
      setState(() {
        _hasApplied = true;
        _detail?['has_applied'] = true;
        _detail?['my_application_status'] = 'applied';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Application submitted successfully!'),
          backgroundColor: AppColors.success,
        ),
      );
    } else if (res['no_resume'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message'] ?? 'Please upload a resume first.'),
          backgroundColor: AppColors.error,
        ),
      );
      widget.onNavigateToProfile?.call();
    } else if (res['conflict'] == true) {
      setState(() => _hasApplied = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('You have already applied to this listing.'),
          backgroundColor: AppColors.lightPrimary,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message'] ?? 'Could not submit application.'),
          backgroundColor: AppColors.error,
        ),
      );
    }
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
      } else if (numVal <= 100) {
        return '₹${numVal % 1 == 0 ? numVal.toInt() : numVal.toStringAsFixed(1)} LPA';
      }
    }
    final cleanStr = str.replaceAll('₹', '').trim();
    return cleanStr.contains('LPA') ? '₹$cleanStr' : '₹$cleanStr LPA';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final item = _detail ?? widget.initialData;

    final companyName = item?['company_name'] ?? 'Company';
    final jobTitle =
        item?['interview_job'] ??
        item?['drive_title'] ??
        'Company Placement Listing';

    final rawMin = item?['ctc_min'] ?? 6.0;
    final rawMax = item?['ctc_max'] ?? 12.0;
    final minFmt = _formatCtcValue(rawMin);
    final maxFmt = _formatCtcValue(rawMax);
    String ctcDisplay = 'CTC Package: $minFmt - $maxFmt';
    if (minFmt == maxFmt) {
      ctcDisplay = 'CTC Package: $minFmt';
    } else {
      final cleanMin = minFmt.replaceAll(' LPA', '');
      ctcDisplay = 'CTC Package: $cleanMin - $maxFmt';
    }

    final isEligible = item?['is_eligible'] ?? true;
    final pdfUrl =
        item?['attachment_pdf_url'] ??
        item?['pdf_url'] ??
        item?['attachment_url'];
    final description = item?['description'] ?? 'No description provided.';
    final reqSkills =
        (item?['required_skills'] as List?) ??
        ['Communication', 'Problem Solving'];
    final selectionRounds =
        (item?['selection_process'] as List?) ??
        [
          {'round_number': 1, 'round_name': 'Aptitude Test'},
          {'round_number': 2, 'round_name': 'Technical Round'},
          {'round_number': 3, 'round_name': 'HR Round'},
        ];
    final bondDetails = item?['bond_time'] ?? item?['bond_details'] ?? '1 Year';
    final scheduleDatetime =
        item?['interview_datetime'] ??
        item?['schedule_datetime'] ??
        'To Be Scheduled';
    final venue =
        item?['interview_venue'] ?? item?['location'] ?? 'Campus Auditorium';

    return Scaffold(
      appBar: AppBar(title: Text(companyName)),
      body: AppAnimatedSwitcher(
        duration: AppMotion.normal,
        child: (_isLoading && _detail == null && widget.initialData == null)
            ? const DriveDetailSkeleton(key: ValueKey('loading'))
            : Column(
                key: const ValueKey('content'),
                children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Header Card
                        Card(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Hero(
                                      tag: 'drive-logo-${widget.listingId}',
                                      child: Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: AppColors.primaryLightBg,
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                        child: const Icon(
                                          Icons.business_rounded,
                                          color: AppColors.lightPrimary,
                                          size: 28,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            companyName,
                                            style: theme.textTheme.titleMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 18,
                                                ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            jobTitle,
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                                  color: isDark
                                                      ? AppColors.darkPrimary
                                                      : AppColors.lightPrimary,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                const Divider(height: 1),
                                const SizedBox(height: 12),

                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        ctcDisplay,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isEligible
                                            ? AppColors.successLightBg
                                            : AppColors.warning.withValues(
                                                alpha: 0.15,
                                              ),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        isEligible
                                            ? '✔ Eligible'
                                            : '⚠ Not Eligible',
                                        style: TextStyle(
                                          color: isEligible
                                              ? AppColors.success
                                              : AppColors.warning,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Auto-Eligibility Criteria Section
                        Text(
                          'Auto-Eligibility Criteria & Policy Requirements',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.grade_rounded,
                                      size: 18,
                                      color: AppColors.lightPrimary,
                                    ),
                                    const SizedBox(width: 8),
                                    const Text(
                                      'Minimum CGPA Cutoff:',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: AppColors.lightTextSecondary,
                                      ),
                                    ),
                                    const Spacer(),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.primaryLightBg,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        '${item?['cgpa_criteria'] ?? item?['min_cgpa'] ?? 6.0}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12,
                                          color: AppColors.lightPrimary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                const Divider(height: 1),
                                const SizedBox(height: 10),

                                const Text(
                                  'Eligible Academic Programs:',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children:
                                      ((item?['eligible_courses'] as List?) ??
                                              ['BTECH_CSE', 'BCA'])
                                          .map((course) {
                                            return Chip(
                                              label: Text(
                                                course.toString(),
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              backgroundColor:
                                                  AppColors.primaryLightBg,
                                              visualDensity:
                                                  VisualDensity.compact,
                                            );
                                          })
                                          .toList(),
                                ),
                                const SizedBox(height: 10),
                                const Divider(height: 1),
                                const SizedBox(height: 10),

                                const Text(
                                  'Policy Requirements Check:',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                _buildPolicyRow(
                                  'Placement Cell Access',
                                  (item?['placement_policy_flags']?['requires_placement_access'] ??
                                      true),
                                ),
                                _buildPolicyRow(
                                  'Academic Placement Eligibility',
                                  (item?['placement_policy_flags']?['requires_placement_eligible'] ??
                                      true),
                                ),
                                _buildPolicyRow(
                                  'Full-Time Job Interest Opt-in',
                                  (item?['placement_policy_flags']?['requires_job_interest'] ??
                                      true),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Selection Process Rounds Stepper
                        if (selectionRounds.isNotEmpty) ...[
                          Text(
                            'Selection Process Rounds',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                children: [
                                  for (
                                    int i = 0;
                                    i < selectionRounds.length;
                                    i++
                                  ) ...[
                                    Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 13,
                                          backgroundColor:
                                              AppColors.lightPrimary,
                                          child: Text(
                                            '${i + 1}',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            (selectionRounds[i]
                                                    as Map)['round_name'] ??
                                                'Round ${i + 1}',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 13,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (i < selectionRounds.length - 1)
                                      const Align(
                                        alignment: Alignment.centerLeft,
                                        child: Padding(
                                          padding: EdgeInsets.only(
                                            left: 12,
                                            top: 4,
                                            bottom: 4,
                                          ),
                                          child: SizedBox(
                                            height: 14,
                                            child: VerticalDivider(
                                              thickness: 2,
                                              color: AppColors.lightPrimary,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],

                        // Listing Schedule & Requirements
                        Text(
                          'Interview Schedule & Venue',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              children: [
                                _buildDetailRow(
                                  Icons.calendar_month_rounded,
                                  'Date & Time',
                                  scheduleDatetime,
                                ),
                                const Divider(height: 16),
                                _buildDetailRow(
                                  Icons.location_on_rounded,
                                  'Venue / Platform',
                                  venue,
                                ),
                                const Divider(height: 16),
                                _buildDetailRow(
                                  Icons.verified_rounded,
                                  'Service Bond',
                                  bondDetails,
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Required Skills Chips
                        if (reqSkills.isNotEmpty) ...[
                          Text(
                            'Required Skills',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: reqSkills.map((sk) {
                              return Chip(
                                label: Text(
                                  sk.toString(),
                                  style: const TextStyle(fontSize: 11),
                                ),
                                backgroundColor: AppColors.primaryLightBg,
                                visualDensity: VisualDensity.compact,
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 16),
                        ],

                        // Resume ATS Doctor & Keyword Gap Analyzer
                        _buildAtsDoctorCard(theme, isDark),
                        const SizedBox(height: 16),

                        // PDF Attachment Section
                        if (pdfUrl != null && pdfUrl.toString().isNotEmpty) ...[
                          Text(
                            'Job Brochure PDF Attachment',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          DeferredPdfViewerCard(
                            pdfUrl: pdfUrl.toString(),
                            title: 'Job Overview & Brochure (PDF)',
                            subtitle:
                                'Tap to view official job description document',
                            icon: Icons.picture_as_pdf_rounded,
                          ),
                          const SizedBox(height: 16),
                        ],

                        // Job Description
                        Text(
                          'Job Description',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                description.toString(),
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  height: 1.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Apply Bar
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.darkSurface
                        : AppColors.lightSurface,
                    border: Border(
                      top: BorderSide(
                        color: isDark
                            ? AppColors.darkOutlineVariant
                            : AppColors.lightOutlineVariant,
                      ),
                    ),
                  ),
                  child: SafeArea(
                    top: false,
                    child: AppScaleOnTap(
                      enableHaptics: true,
                      pressedScale: 0.97,
                      onTap: (_hasApplied || _isApplying) ? null : () {},
                      child: ElevatedButton(
                        onPressed: (_hasApplied || _isApplying)
                            ? null
                            : _handleApply,
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                          backgroundColor: _hasApplied ? AppColors.success : null,
                        ),
                        child: AppLoadingSwitcher(
                          isLoading: _isApplying,
                          spinnerSize: 20,
                          child: Text(
                            _hasApplied ? 'Applied' : 'Apply Now',
                            key: ValueKey(_hasApplied),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
      ),
    );
  }

  Widget _buildDetailRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 18, color: AppColors.lightPrimary),
          const SizedBox(width: 10),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.lightTextSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPolicyRow(String label, bool isRequired) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(
            isRequired
                ? Icons.check_circle_rounded
                : Icons.info_outline_rounded,
            size: 14,
            color: isRequired
                ? AppColors.success
                : AppColors.lightTextSecondary,
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: isRequired
                  ? AppColors.success
                  : AppColors.lightTextSecondary,
              fontWeight: isRequired ? FontWeight.bold : FontWeight.normal,
            ),
          ),
          const Spacer(),
          Text(
            isRequired ? 'Required' : 'Optional',
            style: TextStyle(
              fontSize: 10,
              color: isRequired
                  ? AppColors.success
                  : AppColors.lightTextSecondary,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAtsDoctorCard(ThemeData theme, bool isDark) {
    if (_isLoadingAts) {
      return Card(
        key: const ValueKey('ats-loading'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: const Padding(
          padding: EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SkeletonBox(width: 180, height: 14),
              SizedBox(height: 10),
              SkeletonBox(width: double.infinity, height: 12),
            ],
          ),
        ),
      );
    }

    if (_atsAnalysis == null) {
      return const SizedBox.shrink(key: ValueKey('ats-empty'));
    }

    final score = (_atsAnalysis!['ats_score'] as num?)?.toInt() ?? 0;
    final fitTier = _atsAnalysis!['fit_tier']?.toString() ?? 'MODERATE MATCH';
    final matchedSkills =
        (_atsAnalysis!['matched_skills'] as List?)?.cast<String>() ?? [];
    final missingSkills =
        (_atsAnalysis!['missing_skills'] as List?)?.cast<String>() ?? [];
    final bulletVerbs =
        (_atsAnalysis!['bullet_action_verbs'] as List?)?.cast<String>() ?? [];
    final hasMetrics = _atsAnalysis!['has_quantifiable_metrics'] == true;
    final metricCount = (_atsAnalysis!['metric_count'] as num?)?.toInt() ?? 0;
    final formatHealth =
        _atsAnalysis!['format_health'] as Map<String, dynamic>?;
    final formatScore = (formatHealth?['format_score'] as num?)?.toInt() ?? 0;
    final suggestions =
        (_atsAnalysis!['suggestions'] as List?)?.cast<String>() ?? [];

    Color tierColor;
    if (score >= 80) {
      tierColor = AppColors.success;
    } else if (score >= 60) {
      tierColor = isDark ? AppColors.darkPrimary : AppColors.lightPrimary;
    } else if (score >= 40) {
      tierColor = AppColors.warning;
    } else {
      tierColor = AppColors.error;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.health_and_safety_rounded,
              color: AppColors.lightPrimary,
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Resume Score',
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: tierColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '$score% · $fitTier',
                style: TextStyle(
                  color: tierColor,
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Card(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Progress Bar
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: (score / 100.0).clamp(0.0, 1.0),
                    minHeight: 8,
                    backgroundColor: isDark
                        ? AppColors.darkOutlineVariant
                        : AppColors.lightOutlineVariant,
                    valueColor: AlwaysStoppedAnimation<Color>(tierColor),
                  ),
                ),
                const SizedBox(height: 14),

                // Health Badges Row
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _buildAtsHealthBadge(
                      label: 'Format: $formatScore/100',
                      isGood: formatScore >= 80,
                    ),
                    _buildAtsHealthBadge(
                      label: hasMetrics
                          ? 'Metrics ($metricCount)'
                          : 'No Metrics',
                      isGood: hasMetrics,
                    ),
                    _buildAtsHealthBadge(
                      label: bulletVerbs.isNotEmpty
                          ? 'Action Verbs (${bulletVerbs.length})'
                          : 'Few Verbs',
                      isGood: bulletVerbs.isNotEmpty,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 12),

                // Matched Skills
                if (matchedSkills.isNotEmpty) ...[
                  const Text(
                    'Matched Keywords:',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: matchedSkills.map((s) {
                      return Chip(
                        avatar: const Icon(
                          Icons.check,
                          size: 14,
                          color: AppColors.success,
                        ),
                        label: Text(
                          s,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.success,
                          ),
                        ),
                        backgroundColor: AppColors.successLightBg,
                        visualDensity: VisualDensity.compact,
                        side: BorderSide.none,
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                ],

                // Missing Skills Gap
                if (missingSkills.isNotEmpty) ...[
                  const Text(
                    'Missing Job Keywords (Add to Resume):',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: missingSkills.map((s) {
                      return Chip(
                        avatar: const Icon(
                          Icons.add_circle_outline,
                          size: 14,
                          color: AppColors.warning,
                        ),
                        label: Text(
                          s,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.warning,
                          ),
                        ),
                        backgroundColor: AppColors.warning.withValues(
                          alpha: 0.12,
                        ),
                        visualDensity: VisualDensity.compact,
                        side: BorderSide.none,
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                ],

                // Suggestions / Recommendations
                if (suggestions.isNotEmpty) ...[
                  const Text(
                    'Actionable Recommendations:',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  for (final sug in suggestions)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '• ',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                          Expanded(
                            child: Text(
                              sug,
                              style: const TextStyle(fontSize: 12, height: 1.3),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAtsHealthBadge({required String label, required bool isGood}) {
    final color = isGood ? AppColors.success : AppColors.warning;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isGood ? Icons.check_circle_outline : Icons.info_outline,
            size: 13,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
