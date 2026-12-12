import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../mock_data/mock_data.dart';
import '../../models/models.dart';
import '../../services/drive_service.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/app_ui.dart';
import 'offer_setup_modal.dart';

class RoundResultScreen extends StatefulWidget {
  final String driveId;
  final Map<String, dynamic> applicantData;
  final VoidCallback? onUpdated;

  const RoundResultScreen({
    super.key,
    required this.driveId,
    required this.applicantData,
    this.onUpdated,
  });

  @override
  State<RoundResultScreen> createState() => _RoundResultScreenState();
}

class _RoundResultScreenState extends State<RoundResultScreen> {
  final DriveService _driveService = DriveService();
  final TextEditingController _messageController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _recordResult(String result) async {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);

    setState(() => _isSubmitting = true);
    final studentId =
        (widget.applicantData['student_id'] ??
                widget.applicantData['user_id'] ??
                widget.applicantData['id'] ??
                '')
            .toString();
    final res = await _driveService.updateCandidateRound(
      widget.driveId,
      studentId,
      result,
      customMessage: _messageController.text,
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (res != null) {
      final studentName =
          (widget.applicantData['name'] ??
                  widget.applicantData['full_name'] ??
                  widget.applicantData['student_name'] ??
                  'Candidate')
              .toString();
      final customNote = _messageController.text.trim();
      final msgText = customNote.isNotEmpty
          ? 'Hi $studentName, you passed this round and moved forward.\nNote: $customNote'
          : 'Hi $studentName, you passed this round and moved to the next round.';

      try {
        final convIndex = MockData.conversations.indexWhere(
          (c) =>
              c.id == studentId ||
              c.partnerName.toLowerCase() == studentName.toLowerCase(),
        );
        Conversation conv;
        if (convIndex != -1) {
          conv = MockData.conversations[convIndex];
          conv.lastMessage = msgText;
          conv.time = 'Just now';
          conv.unreadCount += 1;
        } else {
          conv = Conversation(
            id: studentId.isNotEmpty
                ? studentId
                : 'conv-${DateTime.now().millisecondsSinceEpoch}',
            partnerName: studentName,
            partnerRole: 'Applicant',
            avatarUrl: '',
            lastMessage: msgText,
            time: 'Just now',
            unreadCount: 1,
            isOnline: true,
          );
          MockData.conversations.insert(0, conv);
        }

        final chatMsg = ChatMessage(
          id: 'msg-${DateTime.now().millisecondsSinceEpoch}',
          senderId: 'recruiter',
          senderName: 'Placement office',
          text: msgText,
          time: 'Just now',
          isMe: true,
        );

        MockData.conversationMessages
            .putIfAbsent(conv.id, () => [])
            .add(chatMsg);
      } catch (_) {}

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result == 'pass'
                ? 'Candidate advanced and notified.'
                : 'Candidate marked not selected.',
          ),
          backgroundColor: result == 'pass'
              ? semantics.success
              : theme.colorScheme.error,
        ),
      );
      widget.onUpdated?.call();
      Navigator.pop(context);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Could not update round result.'),
          backgroundColor: theme.colorScheme.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);

    final app = widget.applicantData;
    final name =
        (app['name'] ??
                app['full_name'] ??
                app['student_name'] ??
                'Candidate')
            .toString();
    final cgpa = (app['cgpa'] ?? app['CGPA'] ?? '--').toString();
    final course = (app['course'] ?? app['degree'] ?? '').toString();
    final isEligible = app['is_eligible'] ?? app['meets_cgpa_criteria'] ?? true;
    final currentRound = app['current_round'] ?? 0;
    final finalOutcome = (app['final_outcome'] ?? app['status'] ?? 'in_progress')
        .toString()
        .toLowerCase();
    final roundHistory = (app['round_history'] as List?) ?? [];

    return AppScreenScaffold(
      title: 'Round result',
      scrollable: true,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppCard(
            child: Row(
              children: [
                AppAvatar(radius: 26, imageUrl: '', fallbackText: name),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: theme.textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                        [
                          if (course.isNotEmpty) course,
                          'CGPA $cgpa',
                        ].join(' • '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: semantics.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      AppStatusBadge(
                        icon: isEligible
                            ? Icons.check_circle_rounded
                            : Icons.warning_amber_rounded,
                        label: isEligible ? 'Eligible' : 'Below cutoff',
                        foregroundColor: isEligible
                            ? semantics.success
                            : semantics.warning,
                        backgroundColor: isEligible
                            ? semantics.successBg
                            : semantics.warningBg,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          const SectionHeader(title: 'Current status'),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            child: Column(
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.layers_outlined,
                      size: 18,
                      color: semantics.textSecondary,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'Completed rounds',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: semantics.textSecondary,
                        ),
                      ),
                    ),
                    Text('$currentRound', style: theme.textTheme.titleSmall),
                  ],
                ),
                const Divider(height: AppSpacing.xl),
                Row(
                  children: [
                    Icon(
                      Icons.flag_outlined,
                      size: 18,
                      color: semantics.textSecondary,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'Outcome',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: semantics.textSecondary,
                        ),
                      ),
                    ),
                    AppStatusBadge(
                      label: finalOutcome.replaceAll('_', ' '),
                      foregroundColor: finalOutcome == 'selected'
                          ? semantics.success
                          : finalOutcome == 'rejected'
                          ? scheme.error
                          : scheme.primary,
                      backgroundColor: finalOutcome == 'selected'
                          ? semantics.successBg
                          : finalOutcome == 'rejected'
                          ? semantics.errorBg
                          : scheme.primaryContainer,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          const SectionHeader(title: 'Round history'),
          const SizedBox(height: AppSpacing.sm),
          if (roundHistory.isEmpty)
            const AppCard(
              child: EmptyState(
                icon: Icons.history_rounded,
                message: 'No rounds recorded yet',
              ),
            )
          else
            AppCard(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Column(
                children: roundHistory.map<Widget>((rh) {
                  final item = rh as Map;
                  final rNum = item['round_number'] ?? 1;
                  final rName = item['round_name'] ?? 'Round';
                  final rRes = (item['result'] ?? 'pending').toString();
                  final passed = rRes.toLowerCase() == 'pass';

                  return ListTile(
                    dense: true,
                    leading: CircleAvatar(
                      radius: 13,
                      backgroundColor: passed
                          ? semantics.success
                          : scheme.error,
                      child: Icon(
                        passed ? Icons.check : Icons.close,
                        size: 14,
                        color: passed
                            ? (ThemeData.estimateBrightnessForColor(semantics.success) == Brightness.dark
                                ? Colors.white
                                : Colors.black)
                            : scheme.onError,
                      ),
                    ),
                    title: Text(
                      'Round $rNum: $rName',
                      style: theme.textTheme.titleSmall,
                    ),
                    subtitle: Text(
                      rRes,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: semantics.textSecondary,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          if (finalOutcome == 'in_progress') ...[
            const SizedBox(height: AppSpacing.xl),
            const SectionHeader(title: 'Record decision'),
            const SizedBox(height: AppSpacing.sm),
            AppTextField(
              controller: _messageController,
              maxLines: 2,
              label: 'Note to applicant (optional)',
              hint: 'e.g. Technical interview tomorrow at 10 AM',
              prefixIcon: Icons.mark_email_unread_outlined,
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: AppButton.primary(
                    label: 'Pass',
                    icon: Icons.check_circle_rounded,
                    isLoading: _isSubmitting,
                    backgroundColor: semantics.success,
                    onPressed: _isSubmitting
                        ? null
                        : () {
                            HapticFeedback.lightImpact();
                            _recordResult('pass');
                          },
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: AppButton.primary(
                    label: 'Fail',
                    icon: Icons.cancel_rounded,
                    isLoading: _isSubmitting,
                    backgroundColor: scheme.error,
                    onPressed: _isSubmitting
                        ? null
                        : () {
                            HapticFeedback.lightImpact();
                            _recordResult('fail');
                          },
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          AppButton.secondary(
            label: 'Setup offer',
            icon: Icons.workspace_premium_rounded,
            foregroundColor: semantics.success,
            onPressed: () {
              final studentId =
                  (app['student_id'] ?? app['user_id'] ?? app['id'] ?? '')
                      .toString();
              OfferSetupModal.show(
                context,
                driveId: widget.driveId,
                studentId: studentId,
                candidateName: name,
                companyName: 'Company',
                roleTitle: (app['role'] ?? app['job_title'] ?? 'Role')
                    .toString(),
                initialOfferData: app['offer_details'] as Map<String, dynamic>?,
              ).then((val) {
                if (val == true) {
                  widget.onUpdated?.call();
                }
              });
            },
          ),
          const SizedBox(height: AppSpacing.xl),
        ],
      ),
    );
  }
}
