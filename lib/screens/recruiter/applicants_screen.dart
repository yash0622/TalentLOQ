import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import '../../controllers/paging_controller.dart';
import '../../core/navigation/app_route.dart';
import '../../network/api_client.dart';
import '../../services/application_visibility_state.dart';
import '../../services/recruiter_service.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/paginated_list_view.dart';
import '../../widgets/recruiter_ai_insight_modal.dart';
import '../../widgets/skeleton_widgets.dart';
import 'offer_setup_modal.dart';
import 'round_result_screen.dart';
import 'talent_comparison_screen.dart';

class ApplicantsScreen extends StatefulWidget {
  final String listingId;
  final String companyName;
  final String interviewJob;

  const ApplicantsScreen({
    super.key,
    required this.listingId,
    required this.companyName,
    required this.interviewJob,
  });

  @override
  State<ApplicantsScreen> createState() => _ApplicantsScreenState();
}

class _ApplicantsScreenState extends State<ApplicantsScreen> {
  final RecruiterService _recruiterService = RecruiterService();
  late final PagingController<Map<String, dynamic>> _pagingController;

  @override
  void initState() {
    super.initState();
    ApplicationVisibilityState.instance.addListener(_onApplicationRecorded);
    _pagingController = PagingController<Map<String, dynamic>>(
      fetchPage: (page, limit) =>
          _recruiterService.getListingApplicantsPaginated(
            widget.listingId,
            page: page,
            limit: limit,
          ),
    );
  }

  @override
  void dispose() {
    _pagingController.dispose();
    ApplicationVisibilityState.instance.removeListener(_onApplicationRecorded);
    super.dispose();
  }

  void _onApplicationRecorded() {
    if (mounted) _pagingController.refresh();
  }

  String _formatAppliedAt(dynamic rawVal) {
    if (rawVal == null) return 'Recently';
    final str = rawVal.toString().trim();
    if (str.isEmpty || str.toLowerCase() == 'recently') return 'Recently';
    try {
      final dt = DateTime.parse(str).toLocal();
      const months = [
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'May',
        'Jun',
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec',
      ];
      return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
    } catch (_) {
      return str.contains('T') ? str.split('T').first : str;
    }
  }

  Future<File?> _fetchStudentResume(
    String resumeLink,
    String studentName,
  ) async {
    final cleanPath = resumeLink.trim();
    if (cleanPath.isEmpty) return null;

    final tempDir = Directory.systemTemp;
    final safeFileName = '${studentName.replaceAll(' ', '_')}_resume.pdf';
    final tempPdf = File('${tempDir.path}/$safeFileName');

    try {
      final dio = ApiClient.instance.dio;
      var endpoint = cleanPath;
      if (!cleanPath.startsWith('http') && !cleanPath.startsWith('/')) {
        endpoint = '/$cleanPath';
      }

      final response = await dio.get<List<int>>(
        endpoint,
        options: Options(
          responseType: ResponseType.bytes,
          headers: {'ngrok-skip-browser-warning': 'true'},
        ),
      );

      if (response.statusCode == 200 &&
          response.data != null &&
          response.data!.isNotEmpty) {
        await tempPdf.writeAsBytes(response.data!);
        return tempPdf;
      }
    } catch (_) {}

    if (cleanPath.startsWith('/api/v1/files/') ||
        cleanPath.startsWith('/static/uploads/') ||
        cleanPath.startsWith('http')) {
      try {
        final baseUrl = ApiClient.instance.dio.options.baseUrl;
        final fullUrl = cleanPath.startsWith('http')
            ? cleanPath
            : '$baseUrl${cleanPath.startsWith('/') ? '' : '/'}$cleanPath';
        final client = HttpClient();
        final request = await client.getUrl(Uri.parse(fullUrl));
        request.headers.add('ngrok-skip-browser-warning', 'true');
        request.headers.add('User-Agent', 'TalentloqApp/1.0');
        final response = await request.close();
        if (response.statusCode == 200) {
          final bytes = await response.fold<List<int>>(
            [],
            (prev, el) => prev..addAll(el),
          );
          if (bytes.isNotEmpty && bytes.length > 50) {
            await tempPdf.writeAsBytes(bytes);
            return tempPdf;
          }
        }
      } catch (_) {}
    }

    final directFile = File(cleanPath);
    if (directFile.existsSync() && cleanPath.toLowerCase().endsWith('.pdf')) {
      return directFile;
    }

    return null;
  }

  Future<void> _openResumeViewer(
    BuildContext context,
    Map<String, dynamic> app,
  ) async {
    final semantics = AppSemanticColors.of(context);
    final studentName = (app['name'] ?? app['full_name'] ?? 'Candidate')
        .toString();
    final resumeLink =
        (app['resume_link'] ??
                app['resume_id_used'] ??
                app['resume_url'] ??
                app['resume_id'] ??
                '')
            .toString();

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Loading resume…'),
        duration: Duration(milliseconds: 1200),
      ),
    );

    final pdfFile = await _fetchStudentResume(resumeLink, studentName);

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    if (pdfFile == null || !pdfFile.existsSync()) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Resume not available.'),
          backgroundColor: semantics.warning,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    try {
      final result = await OpenFilex.open(pdfFile.path);
      if (result.type != ResultType.done && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Opened resume: ${pdfFile.path}')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Could not open resume.'),
            backgroundColor: semantics.warning,
          ),
        );
      }
    }
  }

  void _showStudentDetailsModal(
    BuildContext context,
    Map<String, dynamic> app,
  ) {
    final studentName = (app['name'] ?? app['full_name'] ?? 'Candidate')
        .toString();
    final studentId = (app['student_id'] ?? app['user_id'] ?? '').toString();
    final email = (app['email'] ?? app['email_address'] ?? 'Not specified')
        .toString();
    final phone =
        (app['phone_number'] ??
                app['phone'] ??
                app['mobile'] ??
                'Not specified')
            .toString();
    final course = (app['course'] ?? app['degree'] ?? 'Not specified')
        .toString();
    final cgpa = (app['cgpa'] ?? app['CGPA'] ?? '--').toString();
    final meetsCgpa = app['is_eligible'] ?? app['meets_cgpa_criteria'] ?? true;
    final appliedAt = _formatAppliedAt(app['applied_at']);
    final currentRound = (app['current_round'] ?? 0).toString();
    final finalOutcome = (app['final_outcome'] ?? app['status'] ?? 'applied')
        .toString()
        .replaceAll('_', ' ');

    AppRoute.showBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        final theme = Theme.of(sheetCtx);
        final scheme = theme.colorScheme;
        final semantics = AppSemanticColors.of(sheetCtx);

        return Container(
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    children: [
                      AppAvatar(
                        radius: 26,
                        imageUrl: '',
                        fallbackText: studentName,
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              studentName,
                              style: theme.textTheme.titleLarge,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '$course • ID $studentId',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: semantics.textSecondary,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(sheetCtx),
                      ),
                    ],
                  ),
                  const Divider(height: AppSpacing.xl),
                  AppCard(
                    child: Column(
                      children: [
                        _buildDetailRow(
                          sheetCtx,
                          Icons.business_rounded,
                          'Company',
                          widget.companyName,
                          textColor: scheme.primary,
                        ),
                        const Divider(height: AppSpacing.lg),
                        _buildDetailRow(
                          sheetCtx,
                          Icons.work_outline_rounded,
                          'Role',
                          widget.interviewJob,
                        ),
                        const Divider(height: AppSpacing.lg),
                        _buildDetailRow(
                          sheetCtx,
                          Icons.email_outlined,
                          'Email',
                          email,
                        ),
                        const Divider(height: AppSpacing.lg),
                        _buildDetailRow(
                          sheetCtx,
                          Icons.phone_outlined,
                          'Phone',
                          phone,
                        ),
                        const Divider(height: AppSpacing.lg),
                        _buildDetailRow(
                          sheetCtx,
                          Icons.school_outlined,
                          'Course',
                          course,
                        ),
                        const Divider(height: AppSpacing.lg),
                        _buildDetailRow(
                          sheetCtx,
                          Icons.star_outline_rounded,
                          'CGPA',
                          '$cgpa / 10.0',
                        ),
                        const Divider(height: AppSpacing.lg),
                        _buildDetailRow(
                          sheetCtx,
                          Icons.verified_user_outlined,
                          'Eligibility',
                          meetsCgpa ? 'Eligible' : 'Below cutoff',
                          textColor: meetsCgpa
                              ? semantics.success
                              : semantics.warning,
                        ),
                        const Divider(height: AppSpacing.lg),
                        _buildDetailRow(
                          sheetCtx,
                          Icons.calendar_today_outlined,
                          'Applied',
                          appliedAt,
                        ),
                        const Divider(height: AppSpacing.lg),
                        _buildDetailRow(
                          sheetCtx,
                          Icons.timeline_rounded,
                          'Status',
                          'Round $currentRound ($finalOutcome)',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  AppButton.primary(
                    label: 'View screening summary',
                    icon: Icons.bolt_rounded,
                    onPressed: () {
                      Navigator.pop(sheetCtx);
                      RecruiterAIInsightModal.show(
                        context,
                        driveId: widget.listingId,
                        studentId: studentId,
                        studentName: studentName,
                        jobTitle: widget.interviewJob,
                        onViewResume: () => _openResumeViewer(context, app),
                        onRecordRound: () {
                          AppRoute.push(
                            context,
                            RoundResultScreen(
                              driveId: widget.listingId,
                              applicantData: app,
                              onUpdated: () => _pagingController.refresh(),
                            ),
                          );
                        },
                      );
                    },
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: AppButton.secondary(
                          label: 'Resume',
                          icon: Icons.picture_as_pdf_rounded,
                          onPressed: () {
                            Navigator.pop(sheetCtx);
                            _openResumeViewer(context, app);
                          },
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: AppButton.primary(
                          label: 'Record round',
                          icon: Icons.how_to_reg_rounded,
                          onPressed: () {
                            Navigator.pop(sheetCtx);
                            AppRoute.push(
                              context,
                              RoundResultScreen(
                                driveId: widget.listingId,
                                applicantData: app,
                                onUpdated: () => _pagingController.refresh(),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppButton.secondary(
                    label: 'Setup offer',
                    icon: Icons.workspace_premium_rounded,
                    foregroundColor: semantics.success,
                    onPressed: () {
                      Navigator.pop(sheetCtx);
                      OfferSetupModal.show(
                        context,
                        driveId: widget.listingId,
                        studentId: studentId,
                        candidateName: studentName,
                        companyName: widget.companyName,
                        roleTitle: widget.interviewJob,
                        initialOfferData:
                            app['offer_details'] as Map<String, dynamic>?,
                      ).then((val) {
                        if (val == true) {
                          _pagingController.refresh();
                        }
                      });
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDetailRow(
    BuildContext context,
    IconData icon,
    String label,
    String value, {
    Color? textColor,
  }) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    return Row(
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.primary),
        const SizedBox(width: AppSpacing.md),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: semantics.textSecondary,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
            style: theme.textTheme.titleSmall?.copyWith(color: textColor),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);
    final hPad = AppSpacing.horizontal(context);

    return AppScreenScaffold(
      title: 'Applicants',
      useHorizontalPadding: false,
      actions: [
        IconButton(
          icon: Icon(Icons.auto_awesome_rounded, color: scheme.primary),
          onPressed: () {
            AppRoute.push(
              context,
              TalentComparisonScreen(
                driveId: widget.listingId,
                companyName: widget.companyName,
                interviewJob: widget.interviewJob,
              ),
            );
          },
          tooltip: 'Compare candidates',
        ),
        IconButton(
          icon: const Icon(Icons.refresh_rounded),
          onPressed: () => _pagingController.refresh(),
          tooltip: 'Refresh',
        ),
      ],
      body: RefreshIndicator(
        onRefresh: () => _pagingController.refresh(),
        child: Column(
          children: [
            ListenableBuilder(
              listenable: _pagingController,
              builder: (context, _) {
                final total = _pagingController.items.isNotEmpty
                    ? _pagingController.items.length
                    : _pagingController.totalCount;

                return Container(
                  width: double.infinity,
                  padding: EdgeInsets.symmetric(
                    horizontal: hPad,
                    vertical: AppSpacing.md,
                  ),
                  decoration: BoxDecoration(
                    color: theme.appBarTheme.backgroundColor ?? scheme.surface,
                    border: Border(
                      bottom: BorderSide(color: scheme.outlineVariant),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.companyName,
                              style: theme.textTheme.titleMedium,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              widget.interviewJob,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: semantics.textSecondary,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      AppStatusBadge(
                        label: '$total applied',
                        foregroundColor: scheme.primary,
                        backgroundColor: scheme.primaryContainer,
                      ),
                    ],
                  ),
                );
              },
            ),
            Expanded(
              child: PaginatedListView<Map<String, dynamic>>(
                controller: _pagingController,
                itemKey: (item) => ValueKey(
                  item['app_id'] ?? item['student_id'] ?? item.hashCode,
                ),
                skeletonBuilder: (_, _) => const ApplicantRowSkeleton(),
                emptyWidget: const EmptyState(
                  icon: Icons.people_outline_rounded,
                  message: 'No applicants yet',
                  subtitle:
                      'Applications for this listing will appear here once submitted.',
                ),
                itemBuilder: (context, app, index) {
                  final studentName =
                      (app['name'] ?? app['full_name'] ?? 'Candidate')
                          .toString();
                  final cgpa = (app['cgpa'] ?? app['CGPA'] ?? '--').toString();
                  final meetsCgpa =
                      app['is_eligible'] ?? app['meets_cgpa_criteria'] ?? true;
                  final appliedAt = app['applied_at'] ?? 'Recently';
                  final resumeLink =
                      (app['resume_link'] ??
                              app['resume_id_used'] ??
                              app['resume_url'] ??
                              app['resume_id'] ??
                              '')
                          .toString();
                  final hasResume = resumeLink.trim().isNotEmpty;

                  return Padding(
                    padding: EdgeInsets.symmetric(horizontal: hPad),
                    child: AppCard(
                      onTap: () => _showStudentDetailsModal(context, app),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              AppAvatar(
                                radius: 22,
                                imageUrl: '',
                                fallbackText: studentName,
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      studentName,
                                      style: theme.textTheme.titleMedium,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      'CGPA $cgpa • Round ${app['current_round'] ?? 0}',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: semantics.textSecondary,
                                          ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              AppStatusBadge(
                                icon: meetsCgpa
                                    ? Icons.check_circle_rounded
                                    : Icons.warning_amber_rounded,
                                label: meetsCgpa ? 'Eligible' : 'Below cutoff',
                                foregroundColor: meetsCgpa
                                    ? semantics.success
                                    : semantics.warning,
                                backgroundColor: meetsCgpa
                                    ? semantics.successBg
                                    : semantics.warningBg,
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            'Applied ${_formatAppliedAt(appliedAt)}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: semantics.textSecondary,
                            ),
                          ),
                          const Divider(height: AppSpacing.xl),
                          Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.sm,
                            children: [
                              AppButton.secondary(
                                label: 'Insights',
                                icon: Icons.bolt_rounded,
                                expanded: false,
                                onPressed: () {
                                  RecruiterAIInsightModal.show(
                                    context,
                                    driveId: widget.listingId,
                                    studentId:
                                        (app['student_id'] ??
                                                app['user_id'] ??
                                                '')
                                            .toString(),
                                    studentName: studentName,
                                    jobTitle: widget.interviewJob,
                                    onViewResume: () =>
                                        _openResumeViewer(context, app),
                                    onRecordRound: () {
                                      AppRoute.push(
                                        context,
                                        RoundResultScreen(
                                          driveId: widget.listingId,
                                          applicantData: app,
                                          onUpdated: () =>
                                              _pagingController.refresh(),
                                        ),
                                      );
                                    },
                                  );
                                },
                              ),
                              AppButton.secondary(
                                label: hasResume ? 'Resume' : 'No resume',
                                icon: Icons.picture_as_pdf_rounded,
                                expanded: false,
                                onPressed: () =>
                                    _openResumeViewer(context, app),
                              ),
                              AppButton.primary(
                                label: 'Round',
                                icon: Icons.how_to_reg_rounded,
                                expanded: false,
                                onPressed: () {
                                  AppRoute.push(
                                    context,
                                    RoundResultScreen(
                                      driveId: widget.listingId,
                                      applicantData: app,
                                      onUpdated: () =>
                                          _pagingController.refresh(),
                                    ),
                                  );
                                },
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
          ],
        ),
      ),
    );
  }
}
