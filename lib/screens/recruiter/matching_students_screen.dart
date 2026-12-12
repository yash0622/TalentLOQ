import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../controllers/paging_controller.dart';
import '../../core/navigation/app_route.dart';
import '../../models/models.dart';
import '../../services/recruiter_service.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/paginated_list_view.dart';
import '../../widgets/skeleton_widgets.dart';
import '../interview/interview_scheduling_screen.dart';
import 'candidate_detail_screen.dart';

class MatchingStudentsScreen extends StatefulWidget {
  final String driveId;
  final String companyName;
  final String driveTitle;
  final List<String> requiredSkills;

  const MatchingStudentsScreen({
    super.key,
    required this.driveId,
    required this.companyName,
    required this.driveTitle,
    this.requiredSkills = const [],
  });

  @override
  State<MatchingStudentsScreen> createState() => _MatchingStudentsScreenState();
}

class _MatchingStudentsScreenState extends State<MatchingStudentsScreen> {
  final RecruiterService _recruiterService = RecruiterService();
  late PagingController<Map<String, dynamic>> _pagingController;

  String _matchType = 'any';
  double? _minCgpa;

  @override
  void initState() {
    super.initState();
    _initController();
  }

  @override
  void dispose() {
    _pagingController.dispose();
    super.dispose();
  }

  void _initController() {
    _pagingController = PagingController<Map<String, dynamic>>(
      fetchPage: (page, limit) =>
          _recruiterService.getMatchingStudentsPaginated(
            widget.driveId,
            matchType: _matchType,
            minCgpa: _minCgpa,
            page: page,
            limit: limit,
          ),
    );
  }

  void _setMatchType(String type) {
    if (_matchType == type) return;
    setState(() {
      _matchType = type;
      _pagingController.dispose();
      _initController();
    });
  }

  Candidate _createCandidate(Map<String, dynamic> item) {
    final matchCount = item['match_count'] is num
        ? (item['match_count'] as num).toDouble()
        : 0.0;
    final totalReq =
        (item['total_required'] is num && (item['total_required'] as num) > 0)
        ? (item['total_required'] as num).toDouble()
        : (widget.requiredSkills.isNotEmpty
              ? widget.requiredSkills.length.toDouble()
              : 0.0);
    final matchScoreOutOf10 = totalReq > 0
        ? ((matchCount / totalReq) * 10.0).clamp(0.0, 10.0)
        : (matchCount > 0 ? (matchCount <= 10 ? matchCount : 10.0) : 7.5);

    return Candidate(
      id: (item['student_id'] ?? '').toString(),
      name: (item['name'] ?? 'Candidate').toString(),
      roleTitle: widget.driveTitle,
      avatarUrl: (item['avatar_url'] ?? '').toString(),
      location: (item['location'] ?? '').toString(),
      experience: 'Student',
      education: (item['branch'] ?? '').toString(),
      matchScore: matchScoreOutOf10,
      skills: List<String>.from(
        item['skills'] ?? item['matched_skills'] ?? const [],
      ),
      bio: 'CGPA: ${item['cgpa'] ?? '--'}',
      status: 'Available',
      skillGaps: List<String>.from(item['missing_skills'] ?? const []),
      cgpa: (item['cgpa'] is num)
          ? (item['cgpa'] as num).toDouble()
          : (double.tryParse(item['cgpa']?.toString() ?? '') ?? 0.0),
      resumeUrl: (item['resume_url'] ?? item['resume_link'])?.toString(),
    );
  }

  void _openCandidateDetail(Map<String, dynamic> item) {
    final candidate = _createCandidate(item);
    AppRoute.push(
      context,
      CandidateDetailScreen(
        candidate: candidate,
        onBack: () => Navigator.pop(context),
        onScheduleInterview: () {
          Navigator.pop(context);
          _selectForInterview(item);
        },
        onSendMessage: () {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Open Messages to chat with ${candidate.name}.')),
          );
        },
      ),
    );
  }

  void _selectForInterview(Map<String, dynamic> item) {
    final candidate = _createCandidate(item);
    final semantics = AppSemanticColors.of(context);

    AppRoute.push(
      context,
      InterviewSchedulingScreen(
        candidate: candidate,
        onBack: () => Navigator.pop(context),
        onBookedSuccess: () {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Interview scheduled for ${candidate.name}.'),
              backgroundColor: semantics.success,
            ),
          );
        },
      ),
    );
  }

  void _showRequiredSkillsModal(BuildContext context) {
    AppRoute.showBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalContext) {
        final theme = Theme.of(modalContext);
        final scheme = theme.colorScheme;
        final semantics = AppSemanticColors.of(modalContext);

        return Container(
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: SafeArea(
            top: false,
            child: DraggableScrollableSheet(
              initialChildSize: 0.72,
              minChildSize: 0.35,
              maxChildSize: 0.92,
              expand: false,
              builder: (_, scrollController) {
                return Column(
                  children: [
                    const SizedBox(height: AppSpacing.md),
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: scheme.outlineVariant,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xl,
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.psychology_rounded, color: scheme.primary),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Required skills',
                                  style: theme.textTheme.titleLarge,
                                ),
                                Text(
                                  '${widget.companyName} • ${widget.driveTitle}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: semantics.textSecondary,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          AppStatusBadge(
                            label: '${widget.requiredSkills.length}',
                            foregroundColor: scheme.primary,
                            backgroundColor: scheme.primaryContainer,
                          ),
                          IconButton(
                            tooltip: 'Close',
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => Navigator.pop(modalContext),
                          ),
                        ],
                      ),
                    ),
                    Divider(height: AppSpacing.lg, color: scheme.outlineVariant),
                    Expanded(
                      child: ListView.separated(
                        controller: scrollController,
                        padding: AppSpacing.screen(modalContext),
                        itemCount: widget.requiredSkills.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: AppSpacing.sm),
                        itemBuilder: (context, index) {
                          final skill = widget.requiredSkills[index];
                          return AppCard(
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 13,
                                  backgroundColor: scheme.primaryContainer,
                                  child: Text(
                                    '${index + 1}',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: scheme.primary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.md),
                                Expanded(
                                  child: Text(
                                    skill,
                                    style: theme.textTheme.titleSmall,
                                  ),
                                ),
                                Icon(
                                  Icons.check_circle_rounded,
                                  size: 18,
                                  color: scheme.primary,
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);
    final hPad = AppSpacing.horizontal(context);

    return AppScreenScaffold(
      title: 'Matched candidates',
      useHorizontalPadding: false,
      body: Column(
        children: [
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: hPad,
              vertical: AppSpacing.md,
            ),
            decoration: BoxDecoration(
              color: theme.appBarTheme.backgroundColor ?? scheme.surface,
              border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${widget.companyName} • ${widget.driveTitle}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: semantics.textSecondary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: AppSpacing.sm),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment<String>(
                        value: 'any',
                        label: Text('Any match'),
                        icon: Icon(Icons.filter_list_rounded, size: 16),
                      ),
                      ButtonSegment<String>(
                        value: 'all',
                        label: Text('All skills'),
                        icon: Icon(Icons.done_all_rounded, size: 16),
                      ),
                    ],
                    selected: {_matchType},
                    onSelectionChanged: (newSelection) {
                      HapticFeedback.lightImpact();
                      _setMatchType(newSelection.first);
                    },
                  ),
                ),
                if (widget.requiredSkills.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  ActionChip(
                    avatar: Icon(
                      Icons.psychology_rounded,
                      size: 16,
                      color: scheme.primary,
                    ),
                    label: Text(
                      'Required skills (${widget.requiredSkills.length})',
                    ),
                    onPressed: () => _showRequiredSkillsModal(context),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _pagingController.refresh(),
              child: PaginatedListView<Map<String, dynamic>>(
                controller: _pagingController,
                itemKey: (item) => ValueKey(item['student_id'] ?? item.hashCode),
                skeletonBuilder: (_, _) => const DriveCardSkeleton(),
                emptyWidget: EmptyState(
                  icon: Icons.person_search_outlined,
                  message: _matchType == 'all'
                      ? 'No full matches yet'
                      : 'No matching candidates yet',
                  subtitle: _matchType == 'all'
                      ? 'Try switching to "Any match" to see partial skill matches.'
                      : 'No candidates match the listed skills yet.',
                ),
                itemBuilder: (context, item, index) {
                  final name = (item['name'] ?? 'Candidate').toString();
                  final branch = (item['branch'] ?? '').toString();
                  final matchedSkills = List<String>.from(
                    item['matched_skills'] ?? const [],
                  );
                  final missingSkills = List<String>.from(
                    item['missing_skills'] ?? const [],
                  );
                  final matchCount = item['match_count'] ?? matchedSkills.length;
                  final totalReq =
                      item['total_required'] ??
                      (widget.requiredSkills.isNotEmpty
                          ? widget.requiredSkills.length
                          : (matchedSkills.length + missingSkills.length));
                  final safeTotalReq = totalReq > 0 ? totalReq : 1;
                  final matchPct = totalReq > 0
                      ? ((matchCount / totalReq) * 100).round()
                      : 100;
                  final isFullMatch = matchCount >= totalReq && totalReq > 0;

                  final matchFg = isFullMatch
                      ? semantics.success
                      : scheme.primary;
                  final matchBg = isFullMatch
                      ? semantics.successBg
                      : scheme.primaryContainer;

                  return Padding(
                    padding: EdgeInsets.symmetric(horizontal: hPad),
                    child: AppCard(
                      onTap: () => _openCandidateDetail(item),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              AppAvatar(
                                radius: 22,
                                imageUrl: (item['avatar_url'] ?? '').toString(),
                                fallbackText: name,
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleMedium,
                                    ),
                                    if (branch.isNotEmpty)
                                      Text(
                                        branch,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: semantics.textSecondary,
                                            ),
                                      ),
                                  ],
                                ),
                              ),
                              AppStatusBadge(
                                label: '$matchCount/$totalReq ($matchPct%)',
                                foregroundColor: matchFg,
                                backgroundColor: matchBg,
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.md),
                          LinearProgressIndicator(
                            value: (matchCount / safeTotalReq).clamp(0.0, 1.0),
                            minHeight: 6,
                            borderRadius: BorderRadius.circular(AppSpacing.xs),
                            backgroundColor: scheme.outlineVariant,
                            valueColor: AlwaysStoppedAnimation<Color>(matchFg),
                          ),
                          if (matchedSkills.isNotEmpty ||
                              missingSkills.isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.md),
                            Wrap(
                              spacing: AppSpacing.xs,
                              runSpacing: AppSpacing.xs,
                              children: [
                                ...matchedSkills.map(
                                  (s) => AppStatusBadge(
                                    icon: Icons.check_rounded,
                                    label: s,
                                    foregroundColor: semantics.success,
                                    backgroundColor: semantics.successBg,
                                  ),
                                ),
                                ...missingSkills.map(
                                  (s) => AppStatusBadge(
                                    icon: Icons.close_rounded,
                                    label: s,
                                    foregroundColor: semantics.textSecondary,
                                    backgroundColor: semantics.mutedSurface,
                                  ),
                                ),
                              ],
                            ),
                          ],
                          const SizedBox(height: AppSpacing.lg),
                          Row(
                            children: [
                              Expanded(
                                child: AppButton.secondary(
                                  label: 'Profile',
                                  icon: Icons.person_outline_rounded,
                                  onPressed: () => _openCandidateDetail(item),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: AppButton.primary(
                                  label: 'Schedule',
                                  icon: Icons.event_available_rounded,
                                  onPressed: () => _selectForInterview(item),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
