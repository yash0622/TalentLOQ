import 'package:flutter/material.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_ui.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const sections = <(String, String)>[
      (
        '1. Our promise',
        'We only collect information needed to run campus placement drives. We do not sell your personal data or share your files with companies you have not applied to.',
      ),
      (
        '2. What we collect',
        '• Profile details: Name, college email, phone number, enrollment number, branch, semester, CGPA, and backlog counts.\n'
            '• Academic documents: Class 10th, 12th, or diploma marksheets, college grade cards, and your resume.\n'
            '• Skills and links: Technical skills, projects, and GitHub or LinkedIn links.\n'
            '• Recruiter details: Work email, company name, and drive criteria.',
      ),
      (
        '3. How we use your information',
        '• Check whether you meet eligibility criteria for a drive.\n'
            '• Review resume formatting and keyword coverage.\n'
            '• Share your profile and resume with recruiters when you apply.\n'
            '• Send updates when interviews or round results are posted.',
      ),
      (
        '4. How we protect your data',
        'Uploaded documents are kept in protected storage, and phone numbers and resume text are encrypted. Only recruiters for drives you apply to can view your application.',
      ),
      (
        '5. Who can see your information',
        '• Recruiters: Companies you apply to can view your profile and resume.\n'
            '• Placement coordinators: Your college placement office can view application status to help coordinate rounds.',
      ),
      (
        '6. Your rights',
        '• View and edit your profile anytime.\n'
            '• Upload an updated resume whenever needed.\n'
            '• Request account and document deletion after placement season ends.',
      ),
      (
        '7. Retention',
        'Records are retained during active enrollment and placement seasons, then archived or deleted under college placement rules.',
      ),
      (
        '8. Contact',
        'Email: support@talentloq.app\n'
            'Address: Vadodara, Gujarat, India\n'
            'Last updated: October 2026',
      ),
    ];

    return AppScreenScaffold(
      title: 'Privacy policy',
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
