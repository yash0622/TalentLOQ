import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/motion/app_motion.dart';
import '../../core/navigation/app_route.dart';
import '../../network/api_client.dart';
import '../../services/token_storage_service.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/skeleton_widgets.dart';
import 'document_verification_screen.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final TokenStorageService _tokenStorage = TokenStorageService();
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _emailController;
  late final TextEditingController _universityController;

  String _education = '';
  double _cgpa = 0.0;
  int _activeBacklogs = 0;
  int _closedBacklogs = 0;
  List<String> _skills = [];
  double? _tenthPercentage;
  double? _twelfthPercentage;
  double? _diplomaCgpa;
  String? _enrollmentNumber;
  int? _currentSemester;

  bool _isLoading = true;
  bool _isSaving = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _emailController = TextEditingController();
    _universityController = TextEditingController();
    _loadProfile();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _universityController.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    setState(() => _loadError = null);
    try {
      Map<String, dynamic> remote = {};
      var remoteFailed = false;
      try {
        final res = await ApiClient.instance.dio.get('/auth/me');
        if (res.statusCode == 200 && res.data is Map) {
          remote = Map<String, dynamic>.from(res.data as Map);
        }
      } catch (_) {
        remoteFailed = true;
      }

      final profile = await _tokenStorage.getStudentProfile();

      if (remoteFailed &&
          (profile['email'] ?? '').toString().isEmpty &&
          (profile['full_name'] ?? '').toString().isEmpty) {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _loadError =
                'Could not load your profile. Check your connection and try again.';
          });
        }
        return;
      }

      if (!mounted) return;
      setState(() {
        _nameController.text =
            (remote['full_name'] ?? profile['full_name'] ?? '').toString();
        _emailController.text = (remote['email'] ?? profile['email'] ?? '')
            .toString();
        _universityController.text =
            (remote['university'] ?? profile['university'] ?? 'GSFC University')
                .toString();

        _education = (remote['education'] ?? profile['education'] ?? '')
            .toString();
        _cgpa =
            (remote['cgpa'] as num?)?.toDouble() ??
            (profile['cgpa'] as num?)?.toDouble() ??
            0.0;
        _activeBacklogs =
            (remote['active_backlogs'] as num?)?.toInt() ??
            (profile['active_backlogs'] as num?)?.toInt() ??
            0;
        _closedBacklogs =
            (remote['closed_backlogs'] as num?)?.toInt() ??
            (profile['closed_backlogs'] as num?)?.toInt() ??
            0;

        if (remote['skills'] is List) {
          _skills = List<String>.from(remote['skills'] as List);
        } else if (profile['skills'] is List) {
          _skills = List<String>.from(profile['skills'] as List);
        }

        _tenthPercentage = (remote['tenth_percentage'] as num?)?.toDouble();
        _twelfthPercentage = (remote['twelfth_percentage'] as num?)?.toDouble();
        _diplomaCgpa = (remote['diploma_cgpa'] as num?)?.toDouble();
        _enrollmentNumber = remote['enrollment_number']?.toString();
        _currentSemester = (remote['current_semester'] as num?)?.toInt();

        _isLoading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadError =
              'Could not load your profile. Check your connection and try again.';
        });
      }
    }
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    final fullName = _nameController.text.trim();
    final email = _emailController.text.trim();
    final university = _universityController.text.trim();

    final semantics = AppSemanticColors.of(context);
    final errorColor = Theme.of(context).colorScheme.error;

    try {
      await ApiClient.instance.dio.put(
        '/auth/me',
        data: {'full_name': fullName, 'email': email, 'university': university},
      );

      await _tokenStorage.saveStudentProfile(
        email: email,
        fullName: fullName,
        university: university,
        education: _education,
        cgpa: _cgpa,
        activeBacklogs: _activeBacklogs,
        closedBacklogs: _closedBacklogs,
        skills: _skills,
      );

      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Profile updated.'),
            backgroundColor: semantics.success,
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Could not save changes. Check your connection and try again.',
            ),
            backgroundColor: errorColor,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);

    return AppScreenScaffold(
      title: 'Edit profile',
      useHorizontalPadding: false,
      actions: (_isLoading || _loadError != null)
          ? null
          : [
              TextButton.icon(
                onPressed: _isSaving
                    ? null
                    : () {
                        HapticFeedback.lightImpact();
                        _saveProfile();
                      },
                icon: AppLoadingSwitcher(
                  isLoading: _isSaving,
                  spinnerSize: 16,
                  spinnerColor: scheme.primary,
                  child: const Icon(Icons.check_rounded, size: 20),
                ),
                label: const Text('Save'),
              ),
              const SizedBox(width: AppSpacing.xs),
            ],
      body: AppAnimatedSwitcher(
        duration: AppMotion.normal,
        child: _isLoading
            ? const ProfileSkeleton(key: ValueKey('loading'))
            : _loadError != null
            ? ErrorState(
                key: const ValueKey('error'),
                message: _loadError!,
                onRetry: () {
                  setState(() => _isLoading = true);
                  _loadProfile();
                },
              )
            : Form(
                key: _formKey,
                child: ListView(
                  padding: AppSpacing.screen(context),
                  children: [
                    Center(
                      child: Column(
                        children: [
                          CircleAvatar(
                            radius: 36,
                            backgroundColor: scheme.primaryContainer,
                            child: Text(
                              _nameController.text.isNotEmpty
                                  ? _nameController.text[0].toUpperCase()
                                  : 'S',
                              style: theme.textTheme.headlineMedium?.copyWith(
                                color: scheme.primary,
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          AppStatusBadge(
                            icon: Icons.verified_rounded,
                            label: _universityController.text.isNotEmpty
                                ? _universityController.text
                                : 'GSFC University',
                            foregroundColor: scheme.primary,
                            backgroundColor: scheme.primaryContainer,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    const SectionHeader(title: 'Personal information'),
                    const SizedBox(height: AppSpacing.md),
                    AppCard(
                      child: Column(
                        children: [
                          AppTextField(
                            controller: _nameController,
                            label: 'Full name',
                            prefixIcon: Icons.badge_outlined,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? 'Enter your full name'
                                : null,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          AppTextField(
                            controller: _emailController,
                            label: 'Email',
                            prefixIcon: Icons.email_outlined,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            validator: (v) => (v == null || !v.contains('@'))
                                ? 'Enter a valid email'
                                : null,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          AppTextField(
                            controller: _universityController,
                            label: 'University',
                            prefixIcon: Icons.account_balance_rounded,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.done,
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? 'Enter your university name'
                                : null,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    const SectionHeader(title: 'Academic details'),
                    const SizedBox(height: AppSpacing.md),
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Academic fields come from verified documents and cannot be edited manually.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: semantics.textSecondary,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Row(
                            children: [
                              Expanded(
                                child: _buildMetricTile(
                                  context: context,
                                  label: 'CGPA',
                                  value: _cgpa > 0
                                      ? '$_cgpa / 10.0'
                                      : 'Pending',
                                  isVerified: _cgpa > 0,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: _buildMetricTile(
                                  context: context,
                                  label: 'Backlogs',
                                  value: '$_activeBacklogs active',
                                  isVerified: true,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Row(
                            children: [
                              Expanded(
                                child: _buildMetricTile(
                                  context: context,
                                  label: 'Class 10th',
                                  value: _tenthPercentage != null
                                      ? '$_tenthPercentage%'
                                      : 'Pending',
                                  isVerified: _tenthPercentage != null,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: _buildMetricTile(
                                  context: context,
                                  label: '12th / Diploma',
                                  value: _twelfthPercentage != null
                                      ? '$_twelfthPercentage%'
                                      : (_diplomaCgpa != null
                                            ? '$_diplomaCgpa CGPA'
                                            : 'Pending'),
                                  isVerified:
                                      _twelfthPercentage != null ||
                                      _diplomaCgpa != null,
                                ),
                              ),
                            ],
                          ),
                          if (_education.isNotEmpty ||
                              _enrollmentNumber != null) ...[
                            const Divider(height: AppSpacing.xl),
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Degree',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: semantics.textSecondary,
                                            ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        _education.isNotEmpty
                                            ? (_currentSemester != null
                                                  ? '$_education (Sem $_currentSemester)'
                                                  : _education)
                                            : 'Not specified',
                                        style: theme.textTheme.titleSmall,
                                      ),
                                    ],
                                  ),
                                ),
                                if (_enrollmentNumber != null) ...[
                                  const SizedBox(width: AppSpacing.md),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        'Enrollment no.',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: semantics.textSecondary,
                                            ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        _enrollmentNumber!,
                                        style: theme.textTheme.titleSmall,
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ],
                          const Divider(height: AppSpacing.xl),
                          Text('Skills', style: theme.textTheme.titleSmall),
                          const SizedBox(height: AppSpacing.sm),
                          if (_skills.isNotEmpty)
                            Wrap(
                              spacing: AppSpacing.sm,
                              runSpacing: AppSpacing.sm,
                              children: _skills
                                  .map(
                                    (s) => AppStatusBadge(
                                      icon: Icons.check_circle_rounded,
                                      label: s,
                                      foregroundColor: scheme.primary,
                                      backgroundColor: scheme.primaryContainer,
                                    ),
                                  )
                                  .toList(),
                            )
                          else
                            Text(
                              'No skills extracted from your resume yet.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: semantics.textSecondary,
                              ),
                            ),
                          const SizedBox(height: AppSpacing.lg),
                          AppButton.primary(
                            label: 'Manage documents',
                            icon: Icons.document_scanner_rounded,
                            onPressed: () async {
                              await AppRoute.push(
                                context,
                                const DocumentVerificationScreen(),
                              );
                              _loadProfile();
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildMetricTile({
    required BuildContext context,
    required String label,
    required String value,
    required bool isVerified,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
        border: Border.all(
          color: isVerified
              ? semantics.success.withValues(alpha: 0.35)
              : scheme.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: semantics.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (isVerified)
                Icon(
                  Icons.check_circle_rounded,
                  size: 14,
                  color: semantics.success,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            value,
            style: theme.textTheme.titleSmall?.copyWith(
              color: isVerified ? semantics.success : null,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
