import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/navigation/app_route.dart';
import '../../models/models.dart';
import '../../network/api_client.dart';
import '../../services/token_storage_service.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../utils/jwt_decoder_util.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/permission_dialogs.dart';
import '../../widgets/skeleton_widgets.dart';
import '../info/about_us_screen.dart';
import '../info/privacy_policy_screen.dart';
import '../info/terms_conditions_screen.dart';
import 'document_verification_screen.dart';
import 'edit_profile_screen.dart';

class ProfileApplicationsScreen extends StatefulWidget {
  final Function(Job) onSelectJob;

  const ProfileApplicationsScreen({super.key, required this.onSelectJob});

  @override
  State<ProfileApplicationsScreen> createState() =>
      _ProfileApplicationsScreenState();
}

class _ProfileApplicationsScreenState extends State<ProfileApplicationsScreen> {
  final TokenStorageService _tokenStorage = TokenStorageService();

  bool _isLoading = true;
  String? _loadError;

  String _studentEmail = '';
  String _fullName = '';
  String _university = '';
  String _education = '';
  double _cgpa = 0.0;
  int _activeBacklogs = 0;
  int _closedBacklogs = 0;
  List<String> _skills = [];
  List<String> _technicalSkills = [];
  List<String> _softSkills = [];
  List<String> _languages = [];
  Map<String, dynamic> _verifiedFieldsMap = {};

  double? _tenthPercentage;
  String? _tenthBoard;
  int? _tenthYear;
  double? _twelfthPercentage;
  double? _diplomaCgpa;
  String? _twelfthBoard;
  bool _isTenthVerified = false;
  bool _isTwelfthVerified = false;
  bool _isCgpaVerified = false;
  bool _isSkillsExpanded = false;
  Map<String, String> _socialLinks = {};
  bool _hasResume = false;
  int _internshipCount = 0;
  List<dynamic> _internships = [];
  List<String> _deploymentSkills = [];
  int? _resumeScore;
  Map<String, dynamic>? _resumeScoreDetails;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  String _deriveNameFromEmail(String email) {
    if (email.isEmpty || !email.contains('@')) return '';
    final prefix = email.split('@')[0];
    return prefix
        .replaceAll('.', ' ')
        .replaceAll('_', ' ')
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
        .join(' ');
  }

  Future<void> _loadProfile() async {
    setState(() => _loadError = null);

    try {
      final profile = await _tokenStorage.getStudentProfile();
      final accessToken = await _tokenStorage.getAccessToken();

      var localEmail = profile['email'] as String? ?? '';
      if (localEmail.isEmpty && accessToken != null) {
        localEmail = JwtDecoderUtil.getUserIdFromToken(accessToken) ?? '';
      }
      var localFullName =
          profile['full_name'] as String? ??
          profile['fullName'] as String? ??
          '';
      if (localFullName.isEmpty) {
        localFullName = _deriveNameFromEmail(localEmail);
      }

      if (mounted && localEmail.isNotEmpty) {
        setState(() {
          _studentEmail = localEmail;
          _fullName = localFullName;
          _university = (profile['university'] ?? '').toString();
          _education = profile['education'] as String? ?? '';
          _cgpa = (profile['cgpa'] is num)
              ? (profile['cgpa'] as num).toDouble()
              : 0.0;
          _activeBacklogs = (profile['active_backlogs'] is num)
              ? (profile['active_backlogs'] as num).toInt()
              : 0;
          _closedBacklogs = (profile['closed_backlogs'] is num)
              ? (profile['closed_backlogs'] as num).toInt()
              : 0;
          if (profile['skills'] is List) {
            _skills = List<String>.from(profile['skills'] as List);
          }
          _isLoading = false;
        });
      }
    } catch (_) {}

    try {
      var networkFailed = false;
      Map<String, dynamic> remoteProfile = {};
      Map<String, dynamic> verificationState = {};

      final responses = await Future.wait([
        ApiClient.instance.dio
            .get('/auth/me')
            .catchError(
              (_) => Response(requestOptions: RequestOptions(), statusCode: 500),
            ),
        ApiClient.instance.dio
            .get('/documents/profile/verification-state')
            .catchError(
              (_) => Response(requestOptions: RequestOptions(), statusCode: 500),
            ),
      ]);

      if (responses[0].statusCode == 200 && responses[0].data is Map) {
        remoteProfile = Map<String, dynamic>.from(responses[0].data as Map);
      } else {
        networkFailed = true;
      }
      if (responses[1].statusCode == 200 && responses[1].data is Map) {
        verificationState = Map<String, dynamic>.from(responses[1].data as Map);
      }

      final profile = await _tokenStorage.getStudentProfile();
      final accessToken = await _tokenStorage.getAccessToken();

      var email =
          remoteProfile['email'] as String? ??
          profile['email'] as String? ??
          '';
      if (email.isEmpty && accessToken != null) {
        email = JwtDecoderUtil.getUserIdFromToken(accessToken) ?? '';
      }

      var fullName =
          remoteProfile['full_name'] as String? ??
          profile['full_name'] as String? ??
          profile['fullName'] as String? ??
          '';
      if (fullName.isEmpty) {
        fullName = _deriveNameFromEmail(email);
      }

      final university =
          (remoteProfile['university'] ?? profile['university'] ?? '')
              .toString();

      var education =
          remoteProfile['education'] as String? ??
          profile['education'] as String? ??
          '';
      final cgpa = (remoteProfile['cgpa'] is num)
          ? (remoteProfile['cgpa'] as num).toDouble()
          : ((profile['cgpa'] is num)
                ? (profile['cgpa'] as num).toDouble()
                : 0.0);
      final activeBacklogs = (remoteProfile['active_backlogs'] is num)
          ? (remoteProfile['active_backlogs'] as num).toInt()
          : ((profile['active_backlogs'] is num)
                ? (profile['active_backlogs'] as num).toInt()
                : 0);
      final closedBacklogs = (remoteProfile['closed_backlogs'] is num)
          ? (remoteProfile['closed_backlogs'] as num).toInt()
          : ((profile['closed_backlogs'] is num)
                ? (profile['closed_backlogs'] as num).toInt()
                : 0);

      const softKeywords = {
        'problem solving',
        'critical thinking',
        'communication',
        'teamwork',
        'team leadership',
        'leadership',
        'collaboration',
        'time management',
        'adaptability',
        'agile',
        'scrum',
        'creative thinking',
        'decision making',
        'interpersonal skills',
        'work ethic',
        'public speaking',
        'analytical thinking',
      };

      var rawSkills = <String>[];
      if (remoteProfile['skills'] is List) {
        rawSkills = List<String>.from(remoteProfile['skills'] as List);
      } else if (profile['skills'] is List) {
        rawSkills = List<String>.from(profile['skills'] as List);
      }

      var techSkills = <String>[];
      var softSkills = <String>[];
      if (remoteProfile['technical_skills'] is List) {
        techSkills = List<String>.from(
          remoteProfile['technical_skills'] as List,
        );
      }
      if (remoteProfile['soft_skills'] is List) {
        softSkills = List<String>.from(remoteProfile['soft_skills'] as List);
      }
      if (techSkills.isEmpty && softSkills.isEmpty && rawSkills.isNotEmpty) {
        for (final s in rawSkills) {
          if (softKeywords.contains(s.toLowerCase().trim())) {
            softSkills.add(s);
          } else {
            techSkills.add(s);
          }
        }
      } else if (techSkills.isEmpty && rawSkills.isNotEmpty) {
        techSkills = List<String>.from(rawSkills);
      }

      var languages = <String>[];
      if (remoteProfile['languages'] is List) {
        languages = List<String>.from(remoteProfile['languages'] as List);
      }

      await _tokenStorage.saveStudentProfile(
        email: email,
        fullName: fullName,
        university: university,
        education: education,
        cgpa: cgpa,
        activeBacklogs: activeBacklogs,
        closedBacklogs: closedBacklogs,
        skills: rawSkills,
      );

      final tenthPercentage = (remoteProfile['tenth_percentage'] is num)
          ? (remoteProfile['tenth_percentage'] as num).toDouble()
          : null;
      final tenthBoard = remoteProfile['tenth_board'] as String?;
      final tenthYear = (remoteProfile['tenth_passing_year'] is num)
          ? (remoteProfile['tenth_passing_year'] as num).toInt()
          : null;

      final twelfthPercentage = (remoteProfile['twelfth_percentage'] is num)
          ? (remoteProfile['twelfth_percentage'] as num).toDouble()
          : null;
      final diplomaCgpa = (remoteProfile['diploma_cgpa'] is num)
          ? (remoteProfile['diploma_cgpa'] as num).toDouble()
          : null;
      final twelfthBoard = remoteProfile['twelfth_board'] as String?;

      final branch = remoteProfile['branch'] as String?;
      final course = remoteProfile['course'] as String? ?? 'B.Tech';
      if (education.isEmpty ||
          education == 'Pending Document Verification' ||
          education == 'Not Specified') {
        if (branch != null && branch.isNotEmpty) {
          education = '$course - $branch';
        }
      }

      final verifiedFields =
          remoteProfile['verified_fields'] as Map<String, dynamic>? ?? {};
      final isTenthVerified = verifiedFields.containsKey('tenth_percentage');
      final isTwelfthVerified =
          verifiedFields.containsKey('twelfth_percentage') ||
          verifiedFields.containsKey('diploma_cgpa');
      final isCgpaVerified = verifiedFields.containsKey('CGPA');

      var hasResume = remoteProfile['has_resume'] == true;
      if (remoteProfile['documents'] is Map &&
          remoteProfile['documents']['resume'] != null) {
        hasResume = true;
      }
      if (verificationState['documents_summary'] is Map &&
          verificationState['documents_summary']['resume'] != null) {
        hasResume = true;
      }

      final socialLinks = <String, String>{};
      if (hasResume) {
        if (remoteProfile['social_links'] is Map) {
          (remoteProfile['social_links'] as Map).forEach((k, v) {
            if (v != null && v.toString().trim().isNotEmpty) {
              socialLinks[k.toString().toLowerCase()] = v.toString().trim();
            }
          });
        }
        for (final key in ['linkedin', 'github', 'leetcode', 'portfolio']) {
          final v = remoteProfile['${key}_url'];
          if (v != null &&
              v.toString().trim().isNotEmpty &&
              !socialLinks.containsKey(key)) {
            socialLinks[key] = v.toString().trim();
          }
        }
      }

      var internshipCount = (remoteProfile['internship_count'] is num)
          ? (remoteProfile['internship_count'] as num).toInt()
          : 0;
      final internships = (remoteProfile['internships'] is List)
          ? remoteProfile['internships'] as List
          : <dynamic>[];
      if (internships.isNotEmpty) {
        internshipCount = internships.length;
      } else if (internshipCount > 10) {
        internshipCount = 1;
      }

      final noiseRegex = RegExp(
        r'^(?:\d{4}|\d+\+|[0-9]+|january|february|march|april|may|june|july|august|september|october|november|december|intern|trainee|developer|engineer|technology|solutions|services|across|resolved|reusable|bugs|layout|team|projects?)$',
        caseSensitive: false,
      );
      techSkills = techSkills
          .where(
            (s) =>
                !noiseRegex.hasMatch(s.trim()) &&
                !s.contains(RegExp(r'\d{4}')) &&
                s.trim().length > 1,
          )
          .toList();

      final deploymentSkills = (remoteProfile['deployment_skills'] is List)
          ? List<String>.from(remoteProfile['deployment_skills'] as List)
          : <String>[];

      final resumeScore = (remoteProfile['resume_score'] is num)
          ? (remoteProfile['resume_score'] as num).toInt()
          : ((profile['resume_score'] is num)
                ? (profile['resume_score'] as num).toInt()
                : null);

      if (mounted) {
        setState(() {
          _studentEmail = email;
          _fullName = fullName;
          _university = university;
          _education = education;
          _cgpa = cgpa;
          _activeBacklogs = activeBacklogs;
          _closedBacklogs = closedBacklogs;
          _skills = rawSkills;
          _technicalSkills = techSkills;
          _softSkills = softSkills;
          _languages = languages;
          _internshipCount = internshipCount;
          _internships = internships;
          _deploymentSkills = deploymentSkills;
          _verifiedFieldsMap =
              verificationState['document_verified_fields'] is Map
              ? Map<String, dynamic>.from(
                  verificationState['document_verified_fields'] as Map,
                )
              : {};
          _tenthPercentage = tenthPercentage;
          _tenthBoard = tenthBoard;
          _tenthYear = tenthYear;
          _twelfthPercentage = twelfthPercentage;
          _diplomaCgpa = diplomaCgpa;
          _twelfthBoard = twelfthBoard;
          _isTenthVerified = isTenthVerified;
          _isTwelfthVerified = isTwelfthVerified;
          _isCgpaVerified = isCgpaVerified;
          _hasResume = hasResume;
          _socialLinks = socialLinks;
          _resumeScore = resumeScore;
          if (networkFailed && email.isEmpty) {
            _loadError =
                'Could not load your profile. Check your connection and try again.';
          }
        });
      }
    } catch (_) {
      if (mounted && _studentEmail.isEmpty) {
        setState(() {
          _loadError =
              'Could not load your profile. Check your connection and try again.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _openPlatformUrl(
    String rawUrl, {
    required String appName,
    IconData? icon,
    Color? brandColor,
  }) async {
    final allow = await PermissionDialogs.requestExternalAppPermission(
      context,
      appName: appName,
      targetUrl: rawUrl,
      icon: icon,
      brandColor: brandColor,
    );
    if (!allow) return;

    try {
      final uri = Uri.parse(rawUrl);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        await launchUrl(uri);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not open $appName.'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  Widget _buildPlatformChip(String platform, String url) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final visuals = _getPlatformVisuals(platform, isDark);
    final label = visuals.$1;
    final icon = visuals.$2;
    final color = visuals.$3;
    final bg = visuals.$4;

    return ActionChip(
      avatar: Icon(icon, size: 16, color: color),
      label: Text(label, style: TextStyle(color: color)),
      backgroundColor: bg,
      side: BorderSide(color: color.withValues(alpha: 0.35)),
      onPressed: () =>
          _openPlatformUrl(url, appName: label, icon: icon, brandColor: color),
    );
  }

  Widget _buildResumeScoreChip() {
    final score = _resumeScore;
    if (score == null) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    final semantics = AppSemanticColors.of(context);
    final Color color = score >= 80
        ? semantics.success
        : score >= 60
        ? scheme.primary
        : semantics.warning;
    final Color bg = score >= 80
        ? semantics.successBg
        : score >= 60
        ? scheme.primaryContainer
        : semantics.warningBg;

    return ActionChip(
      avatar: Icon(Icons.analytics_rounded, size: 16, color: color),
      label: Text('Resume score $score%', style: TextStyle(color: color)),
      backgroundColor: bg,
      side: BorderSide(color: color.withValues(alpha: 0.35)),
      onPressed: _showResumeScoreBottomSheet,
    );
  }

  Future<void> _showResumeScoreBottomSheet() async {
    if (_resumeScoreDetails == null) {
      await _fetchResumeScoreDetails();
    }
    if (!mounted) return;

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);

    AppRoute.showBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: scheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final details = _resumeScoreDetails;
        if (details == null) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _SheetHandle(color: scheme.outlineVariant),
                  const SizedBox(height: AppSpacing.xl),
                  const EmptyState(
                    icon: Icons.analytics_outlined,
                    message: 'Resume score details unavailable',
                    subtitle: 'Upload a resume to view breakdown metrics.',
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  AppButton.primary(
                    label: 'Close',
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
            ),
          );
        }

        final score =
            (_resumeScore ?? (details['score'] as num?)?.toInt()) ?? 0;
        final formatScore = (details['format_score'] as num?)?.toInt();
        final metricCount = (details['metric_count'] as num?)?.toInt();
        final actionVerbsCount = (details['action_verbs_count'] as num?)
            ?.toInt();
        final skillsCount = (details['skills_count'] as num?)?.toInt();
        final tier =
            details['tier']?.toString() ??
            (score >= 80
                ? 'Excellent'
                : (score >= 60 ? 'Strong' : (score >= 50 ? 'Good' : 'Fair')));

        final Color tierColor = score >= 80
            ? semantics.success
            : score >= 60
            ? scheme.primary
            : semantics.warning;
        final Color tierBg = score >= 80
            ? semantics.successBg
            : score >= 60
            ? scheme.primaryContainer
            : semantics.warningBg;

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(child: _SheetHandle(color: scheme.outlineVariant)),
                const SizedBox(height: AppSpacing.lg),
                Row(
                  children: [
                    Icon(Icons.analytics_rounded, color: tierColor),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'Resume score',
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                    AppStatusBadge(
                      label: '$score% · $tier',
                      foregroundColor: tierColor,
                      backgroundColor: tierBg,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                LinearProgressIndicator(
                  value: (score / 100.0).clamp(0.0, 1.0),
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(AppSpacing.xs),
                  backgroundColor: scheme.outlineVariant,
                  valueColor: AlwaysStoppedAnimation<Color>(tierColor),
                ),
                const Divider(height: AppSpacing.xl),
                _buildProvenanceRow(
                  'Format score',
                  formatScore != null ? '$formatScore / 100' : 'Unavailable',
                  Icons.rule_folder_rounded,
                ),
                const SizedBox(height: AppSpacing.md),
                _buildProvenanceRow(
                  'Action verbs',
                  actionVerbsCount != null
                      ? '$actionVerbsCount found'
                      : 'Unavailable',
                  Icons.bolt_rounded,
                ),
                const SizedBox(height: AppSpacing.md),
                _buildProvenanceRow(
                  'Metrics found',
                  metricCount != null ? '$metricCount found' : 'Unavailable',
                  Icons.tag_rounded,
                ),
                const SizedBox(height: AppSpacing.md),
                _buildProvenanceRow(
                  'Skills matched',
                  skillsCount != null ? '$skillsCount extracted' : 'Unavailable',
                  Icons.psychology_rounded,
                ),
                const SizedBox(height: AppSpacing.xl),
                AppButton.primary(
                  label: 'Close',
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _fetchResumeScoreDetails() async {
    try {
      final res = await ApiClient.instance.dio.get('/auth/resume-score');
      if (res.statusCode == 200 && res.data is Map && mounted) {
        setState(() {
          _resumeScoreDetails = Map<String, dynamic>.from(res.data as Map);
          if (_resumeScoreDetails!['score'] is num) {
            _resumeScore = (_resumeScoreDetails!['score'] as num).toInt();
          }
        });
      }
    } catch (_) {}
  }

  (String, IconData, Color, Color) _getPlatformVisuals(
    String platform,
    bool isDark,
  ) {
    final scheme = Theme.of(context).colorScheme;
    switch (platform.toLowerCase()) {
      case 'linkedin':
        return (
          'LinkedIn',
          Icons.work_outline_rounded,
          const Color(0xFF0A66C2),
          const Color(0xFF0A66C2).withValues(alpha: isDark ? 0.2 : 0.1),
        );
      case 'github':
        return (
          'GitHub',
          Icons.code_rounded,
          isDark ? const Color(0xFFE6EDF3) : const Color(0xFF24292E),
          isDark
              ? Colors.white.withValues(alpha: 0.12)
              : const Color(0xFF24292E).withValues(alpha: 0.08),
        );
      case 'leetcode':
        return (
          'LeetCode',
          Icons.terminal_rounded,
          const Color(0xFFFFA116),
          const Color(0xFFFFA116).withValues(alpha: isDark ? 0.2 : 0.1),
        );
      case 'codeforces':
        return (
          'Codeforces',
          Icons.leaderboard_rounded,
          const Color(0xFF1F8ACB),
          const Color(0xFF1F8ACB).withValues(alpha: isDark ? 0.2 : 0.1),
        );
      case 'codechef':
        return (
          'CodeChef',
          Icons.data_object_rounded,
          const Color(0xFF8B5A2B),
          const Color(0xFF8B5A2B).withValues(alpha: isDark ? 0.2 : 0.1),
        );
      case 'hackerrank':
        return (
          'HackerRank',
          Icons.military_tech_rounded,
          const Color(0xFF00EA64),
          const Color(0xFF00EA64).withValues(alpha: isDark ? 0.2 : 0.1),
        );
      case 'kaggle':
        return (
          'Kaggle',
          Icons.analytics_outlined,
          const Color(0xFF20BEFF),
          const Color(0xFF20BEFF).withValues(alpha: isDark ? 0.2 : 0.1),
        );
      case 'geeksforgeeks':
        return (
          'GeeksforGeeks',
          Icons.computer_rounded,
          const Color(0xFF2F8D46),
          const Color(0xFF2F8D46).withValues(alpha: isDark ? 0.2 : 0.1),
        );
      case 'portfolio':
        return (
          'Portfolio',
          Icons.language_rounded,
          scheme.primary,
          scheme.primaryContainer,
        );
      case 'twitter':
        return (
          'X / Twitter',
          Icons.alternate_email_rounded,
          const Color(0xFF1DA1F2),
          const Color(0xFF1DA1F2).withValues(alpha: isDark ? 0.2 : 0.1),
        );
      default:
        return (
          platform.toUpperCase(),
          Icons.link_rounded,
          scheme.primary,
          scheme.primaryContainer,
        );
    }
  }

  void _showProvenanceBottomSheet({
    required String fieldKey,
    required String fieldTitle,
    required String currentValue,
    required bool isVerified,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);
    final fieldMeta = _verifiedFieldsMap[fieldKey] is Map
        ? _verifiedFieldsMap[fieldKey] as Map
        : null;
    final provenance = fieldMeta?['provenance'] is Map
        ? fieldMeta!['provenance'] as Map
        : null;

    final confidence =
        (fieldMeta?['confidence'] ?? provenance?['confidence'] ?? 95.0) as num;
    final extractionMethod =
        (fieldMeta?['extraction_method'] ??
                provenance?['extraction_method'] ??
                'native')
            .toString();
    final sourceDoc =
        (fieldMeta?['source'] ??
                provenance?['source'] ??
                provenance?['source_document_type'] ??
                'Academic marksheet')
            .toString();
    final verifiedAt = (provenance?['verified_at'] ?? '').toString();

    AppRoute.showBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: scheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: _SheetHandle(color: scheme.outlineVariant)),
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(fieldTitle, style: theme.textTheme.titleMedium),
                        const SizedBox(height: 2),
                        Text(
                          currentValue,
                          style: theme.textTheme.headlineMedium?.copyWith(
                            color: isVerified ? semantics.success : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                  AppStatusBadge(
                    icon: isVerified
                        ? Icons.verified_rounded
                        : Icons.info_outline_rounded,
                    label: isVerified ? 'Verified' : 'Unverified',
                    foregroundColor: isVerified
                        ? semantics.success
                        : semantics.warning,
                    backgroundColor: isVerified
                        ? semantics.successBg
                        : semantics.warningBg,
                  ),
                ],
              ),
              const Divider(height: AppSpacing.xl),
              _buildProvenanceRow(
                'Source',
                sourceDoc,
                Icons.description_outlined,
              ),
              const SizedBox(height: AppSpacing.md),
              _buildProvenanceRow(
                'Method',
                extractionMethod == 'ocr'
                    ? 'OCR scan'
                    : (extractionMethod == 'manual_override'
                          ? 'Admin verified'
                          : 'PDF text extraction'),
                Icons.memory_rounded,
              ),
              const SizedBox(height: AppSpacing.md),
              _buildProvenanceRow(
                'Confidence',
                '$confidence%',
                Icons.analytics_outlined,
              ),
              if (verifiedAt.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                _buildProvenanceRow(
                  'Verified on',
                  verifiedAt.split('T')[0],
                  Icons.schedule_rounded,
                ),
              ],
              const SizedBox(height: AppSpacing.xl),
              AppButton.secondary(
                label: 'Report incorrect value',
                icon: Icons.flag_outlined,
                foregroundColor: scheme.error,
                onPressed: () {
                  Navigator.pop(ctx);
                  _showDisputeDialog(
                    fieldKey: fieldKey,
                    fieldTitle: fieldTitle,
                    currentValue: currentValue,
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showInternshipsModal() {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);

    AppRoute.showBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: scheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.75,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(child: _SheetHandle(color: scheme.outlineVariant)),
                const SizedBox(height: AppSpacing.lg),
                const SectionHeader(title: 'Internships'),
                const SizedBox(height: AppSpacing.md),
                if (_internships.isEmpty)
                  EmptyState(
                    icon: Icons.info_outline_rounded,
                    message: _internshipCount > 0
                        ? '$_internshipCount internship${_internshipCount > 1 ? 's' : ''} found on resume'
                        : 'No internships listed yet',
                    subtitle:
                        'Add internship details to your resume to show them here.',
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: _internships.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: AppSpacing.lg),
                      itemBuilder: (_, i) {
                        final item = _internships[i] is Map
                            ? _internships[i] as Map
                            : {'description': _internships[i].toString()};
                        final comp = (item['company_name'] ?? 'Company')
                            .toString();
                        final role = (item['role_title'] ?? 'Intern')
                            .toString();
                        final dur = (item['duration'] ?? '').toString();
                        final desc = (item['description'] ?? '').toString();

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    role,
                                    style: theme.textTheme.titleMedium,
                                  ),
                                ),
                                if (dur.isNotEmpty) ...[
                                  const SizedBox(width: AppSpacing.sm),
                                  AppStatusBadge(
                                    label: dur,
                                    foregroundColor: scheme.primary,
                                    backgroundColor: scheme.primaryContainer,
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              comp,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: scheme.primary,
                              ),
                            ),
                            if (desc.isNotEmpty && desc != '$role at $comp') ...[
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                desc,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: semantics.textSecondary,
                                ),
                              ),
                            ],
                          ],
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showDeploymentModal() {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);

    AppRoute.showBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: scheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.75,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(child: _SheetHandle(color: scheme.outlineVariant)),
                const SizedBox(height: AppSpacing.lg),
                Row(
                  children: [
                    const Expanded(
                      child: SectionHeader(title: 'Cloud & deployment'),
                    ),
                    if (_deploymentSkills.isNotEmpty)
                      AppStatusBadge(
                        label: '${_deploymentSkills.length} tools',
                        foregroundColor: scheme.primary,
                        backgroundColor: scheme.primaryContainer,
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                if (_deploymentSkills.isEmpty)
                  const EmptyState(
                    icon: Icons.cloud_off_rounded,
                    message: 'No deployment tools listed',
                    subtitle:
                        'Add tools like Docker, AWS, GCP, or Git to your resume.',
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: _deploymentSkills.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppSpacing.sm),
                      itemBuilder: (_, i) {
                        final skill = _deploymentSkills[i];
                        return AppCard(
                          child: Row(
                            children: [
                              Icon(
                                Icons.cloud_queue_rounded,
                                size: 20,
                                color: scheme.primary,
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
                                color: semantics.success,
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
      ),
    );
  }

  void _showDisputeDialog({
    required String fieldKey,
    required String fieldTitle,
    required String currentValue,
  }) {
    final reasonController = TextEditingController();
    final suggestedController = TextEditingController();
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);

    AppRoute.showDialog(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.flag_rounded, color: theme.colorScheme.error),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: Text('Dispute $fieldTitle')),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Current value: $currentValue. Suggest the corrected value for coordinator review.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: semantics.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: suggestedController,
                decoration: const InputDecoration(
                  labelText: 'Correct value',
                  hintText: 'e.g. 8.95',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: reasonController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Note (optional)',
                  hintText: 'Add context for the reviewer',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final suggested = suggestedController.text.trim();
              final note = reasonController.text.trim();
              Navigator.pop(dCtx);
              try {
                final reason =
                    '${suggested.isNotEmpty ? 'Suggested: $suggested. ' : ''}$note';
                await ApiClient.instance.dio.post(
                  '/documents/profile/verified-data/$fieldKey/flag',
                  data: {'reason': reason},
                );
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('$fieldTitle flagged for review.'),
                      backgroundColor: semantics.success,
                    ),
                  );
                  _loadProfile();
                }
              } catch (_) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: const Text('Could not submit request.'),
                      backgroundColor: theme.colorScheme.error,
                    ),
                  );
                }
              }
            },
            child: const Text('Submit'),
          ),
        ],
      ),
    ).whenComplete(() {
      reasonController.dispose();
      suggestedController.dispose();
    });
  }

  Widget _buildProvenanceRow(String label, String value, IconData icon) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    return Row(
      children: [
        Icon(icon, size: 18, color: semantics.textSecondary),
        const SizedBox(width: AppSpacing.sm),
        Text(
          '$label: ',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: semantics.textSecondary,
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: theme.textTheme.titleSmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Future<void> _showEditProfileModal() async {
    final updated = await AppRoute.push(context, const EditProfileScreen());
    if (updated == true) {
      _loadProfile();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const ProfileSkeleton();
    }

    if (_loadError != null && _studentEmail.isEmpty) {
      return ErrorState(
        message: _loadError!,
        onRetry: () {
          setState(() => _isLoading = true);
          _loadProfile();
        },
      );
    }

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);
    final hPad = AppSpacing.horizontal(context);
    final displayTechSkills = _technicalSkills.isNotEmpty
        ? _technicalSkills
        : _skills;

    return RefreshIndicator(
      onRefresh: _loadProfile,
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
            if (_loadError != null) ...[
              AppCard(
                color: semantics.errorBg,
                borderColor: scheme.error.withValues(alpha: 0.3),
                child: Row(
                  children: [
                    Icon(Icons.error_outline_rounded, color: scheme.error),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        _loadError!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.error,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _loadProfile,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _fullName.isNotEmpty ? _fullName : 'Student',
                    style: theme.textTheme.headlineMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (_education.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      _education,
                      style: theme.textTheme.bodyMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  if (_studentEmail.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      _studentEmail,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: semantics.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  const SizedBox(height: AppSpacing.md),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      if (_university.isNotEmpty)
                        AppStatusBadge(
                          icon: Icons.school_rounded,
                          label: _university,
                          foregroundColor: scheme.onSurface,
                          backgroundColor: semantics.mutedSurface,
                        ),
                      AppStatusBadge(
                        icon: Icons.verified_user_rounded,
                        label: 'Verified student',
                        foregroundColor: semantics.success,
                        backgroundColor: semantics.successBg,
                      ),
                    ],
                  ),
                  if (_hasResume &&
                      (_socialLinks.values.any((u) => u.trim().isNotEmpty) ||
                          _resumeScore != null)) ...[
                    const Divider(height: AppSpacing.xl),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: [
                        for (final entry in _socialLinks.entries.where(
                          (e) => e.value.trim().isNotEmpty,
                        ))
                          _buildPlatformChip(entry.key, entry.value),
                        if (_hasResume && _resumeScore != null)
                          _buildResumeScoreChip(),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Academic details',
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.edit_outlined, color: scheme.primary),
                        onPressed: _showEditProfileModal,
                        tooltip: 'Edit profile',
                      ),
                    ],
                  ),
                  const Divider(height: AppSpacing.xl),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _AcademicTapTile(
                          label: 'Current CGPA',
                          value: (_isCgpaVerified && _cgpa > 0)
                              ? '$_cgpa / 10.0'
                              : '--',
                          color: (_isCgpaVerified && _cgpa > 0)
                              ? semantics.success
                              : null,
                          onTap: () => _showProvenanceBottomSheet(
                            fieldKey: 'CGPA',
                            fieldTitle: 'Current CGPA',
                            currentValue: _cgpa > 0 ? '$_cgpa / 10.0' : '--',
                            isVerified: _isCgpaVerified,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.lg),
                      Expanded(
                        child: _AcademicTapTile(
                          label: '12th / Diploma',
                          value: _diplomaCgpa != null
                              ? '$_diplomaCgpa CGPA'
                              : (_twelfthPercentage != null
                                    ? '$_twelfthPercentage%'
                                    : '--'),
                          subtitle:
                              (_twelfthBoard != null &&
                                  _twelfthBoard!.isNotEmpty)
                              ? _twelfthBoard!
                              : null,
                          color: _isTwelfthVerified ? semantics.success : null,
                          onTap: () => _showProvenanceBottomSheet(
                            fieldKey: _diplomaCgpa != null
                                ? 'diploma_cgpa'
                                : 'twelfth_percentage',
                            fieldTitle: _diplomaCgpa != null
                                ? 'Diploma CGPA'
                                : 'Class 12th score',
                            currentValue: _diplomaCgpa != null
                                ? '$_diplomaCgpa CGPA'
                                : (_twelfthPercentage != null
                                      ? '$_twelfthPercentage%'
                                      : '--'),
                            isVerified: _isTwelfthVerified,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _AcademicTapTile(
                          label: 'Class 10th score',
                          value: _tenthPercentage != null
                              ? '$_tenthPercentage%'
                              : '--',
                          subtitle:
                              (_tenthBoard != null && _tenthBoard!.isNotEmpty)
                              ? '${_tenthBoard!.contains('GSEB') ? 'GSEB' : (_tenthBoard!.contains('CBSE') ? 'CBSE' : _tenthBoard!)}${_tenthYear != null ? ' • $_tenthYear' : ''}'
                              : null,
                          color: _isTenthVerified ? semantics.success : null,
                          onTap: () => _showProvenanceBottomSheet(
                            fieldKey: 'tenth_percentage',
                            fieldTitle: 'Class 10th score',
                            currentValue: _tenthPercentage != null
                                ? '$_tenthPercentage%'
                                : '--',
                            isVerified: _isTenthVerified,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.lg),
                      Expanded(
                        child: _AcademicTapTile(
                          label: 'Backlogs',
                          value: !_isCgpaVerified
                              ? '--'
                              : (_activeBacklogs == 0
                                    ? 'None'
                                    : '$_activeBacklogs active'),
                          subtitle: _closedBacklogs > 0
                              ? '$_closedBacklogs cleared'
                              : null,
                          color: !_isCgpaVerified
                              ? null
                              : (_activeBacklogs == 0
                                    ? semantics.success
                                    : scheme.error),
                          onTap: () => _showProvenanceBottomSheet(
                            fieldKey: 'active_backlogs',
                            fieldTitle: 'Backlogs',
                            currentValue: !_isCgpaVerified
                                ? '--'
                                : (_activeBacklogs == 0
                                      ? 'None'
                                      : '$_activeBacklogs active'),
                            isVerified: _isCgpaVerified && _activeBacklogs == 0,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    children: [
                      Expanded(
                        child: AppCard(
                          onTap: _showInternshipsModal,
                          padding: const EdgeInsets.all(AppSpacing.md),
                          color: scheme.surfaceContainerLow,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.work_history_rounded,
                                    size: 16,
                                    color: _internshipCount > 0
                                        ? semantics.success
                                        : scheme.primary,
                                  ),
                                  const SizedBox(width: AppSpacing.xs),
                                  Expanded(
                                    child: Text(
                                      'Internships',
                                      style: theme.textTheme.bodySmall,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                _internshipCount > 0
                                    ? '$_internshipCount completed'
                                    : '0 listed',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  color: _internshipCount > 0
                                      ? semantics.success
                                      : semantics.textSecondary,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: AppCard(
                          onTap: _showDeploymentModal,
                          padding: const EdgeInsets.all(AppSpacing.md),
                          color: scheme.surfaceContainerLow,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.cloud_done_rounded,
                                    size: 16,
                                    color: _deploymentSkills.isNotEmpty
                                        ? scheme.primary
                                        : semantics.textSecondary,
                                  ),
                                  const SizedBox(width: AppSpacing.xs),
                                  Expanded(
                                    child: Text(
                                      'Deployment',
                                      style: theme.textTheme.bodySmall,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                _deploymentSkills.isNotEmpty
                                    ? _deploymentSkills.take(2).join(', ')
                                    : 'None listed',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  color: _deploymentSkills.isNotEmpty
                                      ? null
                                      : semantics.textSecondary,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: AppSpacing.xl),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Technical skills',
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      if (displayTechSkills.isNotEmpty)
                        AppStatusBadge(
                          label: '${displayTechSkills.length}',
                          foregroundColor: scheme.primary,
                          backgroundColor: scheme.primaryContainer,
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (displayTechSkills.isNotEmpty) ...[
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children:
                          (_isSkillsExpanded
                                  ? displayTechSkills
                                  : displayTechSkills.take(12))
                              .map((skill) => Chip(label: Text(skill)))
                              .toList(),
                    ),
                    if (displayTechSkills.length > 12) ...[
                      const SizedBox(height: AppSpacing.xs),
                      TextButton.icon(
                        onPressed: () => setState(
                          () => _isSkillsExpanded = !_isSkillsExpanded,
                        ),
                        icon: Icon(
                          _isSkillsExpanded
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                        ),
                        label: Text(
                          _isSkillsExpanded
                              ? 'Show fewer'
                              : 'Show all ${displayTechSkills.length} skills',
                        ),
                      ),
                    ],
                  ] else
                    Text(
                      'No technical skills listed yet.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: semantics.textSecondary,
                      ),
                    ),
                  if (_softSkills.isNotEmpty) ...[
                    const Divider(height: AppSpacing.xl),
                    Text('Soft skills', style: theme.textTheme.titleMedium),
                    const SizedBox(height: AppSpacing.md),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: _softSkills
                          .map((skill) => Chip(label: Text(skill)))
                          .toList(),
                    ),
                  ],
                  if (_languages.isNotEmpty) ...[
                    const Divider(height: AppSpacing.xl),
                    Text('Languages', style: theme.textTheme.titleMedium),
                    const SizedBox(height: AppSpacing.md),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: _languages
                          .map((lang) => Chip(label: Text(lang)))
                          .toList(),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            AppCard(
              onTap: () async {
                await AppRoute.push(
                  context,
                  const DocumentVerificationScreen(),
                );
                _loadProfile();
              },
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.verified_user_rounded,
                      color: scheme.primary,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Verify documents',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'PDF, PNG, JPG, JPEG (Max 10MB)',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: semantics.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: scheme.primary),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Center(
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: AppSpacing.sm,
                children: [
                  AppButton.text(
                    label: 'About',
                    onPressed: () =>
                        AppRoute.push(context, const AboutUsScreen()),
                  ),
                  AppButton.text(
                    label: 'Privacy',
                    onPressed: () =>
                        AppRoute.push(context, const PrivacyPolicyScreen()),
                  ),
                  AppButton.text(
                    label: 'Terms',
                    onPressed: () =>
                        AppRoute.push(context, const TermsConditionsScreen()),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AcademicTapTile extends StatelessWidget {
  final String label;
  final String value;
  final String? subtitle;
  final Color? color;
  final VoidCallback onTap;

  const _AcademicTapTile({
    required this.label,
    required this.value,
    this.subtitle,
    this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: semantics.textSecondary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                value,
                style: theme.textTheme.titleSmall?.copyWith(color: color),
              ),
              if (subtitle != null && subtitle!.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: semantics.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SheetHandle extends StatelessWidget {
  final Color color;
  const _SheetHandle({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 4,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}
