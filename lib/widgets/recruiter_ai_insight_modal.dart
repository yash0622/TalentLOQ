import 'package:flutter/material.dart';
import '../core/navigation/app_route.dart';
import '../services/recruiter_service.dart';
import '../core/motion/app_motion.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';
import 'app_ui.dart';
import 'skeleton_widgets.dart';
import 'app_avatar.dart';

class RecruiterAIInsightModal extends StatefulWidget {
  final String driveId;
  final String studentId;
  final String studentName;
  final String jobTitle;
  final VoidCallback? onViewResume;
  final VoidCallback? onRecordRound;

  const RecruiterAIInsightModal({
    super.key,
    required this.driveId,
    required this.studentId,
    required this.studentName,
    required this.jobTitle,
    this.onViewResume,
    this.onRecordRound,
  });

  static void show(
    BuildContext context, {
    required String driveId,
    required String studentId,
    required String studentName,
    required String jobTitle,
    VoidCallback? onViewResume,
    VoidCallback? onRecordRound,
  }) {
    AppRoute.showBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => RecruiterAIInsightModal(
        driveId: driveId,
        studentId: studentId,
        studentName: studentName,
        jobTitle: jobTitle,
        onViewResume: onViewResume,
        onRecordRound: onRecordRound,
      ),
    );
  }

  @override
  State<RecruiterAIInsightModal> createState() => _RecruiterAIInsightModalState();
}

class _RecruiterAIInsightModalState extends State<RecruiterAIInsightModal> {
  final RecruiterService _recruiterService = RecruiterService();

  bool _isLoading = true;
  bool _isRefreshing = false;
  Map<String, dynamic>? _insightData;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _fetchInsight();
  }

  Future<void> _fetchInsight({bool bypassCache = false}) async {
    if (widget.driveId.trim().isEmpty || widget.studentId.trim().isEmpty) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Missing candidate or drive ID.';
        });
      }
      return;
    }

    if (bypassCache) {
      setState(() => _isRefreshing = true);
    } else {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    try {
      final res = await _recruiterService.getApplicantAIInsight(
        widget.driveId,
        widget.studentId,
        bypassCache: bypassCache,
      );
      if (mounted) {
        setState(() {
          _insightData = res;
          _isLoading = false;
          _isRefreshing = false;
          if (res == null) {
            _errorMessage = 'Could not generate screening insights.';
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isRefreshing = false;
          _errorMessage = 'Screening insight generation failed.';
        });
      }
    }
  }

  Color _getScoreColor(int score, AppSemanticColors semantics, ColorScheme scheme) {
    if (score >= 75) return semantics.success;
    if (score >= 50) return semantics.warning;
    return scheme.error;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return DraggableScrollableSheet(
      initialChildSize: 0.82,
      minChildSize: 0.5,
      maxChildSize: 0.94,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              // Drag Handle
              const SizedBox(height: 12),
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                child: Row(
                  children: [
                    AppAvatar(
                      radius: 20,
                      imageUrl: '',
                      fallbackText: widget.studentName,
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.studentName,
                            style: theme.textTheme.titleMedium,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            'Target: ${widget.jobTitle}',
                            style: theme.textTheme.bodySmall,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    if (_isRefreshing)
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else
                      IconButton(
                        icon: const Icon(Icons.refresh_rounded, size: 20),
                        onPressed: () => _fetchInsight(bypassCache: true),
                        tooltip: 'Refresh summary',
                      ),
                    IconButton(
                      tooltip: 'Close',
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              const Divider(height: AppSpacing.lg),
              Expanded(
                child: AppAnimatedSwitcher(
                  duration: AppMotion.quick,
                  child: _isLoading
                      ? ListView(
                          key: const ValueKey('loading'),
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          children: const [
                            DriveCardSkeleton(),
                            SizedBox(height: AppSpacing.md),
                            DriveCardSkeleton(),
                          ],
                        )
                      : (_errorMessage != null || _insightData == null)
                          ? KeyedSubtree(
                              key: const ValueKey('error'),
                              child: ErrorState(
                                message: _errorMessage ?? 'Summary unavailable.',
                                onRetry: () => _fetchInsight(bypassCache: true),
                              ),
                            )
                          : KeyedSubtree(
                              key: const ValueKey('content'),
                              child: _buildInsightContent(context, scrollController, isDark),
                            ),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  border: Border(
                    top: BorderSide(color: theme.colorScheme.outlineVariant),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Row(
                    children: [
                      if (widget.onViewResume != null)
                        Expanded(
                          child: AppButton.secondary(
                            label: 'View resume',
                            icon: Icons.picture_as_pdf_rounded,
                            onPressed: () {
                              Navigator.pop(context);
                              widget.onViewResume?.call();
                            },
                          ),
                        ),
                      if (widget.onViewResume != null &&
                          widget.onRecordRound != null)
                        const SizedBox(width: AppSpacing.md),
                      if (widget.onRecordRound != null)
                        Expanded(
                          child: AppButton.primary(
                            label: 'Record round',
                            icon: Icons.how_to_reg_rounded,
                            onPressed: () {
                              Navigator.pop(context);
                              widget.onRecordRound?.call();
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildInsightContent(BuildContext context, ScrollController scrollController, bool isDark) {
    final data = _insightData ?? {};
    final overallScore = (data['overall_match_score'] as num?)?.toInt() ?? 65;
    final fitLevel = data['fit_level']?.toString() ?? 'Medium Fit';
    final currentRound = (data['current_round'] as num?)?.toInt() ?? 1;
    final roleArchetype = data['role_archetype']?.toString() ?? '';
    final weights = (data['calibrated_weights'] as Map<String, dynamic>?) ?? {'core': 40, 'project': 30, 'readiness': 15, 'learnability': 15};
    final rubric = data['rubric_breakdown'] as Map<String, dynamic>? ?? {};
    final cheatSheet = data['recruiter_cheat_sheet'] as Map<String, dynamic>? ?? {};
    final strengths = (cheatSheet['key_strengths'] as List?) ?? [];
    final blindspots = (cheatSheet['blindspots'] as List?) ?? [];
    final icebreaker = cheatSheet['suggested_interview_icebreaker']?.toString() ?? '';
    final recommendation = cheatSheet['hiring_recommendation']?.toString() ?? '';
    final roundFocus = cheatSheet['round_focus']?.toString() ?? '';

    final questions = (data['predicted_interview_questions'] as List?) ?? [];
    final equivalences = (data['semantic_equivalences'] as List?) ?? [];
    final evidenceList = (data['project_evidence'] as List?) ?? [];

    final semantics = AppSemanticColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final scoreColor = _getScoreColor(overallScore, semantics, scheme);
    final scoreTextColor =
        ThemeData.estimateBrightnessForColor(scoreColor) == Brightness.dark
            ? Colors.white
            : Colors.black;

    return ListView(
      controller: scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      children: [
        // Score & Fit Summary
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: scoreColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scoreColor.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: scoreColor,
                child: Text(
                  '$overallScore%',
                  style: TextStyle(
                    color: scoreTextColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            fitLevel,
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: scoreColor),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: scoreColor.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'Round $currentRound',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: scoreColor),
                          ),
                        ),
                      ],
                    ),
                    if (roleArchetype.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        roleArchetype,
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: semantics.textSecondary),
                      ),
                    ],
                    const SizedBox(height: 2),
                    Text(
                      recommendation.isNotEmpty ? recommendation : 'Review project evidence and probe technical depth.',
                      style: TextStyle(fontSize: 11.5, color: semantics.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        Row(
          children: [
            Icon(Icons.bolt_rounded, size: 18, color: AppSemanticColors.of(context).warning),
            const SizedBox(width: AppSpacing.xs),
            Text('Screening summary', style: Theme.of(context).textTheme.titleSmall),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),

        if (roundFocus.isNotEmpty) ...[
          AppCard(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.gps_fixed_rounded, size: 16, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(roundFocus, style: Theme.of(context).textTheme.bodyMedium),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],

        if (strengths.isNotEmpty) ...[
          _buildBulletBox(
            context,
            title: 'Strengths',
            icon: Icons.star_rounded,
            color: AppSemanticColors.of(context).success,
            bgColor: AppSemanticColors.of(context).successBg,
            items: strengths,
          ),
          const SizedBox(height: AppSpacing.sm),
        ],

        if (blindspots.isNotEmpty) ...[
          _buildBulletBox(
            context,
            title: 'Areas to verify',
            icon: Icons.visibility_outlined,
            color: AppSemanticColors.of(context).warning,
            bgColor: AppSemanticColors.of(context).warningBg,
            items: blindspots,
          ),
          const SizedBox(height: AppSpacing.sm),
        ],

        if (icebreaker.isNotEmpty) ...[
          _buildBulletBox(
            context,
            title: 'Suggested opening question',
            icon: Icons.chat_bubble_outline_rounded,
            color: Theme.of(context).colorScheme.primary,
            bgColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.08),
            items: ['"$icebreaker"'],
          ),
          const SizedBox(height: AppSpacing.lg),
        ],

        Text('Score breakdown', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: AppSpacing.sm),
        _buildRubricBar(context, 'Core skills (${weights['core'] ?? 40}%)', (rubric['core_tech_score'] as num?)?.toInt() ?? 70),
        const SizedBox(height: AppSpacing.sm),
        _buildRubricBar(context, 'Project depth (${weights['project'] ?? 30}%)', (rubric['project_depth_score'] as num?)?.toInt() ?? 65),
        const SizedBox(height: AppSpacing.sm),
        _buildRubricBar(context, 'Role readiness (${weights['readiness'] ?? 15}%)', (rubric['role_readiness_score'] as num?)?.toInt() ?? 60),
        const SizedBox(height: AppSpacing.sm),
        _buildRubricBar(context, 'Learning readiness (${weights['learnability'] ?? 15}%)', (rubric['gap_learnability_score'] as num?)?.toInt() ?? 75),
        const SizedBox(height: AppSpacing.lg),

        // Questions to Ask Candidate with Answer Benchmarks
        if (questions.isNotEmpty) ...[
          Row(
            children: [
              Icon(Icons.contact_support_outlined, size: 18, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: AppSpacing.xs),
              Text('Suggested interview questions', style: Theme.of(context).textTheme.titleSmall),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          for (int i = 0; i < questions.length; i++) ...[
            () {
              final rawQ = questions[i];
              final Map<String, dynamic> qMap = rawQ is Map
                  ? Map<String, dynamic>.from(rawQ)
                  : {'question': rawQ?.toString() ?? ''};
              final qText = qMap['question']?.toString() ?? '';
              final expectedConcept = qMap['expected_concept']?.toString();
              final strongSignal = qMap['strong_signal']?.toString();
              final redFlagSignal = qMap['red_flag_signal']?.toString();
              final semantics = AppSemanticColors.of(context);
              final theme = Theme.of(context);

              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: AppCard(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  color: theme.colorScheme.surfaceContainerLow,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AppStatusBadge(
                            label: 'Q${i + 1}',
                            foregroundColor: theme.colorScheme.primary,
                            backgroundColor: theme.colorScheme.primary.withValues(alpha: 0.12),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(qText, style: theme.textTheme.titleSmall),
                          ),
                        ],
                      ),
                      if (expectedConcept != null && expectedConcept.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.track_changes_rounded, size: 14, color: semantics.textSecondary),
                            const SizedBox(width: AppSpacing.xs),
                            Expanded(
                              child: Text('Look for: $expectedConcept', style: theme.textTheme.bodySmall),
                            ),
                          ],
                        ),
                      ],
                      if (strongSignal != null && strongSignal.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.check_circle_outline_rounded, size: 14, color: semantics.success),
                            const SizedBox(width: AppSpacing.xs),
                            Expanded(
                              child: Text(
                                'Strong answer: $strongSignal',
                                style: theme.textTheme.bodySmall?.copyWith(color: semantics.success),
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (redFlagSignal != null && redFlagSignal.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.warning_amber_rounded, size: 14, color: semantics.error),
                            const SizedBox(width: AppSpacing.xs),
                            Expanded(
                              child: Text(
                                'Watch out for: $redFlagSignal',
                                style: theme.textTheme.bodySmall?.copyWith(color: semantics.error),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }(),
          ],
          const SizedBox(height: AppSpacing.md),
        ],

        if (evidenceList.isNotEmpty) ...[
          Row(
            children: [
              Icon(Icons.inventory_2_outlined, size: 18, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: AppSpacing.xs),
              Text('Project evidence', style: Theme.of(context).textTheme.titleSmall),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final ev in evidenceList) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: AppCard(
                padding: const EdgeInsets.all(AppSpacing.md),
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ev['project_title']?.toString() ?? 'Project',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      ev['evidence']?.toString() ?? '',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
        ],

        if (equivalences.isNotEmpty) ...[
          Row(
            children: [
              Icon(Icons.alt_route_rounded, size: 18, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: AppSpacing.xs),
              Text('Related skills', style: Theme.of(context).textTheme.titleSmall),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final eq in equivalences)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      eq['student_skill']?.toString() ?? '',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: Theme.of(context).colorScheme.primary,
                          ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Icon(Icons.arrow_forward_rounded, size: 14, color: AppSemanticColors.of(context).textSecondary),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      '${eq['job_requirement']} (${eq['transferability']})',
                      style: Theme.of(context).textTheme.bodySmall,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: AppSpacing.md),
        ],
      ],
    );
  }

  Widget _buildBulletBox(
    BuildContext context, {
    required String title,
    required IconData icon,
    required Color color,
    required Color bgColor,
    required List<dynamic> items,
  }) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: AppSpacing.xs),
              Text(
                title,
                style: theme.textTheme.labelLarge?.copyWith(color: color),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Text('• $item', style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurface)),
            ),
        ],
      ),
    );
  }

  Widget _buildRubricBar(BuildContext context, String title, int score) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final color = _getScoreColor(score, semantics, theme.colorScheme);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(child: Text(title, style: theme.textTheme.bodySmall)),
            const SizedBox(width: AppSpacing.sm),
            Text('$score/100', style: theme.textTheme.labelMedium?.copyWith(color: color)),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppSpacing.xs),
          child: LinearProgressIndicator(
            value: score / 100.0,
            minHeight: 4,
            backgroundColor: theme.colorScheme.surfaceContainerHigh,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }
}
