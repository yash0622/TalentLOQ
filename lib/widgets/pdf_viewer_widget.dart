import 'package:flutter/material.dart';
import '../core/motion/app_motion.dart';
import '../theme/app_spacing.dart';
import '../utils/document_viewer_helper.dart';
import 'app_ui.dart';

/// Card that defers downloading/opening a PDF until the user taps it.
class DeferredPdfViewerCard extends StatefulWidget {
  final String pdfUrl;
  final String title;
  final String subtitle;
  final IconData icon;

  const DeferredPdfViewerCard({
    super.key,
    required this.pdfUrl,
    this.title = 'PDF attachment',
    this.subtitle = 'Tap to view PDF',
    this.icon = Icons.picture_as_pdf_rounded,
  });

  @override
  State<DeferredPdfViewerCard> createState() => _DeferredPdfViewerCardState();
}

class _DeferredPdfViewerCardState extends State<DeferredPdfViewerCard> {
  bool _isOpening = false;

  Future<void> _handlePdfTap() async {
    if (_isOpening) return;
    setState(() => _isOpening = true);
    try {
      await DocumentViewerHelper.viewDocument(
        context,
        fileUrl: widget.pdfUrl,
        docTitle: widget.title,
        filename: widget.subtitle,
      );
    } finally {
      if (mounted) setState(() => _isOpening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      onTap: _isOpening ? null : _handlePdfTap,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: theme.colorScheme.error.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
            ),
            child: Icon(widget.icon, color: theme.colorScheme.error, size: 22),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.title,
                  style: theme.textTheme.titleSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  widget.subtitle,
                  style: theme.textTheme.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          ElevatedButton.icon(
            onPressed: _isOpening ? null : _handlePdfTap,
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(100, AppSpacing.minTapTarget),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            ),
            icon: _isOpening
                ? const SizedBox.shrink()
                : const Icon(Icons.remove_red_eye_rounded, size: 18),
            label: AppLoadingSwitcher(
              isLoading: _isOpening,
              spinnerSize: 16,
              child: const Text('View PDF'),
            ),
          ),
        ],
      ),
    );
  }
}
