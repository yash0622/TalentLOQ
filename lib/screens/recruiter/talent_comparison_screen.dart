import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/motion/app_motion.dart';
import '../../services/recruiter_service.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../utils/document_viewer_helper.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/skeleton_widgets.dart';

class TalentComparisonScreen extends StatefulWidget {
  final String driveId;
  final String companyName;
  final String interviewJob;

  const TalentComparisonScreen({
    super.key,
    required this.driveId,
    required this.companyName,
    required this.interviewJob,
  });

  @override
  State<TalentComparisonScreen> createState() => _TalentComparisonScreenState();
}

class _TalentComparisonScreenState extends State<TalentComparisonScreen> {
  final RecruiterService _recruiterService = RecruiterService();

  bool _isLoading = true;
  String _errorMessage = '';
  List<Map<String, dynamic>> _candidates = [];
  List<String> _requiredSkills = [];
  String _selectedFilter = 'all';

  @override
  void initState() {
    super.initState();
    _fetchComparison();
  }

  Future<void> _fetchComparison() async {
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      final data = await _recruiterService.getTalentComparison(widget.driveId);
      if (!mounted) return;

      if (data != null && data['candidates'] is List) {
        setState(() {
          _candidates = List<Map<String, dynamic>>.from(
            data['candidates'] as List,
          );
          if (data['required_skills'] is List) {
            _requiredSkills = List<String>.from(
              data['required_skills'] as List,
            );
          }
          _isLoading = false;
        });
      } else {
        setState(() {
          _isLoading = false;
          _errorMessage =
              'Could not load candidate comparison. Please try again.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage =
              'Could not load candidate comparison. Check your connection.';
        });
      }
    }
  }

  List<Map<String, dynamic>> get _filteredCandidates {
    switch (_selectedFilter) {
      case 'top':
        return _candidates
            .where((c) => (c['composite_score'] as num? ?? 0) >= 70)
            .toList();
      case 'internships':
        return _candidates
            .where((c) => (c['internship_count'] as num? ?? 0) > 0)
            .toList();
      case 'devops':
        return _candidates.where((c) {
          final dep = c['deployment_skills'];
          return dep is List && dep.isNotEmpty;
        }).toList();
      default:
        return _candidates;
    }
  }

  Color _getRankColor(BuildContext context, int rank) {
    final scheme = Theme.of(context).colorScheme;
    final semantics = AppSemanticColors.of(context);
    switch (rank) {
      case 1:
        return semantics.success;
      case 2:
        return scheme.primary;
      case 3:
        return semantics.warning;
      default:
        return semantics.textSecondary;
    }
  }

  Future<void> _viewResume(Map<String, dynamic> candidate) async {
    final resumeLink = (candidate['resume_url'] ?? '').toString().trim();
    final name = (candidate['name'] ?? 'Candidate').toString();

    if (resumeLink.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No resume uploaded for this candidate.')),
      );
      return;
    }

    await DocumentViewerHelper.viewDocument(
      context,
      fileUrl: resumeLink,
      docTitle: '$name Resume',
      filename: '${name.replaceAll(' ', '_')}_resume.pdf',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);
    final hPad = AppSpacing.horizontal(context);
    final filtered = _filteredCandidates;

    return AppScreenScaffold(
      title: 'Compare candidates',
      useHorizontalPadding: false,
      actions: [
        IconButton(
          icon: const Icon(Icons.refresh_rounded),
          onPressed: _fetchComparison,
          tooltip: 'Refresh',
        ),
      ],
      body: AppAnimatedSwitcher(
        duration: AppMotion.quick,
        child: _isLoading
            ? ListView.separated(
                key: const ValueKey('compare-loading'),
                padding: AppSpacing.screen(context),
                physics: const NeverScrollableScrollPhysics(),
                itemCount: 4,
                separatorBuilder: (_, _) =>
                    const SizedBox(height: AppSpacing.md),
                itemBuilder: (_, _) => const DriveCardSkeleton(),
              )
            : _errorMessage.isNotEmpty
            ? ErrorState(
                key: const ValueKey('compare-error'),
                message: _errorMessage,
                onRetry: _fetchComparison,
              )
            : RefreshIndicator(
                key: const ValueKey('compare-content'),
                onRefresh: _fetchComparison,
                child: Column(
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        hPad,
                        AppSpacing.md,
                        hPad,
                        AppSpacing.sm,
                      ),
                      child: AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${widget.companyName} • ${widget.interviewJob}',
                                    style: theme.textTheme.titleSmall,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                AppStatusBadge(
                                  label: '${_candidates.length} ranked',
                                  foregroundColor: scheme.primary,
                                  backgroundColor: scheme.primaryContainer,
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              'Weighted: 40% skills, 30% deployment, 30% internships.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: semantics.textSecondary,
                              ),
                            ),
                            if (_requiredSkills.isNotEmpty) ...[
                              const SizedBox(height: AppSpacing.sm),
                              Wrap(
                                spacing: AppSpacing.xs,
                                runSpacing: AppSpacing.xs,
                                children: _requiredSkills
                                    .take(6)
                                    .map((sk) => Chip(label: Text(sk)))
                                    .toList(),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.symmetric(
                        horizontal: hPad,
                        vertical: AppSpacing.xs,
                      ),
                      child: Row(
                        children: [
                          _buildFilterChip(
                            'all',
                            'All (${_candidates.length})',
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          _buildFilterChip('top', 'Top (70%+)'),
                          const SizedBox(width: AppSpacing.sm),
                          _buildFilterChip('internships', 'Internships'),
                          const SizedBox(width: AppSpacing.sm),
                          _buildFilterChip('devops', 'Deployment'),
                        ],
                      ),
                    ),
                    Expanded(
                      child: filtered.isEmpty
                          ? EmptyState(
                              icon: Icons.filter_list_off_rounded,
                              message: _candidates.isEmpty
                                  ? 'No applicants to compare'
                                  : 'No candidates match this filter',
                              actionLabel: _selectedFilter != 'all'
                                  ? 'Show all'
                                  : null,
                              onAction: _selectedFilter != 'all'
                                  ? () => setState(() => _selectedFilter = 'all')
                                  : null,
                            )
                          : ListView.separated(
                              padding: EdgeInsets.fromLTRB(
                                hPad,
                                AppSpacing.sm,
                                hPad,
                                AppSpacing.xl,
                              ),
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: AppSpacing.md),
                              itemBuilder: (context, index) {
                                final cand = filtered[index];
                                final rank = (cand['rank'] as num? ?? index + 1)
                                    .toInt();
                                final name = (cand['name'] ?? 'Candidate')
                                    .toString();
                                final course = (cand['course'] ?? '')
                                    .toString();
                                final cgpa = (cand['cgpa'] as num? ?? 0.0)
                                    .toDouble();
                                final compositeScore =
                                    (cand['composite_score'] as num? ?? 0.0)
                                        .toDouble();
                                final skillScore =
                                    (cand['skill_score'] as num? ?? 0.0)
                                        .toDouble();
                                final depScore =
                                    (cand['deployment_score'] as num? ?? 0.0)
                                        .toDouble();
                                final internshipCount =
                                    (cand['internship_count'] as num? ?? 0)
                                        .toInt();
                                final depSkills =
                                    (cand['deployment_skills'] as List?) ?? [];
                                final strengths =
                                    (cand['strengths_summary'] ?? '')
                                        .toString();

                                final rankColor = _getRankColor(context, rank);
                                final scoreFg = compositeScore >= 70
                                    ? semantics.success
                                    : (compositeScore >= 50
                                          ? scheme.primary
                                          : semantics.warning);
                                final scoreBg = compositeScore >= 70
                                    ? semantics.successBg
                                    : (compositeScore >= 50
                                          ? scheme.primaryContainer
                                          : semantics.warningBg);

                                return AppCard(
                                  borderColor: rank <= 3
                                      ? rankColor.withValues(alpha: 0.45)
                                      : null,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          CircleAvatar(
                                            radius: 16,
                                            backgroundColor: rankColor
                                                .withValues(alpha: 0.14),
                                            child: Text(
                                              '#$rank',
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    color: rankColor,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                            ),
                                          ),
                                          const SizedBox(width: AppSpacing.sm),
                                          AppAvatar(
                                            radius: 20,
                                            imageUrl: '',
                                            fallbackText: name,
                                          ),
                                          const SizedBox(width: AppSpacing.md),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  name,
                                                  style: theme
                                                      .textTheme
                                                      .titleMedium,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                                Text(
                                                  [
                                                    if (course.isNotEmpty)
                                                      course,
                                                    'CGPA ${cgpa.toStringAsFixed(2)}',
                                                  ].join(' • '),
                                                  style: theme
                                                      .textTheme
                                                      .bodySmall
                                                      ?.copyWith(
                                                        color: semantics
                                                            .textSecondary,
                                                      ),
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ],
                                            ),
                                          ),
                                          AppStatusBadge(
                                            label:
                                                '${compositeScore.toStringAsFixed(1)}%',
                                            foregroundColor: scoreFg,
                                            backgroundColor: scoreBg,
                                          ),
                                        ],
                                      ),
                                      const Divider(height: AppSpacing.xl),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: _buildMetricPill(
                                              context,
                                              'Skills',
                                              '${skillScore.toInt()}%',
                                              scheme.primary,
                                            ),
                                          ),
                                          const SizedBox(width: AppSpacing.sm),
                                          Expanded(
                                            child: _buildMetricPill(
                                              context,
                                              'Deploy',
                                              '${depScore.toInt()}%',
                                              depScore > 0
                                                  ? semantics.success
                                                  : semantics.textSecondary,
                                            ),
                                          ),
                                          const SizedBox(width: AppSpacing.sm),
                                          Expanded(
                                            child: _buildMetricPill(
                                              context,
                                              'Interns',
                                              '$internshipCount',
                                              internshipCount > 0
                                                  ? semantics.success
                                                  : semantics.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (depSkills.isNotEmpty) ...[
                                        const SizedBox(height: AppSpacing.md),
                                        Wrap(
                                          spacing: AppSpacing.xs,
                                          runSpacing: AppSpacing.xs,
                                          children: depSkills
                                              .map(
                                                (ds) => AppStatusBadge(
                                                  icon: Icons.cloud_done_rounded,
                                                  label: ds.toString(),
                                                  foregroundColor:
                                                      semantics.success,
                                                  backgroundColor:
                                                      semantics.successBg,
                                                ),
                                              )
                                              .toList(),
                                        ),
                                      ],
                                      if (strengths.isNotEmpty) ...[
                                        const SizedBox(height: AppSpacing.sm),
                                        Text(
                                          strengths,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: semantics.textSecondary,
                                              ),
                                        ),
                                      ],
                                      const SizedBox(height: AppSpacing.md),
                                      AppButton.secondary(
                                        label: 'View resume',
                                        icon: Icons.picture_as_pdf_rounded,
                                        onPressed: () => _viewResume(cand),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildFilterChip(String filterKey, String label) {
    final isSelected = _selectedFilter == filterKey;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) {
        HapticFeedback.lightImpact();
        setState(() => _selectedFilter = filterKey);
      },
    );
  }

  Widget _buildMetricPill(
    BuildContext context,
    String title,
    String value,
    Color color,
  ) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: semantics.mutedSurface,
        borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.bodySmall?.copyWith(
              color: semantics.textSecondary,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: theme.textTheme.titleSmall?.copyWith(color: color),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
