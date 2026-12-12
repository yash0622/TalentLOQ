import 'package:flutter/material.dart';
import 'package:talentloq/models/models.dart';
import '../../core/navigation/app_route.dart';
import '../../services/recruiter_service.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/skeleton_widgets.dart';
import 'add_company_form.dart';
import 'candidate_detail_screen.dart';
import 'my_listings_screen.dart';
import 'recruiter_ai_screen.dart';

class RecruiterDashboardScreen extends StatefulWidget {
  final VoidCallback? onOpenDrawer;
  const RecruiterDashboardScreen({super.key, this.onOpenDrawer});

  @override
  State<RecruiterDashboardScreen> createState() =>
      _RecruiterDashboardScreenState();
}

class _RecruiterDashboardScreenState extends State<RecruiterDashboardScreen> {
  final RecruiterService _recruiterService = RecruiterService();
  bool _isLoading = true;
  String? _loadError;
  int _registeredStudents = 0;
  int _activeListings = 0;
  int _offersMade = 0;

  @override
  void initState() {
    super.initState();
    _fetchStats();
  }

  Future<void> _fetchStats() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final stats = await _recruiterService.getRecruiterStats();
      if (!mounted) return;
      setState(() {
        _registeredStudents = (stats['total_registered_students'] as int?) ?? 0;
        _activeListings =
            (stats['total_active_listings'] as int?) ??
            (stats['total_active_drives'] as int?) ??
            0;
        _offersMade = (stats['total_offers_made'] as int?) ?? 0;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError =
            'Could not load dashboard metrics. Check your connection and try again.';
      });
    }
  }

  void _openAddForm() {
    AppRoute.push(context, AddCompanyForm(onSuccess: _fetchStats));
  }

  void _openMyListings() {
    AppRoute.push(context, const MyListingsScreen());
  }

  Future<void> _showStudentsModal() async {
    var futureStudents = _recruiterService.getRegisteredStudents();

    AppRoute.showBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (modalCtx, setModalState) {
            final theme = Theme.of(modalCtx);
            final scheme = theme.colorScheme;
            final semantics = AppSemanticColors.of(modalCtx);

            return DraggableScrollableSheet(
              initialChildSize: 0.75,
              minChildSize: 0.4,
              maxChildSize: 0.9,
              expand: false,
              builder: (_, scrollController) {
                return SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Registered students',
                                style: theme.textTheme.titleLarge,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Close',
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () => Navigator.pop(ctx),
                            ),
                          ],
                        ),
                        const Divider(height: AppSpacing.md),
                        Expanded(
                          child: FutureBuilder<List<dynamic>>(
                            future: futureStudents,
                            builder: (context, snapshot) {
                              if (snapshot.connectionState ==
                                  ConnectionState.waiting) {
                                return ListView.builder(
                                  controller: scrollController,
                                  itemCount: 3,
                                  itemBuilder: (_, _) => const Padding(
                                    padding: EdgeInsets.only(
                                      bottom: AppSpacing.md,
                                    ),
                                    child: ApplicantRowSkeleton(),
                                  ),
                                );
                              }
                              if (snapshot.hasError) {
                                return ErrorState(
                                  message: 'Could not load students.',
                                  onRetry: () {
                                    setModalState(() {
                                      futureStudents = _recruiterService
                                          .getRegisteredStudents();
                                    });
                                  },
                                );
                              }
                              final students = snapshot.data ?? [];
                              if (students.isEmpty) {
                                return const EmptyState(
                                  icon: Icons.school_outlined,
                                  message: 'No registered students yet',
                                );
                              }

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      bottom: AppSpacing.sm,
                                    ),
                                    child: Text(
                                      '${students.length} student records',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: semantics.textSecondary,
                                          ),
                                    ),
                                  ),
                                  Expanded(
                                    child: ListView.separated(
                                      controller: scrollController,
                                      itemCount: students.length,
                                      separatorBuilder: (_, _) =>
                                          const SizedBox(height: AppSpacing.sm),
                                      itemBuilder: (context, index) {
                                        final s = Map<String, dynamic>.from(
                                          students[index] as Map,
                                        );
                                        final name =
                                            (s['full_name'] ??
                                                    s['name'] ??
                                                    'Student')
                                                .toString();
                                        final email = (s['email'] ?? '')
                                            .toString();
                                        final course = (s['course'] ?? '')
                                            .toString();
                                        final cgpa =
                                            (s['CGPA'] ?? s['cgpa'] ?? '--')
                                                .toString();
                                        final hasAccess =
                                            s['has_placement_access'] ?? true;

                                        return AppCard(
                                          padding: const EdgeInsets.all(
                                            AppSpacing.md,
                                          ),
                                          child: Row(
                                            children: [
                                              AppAvatar(
                                                radius: 20,
                                                imageUrl: '',
                                                fallbackText: name,
                                              ),
                                              const SizedBox(
                                                width: AppSpacing.md,
                                              ),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      name,
                                                      style: theme
                                                          .textTheme
                                                          .titleSmall,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                    if (email.isNotEmpty)
                                                      Text(
                                                        email,
                                                        style: theme
                                                            .textTheme
                                                            .bodySmall
                                                            ?.copyWith(
                                                              color: semantics
                                                                  .textSecondary,
                                                            ),
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                    if (course.isNotEmpty)
                                                      Text(
                                                        course,
                                                        style: theme
                                                            .textTheme
                                                            .bodySmall
                                                            ?.copyWith(
                                                              color: semantics
                                                                  .textSecondary,
                                                            ),
                                                      ),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(
                                                width: AppSpacing.sm,
                                              ),
                                              Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.end,
                                                children: [
                                                  AppStatusBadge(
                                                    label: 'CGPA $cgpa',
                                                    foregroundColor:
                                                        semantics.success,
                                                    backgroundColor:
                                                        semantics.successBg,
                                                  ),
                                                  const SizedBox(
                                                    height: AppSpacing.xs,
                                                  ),
                                                  AppStatusBadge(
                                                    icon: hasAccess
                                                        ? Icons
                                                              .check_circle_outline_rounded
                                                        : Icons.block_rounded,
                                                    label: hasAccess
                                                        ? 'Active'
                                                        : 'Restricted',
                                                    foregroundColor: hasAccess
                                                        ? scheme.primary
                                                        : scheme.error,
                                                    backgroundColor: hasAccess
                                                        ? scheme
                                                              .primaryContainer
                                                        : semantics.errorBg,
                                                  ),
                                                ],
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
                      ],
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Future<void> _showPlacementOffersModal() async {
    AppRoute.showBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final semantics = AppSemanticColors.of(ctx);

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.emoji_events_rounded, color: semantics.warning),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'Placement offers',
                        style: theme.textTheme.titleLarge,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const Divider(height: AppSpacing.lg),
                if (_offersMade == 0)
                  const EmptyState(
                    icon: Icons.emoji_events_outlined,
                    message: 'No offers recorded yet',
                    subtitle:
                        'Issued placement offers across your drives appear here.',
                  )
                else ...[
                  AppCard(
                    color: semantics.successBg,
                    borderColor: semantics.success.withValues(alpha: 0.35),
                    child: Row(
                      children: [
                        Icon(Icons.verified_rounded, color: semantics.success),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '$_offersMade offer${_offersMade == 1 ? '' : 's'} recorded',
                                style: theme.textTheme.titleMedium,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Open any listing to inspect candidate-level offer status and response deadlines.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: semantics.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  AppButton.primary(
                    label: 'View listings',
                    onPressed: () {
                      Navigator.pop(ctx);
                      _openMyListings();
                    },
                  ),
                ],
              ],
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

    return Scaffold(
      appBar: AppBar(
        titleSpacing: hPad,
        title: const Text('Dashboard'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _fetchStats,
            tooltip: 'Refresh',
          ),
          if (widget.onOpenDrawer != null)
            IconButton(
              tooltip: 'Menu',
              icon: const Icon(Icons.menu_rounded),
              onPressed: widget.onOpenDrawer,
            ),
        ],
      ),
      body: _loadError != null && !_isLoading
          ? ErrorState(message: _loadError!, onRetry: _fetchStats)
          : RefreshIndicator(
              onRefresh: _fetchStats,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  hPad,
                  AppSpacing.lg,
                  hPad,
                  AppSpacing.dockClearance,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionHeader(title: 'Overview'),
                    const SizedBox(height: AppSpacing.md),
                    if (_isLoading)
                      const StatCardSkeleton()
                    else ...[
                      Row(
                        children: [
                          Expanded(
                            child: AppCard(
                              onTap: _showStudentsModal,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    Icons.school_rounded,
                                    color: scheme.primary,
                                    size: 20,
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  Text(
                                    '$_registeredStudents',
                                    style: theme.textTheme.headlineMedium,
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(
                                    'Registered students',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: semantics.textSecondary,
                                    ),
                                    maxLines: 2,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: AppCard(
                              onTap: _openMyListings,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    Icons.campaign_rounded,
                                    color: semantics.success,
                                    size: 20,
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  Text(
                                    '$_activeListings',
                                    style: theme.textTheme.headlineMedium,
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(
                                    'Active drives',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: semantics.textSecondary,
                                    ),
                                    maxLines: 2,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      AppCard(
                        onTap: _showPlacementOffersModal,
                        child: Row(
                          children: [
                            Icon(
                              Icons.emoji_events_rounded,
                              color: semantics.warning,
                              size: 24,
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '$_offersMade offers recorded',
                                    style: theme.textTheme.titleMedium,
                                  ),
                                  Text(
                                    'Across active drives',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: semantics.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              color: semantics.textSecondary,
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xl),
                    const SectionHeader(title: 'Quick actions'),
                    const SizedBox(height: AppSpacing.md),
                    AppCard(
                      borderColor: scheme.primary.withValues(alpha: 0.35),
                      onTap: () {
                        final aiConv = Conversation(
                          id: 'recruiter_ai_bot',
                          partnerName: 'TalentLOQ Assistant',
                          partnerRole: 'Recruiter assistant',
                          avatarUrl: '',
                          lastMessage:
                              'Ask about candidates, CGPA, or comparisons.',
                          time: 'Active',
                          unreadCount: 0,
                          isOnline: true,
                        );
                        AppRoute.push(
                          context,
                          RecruiterAiScreen(
                            conversation: aiConv,
                            onBack: () => Navigator.pop(context),
                            onSelectCandidate: (cand) {
                              AppRoute.push(
                                context,
                                CandidateDetailScreen(
                                  candidate: cand,
                                  onBack: () => Navigator.pop(context),
                                  onScheduleInterview: () =>
                                      Navigator.pop(context),
                                  onSendMessage: () => Navigator.pop(context),
                                ),
                              );
                            },
                          ),
                        );
                      },
                      child: Row(
                        children: [
                          Icon(Icons.psychology_rounded, color: scheme.primary),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'TalentLOQ Agent',
                                  style: theme.textTheme.titleMedium,
                                ),
                                Text(
                                  'Search, filter, and compare applicants.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: semantics.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: scheme.primary,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppCard(
                      onTap: _openAddForm,
                      child: Row(
                        children: [
                          Icon(
                            Icons.add_business_rounded,
                            color: scheme.primary,
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Post drive',
                                  style: theme.textTheme.titleMedium,
                                ),
                                Text(
                                  'Create or publish a placement listing.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: semantics.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: semantics.textSecondary,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppCard(
                      onTap: _openMyListings,
                      child: Row(
                        children: [
                          Icon(
                            Icons.folder_shared_rounded,
                            color: semantics.success,
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Manage drives',
                                  style: theme.textTheme.titleMedium,
                                ),
                                Text(
                                  'Review applicants and update rounds.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: semantics.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: semantics.textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
