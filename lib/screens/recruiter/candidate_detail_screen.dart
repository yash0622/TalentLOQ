import 'package:flutter/material.dart';
import '../../models/models.dart';
import '../../services/recruiter_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/document_viewer_helper.dart';
import '../../widgets/app_avatar.dart';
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
      final record = await _recruiterService.getStudentAcademicRecord(widget.candidate.id);
      if (mounted && record != null) {
        setState(() {
          _ugDocument = record['ug_document'] as Map<String, dynamic>?;
          _resumeDocument = record['resume_document'] as Map<String, dynamic>?;
          if (record['skills'] is List && (record['skills'] as List).isNotEmpty) {
            final fetched = (record['skills'] as List).map((e) => e.toString().trim()).where((s) => s.isNotEmpty);
            _skills = {..._skills, ...fetched}.toList();
          }
          _isLoadingDocs = false;
        });
        return;
      }
    } catch (e) {
      debugPrint('[FETCH ACADEMIC ERROR] $e');
    }
    if (mounted) {
      setState(() => _isLoadingDocs = false);
    }
  }

  void _markValidation(String newStatus) {
    setState(() {
      _validationStatus = newStatus;
    });
    final statusText = newStatus == 'valid'
        ? 'Valid for Role'
        : newStatus == 'not_valid'
            ? 'Not Valid'
            : 'Pending Review';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Candidate "${widget.candidate.name}" marked as $statusText.'),
        backgroundColor: newStatus == 'valid'
            ? AppColors.success
            : newStatus == 'not_valid'
                ? AppColors.error
                : AppColors.warning,
      ),
    );
  }

  Future<void> _viewDocument(String? fileUrl, String docTitle) async {
    final filename = docTitle.toLowerCase().contains('undergraduate')
        ? (_ugDocument?['filename']?.toString())
        : (_resumeDocument?['filename']?.toString());

    await DocumentViewerHelper.viewDocument(
      context,
      fileUrl: fileUrl,
      docTitle: docTitle,
      filename: filename,
    );
  }

  Widget _buildDocumentCard({
    required BuildContext context,
    required bool isDark,
    required String title,
    required IconData icon,
    required Map<String, dynamic>? docData,
    String? fallbackUrl,
  }) {
    final hasDoc = docData != null || (fallbackUrl != null && fallbackUrl.isNotEmpty);
    final fileUrl = docData?['file_url']?.toString() ?? fallbackUrl;
    final filename = docData?['filename']?.toString() ?? (hasDoc ? '$title.pdf' : 'Not uploaded');
    final docId = docData?['document_id']?.toString() ?? (hasDoc ? 'doc_${title.toLowerCase().replaceAll(' ', '_')}' : null);
    final status = docData?['processing_status']?.toString() ?? (hasDoc ? 'VERIFIED' : 'MISSING');
    final isPending = status == 'MANUAL_REVIEW' || status == 'REVIEW_REQUIRED';

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isPending
              ? AppColors.warning.withValues(alpha: 0.5)
              : (isDark ? AppColors.darkOutlineVariant : AppColors.lightOutlineVariant),
          width: isPending ? 1.5 : 1.0,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _viewDocument(fileUrl, title),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: isPending
                      ? AppColors.warning.withValues(alpha: 0.15)
                      : AppColors.lightPrimary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isPending ? Icons.rate_review_rounded : icon,
                  color: isPending ? AppColors.warning : AppColors.lightPrimary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isPending
                          ? 'Queued for Coordinator Review'
                          : (hasDoc ? filename : 'Document not uploaded yet'),
                      style: TextStyle(
                        fontSize: 11,
                        color: isPending
                            ? AppColors.warning
                            : (hasDoc
                                ? (isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary)
                                : AppColors.warning),
                        fontWeight: isPending ? FontWeight.w600 : FontWeight.normal,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (isPending && docId != null) ...[
                InkWell(
                  onTap: () async {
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
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.warning, width: 1.2),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.verified_user_rounded, color: AppColors.warning, size: 13),
                        SizedBox(width: 4),
                        Text(
                          'Quick Verify',
                          style: TextStyle(color: AppColors.warning, fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.lightTextSecondary),
              ] else if (hasDoc) ...[
                InkWell(
                  onTap: docId != null
                      ? () async {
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
                        }
                      : null,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.successLightBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.verified_rounded, color: AppColors.success, size: 12),
                        SizedBox(width: 4),
                        Text(
                          'Verified',
                          style: TextStyle(color: AppColors.success, fontSize: 10, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.lightTextSecondary),
              ] else ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'Missing',
                    style: TextStyle(color: AppColors.warning, fontSize: 10, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final candidate = widget.candidate;

    // Normalize match score to 0 - 10 scale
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
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: widget.onBack,
        ),
        title: const Text('Candidate Profile'),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Candidate Header Card
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              AppAvatar(
                                radius: 32,
                                imageUrl: candidate.avatarUrl,
                                fallbackText: candidate.name,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      candidate.name,
                                      style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      candidate.roleTitle,
                                      style: theme.textTheme.bodyMedium?.copyWith(
                                        color: isDark ? AppColors.darkPrimary : AppColors.lightPrimary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${candidate.education} • CGPA ${candidate.cgpa.toStringAsFixed(2)}',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          const Divider(height: 1),
                          const SizedBox(height: 12),
                          // Match Score & Validation Status (Wrap prevents overflow on narrow screens)
                          SizedBox(
                            width: double.infinity,
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: AppColors.successLightBg,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.bolt_rounded, color: AppColors.success, size: 15),
                                      const SizedBox(width: 4),
                                      Text(
                                        '${matchScoreOutOf10.toStringAsFixed(1)}/10 Match',
                                        style: const TextStyle(
                                          color: AppColors.success,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: _validationStatus == 'valid'
                                        ? AppColors.successLightBg
                                        : _validationStatus == 'not_valid'
                                            ? AppColors.error.withValues(alpha: 0.14)
                                            : AppColors.warning.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        _validationStatus == 'valid'
                                            ? Icons.check_circle_rounded
                                            : _validationStatus == 'not_valid'
                                                ? Icons.cancel_rounded
                                                : Icons.schedule_rounded,
                                        size: 14,
                                        color: _validationStatus == 'valid'
                                            ? AppColors.success
                                            : _validationStatus == 'not_valid'
                                                ? AppColors.error
                                                : AppColors.warning,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        _validationStatus == 'valid'
                                            ? 'Valid'
                                            : _validationStatus == 'not_valid'
                                                ? 'Not Valid'
                                                : 'Pending Review',
                                        style: TextStyle(
                                          color: _validationStatus == 'valid'
                                              ? AppColors.success
                                              : _validationStatus == 'not_valid'
                                                  ? AppColors.error
                                                  : AppColors.warning,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 11.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (candidate.isAutoApplied) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppColors.primaryLightBg,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.verified_user_rounded, color: AppColors.lightPrimary, size: 14),
                                  SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      'Auto-applied · Approved by student',
                                      style: TextStyle(fontSize: 11, color: AppColors.lightPrimary, fontWeight: FontWeight.w600),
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
                  const SizedBox(height: 16),

                  // Verification Controls
                  Text('Verification', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => _markValidation('valid'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _validationStatus == 'valid' ? AppColors.success : AppColors.success.withValues(alpha: 0.14),
                            foregroundColor: _validationStatus == 'valid' ? Colors.white : AppColors.success,
                            elevation: _validationStatus == 'valid' ? 2 : 0,
                            minimumSize: const Size(0, 46),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(color: AppColors.success.withValues(alpha: 0.4)),
                            ),
                          ),
                          icon: const Icon(Icons.check_circle_rounded, size: 18),
                          label: const Text(
                            'Mark Valid',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => _markValidation('not_valid'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _validationStatus == 'not_valid' ? AppColors.error : AppColors.error.withValues(alpha: 0.14),
                            foregroundColor: _validationStatus == 'not_valid' ? Colors.white : AppColors.error,
                            elevation: _validationStatus == 'not_valid' ? 2 : 0,
                            minimumSize: const Size(0, 46),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(color: AppColors.error.withValues(alpha: 0.4)),
                            ),
                          ),
                          icon: const Icon(Icons.cancel_rounded, size: 18),
                          label: const Text(
                            'Not Valid',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      if (_validationStatus != 'pending') ...[
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 46,
                          height: 46,
                          child: IconButton(
                            tooltip: 'Reset to Pending',
                            icon: const Icon(Icons.restart_alt_rounded, color: AppColors.warning),
                            onPressed: () => _markValidation('pending'),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Skills
                  Row(
                    children: [
                      Text('Skills', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                      const Spacer(),
                      Text(
                        '${_skills.length} total',
                        style: const TextStyle(fontSize: 12, color: AppColors.lightTextSecondary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Card(
                    child: SizedBox(
                      width: double.infinity,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: _skills.isNotEmpty
                            ? Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: _skills.map((skill) {
                                  return Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: isDark ? AppColors.darkSurfaceContainerHigh : const Color(0xFFF1F5F9),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: isDark ? AppColors.darkOutlineVariant : const Color(0xFFE2E8F0),
                                        width: 0.8,
                                      ),
                                    ),
                                    child: Text(
                                      skill,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w500,
                                        color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              )
                            : const Text('No skills listed.', style: TextStyle(fontSize: 12, color: AppColors.lightTextSecondary)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Skill Gaps
                  Text('Skill Gaps', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Card(
                    child: SizedBox(
                      width: double.infinity,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: candidate.skillGaps.isNotEmpty
                            ? Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: candidate.skillGaps.map((gap) {
                                  return Chip(
                                    avatar: const Icon(Icons.warning_amber_rounded, color: AppColors.warning, size: 16),
                                    label: Text(gap, style: const TextStyle(fontSize: 11)),
                                    backgroundColor: AppColors.warning.withValues(alpha: 0.1),
                                    side: BorderSide(color: AppColors.warning.withValues(alpha: 0.3)),
                                  );
                                }).toList(),
                              )
                            : const Text('No skill gaps identified for this role.', style: TextStyle(fontSize: 12, color: AppColors.success)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Academics
                  Text('Academics', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: isDark ? AppColors.darkSurfaceContainerHigh : AppColors.lightSurfaceContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(Icons.school_rounded, color: AppColors.lightPrimary, size: 24),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Current CGPA',
                                  style: TextStyle(fontSize: 11.5, color: AppColors.lightTextSecondary, fontWeight: FontWeight.w500),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${candidate.cgpa.toStringAsFixed(2)} / 10.0',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                ),
                              ],
                            ),
                          ),
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: candidate.activeBacklogs == 0 ? AppColors.successLightBg : AppColors.error.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                candidate.activeBacklogs == 0
                                    ? '0 Backlogs'
                                    : '${candidate.activeBacklogs} Active Backlog${candidate.activeBacklogs == 1 ? '' : 's'}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: candidate.activeBacklogs == 0 ? AppColors.success : AppColors.error,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Documents
                  Text('Documents', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  if (_isLoadingDocs)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 14),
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
                      isDark: isDark,
                      title: 'Undergraduate Result',
                      icon: Icons.assignment_turned_in_rounded,
                      docData: _ugDocument,
                      fallbackUrl: _ugDocument?['file_url'] ?? candidate.ugMarksheetUrl,
                    ),
                    const SizedBox(height: 10),
                    _buildDocumentCard(
                      context: context,
                      isDark: isDark,
                      title: 'Resume Document',
                      icon: Icons.description_rounded,
                      docData: _resumeDocument,
                      fallbackUrl: _resumeDocument?['file_url'] ?? candidate.resumeUrl,
                    ),
                  ],
                ],
              ),
            ),
          ),

          // Bottom Action Bar
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
              border: Border(
                top: BorderSide(
                  color: isDark ? AppColors.darkOutlineVariant : AppColors.lightOutlineVariant,
                ),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: 46,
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
                      icon: const Icon(Icons.workspace_premium_rounded, color: AppColors.success, size: 18),
                      label: const Text(
                        'Setup Offer Package',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: AppColors.success),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppColors.success, width: 1.4),
                        minimumSize: const Size(0, 46),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: widget.onSendMessage,
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 46),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                          label: const Text(
                            'Message',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _validationStatus == 'not_valid' ? null : widget.onScheduleInterview,
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(0, 46),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          icon: const Icon(Icons.calendar_month_rounded, size: 18),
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
