import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/motion/app_motion.dart';
import '../../mock_data/mock_data.dart';
import '../../models/models.dart';
import '../../services/interview_service.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/app_ui.dart';

class InterviewSchedulingScreen extends StatefulWidget {
  final Candidate? candidate;
  final VoidCallback onBack;
  final VoidCallback onBookedSuccess;
  final bool showAppBar;

  const InterviewSchedulingScreen({
    super.key,
    this.candidate,
    required this.onBack,
    required this.onBookedSuccess,
    this.showAppBar = true,
  });

  @override
  State<InterviewSchedulingScreen> createState() =>
      _InterviewSchedulingScreenState();
}

class _InterviewSchedulingScreenState extends State<InterviewSchedulingScreen> {
  int _selectedDateIndex = 0;
  int _selectedTimeIndex = 0;
  int _selectedTypeIndex = 0;
  bool _isSubmitting = false;

  final List<String> _dates = const [
    'Thu, Jul 24',
    'Fri, Jul 25',
    'Mon, Jul 28',
    'Tue, Jul 29',
  ];

  final List<String> _times = const [
    '10:00 AM - 10:45 AM',
    '11:30 AM - 12:15 PM',
    '02:00 PM - 02:45 PM',
    '04:00 PM - 04:45 PM',
  ];

  final List<String> _interviewTypes = const [
    'System design',
    'Live coding',
    'Behavioral interview',
  ];

  Future<void> _submitBooking(Candidate targetCandidate) async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    HapticFeedback.lightImpact();

    try {
      await InterviewService().scheduleInterview(
        studentId: targetCandidate.id,
        candidateName: targetCandidate.name,
        date: _dates[_selectedDateIndex],
        timeSlot: _times[_selectedTimeIndex],
        interviewType: _interviewTypes[_selectedTypeIndex],
      );

      if (mounted) {
        AppToast.show(
          context,
          'Interview scheduled with ${targetCandidate.name} for ${_dates[_selectedDateIndex]}.',
          isSuccess: true,
        );
        widget.onBookedSuccess();
      }
    } catch (_) {
      if (mounted) {
        AppToast.show(
          context,
          'Couldn\'t schedule interview. Check your connection and try again.',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final targetCandidate = widget.candidate ??
        (MockData.candidates.isNotEmpty ? MockData.candidates[0] : null);

    return Scaffold(
      appBar: widget.showAppBar
          ? AppBar(
              leading: IconButton(
                tooltip: 'Back',
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: widget.onBack,
              ),
              title: const Text('Schedule interview'),
            )
          : null,
      body: targetCandidate == null
          ? SafeArea(
              child: EmptyState(
                icon: Icons.person_search_rounded,
                message: 'No candidate selected',
                subtitle: 'Choose a candidate first to book a time slot.',
                actionLabel: 'Back',
                onAction: widget.onBack,
              ),
            )
          : Column(
              children: [
                Expanded(
                  child: SafeArea(
                    bottom: false,
                    child: SingleChildScrollView(
                      padding: AppSpacing.screen(context),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AppCard(
                            child: Row(
                              children: [
                                AppAvatar(
                                  radius: 22,
                                  imageUrl: targetCandidate.avatarUrl,
                                  fallbackText: targetCandidate.name,
                                ),
                                const SizedBox(width: AppSpacing.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        targetCandidate.name,
                                        style: theme.textTheme.titleMedium,
                                      ),
                                      Text(
                                        targetCandidate.roleTitle,
                                        style: theme.textTheme.bodyMedium,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xl),
                          const SectionHeader(title: 'Select date'),
                          const SizedBox(height: AppSpacing.md),
                          Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.sm,
                            children: List.generate(_dates.length, (index) {
                              final isSelected = _selectedDateIndex == index;
                              return ChoiceChip(
                                label: Text(_dates[index]),
                                selected: isSelected,
                                onSelected: _isSubmitting
                                    ? null
                                    : (_) {
                                        HapticFeedback.selectionClick();
                                        setState(() => _selectedDateIndex = index);
                                      },
                              );
                            }),
                          ),
                          const SizedBox(height: AppSpacing.xl),
                          const SectionHeader(title: 'Select time slot'),
                          const SizedBox(height: AppSpacing.md),
                          ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: _times.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: AppSpacing.sm),
                            itemBuilder: (context, index) {
                              final isSelected = _selectedTimeIndex == index;
                              return InkWell(
                                onTap: _isSubmitting
                                    ? null
                                    : () {
                                        HapticFeedback.selectionClick();
                                        setState(() => _selectedTimeIndex = index);
                                      },
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.cardRadius,
                                ),
                                child: Container(
                                  constraints: const BoxConstraints(
                                    minHeight: AppSpacing.minTapTarget,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppSpacing.lg,
                                    vertical: AppSpacing.md,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? theme.colorScheme.primary.withValues(alpha: 0.08)
                                        : theme.colorScheme.surface,
                                    borderRadius: BorderRadius.circular(
                                      AppSpacing.cardRadius,
                                    ),
                                    border: Border.all(
                                      color: isSelected
                                          ? theme.colorScheme.primary
                                          : theme.colorScheme.outlineVariant,
                                      width: isSelected ? 1.5 : 1,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        isSelected
                                            ? Icons.radio_button_checked_rounded
                                            : Icons.radio_button_off_rounded,
                                        color: isSelected
                                            ? theme.colorScheme.primary
                                            : theme.colorScheme.outline,
                                        size: 20,
                                      ),
                                      const SizedBox(width: AppSpacing.md),
                                      Expanded(
                                        child: Text(
                                          _times[index],
                                          style: theme.textTheme.bodyMedium?.copyWith(
                                            color: theme.colorScheme.onSurface,
                                            fontWeight: isSelected
                                                ? FontWeight.w600
                                                : FontWeight.w400,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: AppSpacing.xl),
                          const SectionHeader(title: 'Format'),
                          const SizedBox(height: AppSpacing.md),
                          Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.sm,
                            children: List.generate(_interviewTypes.length, (index) {
                              final isSelected = _selectedTypeIndex == index;
                              return ChoiceChip(
                                label: Text(_interviewTypes[index]),
                                selected: isSelected,
                                onSelected: _isSubmitting
                                    ? null
                                    : (_) {
                                        HapticFeedback.selectionClick();
                                        setState(() => _selectedTypeIndex = index);
                                      },
                              );
                            }),
                          ),
                          const SizedBox(height: AppSpacing.xl),
                        ],
                      ),
                    ),
                  ),
                ),
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: AppSpacing.horizontal(context),
                    vertical: AppSpacing.md,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    border: Border(
                      top: BorderSide(color: theme.colorScheme.outlineVariant),
                    ),
                  ),
                  child: SafeArea(
                    top: false,
                    child: AppButton.primary(
                      label: 'Schedule interview',
                      isLoading: _isSubmitting,
                      onPressed: () => _submitBooking(targetCandidate),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
