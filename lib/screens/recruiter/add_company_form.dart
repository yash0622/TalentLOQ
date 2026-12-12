import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:open_filex/open_filex.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/recruiter_service.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_ui.dart';

class AddCompanyForm extends StatefulWidget {
  final Map<String, dynamic>? initialListing;
  final VoidCallback? onSuccess;

  const AddCompanyForm({super.key, this.initialListing, this.onSuccess});

  @override
  State<AddCompanyForm> createState() => _AddCompanyFormState();
}

class _AddCompanyFormState extends State<AddCompanyForm> {
  final _formKey = GlobalKey<FormState>();
  final RecruiterService _recruiterService = RecruiterService();

  int _currentStep = 0;
  bool _isSubmitting = false;

  late TextEditingController _companyNameController;
  late TextEditingController _companyEmailController;
  late TextEditingController _jobTitleController;
  String _mode = 'on_campus';
  String _employmentType = 'full_time';
  late TextEditingController _locationController;
  late TextEditingController _schoolTagController;
  late TextEditingController _ctcMinController;
  late TextEditingController _ctcMaxController;
  late TextEditingController _stipendController;

  late TextEditingController _descriptionController;
  late TextEditingController _responsibilitiesController;
  late TextEditingController _requiredSkillsController;
  late TextEditingController _preferredSkillsController;
  late TextEditingController _qualificationsController;
  late TextEditingController _additionalReqsController;

  List<String> _selectedCourses = [];
  final TextEditingController _newCourseController = TextEditingController();
  late TextEditingController _cgpaController;
  bool _reqAccess = false;
  bool _reqEligible = false;
  bool _reqJobInterest = false;
  bool _reqInternshipInterest = false;

  List<Map<String, dynamic>> _selectionRounds = [];
  final TextEditingController _newRoundController = TextEditingController();

  DateTime? _selectedScheduleDateTime;
  DateTime? _selectedDeadlineDateTime;
  late TextEditingController _bondTimeController;
  late TextEditingController _venueController;
  String? _pickedPdfPath;
  String? _pickedPdfName;
  bool _isPublished = true;

  static const List<String> _stepTitles = [
    'Basic info',
    'Role details',
    'Eligibility',
    'Rounds',
    'Schedule & PDF',
  ];

  @override
  void initState() {
    super.initState();
    final d = widget.initialListing;

    _companyNameController = TextEditingController(
      text: d?['company_name'] ?? '',
    );
    _companyEmailController = TextEditingController(
      text: d?['company_email'] ?? '',
    );
    _jobTitleController = TextEditingController(
      text: d?['interview_job'] ?? d?['drive_title'] ?? '',
    );
    _mode = d?['mode'] ?? 'on_campus';
    _employmentType = d?['employment_type'] ?? 'full_time';
    _locationController = TextEditingController(
      text: d?['location'] ?? d?['interview_venue'] ?? '',
    );
    _schoolTagController = TextEditingController(text: d?['school_tag'] ?? '');
    _ctcMinController = TextEditingController(
      text: d?['ctc_min'] != null ? d!['ctc_min'].toString() : '',
    );
    _ctcMaxController = TextEditingController(
      text: d?['ctc_max'] != null ? d!['ctc_max'].toString() : '',
    );
    _stipendController = TextEditingController(
      text: d?['stipend'] != null ? d!['stipend'].toString() : '',
    );

    _descriptionController = TextEditingController(
      text: d?['description'] ?? '',
    );
    _responsibilitiesController = TextEditingController(
      text: (d?['key_responsibilities'] as List?)?.join(', ') ?? '',
    );
    _requiredSkillsController = TextEditingController(
      text: (d?['required_skills'] as List?)?.join(', ') ?? '',
    );
    _preferredSkillsController = TextEditingController(
      text: (d?['preferred_skills'] as List?)?.join(', ') ?? '',
    );
    _qualificationsController = TextEditingController(
      text: d?['qualifications'] ?? '',
    );
    _additionalReqsController = TextEditingController(
      text: d?['additional_requirements'] ?? '',
    );

    if (d?['eligible_courses'] != null) {
      _selectedCourses = List<String>.from(d!['eligible_courses']);
    }

    _cgpaController = TextEditingController(
      text: (d?['cgpa_criteria'] ?? d?['min_cgpa']) != null
          ? (d?['cgpa_criteria'] ?? d?['min_cgpa']).toString()
          : '',
    );

    if (d?['selection_process'] != null) {
      _selectionRounds = List<Map<String, dynamic>>.from(
        (d!['selection_process'] as List).map(
          (r) => Map<String, dynamic>.from(r as Map),
        ),
      );
    }

    if (d?['placement_policy_flags'] != null) {
      final flags = Map<String, dynamic>.from(
        d!['placement_policy_flags'] as Map,
      );
      _reqAccess = flags['requires_placement_access'] ?? false;
      _reqEligible = flags['requires_placement_eligible'] ?? false;
      _reqJobInterest = flags['requires_job_interest'] ?? false;
      _reqInternshipInterest = flags['requires_internship_interest'] ?? false;
    }

    _bondTimeController = TextEditingController(
      text: d?['bond_time'] ?? d?['bond_details'] ?? '',
    );
    _venueController = TextEditingController(
      text: d?['interview_venue'] ?? d?['location'] ?? '',
    );
    _isPublished = (d?['status'] ?? 'published') == 'published';
    if (d?['pdf_url'] != null || d?['attachment_pdf_url'] != null) {
      final url = (d?['pdf_url'] ?? d?['attachment_pdf_url']) as String;
      _pickedPdfName = url.split('/').last;
    }
  }

  @override
  void dispose() {
    _companyNameController.dispose();
    _companyEmailController.dispose();
    _jobTitleController.dispose();
    _locationController.dispose();
    _schoolTagController.dispose();
    _ctcMinController.dispose();
    _ctcMaxController.dispose();
    _stipendController.dispose();
    _descriptionController.dispose();
    _responsibilitiesController.dispose();
    _requiredSkillsController.dispose();
    _preferredSkillsController.dispose();
    _qualificationsController.dispose();
    _additionalReqsController.dispose();
    _cgpaController.dispose();
    _newCourseController.dispose();
    _newRoundController.dispose();
    _bondTimeController.dispose();
    _venueController.dispose();
    super.dispose();
  }

  void _addCourse() {
    final text = _newCourseController.text.trim();
    if (text.isEmpty) return;
    if (!_selectedCourses.contains(text)) {
      setState(() {
        _selectedCourses.add(text);
        _newCourseController.clear();
      });
    }
  }

  void _removeCourse(String course) {
    setState(() => _selectedCourses.remove(course));
  }

  Future<void> _pickPdf() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );
      if (result.isNotEmpty && result.single.path != null) {
        setState(() {
          _pickedPdfPath = result.single.path;
          _pickedPdfName = result.single.name;
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not pick PDF file.')),
        );
      }
    }
  }

  Future<void> _openPickedPdf() async {
    if (_pickedPdfPath != null && _pickedPdfPath!.isNotEmpty) {
      try {
        final res = await OpenFilex.open(_pickedPdfPath!);
        if (res.type != ResultType.done && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not open PDF (${res.message}).')),
          );
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not open PDF.')),
          );
        }
      }
    } else if (widget.initialListing?['attachment_pdf_url'] != null) {
      final url = widget.initialListing!['attachment_pdf_url'].toString();
      try {
        await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not open brochure link.')),
          );
        }
      }
    }
  }

  Future<void> _pickScheduleDateTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate:
          _selectedScheduleDateTime ?? now.add(const Duration(days: 7)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_selectedScheduleDateTime ?? now),
    );
    if (time == null) return;

    setState(() {
      _selectedScheduleDateTime = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
  }

  Future<void> _pickDeadlineDateTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate:
          _selectedDeadlineDateTime ?? now.add(const Duration(days: 5)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null) return;

    setState(() {
      _selectedDeadlineDateTime = DateTime(
        date.year,
        date.month,
        date.day,
        23,
        59,
      );
    });
  }

  void _addRound() {
    final text = _newRoundController.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _selectionRounds.add({
        'round_number': _selectionRounds.length + 1,
        'round_name': text,
      });
      _newRoundController.clear();
    });
  }

  void _removeRound(int index) {
    setState(() {
      _selectionRounds.removeAt(index);
      for (int i = 0; i < _selectionRounds.length; i++) {
        _selectionRounds[i]['round_number'] = i + 1;
      }
    });
  }

  Future<void> _submitListing() async {
    if (!(_formKey.currentState?.validate() ?? true)) return;

    setState(() => _isSubmitting = true);

    final isEdit = widget.initialListing != null;
    final listingId =
        widget.initialListing?['listing_id'] ??
        widget.initialListing?['drive_id'];

    final scheduleStr = _selectedScheduleDateTime != null
        ? DateFormat('MMM dd, yyyy • hh:mm a').format(_selectedScheduleDateTime!)
        : (widget.initialListing?['interview_datetime'] ??
              widget.initialListing?['schedule_datetime'] ??
              'To be scheduled');

    final deadlineStr = _selectedDeadlineDateTime != null
        ? DateFormat('MMM dd, yyyy').format(_selectedDeadlineDateTime!)
        : (widget.initialListing?['registration_deadline'] ?? 'Open');

    final cgpaVal = double.tryParse(_cgpaController.text) ?? 0.0;
    final keyResps = _responsibilitiesController.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final reqSkills = _requiredSkillsController.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final prefSkills = _preferredSkillsController.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    final policyFlagsMap = {
      'requires_placement_access': _reqAccess,
      'requires_placement_eligible': _reqEligible,
      'requires_job_interest': _reqJobInterest,
      'requires_internship_interest': _reqInternshipInterest,
    };

    var success = false;

    if (isEdit && listingId != null) {
      success = await _recruiterService.editCompanyListing(listingId, {
        'company_name': _companyNameController.text.trim(),
        'company_email': _companyEmailController.text.trim(),
        'interview_job': _jobTitleController.text.trim(),
        'drive_title': _jobTitleController.text.trim(),
        'description': _descriptionController.text.trim(),
        'bond_time': _bondTimeController.text.trim(),
        'bond_details': _bondTimeController.text.trim(),
        'interview_datetime': scheduleStr,
        'schedule_datetime': scheduleStr,
        'registration_deadline': deadlineStr,
        'interview_venue': _venueController.text.trim(),
        'location': _venueController.text.trim(),
        'cgpa_criteria': cgpaVal,
        'min_cgpa': cgpaVal,
        'ctc_min': double.tryParse(_ctcMinController.text) ?? 0.0,
        'ctc_max': double.tryParse(_ctcMaxController.text) ?? 0.0,
        'stipend': double.tryParse(_stipendController.text),
        'mode': _mode,
        'employment_type': _employmentType,
        'school_tag': _schoolTagController.text.trim(),
        'key_responsibilities': keyResps,
        'required_skills': reqSkills,
        'preferred_skills': prefSkills,
        'qualifications': _qualificationsController.text.trim(),
        'additional_requirements': _additionalReqsController.text.trim(),
        'eligible_courses': _selectedCourses,
        'placement_policy_flags': policyFlagsMap,
        'selection_process': _selectionRounds,
        'status': _isPublished ? 'published' : 'draft',
      });
    } else {
      final mapData = <String, dynamic>{
        'company_name': _companyNameController.text.trim(),
        'company_email': _companyEmailController.text.trim(),
        'interview_job': _jobTitleController.text.trim(),
        'drive_title': _jobTitleController.text.trim(),
        'description': _descriptionController.text.trim(),
        'bond_time': _bondTimeController.text.trim(),
        'bond_details': _bondTimeController.text.trim(),
        'interview_datetime': scheduleStr,
        'schedule_datetime': scheduleStr,
        'registration_deadline': deadlineStr,
        'interview_venue': _venueController.text.trim(),
        'location': _venueController.text.trim(),
        'cgpa_criteria': cgpaVal.toString(),
        'min_cgpa': cgpaVal.toString(),
        'ctc_min': (double.tryParse(_ctcMinController.text.trim()) ?? 6.0)
            .toString(),
        'ctc_max': (double.tryParse(_ctcMaxController.text.trim()) ?? 12.0)
            .toString(),
        if (_stipendController.text.trim().isNotEmpty &&
            double.tryParse(_stipendController.text.trim()) != null)
          'stipend': double.parse(_stipendController.text.trim()).toString(),
        'mode': _mode,
        'employment_type': _employmentType,
        'school_tag': _schoolTagController.text.trim(),
        'status_field': _isPublished ? 'published' : 'draft',
        'eligible_courses_json': jsonEncode(_selectedCourses),
        'selection_process_json': jsonEncode(_selectionRounds),
        'policy_flags_json': jsonEncode(policyFlagsMap),
        'required_skills_json': jsonEncode(reqSkills),
      };

      success = await _recruiterService.createCompanyListing(
        mapData,
        _pickedPdfPath,
      );
    }

    if (!mounted) return;
    setState(() => _isSubmitting = false);
    final semantics = AppSemanticColors.of(context);
    final errorColor = Theme.of(context).colorScheme.error;

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isEdit ? 'Listing updated.' : 'Listing created.'),
          backgroundColor: semantics.success,
        ),
      );
      widget.onSuccess?.call();
      Navigator.maybePop(context);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Could not save listing. Check the fields and try again.',
          ),
          backgroundColor: errorColor,
        ),
      );
    }
  }

  Widget _buildStepHeader(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(
        vertical: AppSpacing.md,
        horizontal: AppSpacing.lg,
      ),
      color: scheme.surface,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: List.generate(_stepTitles.length, (index) {
            final isActive = index == _currentStep;
            final isCompleted = index < _currentStep;

            return Padding(
              padding: const EdgeInsets.only(right: AppSpacing.sm),
              child: ChoiceChip(
                selected: isActive,
                onSelected: (_) {
                  if (index <= _currentStep ||
                      (_formKey.currentState?.validate() ?? true)) {
                    setState(() => _currentStep = index);
                  }
                },
                avatar: CircleAvatar(
                  backgroundColor: isActive
                      ? scheme.onPrimary
                      : isCompleted
                      ? scheme.primary
                      : semantics.textSecondary.withValues(alpha: 0.25),
                  child: Text(
                    '${index + 1}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isActive ? scheme.primary : scheme.onPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                label: Text(_stepTitles[index]),
              ),
            );
          }),
        ),
      ),
    );
  }

  Widget _buildStepContent() {
    switch (_currentStep) {
      case 0:
        return _buildStep1BasicInfo();
      case 1:
        return _buildStep2RoleDetails();
      case 2:
        return _buildStep3Eligibility();
      case 3:
        return _buildStep4Rounds();
      case 4:
        return _buildStep5ScheduleAndPdf();
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildStep1BasicInfo() {
    return Column(
      children: [
        AppTextField(
          controller: _companyNameController,
          label: 'Company name',
          prefixIcon: Icons.business_rounded,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          validator: (val) =>
              val == null || val.trim().isEmpty ? 'Enter company name' : null,
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          controller: _companyEmailController,
          label: 'HR contact email',
          prefixIcon: Icons.email_rounded,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          validator: (val) =>
              val == null || val.trim().isEmpty ? 'Enter HR email' : null,
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          controller: _jobTitleController,
          label: 'Role title',
          prefixIcon: Icons.work_rounded,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          validator: (val) =>
              val == null || val.trim().isEmpty ? 'Enter role title' : null,
        ),
        const SizedBox(height: AppSpacing.md),
        DropdownButtonFormField<String>(
          initialValue: _mode,
          decoration: const InputDecoration(
            labelText: 'Mode',
            prefixIcon: Icon(Icons.meeting_room_rounded),
          ),
          items: const [
            DropdownMenuItem(value: 'on_campus', child: Text('On campus')),
            DropdownMenuItem(value: 'off_campus', child: Text('Off campus')),
            DropdownMenuItem(value: 'virtual', child: Text('Remote')),
          ],
          onChanged: (val) => setState(() => _mode = val ?? 'on_campus'),
        ),
        const SizedBox(height: AppSpacing.md),
        DropdownButtonFormField<String>(
          initialValue: _employmentType,
          decoration: const InputDecoration(
            labelText: 'Employment type',
            prefixIcon: Icon(Icons.work_history_rounded),
          ),
          items: const [
            DropdownMenuItem(value: 'full_time', child: Text('Full-time')),
            DropdownMenuItem(value: 'internship', child: Text('Internship')),
            DropdownMenuItem(
              value: 'internship_and_full_time',
              child: Text('Internship + Full-time'),
            ),
          ],
          onChanged: (val) =>
              setState(() => _employmentType = val ?? 'full_time'),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(
              child: AppTextField(
                controller: _ctcMinController,
                label: 'Min CTC (LPA)',
                prefixIcon: Icons.currency_rupee_rounded,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textInputAction: TextInputAction.next,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: AppTextField(
                controller: _ctcMaxController,
                label: 'Max CTC (LPA)',
                prefixIcon: Icons.currency_rupee_rounded,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textInputAction: TextInputAction.done,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStep2RoleDetails() {
    return Column(
      children: [
        AppTextField(
          controller: _descriptionController,
          label: 'Job description',
          maxLines: 3,
          textCapitalization: TextCapitalization.sentences,
          validator: (val) =>
              val == null || val.trim().isEmpty ? 'Enter description' : null,
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          controller: _responsibilitiesController,
          label: 'Responsibilities (comma-separated)',
          maxLines: 2,
          textCapitalization: TextCapitalization.sentences,
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          controller: _requiredSkillsController,
          label: 'Required skills (comma-separated)',
          textCapitalization: TextCapitalization.words,
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          controller: _qualificationsController,
          label: 'Qualifications',
          textCapitalization: TextCapitalization.sentences,
        ),
      ],
    );
  }

  Widget _buildStep3Eligibility() {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Eligible courses', style: theme.textTheme.titleSmall),
        const SizedBox(height: AppSpacing.sm),
        if (_selectedCourses.isEmpty)
          Text(
            'Add courses below (e.g. B.Tech CSE, BCA, MBA).',
            style: theme.textTheme.bodySmall?.copyWith(
              color: semantics.textSecondary,
            ),
          )
        else
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: _selectedCourses
                .map(
                  (course) => Chip(
                    label: Text(course),
                    onDeleted: () => _removeCourse(course),
                  ),
                )
                .toList(),
          ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _newCourseController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  hintText: 'Course name (e.g. B.Tech CSE)',
                  prefixIcon: Icon(Icons.school_rounded),
                ),
                onSubmitted: (_) => _addCourse(),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            IconButton.filled(
              icon: const Icon(Icons.add_rounded),
              onPressed: _addCourse,
              tooltip: 'Add course',
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        AppTextField(
          controller: _cgpaController,
          label: 'Minimum CGPA (0 - 10)',
          prefixIcon: Icons.grade_rounded,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (val) =>
              val == null || val.trim().isEmpty ? 'Enter minimum CGPA' : null,
        ),
        const SizedBox(height: AppSpacing.lg),
        Text('Policy checks', style: theme.textTheme.titleSmall),
        SwitchListTile(
          title: const Text('Require active placement access'),
          value: _reqAccess,
          onChanged: (val) => setState(() => _reqAccess = val),
        ),
        SwitchListTile(
          title: const Text('Require academic eligibility'),
          value: _reqEligible,
          onChanged: (val) => setState(() => _reqEligible = val),
        ),
        SwitchListTile(
          title: const Text('Require full-time job opt-in'),
          value: _reqJobInterest,
          onChanged: (val) => setState(() => _reqJobInterest = val),
        ),
        SwitchListTile(
          title: const Text('Require internship opt-in'),
          value: _reqInternshipInterest,
          onChanged: (val) => setState(() => _reqInternshipInterest = val),
        ),
      ],
    );
  }

  Widget _buildStep4Rounds() {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Selection rounds', style: theme.textTheme.titleSmall),
        const SizedBox(height: AppSpacing.md),
        if (_selectionRounds.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
            child: Text(
              'No rounds added yet.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: semantics.textSecondary,
              ),
            ),
          )
        else
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _selectionRounds.length,
            itemBuilder: (context, index) {
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(radius: 14, child: Text('${index + 1}')),
                title: Text(
                  (_selectionRounds[index]['round_name'] ?? 'Round')
                      .toString(),
                ),
                trailing: IconButton(
                  tooltip: 'Remove round',
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    color: theme.colorScheme.error,
                  ),
                  onPressed: () => _removeRound(index),
                ),
              );
            },
          ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _newRoundController,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'Add round (e.g. Technical interview)',
                ),
                onSubmitted: (_) => _addRound(),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            IconButton.filled(
              tooltip: 'Add round',
              icon: const Icon(Icons.add_rounded),
              onPressed: _addRound,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStep5ScheduleAndPdf() {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);
    final hasPdf =
        _pickedPdfPath != null ||
        widget.initialListing?['attachment_pdf_url'] != null;

    return Column(
      children: [
        AppTextField(
          controller: _venueController,
          label: 'Interview venue or link',
          prefixIcon: Icons.location_on_rounded,
          textCapitalization: TextCapitalization.sentences,
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          controller: _bondTimeController,
          label: 'Service bond (optional)',
          prefixIcon: Icons.verified_rounded,
        ),
        const SizedBox(height: AppSpacing.md),
        AppCard(
          onTap: _pickScheduleDateTime,
          child: Row(
            children: [
              Icon(Icons.calendar_month_rounded, color: scheme.primary),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Interview date',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: semantics.textSecondary,
                      ),
                    ),
                    Text(
                      _selectedScheduleDateTime != null
                          ? DateFormat(
                              'MMM dd, yyyy • hh:mm a',
                            ).format(_selectedScheduleDateTime!)
                          : 'Select date and time',
                      style: theme.textTheme.titleSmall,
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: semantics.textSecondary),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppCard(
          onTap: _pickDeadlineDateTime,
          child: Row(
            children: [
              Icon(Icons.event_busy_rounded, color: semantics.warning),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Registration deadline',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: semantics.textSecondary,
                      ),
                    ),
                    Text(
                      _selectedDeadlineDateTime != null
                          ? DateFormat(
                              'MMM dd, yyyy',
                            ).format(_selectedDeadlineDateTime!)
                          : 'Select deadline',
                      style: theme.textTheme.titleSmall,
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: semantics.textSecondary),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppCard(
          onTap: hasPdf ? _openPickedPdf : _pickPdf,
          child: Row(
            children: [
              Icon(Icons.picture_as_pdf_rounded, color: scheme.error, size: 28),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Job brochure PDF',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: semantics.textSecondary,
                      ),
                    ),
                    Text(
                      _pickedPdfName ??
                          (hasPdf ? 'Brochure attached' : 'No PDF selected'),
                      style: theme.textTheme.titleSmall,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              AppButton.secondary(
                label: hasPdf ? 'Replace' : 'Pick PDF',
                expanded: false,
                onPressed: _pickPdf,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        SwitchListTile(
          title: const Text('Publish immediately'),
          subtitle: Text(
            _isPublished ? 'Visible to students' : 'Saved as draft',
          ),
          value: _isPublished,
          onChanged: (val) => setState(() => _isPublished = val),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isEdit = widget.initialListing != null;

    return AppScreenScaffold(
      title: isEdit ? 'Edit drive' : 'Post drive',
      useHorizontalPadding: false,
      body: Form(
        key: _formKey,
        child: Column(
          children: [
            _buildStepHeader(context),
            Divider(height: 1, color: scheme.outlineVariant),
            Expanded(
              child: SingleChildScrollView(
                padding: AppSpacing.screen(context),
                child: _buildStepContent(),
              ),
            ),
            Container(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.horizontal(context),
                AppSpacing.md,
                AppSpacing.horizontal(context),
                AppSpacing.md,
              ),
              decoration: BoxDecoration(
                color: scheme.surface,
                border: Border(top: BorderSide(color: scheme.outlineVariant)),
              ),
              child: SafeArea(
                top: false,
                child: Row(
                  children: [
                    if (_currentStep > 0) ...[
                      Expanded(
                        child: AppButton.secondary(
                          label: 'Back',
                          onPressed: () => setState(() => _currentStep -= 1),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                    ],
                    Expanded(
                      flex: 2,
                      child: AppButton.primary(
                        label: _currentStep == 4
                            ? (isEdit ? 'Save' : 'Publish')
                            : 'Next',
                        isLoading: _isSubmitting,
                        onPressed: _isSubmitting
                            ? null
                            : () {
                                HapticFeedback.lightImpact();
                                if (!(_formKey.currentState?.validate() ??
                                    true)) {
                                  return;
                                }
                                if (_currentStep < 4) {
                                  setState(() => _currentStep += 1);
                                } else {
                                  _submitListing();
                                }
                              },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
