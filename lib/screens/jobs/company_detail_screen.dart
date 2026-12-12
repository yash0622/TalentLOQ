import 'package:flutter/material.dart';
import '../../core/motion/app_motion.dart';
import '../../core/navigation/app_route.dart';
import '../../services/application_visibility_state.dart';
import '../../services/drive_service.dart';
import '../../services/token_storage_service.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_ui.dart';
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
  bool _hasError = false;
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
    if (widget.studentCgpa != null && widget.studentCgpa! > 0.0) {
      return widget.studentCgpa!;
    }
    return 0.0;
  }

  Future<void> _fetchAtsCheck() async {
    setState(() => _isLoadingAts = true);
    try {
      final res = await _driveService.getDriveAtsCheck(widget.listingId);
      if (mounted) {
        setState(() {
          _atsAnalysis = res;
          _isLoadingAts = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingAts = false);
    }
  }

  Future<void> _fetchDetail() async {
    try {
      final res = await _driveService.getDriveDetail(widget.listingId);
      if (!mounted) return;
      if (res != null) {
        setState(() {
          _detail = res;
          _hasApplied =
              res['has_applied'] == true ||
              ApplicationVisibilityState.instance.isApplied(widget.listingId);
          _isLoading = false;
          _hasError = false;
        });
      } else {
        setState(() {
          _isLoading = false;
          _hasError = _detail == null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _hasError = _detail == null;
        });
      }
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
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);

    if (!widget.hasResume) {
      final shouldRedirect = await AppRoute.showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: semantics.warning),
              const SizedBox(width: AppSpacing.sm),
              const Expanded(child: Text('Resume required')),
            ],
          ),
          content: const Text(
            'Upload a resume in your profile before applying.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Upload resume'),
            ),
          ],
        ),
      );

      if (shouldRedirect == true && mounted) {
        widget.onNavigateToProfile?.call();
        Navigator.maybePop(context);
      }
      return;
    }

    if (!isEligible) {
      final confirmed = await AppRoute.showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Row(
            children: [
              Icon(Icons.error_outline_rounded, color: semantics.warning),
              const SizedBox(width: AppSpacing.sm),
              const Expanded(child: Text('Eligibility warning')),
            ],
          ),
          content: Text(
            'You do not meet all criteria for this drive.\n\n'
            'Minimum CGPA: ${(_detail?['cgpa_criteria'] ?? _detail?['min_cgpa'] ?? 6.0)}\n'
            'Your CGPA: ${_effectiveCgpa > 0.0 ? _effectiveCgpa.toStringAsFixed(2) : "Not available"}\n\n'
            'Apply anyway?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: semantics.warning,
                foregroundColor: ThemeData.estimateBrightnessForColor(semantics.warning) == Brightness.dark
                    ? Colors.white
                    : Colors.black,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Apply anyway'),
            ),
          ],
        ),
      );

      if (confirmed != true) return;
    }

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
        SnackBar(
          content: const Text('Application submitted.'),
          backgroundColor: semantics.success,
        ),
      );
    } else if (res['no_resume'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message'] ?? 'Please upload a resume first.'),
          backgroundColor: theme.colorScheme.error,
        ),
      );
      widget.onNavigateToProfile?.call();
    } else if (res['conflict'] == true) {
      setState(() => _hasApplied = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('You have already applied to this drive.'),
          backgroundColor: theme.colorScheme.primary,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message'] ?? 'Could not submit application.'),
          backgroundColor: theme.colorScheme.error,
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
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);
    final item = _detail ?? widget.initialData;

    final companyName = (item?['company_name'] ?? 'Drive details').toString();
    final jobTitle =
        (item?['interview_job'] ?? item?['drive_title'] ?? 'Placement role')
            .toString();

    final minFmt = _formatCtcValue(item?['ctc_min']);
    final maxFmt = _formatCtcValue(item?['ctc_max']);
    final String ctcDisplay;
    if (minFmt.isEmpty && maxFmt.isEmpty) {
      ctcDisplay = 'Compensation not specified';
    } else if (minFmt == maxFmt || maxFmt.isEmpty) {
      ctcDisplay = minFmt;
    } else if (minFmt.isEmpty) {
      ctcDisplay = maxFmt;
    } else {
      ctcDisplay = '${minFmt.replaceAll(' LPA', '')} - $maxFmt';
    }

    final isEligible = item?['is_eligible'] ?? true;
    final pdfUrl =
        item?['attachment_pdf_url'] ??
        item?['pdf_url'] ??
        item?['attachment_url'];
    final description = (item?['description'] ?? 'No description provided.')
        .toString();
    final reqSkills = (item?['required_skills'] as List?) ?? const [];
    final selectionRounds = (item?['selection_process'] as List?) ?? const [];
    final bondDetails =
        (item?['bond_time'] ?? item?['bond_details'] ?? 'Not specified')
            .toString();
    final scheduleDatetime =
        (item?['interview_datetime'] ??
                item?['schedule_datetime'] ??
                'To be scheduled')
            .toString();
    final venue =
        (item?['interview_venue'] ?? item?['location'] ?? 'Not specified')
            .toString();
    final eligibleCourses =
        (item?['eligible_courses'] as List?) ?? const [];

    return AppScreenScaffold(
      title: companyName,
      useHorizontalPadding: false,
      body: AppAnimatedSwitcher(
        duration: AppMotion.normal,
        child: (_isLoading && item == null)
            ? const DriveDetailSkeleton(key: ValueKey('loading'))
            : (_hasError && item == null)
            ? ErrorState(
                key: const ValueKey('error'),
                message:
                    'Could not load drive details. Check your connection and try again.',
                onRetry: () {
                  setState(() {
                    _isLoading = true;
                    _hasError = false;
                  });
                  _fetchDetail();
                },
              )
            : Column(
                key: const ValueKey('content'),
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: AppSpacing.screen(context),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AppCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    HeroMode(
                                      enabled: !AppMotion.reduceMotion(context),
                                      child: Hero(
                                        tag: 'drive-logo-${widget.listingId}',
                                        child: Container(
                                          width: 48,
                                          height: 48,
                                          decoration: BoxDecoration(
                                            color:
                                                scheme.surfaceContainerHighest,
                                            borderRadius: BorderRadius.circular(
                                              AppSpacing.cardRadius,
                                            ),
                                          ),
                                          child: Icon(
                                            Icons.business_rounded,
                                            color: scheme.primary,
                                            size: 24,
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
                                            style: theme.textTheme.titleLarge,
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            jobTitle,
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                                  color: scheme.primary,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const Divider(height: AppSpacing.xl),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        ctcDisplay,
                                        style: theme.textTheme.titleSmall,
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.sm),
                                    AppStatusBadge(
                                      icon: isEligible
                                          ? Icons.check_circle_outline_rounded
                                          : Icons.warning_amber_rounded,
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
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xl),
                          const SectionHeader(title: 'Eligibility criteria'),
                          const SizedBox(height: AppSpacing.md),
                          AppCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.grade_rounded,
                                      size: 20,
                                      color: scheme.primary,
                                    ),
                                    const SizedBox(width: AppSpacing.sm),
                                    Expanded(
                                      child: Text(
                                        'Minimum CGPA',
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                              color: semantics.textSecondary,
                                            ),
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.sm),
                                    AppStatusBadge(
                                      label:
                                          '${item?['cgpa_criteria'] ?? item?['min_cgpa'] ?? 'None'}',
                                      foregroundColor: scheme.primary,
                                      backgroundColor: scheme.primaryContainer,
                                    ),
                                  ],
                                ),
                                if (eligibleCourses.isNotEmpty) ...[
                                  const Divider(height: AppSpacing.xl),
                                  Text(
                                    'Eligible courses',
                                    style: theme.textTheme.titleSmall,
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  Wrap(
                                    spacing: AppSpacing.sm,
                                    runSpacing: AppSpacing.sm,
                                    children: eligibleCourses
                                        .map(
                                          (course) => Chip(
                                            label: Text(course.toString()),
                                          ),
                                        )
                                        .toList(),
                                  ),
                                ],
                                const Divider(height: AppSpacing.xl),
                                Text(
                                  'Policy requirements',
                                  style: theme.textTheme.titleSmall,
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                _buildPolicyRow(
                                  context,
                                  'Placement cell access',
                                  item?['placement_policy_flags']?['requires_placement_access'] ??
                                      true,
                                ),
                                _buildPolicyRow(
                                  context,
                                  'Academic eligibility',
                                  item?['placement_policy_flags']?['requires_placement_eligible'] ??
                                      true,
                                ),
                                _buildPolicyRow(
                                  context,
                                  'Full-time interest opt-in',
                                  item?['placement_policy_flags']?['requires_job_interest'] ??
                                      true,
                                ),
                              ],
                            ),
                          ),
                          if (selectionRounds.isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.xl),
                            const SectionHeader(title: 'Selection process'),
                            const SizedBox(height: AppSpacing.md),
                            AppCard(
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
                                          backgroundColor: scheme.primary,
                                          child: Text(
                                            '${i + 1}',
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: scheme.onPrimary,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
                                        const SizedBox(width: AppSpacing.md),
                                        Expanded(
                                          child: Text(
                                            ((selectionRounds[i] as Map)['round_name'] ??
                                                    'Round ${i + 1}')
                                                .toString(),
                                            style: theme.textTheme.titleSmall,
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (i < selectionRounds.length - 1)
                                      const SizedBox(height: AppSpacing.md),
                                  ],
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: AppSpacing.xl),
                          const SectionHeader(title: 'Schedule & terms'),
                          const SizedBox(height: AppSpacing.md),
                          AppCard(
                            child: Column(
                              children: [
                                _buildDetailRow(
                                  context,
                                  Icons.calendar_month_rounded,
                                  'Schedule',
                                  scheduleDatetime,
                                ),
                                const Divider(height: AppSpacing.xl),
                                _buildDetailRow(
                                  context,
                                  Icons.location_on_rounded,
                                  'Location',
                                  venue,
                                ),
                                const Divider(height: AppSpacing.xl),
                                _buildDetailRow(
                                  context,
                                  Icons.verified_rounded,
                                  'Service bond',
                                  bondDetails,
                                ),
                              ],
                            ),
                          ),
                          if (reqSkills.isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.xl),
                            const SectionHeader(title: 'Required skills'),
                            const SizedBox(height: AppSpacing.md),
                            Wrap(
                              spacing: AppSpacing.sm,
                              runSpacing: AppSpacing.sm,
                              children: reqSkills
                                  .map((sk) => Chip(label: Text(sk.toString())))
                                  .toList(),
                            ),
                          ],
                          const SizedBox(height: AppSpacing.xl),
                          _buildAtsDoctorCard(context),
                          if (pdfUrl != null &&
                              pdfUrl.toString().isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.xl),
                            const SectionHeader(title: 'Job brochure'),
                            const SizedBox(height: AppSpacing.md),
                            DeferredPdfViewerCard(
                              pdfUrl: pdfUrl.toString(),
                              title: 'Job description (PDF)',
                              subtitle: 'Tap to open document',
                              icon: Icons.picture_as_pdf_rounded,
                            ),
                          ],
                          const SizedBox(height: AppSpacing.xl),
                          const SectionHeader(title: 'Job description'),
                          const SizedBox(height: AppSpacing.md),
                          AppCard(
                            child: SizedBox(
                              width: double.infinity,
                              child: Text(
                                description,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  height: 1.5,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Container(
                    padding: EdgeInsets.fromLTRB(
                      AppSpacing.horizontal(context),
                      AppSpacing.md,
                      AppSpacing.horizontal(context),
                      AppSpacing.md,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      border: Border(
                        top: BorderSide(color: scheme.outlineVariant),
                      ),
                    ),
                    child: SafeArea(
                      top: false,
                      child: AppButton.primary(
                        label: _hasApplied ? 'Applied' : 'Apply now',
                        isLoading: _isApplying,
                        backgroundColor: _hasApplied ? semantics.success : null,
                        onPressed: (_hasApplied || _isApplying)
                            ? null
                            : _handleApply,
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildDetailRow(
    BuildContext context,
    IconData icon,
    String label,
    String value,
  ) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    return Row(
      children: [
        Icon(icon, size: 20, color: theme.colorScheme.primary),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: semantics.textSecondary,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: theme.textTheme.titleSmall,
          ),
        ),
      ],
    );
  }

  Widget _buildPolicyRow(BuildContext context, String label, bool isRequired) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final color = isRequired ? semantics.success : semantics.textSecondary;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        children: [
          Icon(
            isRequired
                ? Icons.check_circle_rounded
                : Icons.info_outline_rounded,
            size: 16,
            color: color,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(color: color),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(
            isRequired ? 'Required' : 'Optional',
            style: theme.textTheme.bodySmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAtsDoctorCard(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);

    if (_isLoadingAts) {
      return const AppCard(
        key: ValueKey('ats-loading'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SkeletonBox(width: 160, height: 14),
            SizedBox(height: AppSpacing.md),
            SkeletonBox(width: double.infinity, height: 12),
          ],
        ),
      );
    }

    if (_atsAnalysis == null) {
      return const SizedBox.shrink(key: ValueKey('ats-empty'));
    }

    final score = (_atsAnalysis!['ats_score'] as num?)?.toInt() ?? 0;
    final fitTier = _atsAnalysis!['fit_tier']?.toString() ?? 'Match';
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

    final Color tierColor = score >= 80
        ? semantics.success
        : score >= 60
        ? scheme.primary
        : score >= 40
        ? semantics.warning
        : scheme.error;
    final Color tierBg = score >= 80
        ? semantics.successBg
        : score >= 60
        ? scheme.primaryContainer
        : score >= 40
        ? semantics.warningBg
        : semantics.errorBg;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(child: SectionHeader(title: 'Resume match')),
            AppStatusBadge(
              label: '$score% · $fitTier',
              foregroundColor: tierColor,
              backgroundColor: tierBg,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LinearProgressIndicator(
                value: (score / 100.0).clamp(0.0, 1.0),
                minHeight: 8,
                borderRadius: BorderRadius.circular(AppSpacing.xs),
                backgroundColor: scheme.outlineVariant,
                valueColor: AlwaysStoppedAnimation<Color>(tierColor),
              ),
              const SizedBox(height: AppSpacing.lg),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  AppStatusBadge(
                    label: 'Format $formatScore/100',
                    foregroundColor: formatScore >= 80
                        ? semantics.success
                        : semantics.warning,
                    backgroundColor: formatScore >= 80
                        ? semantics.successBg
                        : semantics.warningBg,
                  ),
                  AppStatusBadge(
                    label: hasMetrics ? '$metricCount metrics' : 'No metrics',
                    foregroundColor: hasMetrics
                        ? semantics.success
                        : semantics.warning,
                    backgroundColor: hasMetrics
                        ? semantics.successBg
                        : semantics.warningBg,
                  ),
                  AppStatusBadge(
                    label: bulletVerbs.isNotEmpty
                        ? '${bulletVerbs.length} action verbs'
                        : 'Few action verbs',
                    foregroundColor: bulletVerbs.isNotEmpty
                        ? semantics.success
                        : semantics.warning,
                    backgroundColor: bulletVerbs.isNotEmpty
                        ? semantics.successBg
                        : semantics.warningBg,
                  ),
                ],
              ),
              if (matchedSkills.isNotEmpty) ...[
                const Divider(height: AppSpacing.xl),
                Text('Matched keywords', style: theme.textTheme.titleSmall),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: matchedSkills
                      .map(
                        (s) => AppStatusBadge(
                          icon: Icons.check_rounded,
                          label: s,
                          foregroundColor: semantics.success,
                          backgroundColor: semantics.successBg,
                        ),
                      )
                      .toList(),
                ),
              ],
              if (missingSkills.isNotEmpty) ...[
                const Divider(height: AppSpacing.xl),
                Text('Missing keywords', style: theme.textTheme.titleSmall),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: missingSkills
                      .map(
                        (s) => AppStatusBadge(
                          icon: Icons.add_circle_outline_rounded,
                          label: s,
                          foregroundColor: semantics.warning,
                          backgroundColor: semantics.warningBg,
                        ),
                      )
                      .toList(),
                ),
              ],
              if (suggestions.isNotEmpty) ...[
                const Divider(height: AppSpacing.xl),
                Text('Suggestions', style: theme.textTheme.titleSmall),
                const SizedBox(height: AppSpacing.sm),
                for (final sug in suggestions)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('• ', style: theme.textTheme.bodyMedium),
                        Expanded(
                          child: Text(sug, style: theme.textTheme.bodyMedium),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
