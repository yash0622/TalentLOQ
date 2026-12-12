import 'package:flutter/material.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_ui.dart';

class AboutUsScreen extends StatelessWidget {
  const AboutUsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const sections = <(String, String)>[
      (
        'Why we built TalentLOQ',
        'We built TalentLOQ to replace spreadsheets and scattered messages during campus placements. Students and recruiters get one place to check criteria, manage applications, and schedule interviews.',
      ),
      (
        'What you can do',
        'Students:\n'
            '• Check eligibility cutoffs for your branch, CGPA, and backlogs before applying.\n'
            '• Review resume feedback and upload marksheets once for verification.\n'
            '• Track every application and interview slot.\n\n'
            'Recruiters:\n'
            '• Post placement drives with clear eligibility rules.\n'
            '• Review verified academic records and applicant profiles.\n'
            '• Schedule interview rounds and share results.',
      ),
      (
        'College partnership',
        'TalentLOQ operates with the GSFC University placement cell to support students and recruiters on campus.',
      ),
      (
        'Contact us',
        'Student support: support@talentloq.app\n'
            'Recruiter cell: talentloq.recruiter@gmail.com\n'
            'Campus: Vadodara, Gujarat, India',
      ),
    ];

    return AppScreenScaffold(
      title: 'About',
      useHorizontalPadding: false,
      body: ListView.separated(
        padding: AppSpacing.screen(context),
        itemCount: sections.length,
        separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
        itemBuilder: (context, index) {
          final (heading, body) = sections[index];
          return AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(heading, style: theme.textTheme.titleMedium),
                const SizedBox(height: AppSpacing.sm),
                SelectableText(
                  body,
                  style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
