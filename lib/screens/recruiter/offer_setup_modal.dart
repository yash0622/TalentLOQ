import 'package:flutter/material.dart';
import '../../core/navigation/app_route.dart';
import '../../services/drive_service.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_ui.dart';

class OfferSetupModal extends StatefulWidget {
  final String driveId;
  final String studentId;
  final String candidateName;
  final String companyName;
  final String roleTitle;
  final Map<String, dynamic>? initialOfferData;

  const OfferSetupModal({
    super.key,
    required this.driveId,
    required this.studentId,
    required this.candidateName,
    required this.companyName,
    required this.roleTitle,
    this.initialOfferData,
  });

  static Future<bool?> show(
    BuildContext context, {
    required String driveId,
    required String studentId,
    required String candidateName,
    required String companyName,
    required String roleTitle,
    Map<String, dynamic>? initialOfferData,
  }) {
    return AppRoute.showBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => OfferSetupModal(
        driveId: driveId,
        studentId: studentId,
        candidateName: candidateName,
        companyName: companyName,
        roleTitle: roleTitle,
        initialOfferData: initialOfferData,
      ),
    );
  }

  @override
  State<OfferSetupModal> createState() => _OfferSetupModalState();
}

class _OfferSetupModalState extends State<OfferSetupModal> {
  final _formKey = GlobalKey<FormState>();
  final DriveService _driveService = DriveService();

  late final TextEditingController _ctcController;
  late final TextEditingController _baseSalaryController;
  late final TextEditingController _bonusController;
  late final TextEditingController _stocksController;
  late final TextEditingController _roleController;
  late final TextEditingController _locationController;
  late final TextEditingController _notesController;
  late final TextEditingController _offerLetterUrlController;

  String _workMode = 'Hybrid (3 days in office)';
  String _probationPeriod = '3 Months';
  String _bondTerms = 'No bond / Service agreement';
  DateTime _joiningDate = DateTime.now().add(const Duration(days: 90));
  DateTime _deadlineDate = DateTime.now().add(const Duration(days: 14));
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final init = widget.initialOfferData ?? {};
    _ctcController = TextEditingController(
      text: init['ctc']?.toString() ?? '',
    );
    _baseSalaryController = TextEditingController(
      text: init['base_salary']?.toString() ?? '',
    );
    _bonusController = TextEditingController(
      text: init['bonus']?.toString() ?? '',
    );
    _stocksController = TextEditingController(
      text: init['stocks']?.toString() ?? '',
    );
    _roleController = TextEditingController(
      text: init['role_title']?.toString() ?? widget.roleTitle,
    );
    _locationController = TextEditingController(
      text: init['location']?.toString() ?? '',
    );
    _notesController = TextEditingController(
      text: init['special_notes']?.toString() ?? '',
    );
    _offerLetterUrlController = TextEditingController(
      text: init['offer_letter_url']?.toString() ?? '',
    );

    if (init['work_mode'] != null) _workMode = init['work_mode'].toString();
    if (init['probation_period'] != null) {
      _probationPeriod = init['probation_period'].toString();
    }
    if (init['bond_terms'] != null) _bondTerms = init['bond_terms'].toString();
  }

  @override
  void dispose() {
    _ctcController.dispose();
    _baseSalaryController.dispose();
    _bonusController.dispose();
    _stocksController.dispose();
    _roleController.dispose();
    _locationController.dispose();
    _notesController.dispose();
    _offerLetterUrlController.dispose();
    super.dispose();
  }

  Future<void> _pickJoiningDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _joiningDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
    if (picked != null) {
      setState(() => _joiningDate = picked);
    }
  }

  Future<void> _pickDeadlineDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _deadlineDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 90)),
    );
    if (picked != null) {
      setState(() => _deadlineDate = picked);
    }
  }

  Future<void> _handleSubmit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);

    if (_deadlineDate.isAfter(_joiningDate)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Response deadline should be before the joining date.',
          ),
          backgroundColor: semantics.warning,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    final offerData = <String, dynamic>{
      'ctc': _ctcController.text.trim(),
      'base_salary': _baseSalaryController.text.trim(),
      'bonus': _bonusController.text.trim(),
      'stocks': _stocksController.text.trim(),
      'role_title': _roleController.text.trim(),
      'joining_date':
          '${_joiningDate.year}-${_joiningDate.month.toString().padLeft(2, '0')}-${_joiningDate.day.toString().padLeft(2, '0')}',
      'acceptance_deadline':
          '${_deadlineDate.year}-${_deadlineDate.month.toString().padLeft(2, '0')}-${_deadlineDate.day.toString().padLeft(2, '0')}',
      'location': _locationController.text.trim(),
      'work_mode': _workMode,
      'probation_period': _probationPeriod,
      'bond_terms': _bondTerms,
      'special_notes': _notesController.text.trim(),
      'offer_letter_url': _offerLetterUrlController.text.trim().isNotEmpty
          ? _offerLetterUrlController.text.trim()
          : null,
    };

    final ok = await _driveService.setupOffer(
      driveId: widget.driveId,
      studentId: widget.studentId,
      offerData: offerData,
    );

    if (!mounted) return;
    setState(() => _isSaving = false);

    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Offer sent to ${widget.candidateName}.'),
          backgroundColor: semantics.success,
        ),
      );
      Navigator.pop(context, true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Could not save offer. Check your connection.'),
          backgroundColor: theme.colorScheme.error,
        ),
      );
    }
  }

  Widget _responsivePair(
    bool narrow,
    Widget first,
    Widget second,
  ) {
    if (narrow) {
      return Column(
        children: [
          first,
          const SizedBox(height: AppSpacing.md),
          second,
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: first),
        const SizedBox(width: AppSpacing.md),
        Expanded(child: second),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);
    final isNarrow = MediaQuery.sizeOf(context).width < 390;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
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
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            child: Row(
              children: [
                Icon(Icons.workspace_premium_rounded, color: semantics.success),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Offer setup', style: theme.textTheme.titleLarge),
                      Text(
                        '${widget.candidateName} • ${widget.companyName}',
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
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Divider(height: AppSpacing.lg, color: scheme.outlineVariant),
          Expanded(
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xl,
                  vertical: AppSpacing.sm,
                ),
                children: [
                  Text('Position', style: theme.textTheme.titleSmall),
                  const SizedBox(height: AppSpacing.sm),
                  AppTextField(
                    controller: _roleController,
                    label: 'Role title',
                    prefixIcon: Icons.work_outline_rounded,
                    textCapitalization: TextCapitalization.words,
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Enter role title'
                        : null,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text('Compensation', style: theme.textTheme.titleSmall),
                  const SizedBox(height: AppSpacing.sm),
                  _responsivePair(
                    isNarrow,
                    AppTextField(
                      controller: _ctcController,
                      label: 'Total CTC (e.g. 12 LPA)',
                      prefixIcon: Icons.currency_rupee_rounded,
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Required' : null,
                    ),
                    AppTextField(
                      controller: _baseSalaryController,
                      label: 'Fixed base (optional)',
                      prefixIcon: Icons.payments_outlined,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _responsivePair(
                    isNarrow,
                    AppTextField(
                      controller: _bonusController,
                      label: 'Bonus (optional)',
                      prefixIcon: Icons.card_giftcard_rounded,
                    ),
                    AppTextField(
                      controller: _stocksController,
                      label: 'Equity / ESOPs (optional)',
                      prefixIcon: Icons.trending_up_rounded,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text('Dates', style: theme.textTheme.titleSmall),
                  const SizedBox(height: AppSpacing.sm),
                  _responsivePair(
                    isNarrow,
                    AppCard(
                      onTap: _pickJoiningDate,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Joining date',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: semantics.textSecondary,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Row(
                            children: [
                              Icon(
                                Icons.event_rounded,
                                size: 16,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              Text(
                                '${_joiningDate.day}/${_joiningDate.month}/${_joiningDate.year}',
                                style: theme.textTheme.titleSmall,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    AppCard(
                      onTap: _pickDeadlineDate,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Response deadline',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: semantics.textSecondary,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Row(
                            children: [
                              Icon(
                                Icons.alarm_rounded,
                                size: 16,
                                color: semantics.warning,
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              Text(
                                '${_deadlineDate.day}/${_deadlineDate.month}/${_deadlineDate.year}',
                                style: theme.textTheme.titleSmall,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    'Location & work mode',
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppTextField(
                    controller: _locationController,
                    label: 'Location',
                    prefixIcon: Icons.location_on_outlined,
                    textCapitalization: TextCapitalization.words,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<String>(
                    initialValue: _workMode,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Work mode',
                      prefixIcon: Icon(Icons.laptop_mac_rounded),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'On-site (Full Office)',
                        child: Text('On-site'),
                      ),
                      DropdownMenuItem(
                        value: 'Hybrid (3 days in office)',
                        child: Text('Hybrid'),
                      ),
                      DropdownMenuItem(
                        value: 'Remote (Work From Anywhere)',
                        child: Text('Remote'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _workMode = v);
                    },
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text('Terms', style: theme.textTheme.titleSmall),
                  const SizedBox(height: AppSpacing.sm),
                  _responsivePair(
                    isNarrow,
                    DropdownButtonFormField<String>(
                      initialValue: _probationPeriod,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Probation'),
                      items: const [
                        DropdownMenuItem(value: 'None', child: Text('None')),
                        DropdownMenuItem(
                          value: '3 Months',
                          child: Text('3 months'),
                        ),
                        DropdownMenuItem(
                          value: '6 Months',
                          child: Text('6 months'),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _probationPeriod = v);
                      },
                    ),
                    DropdownButtonFormField<String>(
                      initialValue: _bondTerms,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Bond'),
                      items: const [
                        DropdownMenuItem(
                          value: 'No bond / Service agreement',
                          child: Text('No bond'),
                        ),
                        DropdownMenuItem(
                          value: '1 Year Service Bond',
                          child: Text('1 year bond'),
                        ),
                        DropdownMenuItem(
                          value: '2 Years Service Bond',
                          child: Text('2 years bond'),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _bondTerms = v);
                      },
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  AppTextField(
                    controller: _notesController,
                    maxLines: 3,
                    label: 'Note to candidate (optional)',
                    prefixIcon: Icons.notes_rounded,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    controller: _offerLetterUrlController,
                    label: 'Offer letter URL (optional)',
                    prefixIcon: Icons.link_rounded,
                    keyboardType: TextInputType.url,
                  ),
                  const SizedBox(height: AppSpacing.xl),
                ],
              ),
            ),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.md,
              AppSpacing.xl,
              MediaQuery.viewInsetsOf(context).bottom + AppSpacing.md,
            ),
            decoration: BoxDecoration(
              color: scheme.surface,
              border: Border(top: BorderSide(color: scheme.outlineVariant)),
            ),
            child: SafeArea(
              top: false,
              child: AppButton.primary(
                label: 'Send offer',
                icon: Icons.send_rounded,
                isLoading: _isSaving,
                backgroundColor: semantics.success,
                onPressed: _isSaving ? null : _handleSubmit,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
