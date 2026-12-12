import 'package:flutter/material.dart';
import '../core/motion/app_motion.dart';
import '../core/navigation/app_route.dart';
import '../services/recruiter_service.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';
import '../utils/document_viewer_helper.dart';

class DocumentVerificationModal extends StatefulWidget {
  final String documentId;
  final String documentTitle;
  final String? studentName;
  final String? studentId;
  final String? filename;
  final String? fileUrl;
  final Map<String, dynamic>? initialData;

  const DocumentVerificationModal({
    super.key,
    required this.documentId,
    required this.documentTitle,
    this.studentName,
    this.studentId,
    this.filename,
    this.fileUrl,
    this.initialData,
  });

  static Future<bool?> show(
    BuildContext context, {
    required String documentId,
    required String documentTitle,
    String? studentName,
    String? studentId,
    String? filename,
    String? fileUrl,
    Map<String, dynamic>? initialData,
  }) {
    return AppRoute.showBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => DocumentVerificationModal(
        documentId: documentId,
        documentTitle: documentTitle,
        studentName: studentName,
        studentId: studentId,
        filename: filename,
        fileUrl: fileUrl,
        initialData: initialData,
      ),
    );
  }

  @override
  State<DocumentVerificationModal> createState() => _DocumentVerificationModalState();
}

class _DocumentVerificationModalState extends State<DocumentVerificationModal> {
  final RecruiterService _recruiterService = RecruiterService();

  bool _isExtracting = false;
  bool _isSubmitting = false;
  String? _statusMessage;

  // Editable Form Controllers
  final TextEditingController _cgpaController = TextEditingController();
  final TextEditingController _backlogsController = TextEditingController();
  final TextEditingController _percentageController = TextEditingController();
  final TextEditingController _boardController = TextEditingController();
  final TextEditingController _yearController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  Map<String, dynamic> _extractedData = {};

  @override
  void initState() {
    super.initState();
    if (widget.initialData != null) {
      _populateFromData(widget.initialData!);
    }
  }

  void _populateFromData(Map<String, dynamic> data) {
    setState(() {
      _extractedData = Map<String, dynamic>.from(data);

      if (data['cgpa'] != null || data['effective_cgpa'] != null || data['total_cgpa'] != null) {
        final val = data['cgpa'] ?? data['effective_cgpa'] ?? data['total_cgpa'];
        _cgpaController.text = val.toString();
      }

      if (data['active_backlogs'] != null || data['current_backlogs'] != null) {
        final val = data['active_backlogs'] ?? data['current_backlogs'];
        _backlogsController.text = val.toString();
      }

      if (data['percentage'] != null || data['tenth_percentage'] != null || data['twelfth_percentage'] != null) {
        final val = data['percentage'] ?? data['tenth_percentage'] ?? data['twelfth_percentage'];
        _percentageController.text = val.toString();
      }

      if (data['board'] != null || data['board_or_college'] != null || data['university'] != null) {
        final val = data['board'] ?? data['board_or_college'] ?? data['university'];
        _boardController.text = val.toString();
      }

      if (data['passing_year'] != null) {
        _yearController.text = data['passing_year'].toString();
      }
    });
  }

  @override
  void dispose() {
    _cgpaController.dispose();
    _backlogsController.dispose();
    _percentageController.dispose();
    _boardController.dispose();
    _yearController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _viewDocument() async {
    await DocumentViewerHelper.viewDocument(
      context,
      fileUrl: widget.fileUrl,
      docTitle: widget.documentTitle,
      filename: widget.filename,
    );
  }

  Future<void> _runAIExtraction() async {
    setState(() {
      _isExtracting = true;
      _statusMessage = 'Extracting document details...';
    });

    try {
      final res = await _recruiterService.aiExtractDocument(widget.documentId);
      if (mounted) {
        if (res != null && res['extracted_fields'] is Map) {
          final fields = Map<String, dynamic>.from(res['extracted_fields'] as Map);
          _populateFromData(fields);
          setState(() {
            _isExtracting = false;
            _statusMessage = 'Document extraction completed! Review and edit values below.';
          });
        } else {
          setState(() {
            _isExtracting = false;
            _statusMessage = 'Could not extract fields reliably. Enter manually.';
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isExtracting = false;
          _statusMessage = 'Extraction error: $e';
        });
      }
    }
  }

  Future<void> _approveAndSync() async {
    setState(() => _isSubmitting = true);

    final confirmed = Map<String, dynamic>.from(_extractedData);

    if (_cgpaController.text.trim().isNotEmpty) {
      confirmed['cgpa'] = double.tryParse(_cgpaController.text.trim()) ?? 0.0;
    }
    if (_backlogsController.text.trim().isNotEmpty) {
      confirmed['active_backlogs'] = int.tryParse(_backlogsController.text.trim()) ?? 0;
    }
    if (_percentageController.text.trim().isNotEmpty) {
      final p = double.tryParse(_percentageController.text.trim());
      confirmed['percentage'] = p;
      confirmed['tenth_percentage'] = p;
      confirmed['twelfth_percentage'] = p;
    }
    if (_boardController.text.trim().isNotEmpty) {
      confirmed['board'] = _boardController.text.trim();
    }
    if (_yearController.text.trim().isNotEmpty) {
      confirmed['passing_year'] = int.tryParse(_yearController.text.trim());
    }

    final success = await _recruiterService.approveDocument(
      widget.documentId,
      confirmed,
      notes: _notesController.text.trim().isEmpty ? null : _notesController.text.trim(),
    );

    if (mounted) {
      setState(() => _isSubmitting = false);
      if (success) {
        AppToast.show(context, 'Document approved and profile updated.', isSuccess: true);
        Navigator.of(context).pop(true);
      } else {
        AppToast.show(context, 'Couldn\'t approve document. Try again.', isError: true);
      }
    }
  }

  Future<void> _rejectDocument() async {
    final reasonController = TextEditingController();
    try {
      final shouldReject = await AppRoute.showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Reject document'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Enter the reason shown to the student:',
                style: Theme.of(ctx).textTheme.bodyMedium,
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: reasonController,
                decoration: const InputDecoration(
                  hintText: 'e.g. Image is blurry, upload a clearer copy',
                ),
                maxLines: 2,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(ctx).colorScheme.error,
                foregroundColor: Theme.of(ctx).colorScheme.onError,
              ),
              onPressed: () {
                if (reasonController.text.trim().isNotEmpty) {
                  Navigator.pop(ctx, true);
                }
              },
              child: const Text('Reject'),
            ),
          ],
        ),
      );

      if (shouldReject == true && mounted) {
        setState(() => _isSubmitting = true);
        final success = await _recruiterService.rejectDocument(
          widget.documentId,
          reasonController.text.trim(),
        );
        if (mounted) {
          setState(() => _isSubmitting = false);
          if (success) {
            AppToast.show(context, 'Document rejected and student notified.');
            Navigator.of(context).pop(true);
          } else {
            AppToast.show(context, 'Couldn\'t reject document. Try again.', isError: true);
          }
        }
      }
    } finally {
      reasonController.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      ),
      padding: EdgeInsets.only(
        left: AppSpacing.lg,
        right: AppSpacing.lg,
        top: AppSpacing.md,
        bottom: MediaQuery.viewInsetsOf(context).bottom + AppSpacing.xl,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: semantics.warningBg,
                    borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
                  ),
                  child: Icon(Icons.rate_review_rounded, color: semantics.warning, size: 22),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.documentTitle, style: theme.textTheme.titleMedium),
                      if (widget.studentName != null)
                        Text(
                          'Candidate: ${widget.studentName}',
                          style: theme.textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Card(
              color: theme.colorScheme.surfaceContainerLow,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Row(
                  children: [
                    Icon(Icons.attach_file_rounded, size: 20, color: theme.colorScheme.primary),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        widget.filename ?? 'Uploaded document',
                        style: theme.textTheme.labelLarge,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _viewDocument,
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      label: const Text('View file'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isExtracting ? null : _runAIExtraction,
                icon: _isExtracting
                    ? const SizedBox.shrink()
                    : const Icon(Icons.document_scanner_outlined, size: 18),
                label: AppLoadingSwitcher(
                  isLoading: _isExtracting,
                  child: const Text('Extract fields'),
                ),
              ),
            ),
            if (_statusMessage != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
                ),
                child: Text(
                  _statusMessage!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            Text('Verified fields', style: theme.textTheme.titleSmall),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _cgpaController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(labelText: 'CGPA (e.g. 8.45)'),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: TextField(
                    controller: _backlogsController,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(labelText: 'Active backlogs'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _percentageController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(labelText: 'Percentage (%)'),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: TextField(
                    controller: _yearController,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(labelText: 'Passing year'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _boardController,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Board or university'),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _notesController,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'Notes (optional)',
                hintText: 'Add review notes if needed',
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isSubmitting ? null : _rejectDocument,
                    icon: Icon(Icons.cancel_outlined, color: theme.colorScheme.error, size: 18),
                    label: Text(
                      'Reject',
                      style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.error),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: theme.colorScheme.error),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed: _isSubmitting ? null : _approveAndSync,
                    icon: _isSubmitting
                        ? const SizedBox.shrink()
                        : const Icon(Icons.check_circle_rounded, size: 18),
                    label: AppLoadingSwitcher(
                      isLoading: _isSubmitting,
                      child: const Text('Approve & sync'),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: semantics.success,
                      foregroundColor: ThemeData.estimateBrightnessForColor(semantics.success) == Brightness.dark
                          ? Colors.white
                          : Colors.black,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}