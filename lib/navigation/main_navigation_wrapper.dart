import 'dart:async';
import 'package:flutter/services.dart';
import '../core/motion/app_motion.dart';
import '../core/navigation/app_route.dart';
import '../network/api_client.dart';
import '../utils/jwt_decoder_util.dart';
import 'package:flutter/material.dart';
import '../mock_data/mock_data.dart';
import '../models/models.dart';
import '../screens/auth/onboarding_screen.dart';
import '../screens/dashboard/student_dashboard_screen.dart';

import '../screens/jobs/jobs_section_screen.dart';
import '../screens/jobs/job_details_screen.dart';
import '../screens/application/application_success_screen.dart';
import '../screens/profile/profile_applications_screen.dart';
import '../screens/profile/document_verification_screen.dart';
import '../screens/profile/edit_profile_screen.dart';
import '../screens/recruiter/company_portal_screen.dart';
import '../screens/recruiter/recruiter_dashboard_screen.dart';
import '../screens/recruiter/candidate_detail_screen.dart';
import '../screens/chat/messages_list_screen.dart';
import '../screens/chat/chat_interface_screen.dart';
import '../screens/recruiter/recruiter_ai_screen.dart';
import '../screens/interview/interview_scheduling_screen.dart';
import '../screens/info/about_us_screen.dart';
import '../screens/info/privacy_policy_screen.dart';
import '../screens/info/terms_conditions_screen.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';
import '../widgets/app_ui.dart';
import '../widgets/talentloq_branding_header.dart';

import '../services/token_storage_service.dart';
import '../services/auth_service.dart';
import '../services/notification_service.dart';
import '../screens/notifications/notification_inbox_screen.dart';
import '../screens/notifications/notification_settings_screen.dart';
import '../widgets/notification_bell_icon.dart';
import '../widgets/auth/auth_transition_splash.dart';
import '../widgets/sliding_bottom_dock.dart';
import '../widgets/sliding_tab_view.dart';

class MainNavigationWrapper extends StatefulWidget {
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onToggleTheme;

  const MainNavigationWrapper({
    super.key,
    required this.themeMode,
    required this.onToggleTheme,
  });

  @override
  State<MainNavigationWrapper> createState() => _MainNavigationWrapperState();
}

class _MainNavigationWrapperState extends State<MainNavigationWrapper> {
  bool _isLoggedIn = false; // Default: Require Login / Registration
  bool _isCheckingAuth = true;
  bool _isCompletingAuth = false;
  bool _isRecruiterMode = false; // false: Student, true: Recruiter
  int _currentTab = 0;
  final ValueNotifier<double?> _swipeTabProgress = ValueNotifier<double?>(null);

  // Active detail view overlays
  Job? _selectedJob;
  Candidate? _selectedCandidate;
  Conversation? _selectedConversation;
  bool _showApplicationSuccess = false;
  bool _showInterviewScheduler = false;

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  DateTime? _lastBackPressTime;

  final TokenStorageService _tokenStorage = TokenStorageService();
  final AuthService _authService = AuthService();

  @override
  void initState() {
    super.initState();
    ApiClient.instance.onForceLogout = () {
      if (mounted) {
        setState(() {
          _isLoggedIn = false;
          _isRecruiterMode = false;
          _currentTab = 0;
        });
      }
      unawaited(_tokenStorage.saveIsLoggedIn(false));
      unawaited(_tokenStorage.clearTokens());
    };
    _checkAuthStatus();
  }

  @override
  void dispose() {
    _swipeTabProgress.dispose();
    super.dispose();
  }

  void _selectTab(int nextIndex) {
    _swipeTabProgress.value = null;
    if (!mounted) return;
    setState(() {
      _currentTab = nextIndex;
    });
  }

  Future<void> _checkAuthStatus() async {
    try {
      // Immediate, lean auth-check with fallback timeout
      await _resolveAuth().timeout(const Duration(seconds: 3));
    } catch (e) {
      debugPrint('[AUTH STATUS] Error checking auth status: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isCheckingAuth = false;
        });
      }
    }
  }

  Future<void> _resolveAuth() async {
    try {
      final session = await _tokenStorage.getSessionSnapshot();
      final accessToken = session.accessToken;
      final role =
          (accessToken != null
              ? JwtDecoderUtil.getRoleFromToken(accessToken)
              : null) ??
          session.role ??
          'student';

      // If user has previously logged in or has valid tokens, KEEP THEM LOGGED IN!
      if (session.isLoggedIn) {
        if (accessToken == null || JwtDecoderUtil.isTokenExpired(accessToken)) {
          ApiClient.instance.attemptSilentRefresh().catchError((_) => false);
        }

        if (mounted) {
          _isLoggedIn = true;
          _isRecruiterMode = role == 'recruiter' || role == 'admin';
        }
        NotificationService.instance.syncTokenWithBackend();
        return;
      }
    } catch (e) {
      debugPrint('[AUTH STATUS] resolveAuth error: $e');
    }

    if (mounted) {
      _isLoggedIn = false;
      _isRecruiterMode = false;
    }
  }

  Future<void> _handleLoginComplete() async {
    if (!mounted) return;
    final reduce = AppMotion.reduceMotion(context);
    setState(() {
      _isCompletingAuth = true;
    });

    final minSplash = reduce
        ? Future<void>.value()
        : Future<void>.delayed(AppMotion.authTransitionMin);

    late final String role;
    await Future.wait<void>([
      minSplash,
      () async {
        await _tokenStorage.saveIsLoggedIn(true);
        final accessToken = await _tokenStorage.getAccessToken();
        final tokenRole = accessToken != null
            ? JwtDecoderUtil.getRoleFromToken(accessToken)
            : null;
        role = tokenRole ?? await _tokenStorage.getUserRole() ?? 'student';
        if (mounted) {
          unawaited(
            Future.wait([
              precacheImage(
                const AssetImage('assets/logo/talentloq_icon_light.png'),
                context,
              ),
              precacheImage(
                const AssetImage('assets/logo/talentloq_icon_dark.png'),
                context,
              ),
            ]).catchError((_) => <void>[]),
          );
        }
        unawaited(
          Future<void>.sync(() => NotificationService.instance.syncTokenWithBackend())
              .catchError((_) {}),
        );
      }(),
    ]);

    if (!mounted) return;
    setState(() {
      _isRecruiterMode = role == 'recruiter' || role == 'admin';
      _isLoggedIn = true;
      _isCompletingAuth = false;
      _currentTab = 0;
    });
  }

  Future<void> _handleLogout() async {
    // 1. Instantly transition UI to logged-out state (zero visual delay)
    setState(() {
      _isCompletingAuth = false;
      _isLoggedIn = false;
      _isRecruiterMode = false;
      _currentTab = 0;
      _selectedJob = null;
      _selectedCandidate = null;
      _selectedConversation = null;
      _showInterviewScheduler = false;
    });

    if (mounted) {
      AppToast.show(context, 'Logged out successfully', duration: AppMotion.snackMedium);
    }

    // 2. Update local storage immediately
    await _tokenStorage.saveIsLoggedIn(false);

    // 3. Perform network & Firebase token revocations in background
    unawaited(Future.wait([
      _authService.logout(),
      NotificationService.instance.unregisterOnLogout(),
    ]).catchError((e) {
      debugPrint('[LOGOUT] Background cleanup error: $e');
      return <dynamic>[];
    }));
  }

  void _handleBackAction() {
    // 1. If end drawer is open, close it first
    if (_scaffoldKey.currentState?.isEndDrawerOpen ?? false) {
      _scaffoldKey.currentState?.closeEndDrawer();
      return;
    }

    // 2. Dismiss detail overlays in reverse order
    if (_showApplicationSuccess) {
      setState(() {
        _showApplicationSuccess = false;
        _selectedJob = null;
      });
      return;
    }

    if (_showInterviewScheduler) {
      setState(() {
        _showInterviewScheduler = false;
      });
      return;
    }

    if (_selectedJob != null) {
      setState(() {
        _selectedJob = null;
      });
      return;
    }

    if (_selectedCandidate != null) {
      setState(() {
        _selectedCandidate = null;
      });
      return;
    }

    if (_selectedConversation != null) {
      setState(() {
        _selectedConversation = null;
      });
      return;
    }

    // 3. If on a secondary tab, return to Home/Dashboard tab (index 0)
    if (_currentTab != 0) {
      setState(() {
        _currentTab = 0;
      });
      return;
    }

    // 4. At root dashboard: require double back-press within 2 seconds to exit
    final now = DateTime.now();
    if (_lastBackPressTime == null ||
        now.difference(_lastBackPressTime!) > AppMotion.snackMedium) {
      _lastBackPressTime = now;
      AppToast.show(context, 'Press back again to exit TalentLOQ', duration: AppMotion.snackMedium);
    } else {
      SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final Widget content;

    // 0. While checking auth or completing post-login transition, render clean transition splash
    if (_isCheckingAuth || _isCompletingAuth) {
      content = KeyedSubtree(
        key: ValueKey(_isCompletingAuth ? 'auth_completing_splash' : 'auth_bootstrap_splash'),
        child: const AuthTransitionSplash(),
      );
    } else if (!_isLoggedIn) {
      // 1. Unauthenticated auth screen inside fade-through switcher
      content = KeyedSubtree(
        key: const ValueKey('auth_onboarding'),
        child: OnboardingScreen(
          onLoginComplete: () => _handleLoginComplete(),
        ),
      );
    } else if (_showApplicationSuccess && _selectedJob != null) {
      content = KeyedSubtree(
        key: const ValueKey('overlay_application_success'),
        child: ApplicationSuccessScreen(
          job: _selectedJob!,
          onViewApplications: () {
            setState(() {
              _showApplicationSuccess = false;
              _selectedJob = null;
              _currentTab = 3; // Profile & Applications tab
            });
          },
          onReturnHome: () {
            setState(() {
              _showApplicationSuccess = false;
              _selectedJob = null;
              _currentTab = 0; // Dashboard tab
            });
          },
        ),
      );
    } else if (_showInterviewScheduler) {
      content = KeyedSubtree(
        key: const ValueKey('overlay_interview_scheduler'),
        child: InterviewSchedulingScreen(
          candidate: _selectedCandidate,
          onBack: () => setState(() => _showInterviewScheduler = false),
          onBookedSuccess: () => setState(() {
            _showInterviewScheduler = false;
            _selectedCandidate = null;
          }),
        ),
      );
    } else if (_selectedJob != null) {
      content = KeyedSubtree(
        key: ValueKey('overlay_job_${_selectedJob!.id}'),
        child: JobDetailsScreen(
          job: _selectedJob!,
          onBack: () => setState(() => _selectedJob = null),
          onApplySuccess: () {
            setState(() {
              _showApplicationSuccess = true;
            });
          },
        ),
      );
    } else if (_selectedCandidate != null) {
      content = KeyedSubtree(
        key: ValueKey('overlay_candidate_${_selectedCandidate!.id}'),
        child: CandidateDetailScreen(
          candidate: _selectedCandidate!,
          onBack: () => setState(() => _selectedCandidate = null),
          onScheduleInterview: () {
            setState(() {
              _showInterviewScheduler = true;
            });
          },
          onSendMessage: () {
            Conversation? conv;
            try {
              conv = MockData.conversations.firstWhere(
                (c) => c.partnerName.toLowerCase().contains(
                  _selectedCandidate!.name.toLowerCase(),
                ),
              );
            } catch (_) {
              conv = Conversation(
                id: 'conv-${DateTime.now().millisecondsSinceEpoch}',
                partnerName: _selectedCandidate!.name,
                partnerRole: _selectedCandidate!.roleTitle,
                avatarUrl: _selectedCandidate!.avatarUrl,
                lastMessage:
                    'Conversation started with ${_selectedCandidate!.name}',
                time: 'Just now',
                unreadCount: 0,
                isOnline: true,
              );
              MockData.conversations.insert(0, conv);
            }
            setState(() {
              _selectedCandidate = null;
              _selectedConversation = conv;
            });
          },
        ),
      );
    } else if (_selectedConversation != null) {
      final isRecruiterAi = _isRecruiterMode &&
          (_selectedConversation!.id == 'recruiter_ai_bot' ||
           _selectedConversation!.partnerName.toLowerCase().contains('scout') ||
           _selectedConversation!.partnerName.toLowerCase().contains('talent'));

      if (isRecruiterAi) {
        content = KeyedSubtree(
          key: ValueKey('overlay_recruiter_ai_${_selectedConversation!.id}'),
          child: RecruiterAiScreen(
            conversation: _selectedConversation!,
            onBack: () => setState(() => _selectedConversation = null),
            onSelectCandidate: (cand) => setState(() {
              _selectedConversation = null;
              _selectedCandidate = cand;
            }),
            onScheduleCandidate: (cand) => setState(() {
              _selectedConversation = null;
              _selectedCandidate = cand;
              _showInterviewScheduler = true;
            }),
          ),
        );
      } else {
        content = KeyedSubtree(
          key: ValueKey('overlay_chat_${_selectedConversation!.id}'),
          child: ChatInterfaceScreen(
            conversation: _selectedConversation!,
            onBack: () => setState(() => _selectedConversation = null),
          ),
        );
      }
    } else {
      final isDark = theme.brightness == Brightness.dark;
      final bottomInset = MediaQuery.paddingOf(context).bottom;

      // 3. Main Scaffold with True Floating Dock (No bottomNavigationBar slot!)
      content = KeyedSubtree(
        key: const ValueKey('main_scaffold'),
        child: Scaffold(
          key: _scaffoldKey,
          endDrawer: _buildEndDrawer(context, theme, isDark),
          appBar: _buildAppBar(context, theme, isDark),
          body: Stack(
            children: [
              Positioned.fill(
                child: _buildCurrentTabBody(),
              ),
              Positioned(
                left: 20,
                right: 20,
                bottom: bottomInset > 0 ? bottomInset + 8 : 16,
                child: _buildFloatingBottomDock(context, isDark),
              ),
            ],
          ),
        ),
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBackAction();
      },
      child: AnimatedSwitcher(
        duration: AppMotion.reduceMotion(context)
            ? AppMotion.fast
            : AppMotion.slow,
        switchInCurve: AppMotion.motionEmphasized,
        switchOutCurve: AppMotion.motionExit,
        transitionBuilder: (child, animation) {
          if (AppMotion.reduceMotion(context)) {
            return FadeTransition(opacity: animation, child: child);
          }
          return FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.96, end: 1.0).animate(animation),
              child: child,
            ),
          );
        },
        child: content,
      ),
    );
  }

  PreferredSizeWidget? _buildAppBar(BuildContext context, ThemeData theme, bool isDark) {
    if (_isRecruiterMode) {
      switch (_currentTab) {
        case 0:
          final semantics = AppSemanticColors.of(context);
          return AppBar(
            title: Row(
              children: [
                const TalentloqBrandingHeader(height: 24, showWordmark: false),
                const SizedBox(width: AppSpacing.sm),
                Flexible(
                  child: Text(
                    'TalentLOQ',
                    style: theme.textTheme.titleMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                AppStatusBadge(
                  label: 'Recruiter',
                  foregroundColor: semantics.warning,
                  backgroundColor: semantics.warningBg,
                ),
              ],
            ),
            actions: [
              Builder(
                builder: (ctx) => IconButton(
                  tooltip: 'Menu',
                  icon: const Icon(Icons.menu_rounded, size: 24),
                  onPressed: () => Scaffold.of(ctx).openEndDrawer(),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
            ],
          );
        case 1:
          return null;
        case 2:
          return AppBar(title: const Text('Messages'));
        case 3:
          return AppBar(title: const Text('Schedule'));
        default:
          return null;
      }
    } else {
      switch (_currentTab) {
        case 0:
          return AppBar(
            title: Row(
              children: [
                const TalentloqBrandingHeader(height: 24, showWordmark: false),
                const SizedBox(width: AppSpacing.sm),
                Flexible(
                  child: Text(
                    'TalentLOQ',
                    style: theme.textTheme.titleMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                AppStatusBadge(
                  label: 'Student',
                  foregroundColor: theme.colorScheme.primary,
                  backgroundColor:
                      theme.colorScheme.primary.withValues(alpha: 0.12),
                ),
              ],
            ),
            actions: [
              NotificationBellIcon(
                onTap: () {
                  AppRoute.push(context, const NotificationInboxScreen());
                },
              ),
              const SizedBox(width: AppSpacing.sm),
            ],
          );
        case 1:
          return null;
        case 2:
          return AppBar(title: const Text('Messages'));
        case 3:
          return AppBar(
            title: const Text('Profile'),
            actions: [
              Builder(
                builder: (ctx) => IconButton(
                  tooltip: 'Menu',
                  icon: const Icon(Icons.menu_rounded, size: 24),
                  onPressed: () => Scaffold.of(ctx).openEndDrawer(),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
            ],
          );
        default:
          return null;
      }
    }
  }

  Widget _buildFloatingBottomDock(BuildContext context, bool isDark) {
    final navItems = _isRecruiterMode
        ? const [
            DockTabItem(icon: Icons.business_center_outlined, activeIcon: Icons.business_center_rounded, label: 'Portal'),
            DockTabItem(icon: Icons.dashboard_outlined, activeIcon: Icons.dashboard_rounded, label: 'Dashboard'),
            DockTabItem(icon: Icons.chat_bubble_outline_rounded, activeIcon: Icons.chat_bubble_rounded, label: 'Messages'),
            DockTabItem(icon: Icons.calendar_month_outlined, activeIcon: Icons.calendar_month_rounded, label: 'Schedule'),
          ]
        : const [
            DockTabItem(icon: Icons.space_dashboard_outlined, activeIcon: Icons.space_dashboard_rounded, label: 'Dashboard'),
            DockTabItem(icon: Icons.list_alt_outlined, activeIcon: Icons.list_alt_rounded, label: 'Jobs'),
            DockTabItem(icon: Icons.chat_bubble_outline_rounded, activeIcon: Icons.chat_bubble_rounded, label: 'Messages'),
            DockTabItem(icon: Icons.person_outline_rounded, activeIcon: Icons.person_rounded, label: 'Profile'),
          ];

    final scheme = Theme.of(context).colorScheme;
    final semantics = AppSemanticColors.of(context);
    final primaryColor = isDark ? scheme.primary : scheme.onPrimary;
    final activePillBg = isDark ? scheme.primaryContainer : scheme.primary;
    final inactiveColor = semantics.textSecondary;

    return SlidingBottomDock(
      items: navItems,
      currentIndex: _currentTab,
      onSelect: _selectTab,
      primaryColor: primaryColor,
      activePillBg: activePillBg,
      inactiveColor: inactiveColor,
      isDark: isDark,
      swipeProgressListenable: _swipeTabProgress,
    );
  }

  Widget _buildCurrentTabBody() {
    final idx = _currentTab.clamp(0, 3);
    if (_isRecruiterMode) {
      return SlidingTabView(
        key: const ValueKey('recruiter_tabs'),
        currentIndex: idx,
        tabCount: 4,
        onIndexChanged: _selectTab,
        swipeProgressNotifier: _swipeTabProgress,
        tabBuilder: (ctx, i) {
          switch (i) {
            case 0:
              return CompanyPortalScreen(
                key: const PageStorageKey('recruiter_portal_tab'),
                onSelectCandidate: (cand) =>
                    setState(() => _selectedCandidate = cand),
                onScheduleInterview: () =>
                    setState(() => _showInterviewScheduler = true),
              );
            case 1:
              return RecruiterDashboardScreen(
                key: const PageStorageKey('recruiter_dashboard_tab'),
                onOpenDrawer: () => _scaffoldKey.currentState?.openEndDrawer(),
              );
            case 2:
              return MessagesListScreen(
                key: const PageStorageKey('recruiter_messages_tab'),
                isRecruiter: true,
                onSelectConversation: (conv) =>
                    setState(() => _selectedConversation = conv),
              );
            default:
              return InterviewSchedulingScreen(
                key: const PageStorageKey('recruiter_schedule_tab'),
                showAppBar: false,
                onBack: () => _selectTab(0),
                onBookedSuccess: () => _selectTab(0),
              );
          }
        },
      );
    }

    return SlidingTabView(
      key: const ValueKey('student_tabs'),
      currentIndex: idx,
      tabCount: 4,
      onIndexChanged: _selectTab,
      swipeProgressNotifier: _swipeTabProgress,
      tabBuilder: (ctx, i) {
        switch (i) {
          case 0:
            return StudentDashboardScreen(
              key: const PageStorageKey('student_dashboard_tab'),
              onSelectJob: (job) => setState(() => _selectedJob = job),
              onViewAllJobs: () => _selectTab(1),
              onViewMessages: () => _selectTab(2),
              onViewApplications: () => _selectTab(1),
              onScheduleInterview: () =>
                  setState(() => _showInterviewScheduler = true),
            );
          case 1:
            return const JobsSectionScreen(key: PageStorageKey('student_jobs_tab'));
          case 2:
            return MessagesListScreen(
              key: const PageStorageKey('student_messages_tab'),
              isRecruiter: false,
              onSelectConversation: (conv) =>
                  setState(() => _selectedConversation = conv),
            );
          default:
            return ProfileApplicationsScreen(
              key: const PageStorageKey('student_profile_tab'),
              onSelectJob: (job) => setState(() => _selectedJob = job),
            );
        }
      },
    );
  }

  Widget _drawerSectionLabel(ThemeData theme, String label) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.xs,
      ),
      child: Text(label, style: theme.textTheme.labelMedium),
    );
  }

  Widget _drawerActionTile(
    ThemeData theme, {
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Color? titleColor,
  }) {
    final effectiveColor = titleColor ?? theme.colorScheme.onSurface;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.xs,
      ),
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
        ),
        child: Icon(icon, color: color, size: 20),
      ),
      title: Text(
        title,
        style: theme.textTheme.titleSmall?.copyWith(color: effectiveColor),
      ),
      subtitle: Text(subtitle, style: theme.textTheme.bodySmall),
      trailing: Icon(
        Icons.chevron_right_rounded,
        color: titleColor ?? theme.colorScheme.outline,
        size: 20,
      ),
      onTap: onTap,
    );
  }

  Widget _buildEndDrawer(BuildContext context, ThemeData theme, bool isDark) {
    final semantics = AppSemanticColors.of(context);
    final isDarkTheme = isDark;

    return Drawer(
      backgroundColor: theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(
          left: Radius.circular(AppSpacing.lg),
        ),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text('Menu', style: theme.textTheme.titleLarge),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 22),
                    tooltip: 'Close menu',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                children: [
                  _drawerSectionLabel(theme, 'Preferences'),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: AppSpacing.xs,
                    ),
                    leading: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(
                          AppSpacing.chipRadius,
                        ),
                      ),
                      child: Icon(
                        isDarkTheme
                            ? Icons.dark_mode_rounded
                            : Icons.light_mode_rounded,
                        color: theme.colorScheme.onPrimaryContainer,
                        size: 20,
                      ),
                    ),
                    title: Text('Dark theme', style: theme.textTheme.titleSmall),
                    subtitle: Text(
                      isDarkTheme ? 'On' : 'Off',
                      style: theme.textTheme.bodySmall,
                    ),
                    trailing: Switch.adaptive(
                      value: isDarkTheme,
                      onChanged: (bool value) {
                        widget.onToggleTheme(
                          value ? ThemeMode.dark : ThemeMode.light,
                        );
                      },
                    ),
                  ),
                  _drawerActionTile(
                    theme,
                    icon: Icons.notifications_active_outlined,
                    color: theme.colorScheme.primary,
                    title: 'Notification settings',
                    subtitle: 'Manage alerts and reminders',
                    onTap: () {
                      Navigator.of(context).pop();
                      AppRoute.push(context, const NotificationSettingsScreen());
                    },
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                    child: Divider(height: 1),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (!_isRecruiterMode) ...[
                    _drawerSectionLabel(theme, 'Tools'),
                    _drawerActionTile(
                      theme,
                      icon: Icons.verified_user_rounded,
                      color: theme.colorScheme.primary,
                      title: 'Document verification',
                      subtitle: 'Upload marksheet and resume',
                      onTap: () {
                        Navigator.of(context).pop();
                        AppRoute.push(
                          context,
                          const DocumentVerificationScreen(),
                        );
                      },
                    ),
                    _drawerActionTile(
                      theme,
                      icon: Icons.badge_outlined,
                      color: theme.colorScheme.primary,
                      title: 'Edit profile',
                      subtitle: 'Name, email, and university',
                      onTap: () {
                        Navigator.of(context).pop();
                        AppRoute.push(context, const EditProfileScreen());
                      },
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                      child: Divider(height: 1),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  _drawerSectionLabel(theme, 'About'),
                  _drawerActionTile(
                    theme,
                    icon: Icons.info_outline_rounded,
                    color: theme.colorScheme.primary,
                    title: 'About TalentLOQ',
                    subtitle: 'Overview and contact',
                    onTap: () {
                      Navigator.of(context).pop();
                      AppRoute.push(context, const AboutUsScreen());
                    },
                  ),
                  _drawerActionTile(
                    theme,
                    icon: Icons.shield_outlined,
                    color: semantics.success,
                    title: 'Privacy policy',
                    subtitle: 'How we protect your data',
                    onTap: () {
                      Navigator.of(context).pop();
                      AppRoute.push(context, const PrivacyPolicyScreen());
                    },
                  ),
                  _drawerActionTile(
                    theme,
                    icon: Icons.gavel_rounded,
                    color: semantics.warning,
                    title: 'Terms & conditions',
                    subtitle: 'Rules and guidelines',
                    onTap: () {
                      Navigator.of(context).pop();
                      AppRoute.push(context, const TermsConditionsScreen());
                    },
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                    child: Divider(height: 1),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _drawerSectionLabel(theme, 'Account'),
                  _drawerActionTile(
                    theme,
                    icon: Icons.logout_rounded,
                    color: theme.colorScheme.error,
                    title: 'Log out',
                    subtitle: 'Sign out on this device',
                    titleColor: theme.colorScheme.error,
                    onTap: () {
                      Navigator.of(context).pop();
                      _confirmAndLogout();
                    },
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.md,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const TalentloqBrandingHeader(
                    height: 18,
                    showWordmark: false,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Flexible(
                    child: Text(
                      'TalentLOQ',
                      style: theme.textTheme.bodySmall,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmAndLogout() async {
    final theme = Theme.of(context);
    final shouldLogout = await AppRoute.showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Log out', style: theme.textTheme.titleLarge),
        content: Text(
          'Sign out of your account on this device?',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: theme.colorScheme.error,
              foregroundColor: theme.colorScheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );

    if (shouldLogout == true) {
      _handleLogout();
    }
  }
}