import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/navigation/app_route.dart';
import '../../services/drive_service.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_ui.dart';
import '../recruiter/offer_setup_modal.dart';

class OfferDetailsScreen extends StatefulWidget {
  final Map<String, dynamic> drive;
  final Map<String, dynamic> status;
  final Map<String, dynamic> offerDetails;
  final String studentId;
  final String candidateName;
  final bool isRecruiter;
  final VoidCallback? onOfferActionCompleted;

  const OfferDetailsScreen({
    super.key,
    required this.drive,
    required this.status,
    this.offerDetails = const {},
    this.studentId = '',
    this.candidateName = 'Candidate',
    this.isRecruiter = false,
    this.onOfferActionCompleted,
  });

  @override
  State<OfferDetailsScreen> createState() => _OfferDetailsScreenState();
}

class _OfferDetailsScreenState extends State<OfferDetailsScreen> {
  final DriveService _driveService = DriveService();
  late Map<String, dynamic> _currentOffer;
  late String _currentOutcome;
  bool _isAccepting = false;
  bool _isDeclining = false;
  bool get _isSubmitting => _isAccepting || _isDeclining;

  @override
  void initState() {
    super.initState();
    _currentOffer = Map<String, dynamic>.from(widget.offerDetails);
    _currentOutcome = (widget.status['final_outcome'] ?? 'selected')
        .toString()
        .toLowerCase();
  }

  String get _driveId =>
      (widget.drive['drive_id'] ?? widget.drive['listing_id'] ?? '').toString();
  String get _companyName =>
      (widget.drive['company_name'] ?? 'Company').toString();
  String get _roleTitle =>
      (_currentOffer['role_title'] ??
              widget.drive['drive_title'] ??
              widget.drive['interview_job'] ??
              'Placement role')
          .toString();

  String _formatIndianCurrency(
    dynamic value, {
    bool showLakhSuffixIfSmall = false,
  }) {
    if (value == null) return 'Not specified';
    final str = value.toString().replaceAll('₹', '').replaceAll(',', '').trim();
    if (str.isEmpty) return 'Not specified';

    final numVal = double.tryParse(str);
    if (numVal == null) return str.startsWith('₹') ? str : '₹$str';

    if (numVal > 0 && numVal < 1000 && showLakhSuffixIfSmall) {
      final lakhStr = numVal % 1 == 0
          ? numVal.toInt().toString()
          : numVal.toStringAsFixed(2);
      return '₹$lakhStr Lakhs';
    }

    final rupees = (numVal > 0 && numVal < 1000) ? numVal * 100000 : numVal;

    try {
      final formatter = NumberFormat.currency(
        locale: 'en_IN',
        symbol: '₹',
        decimalDigits: rupees % 1 == 0 ? 0 : 2,
      );
      return formatter.format(rupees).trim();
    } catch (_) {
      final isInt = rupees % 1 == 0;
      final intPart = rupees.toInt().toString();
      var formattedInt = intPart;
      if (intPart.length > 3) {
        final last3 = intPart.substring(intPart.length - 3);
        var remaining = intPart.substring(0, intPart.length - 3);
        final chunks = <String>[];
        while (remaining.length > 2) {
          chunks.insert(0, remaining.substring(remaining.length - 2));
          remaining = remaining.substring(0, remaining.length - 2);
        }
        if (remaining.isNotEmpty) chunks.insert(0, remaining);
        formattedInt = '${chunks.join(',')},$last3';
      }
      final decPart = isInt
          ? ''
          : '.${(rupees - rupees.toInt()).toStringAsFixed(2).substring(2)}';
      return '₹$formattedInt$decPart';
    }
  }

  String _formatDate(dynamic dateStr) {
    if (dateStr == null || dateStr.toString().trim().isEmpty) {
      return 'Not specified';
    }
    final s = dateStr.toString().trim();
    try {
      final dt = DateTime.parse(s);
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
      return s;
    }
  }

  Future<void> _handleAccept() async {
    final semantics = AppSemanticColors.of(context);
    final theme = Theme.of(context);

    final confirmed = await AppRoute.showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.check_circle_rounded, color: semantics.success),
            const SizedBox(width: AppSpacing.sm),
            const Expanded(child: Text('Accept offer?')),
          ],
        ),
        content: Text(
          'Accept the offer from $_companyName for "$_roleTitle"? The recruitment team will be notified.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: semantics.success,
              foregroundColor: ThemeData.estimateBrightnessForColor(semantics.success) == Brightness.dark
                  ? Colors.white
                  : Colors.black,
            ),
            child: const Text('Accept'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _isAccepting = true);
    final res = await _driveService.acceptOffer(_driveId);
    if (!mounted) return;
    setState(() => _isAccepting = false);

    if (res) {
      setState(() => _currentOutcome = 'accepted');
      widget.onOfferActionCompleted?.call();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Offer from $_companyName accepted.'),
          backgroundColor: semantics.success,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Could not accept the offer. Please try again.'),
          backgroundColor: theme.colorScheme.error,
        ),
      );
    }
  }

  Future<void> _handleDecline() async {
    final theme = Theme.of(context);
    final reasonController = TextEditingController();
    try {
      final confirmed = await AppRoute.showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: theme.colorScheme.error),
              const SizedBox(width: AppSpacing.sm),
              const Expanded(child: Text('Decline offer?')),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Decline this offer from $_companyName? This action cannot be undone.',
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: reasonController,
                  decoration: const InputDecoration(
                    labelText: 'Reason (optional)',
                    hintText: 'Add a short reason',
                  ),
                  maxLines: 2,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: theme.colorScheme.error,
                foregroundColor: theme.colorScheme.onError,
              ),
              child: const Text('Decline'),
            ),
          ],
        ),
      );

      if (confirmed != true) return;

      setState(() => _isDeclining = true);
      final res = await _driveService.declineOffer(
        _driveId,
        reason: reasonController.text.trim(),
      );
      if (!mounted) return;
      setState(() => _isDeclining = false);

      if (res) {
        setState(() => _currentOutcome = 'declined');
        widget.onOfferActionCompleted?.call();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Offer from $_companyName declined.'),
            backgroundColor: theme.colorScheme.error,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Could not decline the offer. Please try again.',
            ),
            backgroundColor: theme.colorScheme.error,
          ),
        );
      }
    } finally {
      reasonController.dispose();
    }
  }

  Future<void> _openOfferSetup() async {
    final semantics = AppSemanticColors.of(context);
    final updated = await OfferSetupModal.show(
      context,
      driveId: _driveId,
      studentId: widget.studentId,
      candidateName: widget.candidateName,
      companyName: _companyName,
      roleTitle: _roleTitle,
      initialOfferData: _currentOffer,
    );

    if (updated == true) {
      setState(() {});
      widget.onOfferActionCompleted?.call();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Offer details updated.'),
            backgroundColor: semantics.success,
          ),
        );
      }
    }
  }

  Future<void> _openOfferLetter(String url) async {
    if (url.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Offer letter is not available yet.'),
        ),
      );
      return;
    }
    final uri = Uri.tryParse(url);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Could not open the offer letter link.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);

    final rawCtc =
        _currentOffer['ctc_lpa'] ??
        widget.drive['ctc_max'] ??
        widget.drive['ctc_min'];
    final double? rawCtcNum = rawCtc != null
        ? double.tryParse(
            rawCtc.toString().replaceAll('₹', '').replaceAll(',', '').trim(),
          )
        : null;

    final double? totalRupees = rawCtcNum != null
        ? (rawCtcNum < 1000 ? rawCtcNum * 100000 : rawCtcNum)
        : null;
    final String lpaText = totalRupees != null
        ? () {
            final lpaVal = totalRupees / 100000;
            return '${lpaVal % 1 == 0 ? lpaVal.toInt() : lpaVal.toStringAsFixed(1)} LPA';
          }()
        : '';
    final String formattedCtc = totalRupees != null
        ? _formatIndianCurrency(totalRupees)
        : 'Not specified';

    final rawBase = _currentOffer['base_fixed_salary'];
    final double? parsedBase = rawBase != null
        ? double.tryParse(
            rawBase.toString().replaceAll('₹', '').replaceAll(',', '').trim(),
          )
        : (totalRupees != null ? totalRupees * 0.75 : null);
    final double? finalBaseRupees = parsedBase != null
        ? (parsedBase < 1000 ? parsedBase * 100000 : parsedBase)
        : null;
    final String formattedBase = finalBaseRupees != null
        ? _formatIndianCurrency(finalBaseRupees)
        : 'Not specified';

    final rawBonus = _currentOffer['joining_bonus'];
    final String formattedBonus = _formatIndianCurrency(
      rawBonus,
      showLakhSuffixIfSmall: true,
    );

    final rawStocks = _currentOffer['stocks_esops'];
    final String formattedStocks = _formatIndianCurrency(
      rawStocks,
      showLakhSuffixIfSmall: true,
    );

    final String formattedMonthly = totalRupees != null
        ? '~${_formatIndianCurrency(totalRupees / 12)} / month'
        : 'Not specified';

    final joiningDate = _currentOffer['joining_date'] ?? '';
    final deadlineDate = _currentOffer['offer_deadline'] ?? '';
    final location =
        (_currentOffer['job_location'] ?? widget.drive['job_location'] ?? '')
            .toString();
    final workMode =
        (_currentOffer['work_mode'] ?? widget.drive['work_mode'] ?? '')
            .toString();
    final probation = (_currentOffer['probation_period'] ?? '').toString();
    final bond = (_currentOffer['bond_duration'] ?? '').toString();
    final recruiterNote = (_currentOffer['recruiter_notes'] ?? '').toString();
    final offerDocUrl = (_currentOffer['offer_document_url'] ?? '').toString();

    final isAccepted = _currentOutcome == 'accepted';
    final isDeclined = _currentOutcome == 'declined';

    final statusFg = isAccepted
        ? semantics.success
        : isDeclined
        ? scheme.error
        : scheme.primary;
    final statusBg = isAccepted
        ? semantics.successBg
        : isDeclined
        ? semantics.errorBg
        : scheme.primaryContainer;

    return AppScreenScaffold(
      title: 'Offer details',
      scrollable: true,
      actions: [
        if (widget.isRecruiter)
          TextButton.icon(
            onPressed: _openOfferSetup,
            icon: const Icon(Icons.edit_note_rounded, size: 20),
            label: const Text('Edit'),
          ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppCard(
            borderColor: statusFg.withValues(alpha: 0.35),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppStatusBadge(
                  icon: isAccepted
                      ? Icons.check_circle_rounded
                      : isDeclined
                      ? Icons.cancel_rounded
                      : Icons.stars_rounded,
                  label: isAccepted
                      ? 'Offer accepted'
                      : isDeclined
                      ? 'Offer declined'
                      : 'Offer received',
                  foregroundColor: statusFg,
                  backgroundColor: statusBg,
                ),
                if (deadlineDate.toString().isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      Icon(
                        Icons.schedule_rounded,
                        size: 16,
                        color: semantics.textSecondary,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Text(
                          'Accept by ${_formatDate(deadlineDate)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: semantics.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const Divider(height: AppSpacing.xl),
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(
                          AppSpacing.cardRadius,
                        ),
                      ),
                      child: Icon(
                        Icons.business_rounded,
                        color: scheme.primary,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _companyName,
                            style: theme.textTheme.headlineMedium,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _roleTitle,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: semantics.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          const SectionHeader(title: 'Compensation'),
          const SizedBox(height: AppSpacing.md),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Total CTC',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: semantics.textSecondary,
                            ),
                          ),
                          if (lpaText.isNotEmpty)
                            Text(
                              lpaText,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: semantics.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Text(
                      formattedCtc,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: semantics.success,
                      ),
                    ),
                  ],
                ),
                const Divider(height: AppSpacing.xl),
                _buildSalaryRow(
                  context,
                  'Fixed base',
                  formattedBase,
                  Icons.attach_money_rounded,
                ),
                const Divider(height: AppSpacing.xl),
                _buildSalaryRow(
                  context,
                  'Bonus',
                  formattedBonus,
                  Icons.card_giftcard_rounded,
                ),
                const Divider(height: AppSpacing.xl),
                _buildSalaryRow(
                  context,
                  'Equity / ESOPs',
                  formattedStocks,
                  Icons.show_chart_rounded,
                ),
                const Divider(height: AppSpacing.xl),
                _buildSalaryRow(
                  context,
                  'Monthly estimate',
                  formattedMonthly,
                  Icons.payments_outlined,
                  highlight: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          const SectionHeader(title: 'Role & terms'),
          const SizedBox(height: AppSpacing.md),
          AppCard(
            child: Column(
              children: [
                _buildInfoRow(
                  context,
                  Icons.calendar_today_rounded,
                  'Joining date',
                  _formatDate(joiningDate),
                ),
                const Divider(height: AppSpacing.xl),
                _buildInfoRow(
                  context,
                  Icons.event_busy_rounded,
                  'Response deadline',
                  _formatDate(deadlineDate),
                ),
                const Divider(height: AppSpacing.xl),
                _buildInfoRow(
                  context,
                  Icons.location_on_rounded,
                  'Location',
                  location,
                ),
                const Divider(height: AppSpacing.xl),
                _buildInfoRow(
                  context,
                  Icons.home_work_rounded,
                  'Work mode',
                  workMode,
                ),
                const Divider(height: AppSpacing.xl),
                _buildInfoRow(
                  context,
                  Icons.timelapse_rounded,
                  'Probation',
                  probation,
                ),
                const Divider(height: AppSpacing.xl),
                _buildInfoRow(
                  context,
                  Icons.assignment_turned_in_rounded,
                  'Service bond',
                  bond,
                ),
              ],
            ),
          ),
          if (recruiterNote.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xl),
            const SectionHeader(title: 'Recruiter note'),
            const SizedBox(height: AppSpacing.md),
            AppCard(
              color: scheme.surfaceContainerLow,
              child: Text(recruiterNote, style: theme.textTheme.bodyMedium),
            ),
          ],
          const SizedBox(height: AppSpacing.xl),
          const SectionHeader(title: 'Offer letter'),
          const SizedBox(height: AppSpacing.md),
          if (offerDocUrl.isNotEmpty)
            AppCard(
              child: Row(
                children: [
                  Icon(
                    Icons.picture_as_pdf_rounded,
                    color: scheme.error,
                    size: 28,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Offer_letter_${_companyName.replaceAll(' ', '_')}.pdf',
                          style: theme.textTheme.titleSmall,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          'Official PDF document',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: semantics.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  AppButton.primary(
                    label: 'Open',
                    expanded: false,
                    onPressed: () => _openOfferLetter(offerDocUrl),
                  ),
                ],
              ),
            )
          else
            AppCard(
              color: semantics.warningBg,
              borderColor: semantics.warning.withValues(alpha: 0.35),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    color: semantics.warning,
                    size: 20,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      'The offer letter PDF is not uploaded yet.',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: AppSpacing.xl),
          if (widget.isRecruiter)
            AppButton.primary(
              label: 'Edit offer',
              icon: Icons.tune_rounded,
              onPressed: _openOfferSetup,
            )
          else if (isAccepted)
            AppCard(
              color: semantics.successBg,
              borderColor: semantics.success.withValues(alpha: 0.4),
              child: Row(
                children: [
                  Icon(Icons.check_circle_rounded, color: semantics.success),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      'You accepted this offer. The recruiter will contact you with next steps.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: semantics.success,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else if (isDeclined)
            AppCard(
              color: semantics.errorBg,
              borderColor: scheme.error.withValues(alpha: 0.4),
              child: Row(
                children: [
                  Icon(Icons.cancel_rounded, color: scheme.error),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      'You declined this offer.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            Row(
              children: [
                Expanded(
                  child: AppButton.secondary(
                    label: 'Decline',
                    isLoading: _isDeclining,
                    foregroundColor: scheme.error,
                    onPressed: _isSubmitting ? null : _handleDecline,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  flex: 2,
                  child: AppButton.primary(
                    label: 'Accept offer',
                    isLoading: _isAccepting,
                    backgroundColor: semantics.success,
                    onPressed: _isSubmitting ? null : _handleAccept,
                  ),
                ),
              ],
            ),
          const SizedBox(height: AppSpacing.lg),
        ],
      ),
    );
  }

  Widget _buildSalaryRow(
    BuildContext context,
    String label,
    String value,
    IconData icon, {
    bool highlight = false,
  }) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);

    return Row(
      children: [
        Icon(
          icon,
          size: 18,
          color: highlight
              ? theme.colorScheme.primary
              : semantics.textSecondary,
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: highlight ? null : semantics.textSecondary,
              fontWeight: highlight ? FontWeight.w600 : null,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Text(
          value,
          style: theme.textTheme.titleSmall?.copyWith(
            color: highlight ? theme.colorScheme.primary : null,
          ),
        ),
      ],
    );
  }

  Widget _buildInfoRow(
    BuildContext context,
    IconData icon,
    String label,
    String value,
  ) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.primary),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: semantics.textSecondary,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Text(
            value.isNotEmpty ? value : 'Not specified',
            textAlign: TextAlign.end,
            style: theme.textTheme.titleSmall,
          ),
        ),
      ],
    );
  }
}
