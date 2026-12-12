import 'package:flutter/material.dart';
import '../../models/models.dart';
import '../../services/recruiter_service.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../utils/document_viewer_helper.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/document_verification_modal.dart';
import 'offer_setup_modal.dart';

class CandidateDetailScreen extends StatefulWidget {
  final Candidate candidate;
  final VoidCallback onBack;
  final VoidCallback onScheduleInterview;
  final VoidCallback onSendMessage;

  const CandidateDetailScreen({
    super.key,
    required this.candidate,
    required this.onBack,
    required this.onScheduleInterview,
    required this.onSendMessage,
  });

  @override
  State<CandidateDetailScreen> createState() => _CandidateDetailScreenState();
}

class _CandidateDetailScreenState extends State<CandidateDetailScreen> {
  late String _validationStatus;
  final RecruiterService _recruiterService = RecruiterService();
  Map<String, dynamic>? _ugDocument;
  Map<String, dynamic>? _resumeDocument;
  bool _isLoadingDocs = true;
  late List<String> _skills;

  @override
  void initState() {
    super.initState();
    _validationStatus = widget.candidate.validationStatus;
    _skills = List<String>.from(widget.candidate.skills);
    _fetchAcademicAndDocs();
  }

  Future<void> _fetchAcademicAndDocs() async {
    try {
      final record = await _recruiterService.getStudentAcademicRecord(
        widget.candidate.id,
      );
      if (mounted && record != null) {
        setState(() {
          _ugDocument = record['ug_document'] as Map<String, dynamic>?;
          _resumeDocument = record['resume_document'] as Map<String, dynamic>?;
          if (record['skills'] is List &&
              (record['skills'] as List).isNotEmpty) {
            final fetched = (record['skills'] as List)
                .map((e) => e.toString().trim())
                .where((s) => s.isNotEmpty);
            _skills = {..._skills, ...fetched}.toList();
          }
          _isLoadingDocs = false;
        });
        return;
      }
    } catch (_) {}
    if (mounted) {
      setState(() => _isLoadingDocs = false);
    }
  }

  void _markValidation(String newStatus) {
    final semantics = AppSemanticColors.of(context);
    final errorColor = Theme.of(context).colorScheme.error;

    setState(() => _validationStatus = newStatus);
    final statusText = newStatus == 'valid'
        ? 'Valid'
        : newStatus == 'not_valid'
        ? 'Not Valid'
        : 'Pending Review';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${widget.candidate.name} marked as $statusText.'),
        backgroundColor: newStatus == 'valid'
            ? semantics.success
            : newStatus == 'not_valid'
            ? errorColor
            : semantics.warning,
      ),
    );
  }

  Future<void> _viewDocument(String? fileUrl, String docTitle) async {
    final doc = docTitle.toLowerCase().contains('undergraduate')
        ? _ugDocument
        : _resumeDocument;
    final filename = doc?['filename']?.toString();

    await DocumentViewerHelper.viewDocument(
      context,
      fileUrl: fileUrl,
      docTitle: docTitle,
      filename: filename,
    );
  }

  Widget _buildDocumentCard({
    required BuildContext context,
    required String title,
    required IconData icon,
    required Map<String, dynamic>? docData,
    String? fallbackUrl,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);

    final hasDoc =
        docData != null || (fallbackUrl != null && fallbackUrl.isNotEmpty);
    final fileUrl = docData?['file_url']?.toString() ?? fallbackUrl;
    final filename =
        docData?['filename']?.toString() ??
        (hasDoc ? '$title.pdf' : 'Not uploaded');
    final docId =
        docData?['document_id']?.toString() ??
        (hasDoc ? 'doc_${title.toLowerCase().replaceAll(' ', '_')}' : null);
    final status =
        docData?['processing_status']?.toString() ??
        (hasDoc ? 'VERIFIED' : 'MISSING');
    final isPending = status == 'MANUAL_REVIEW' || status == 'REVIEW_REQUIRED';

    return AppCard(
      borderColor: isPending ? semantics.warning.withValues(alpha: 0.45) : null,
      onTap: () => _viewDocument(fileUrl, title),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: isPending ? semantics.warningBg : scheme.primaryContainer,
              borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
            ),
            child: Icon(
              isPending ? Icons.rate_review_rounded : icon,
              color: isPending ? semantics.warning : scheme.primary,
              size: 22,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleSmall),
                const SizedBox(height: 2),
                Text(
                  isPending
                      ? 'Pending review'
                      : (hasDoc ? filename : 'Not uploaded'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isPending || !hasDoc
                        ? semantics.warning
                        : semantics.textSecondary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          if (hasDoc && docId != null)
            ActionChip(
              avatar: Icon(
                isPending ? Icons.verified_user_rounded : Icons.verified_rounded,
                size: 16,
                color: isPending ? semantics.warning : semantics.success,
              ),
              label: Text(isPending ? 'Verify' : 'Verified'),
              onPressed: () async {
                final changed = await DocumentVerificationModal.show(
                  context,
                  documentId: docId,
                  documentTitle: title,
                  studentName: widget.candidate.name,
                  studentId: widget.candidate.id,
                  filename: filename,
                  fileUrl: fileUrl,
                  initialData: docData?['extracted_data'] as Map<String, dynamic>?,
                );
                if (changed == true) {
                  _fetchAcademicAndDocs();
                }
              },
            )
          else
            AppStatusBadge(
              label: 'Missing',
              foregroundColor: semantics.warning,
              backgroundColor: semantics.warningBg,
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);
    final candidate = widget.candidate;

    final double matchScoreOutOf10;
    if (candidate.matchScore > 10.0) {
      matchScoreOutOf10 = (candidate.matchScore / 10.0).clamp(0.0, 10.0);
    } else if (candidate.matchScore > 0 && candidate.matchScore <= 1.0) {
      matchScoreOutOf10 = (candidate.matchScore * 10.0).clamp(0.0, 10.0);
    } else {
      matchScoreOutOf10 = candidate.matchScore.clamp(0.0, 10.0);
    }

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: widget.onBack,
        ),
        title: const Text('Candidate Profile'),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: AppSpacing.screen(context),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppCard(
                    child: Column(
                      children: [
                        Row(
                          children: [
                            AppAvatar(
                              radius: 30,
                              imageUrl: candidate.avatarUrl,
                              fallbackText: candidate.name,
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    candidate.name,
                                    style: theme.textTheme.titleLarge,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    candidate.roleTitle,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: scheme.primary,
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(
                                    '${candidate.education} • CGPA ${candidate.cgpa.toStringAsFixed(2)}',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: semantics.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: AppSpacing.xl),
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.sm,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              AppStatusBadge(
                                icon: Icons.bolt_rounded,
                                label:
                                    '${matchScoreOutOf10.toStringAsFixed(1)}/10 Match',
                                foregroundColor: semantics.success,
                                backgroundColor: semantics.successBg,
                              ),
                              AppStatusBadge(
                                icon: _validationStatus == 'valid'
                                    ? Icons.check_circle_rounded
                                    : _validationStatus == 'not_valid'
                                    ? Icons.cancel_rounded
                                    : Icons.schedule_rounded,
                                label: _validationStatus == 'valid'
                                    ? 'Valid'
                                    : _validationStatus == 'not_valid'
                                    ? 'Not Valid'
                                    : 'Pending Review',
                                foregroundColor: _validationStatus == 'valid'
                                    ? semantics.success
                                    : _validationStatus == 'not_valid'
                                    ? scheme.error
                                    : semantics.warning,
                                backgroundColor: _validationStatus == 'valid'
                                    ? semantics.successBg
                                    : _validationStatus == 'not_valid'
                                    ? semantics.errorBg
                                    : semantics.warningBg,
                              ),
                            ],
                          ),
                        ),
                        if (candidate.isAutoApplied) ...[
                          const SizedBox(height: AppSpacing.md),
                          AppStatusBadge(
                            icon: Icons.verified_user_rounded,
                            label: 'Auto-applied · Approved by student',
                            foregroundColor: scheme.primary,
                            backgroundColor: scheme.primaryContainer,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  const SectionHeader(title: 'Verification'),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => _markValidation('valid'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _validationStatus == 'valid'
                                ? semantics.success
                                : semantics.successBg,
                            foregroundColor: _validationStatus == 'valid'
                                ? Colors.white
                                : semantics.success,
                            elevation: 0,
                            minimumSize: const Size(0, AppSpacing.minTapTarget),
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.sm,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                AppSpacing.cardRadius,
                              ),
                              side: BorderSide(
                                color: semantics.success.withValues(alpha: 0.4),
                              ),
                            ),
                          ),
                          icon: const Icon(
                            Icons.check_circle_rounded,
                            size: 18,
                          ),
                          label: const Text(
                            'Mark Valid',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => _markValidation('not_valid'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _validationStatus == 'not_valid'
                                ? scheme.error
                                : semantics.errorBg,
                            foregroundColor: _validationStatus == 'not_valid'
                                ? Colors.white
                                : scheme.error,
                            elevation: 0,
                            minimumSize: const Size(0, AppSpacing.minTapTarget),
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.sm,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                AppSpacing.cardRadius,
                              ),
                              side: BorderSide(
                                color: scheme.error.withValues(alpha: 0.4),
                              ),
                            ),
                          ),
                          icon: const Icon(Icons.cancel_rounded, size: 18),
                          label: const Text(
                            'Not Valid',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      if (_validationStatus != 'pending') ...[
                        const SizedBox(width: AppSpacing.xs),
                        IconButton(
                          tooltip: 'Reset to pending',
                          icon: Icon(
                            Icons.restart_alt_rounded,
                            color: semantics.warning,
                          ),
                          onPressed: () => _markValidation('pending'),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  Row(
                    children: [
                      const Expanded(child: SectionHeader(title: 'Skills')),
                      Text(
                        '${_skills.length} total',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: semantics.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppCard(
                    child: SizedBox(
                      width: double.infinity,
                      child: _skills.isNotEmpty
                          ? Wrap(
                              spacing: AppSpacing.sm,
                              runSpacing: AppSpacing.sm,
                              children: _skills
                                  .map((skill) => Chip(label: Text(skill)))
                                  .toList(),
                            )
                          : Text(
                              'No skills listed.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: semantics.textSecondary,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  const SectionHeader(title: 'Skill gaps'),
                  const SizedBox(height: AppSpacing.sm),
                  AppCard(
                    child: SizedBox(
                      width: double.infinity,
                      child: candidate.skillGaps.isNotEmpty
                          ? Wrap(
                              spacing: AppSpacing.sm,
                              runSpacing: AppSpacing.sm,
                              children: candidate.skillGaps
                                  .map(
                                    (gap) => AppStatusBadge(
                                      icon: Icons.warning_amber_rounded,
                                      label: gap,
                                      foregroundColor: semantics.warning,
                                      backgroundColor: semantics.warningBg,
                                    ),
                                  )
                                  .toList(),
                            )
                          : Text(
                              'No skill gaps identified for this role.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: semantics.success,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  const SectionHeader(title: 'Academics'),
                  const SizedBox(height: AppSpacing.sm),
                  AppCard(
                    child: Row(
                      children: [
                        Icon(
                          Icons.school_rounded,
                          color: scheme.primary,
                          size: 24,
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Current CGPA',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: semantics.textSecondary,
                                ),
                              ),
                              Text(
                                '${candidate.cgpa.toStringAsFixed(2)} / 10.0',
                                style: theme.textTheme.titleMedium,
                              ),
                            ],
                          ),
                        ),
                        AppStatusBadge(
                          label: candidate.activeBacklogs == 0
                              ? '0 backlogs'
                              : '${candidate.activeBacklogs} active backlog${candidate.activeBacklogs == 1 ? '' : 's'}',
                          foregroundColor: candidate.activeBacklogs == 0
                              ? semantics.success
                              : scheme.error,
                          backgroundColor: candidate.activeBacklogs == 0
                              ? semantics.successBg
                              : semantics.errorBg,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  const SectionHeader(title: 'Documents'),
                  const SizedBox(height: AppSpacing.sm),
                  if (_isLoadingDocs)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
                      child: Center(
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        ),
                      ),
                    )
                  else ...[
                    _buildDocumentCard(
                      context: context,
                      title: 'Undergraduate Result',
                      icon: Icons.assignment_turned_in_rounded,
                      docData: _ugDocument,
                      fallbackUrl:
                          _ugDocument?['file_url'] ?? candidate.ugMarksheetUrl,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _buildDocumentCard(
                      context: context,
                      title: 'Resume Document',
                      icon: Icons.description_rounded,
                      docData: _resumeDocument,
                      fallbackUrl:
                          _resumeDocument?['file_url'] ?? candidate.resumeUrl,
                    ),
                  ],
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: scheme.surface,
              border: Border(top: BorderSide(color: scheme.outlineVariant)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: AppSpacing.minTapTarget,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        OfferSetupModal.show(
                          context,
                          driveId: '',
                          studentId: widget.candidate.id,
                          candidateName: widget.candidate.name,
                          companyName: 'Company',
                          roleTitle: widget.candidate.roleTitle,
                        );
                      },
                      icon: Icon(
                        Icons.workspace_premium_rounded,
                        color: semantics.success,
                        size: 18,
                      ),
                      label: Text(
                        'Setup Offer Package',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: semantics.success),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: semantics.success),
                        minimumSize: const Size(0, AppSpacing.minTapTarget),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            AppSpacing.cardRadius,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: widget.onSendMessage,
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, AppSpacing.minTapTarget),
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                AppSpacing.cardRadius,
                              ),
                            ),
                          ),
                          icon: const Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 18,
                          ),
                          label: const Text(
                            'Message',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _validationStatus == 'not_valid'
                              ? null
                              : widget.onScheduleInterview,
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(0, AppSpacing.minTapTarget),
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                AppSpacing.cardRadius,
                              ),
                            ),
                          ),
                          icon: const Icon(
                            Icons.calendar_month_rounded,
                            size: 18,
                          ),
                          label: const Text(
                            'Schedule',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
