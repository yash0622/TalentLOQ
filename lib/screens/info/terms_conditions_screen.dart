import 'package:flutter/material.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_ui.dart';

class TermsConditionsScreen extends StatelessWidget {
  const TermsConditionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const sections = <(String, String)>[
      (
        '1. Agreement',
        'By signing up for TalentLOQ as a student or recruiter, you agree to these terms.',
      ),
      (
        '2. Eligibility',
        'You must be at least 18 years old and an enrolled student, graduate, or verified recruiter participating through an eligible institution.',
      ),
      (
        '3. Account responsibilities',
        '• Keep your login details and verification codes private.\n'
            '• All marks, backlog counts, and certificates submitted must be genuine. Altered marksheets or false records lead to immediate suspension and referral to the placement committee.',
      ),
      (
        '4. Acceptable use',
        '• Do not upload altered, copied, or fraudulent documents.\n'
            '• Do not post fake drives or misleading job descriptions.\n'
            '• Keep chat respectful and avoid automated scraping or abuse.',
      ),
      (
        '5. Ownership',
        'Your resume, academic files, and project details belong to you. Applying to a drive grants permission to share your application with that recruiter.',
      ),
      (
        '6. Placement disclaimers',
        'Resume feedback and scores are preparation aids, not guarantees of selection. Hiring companies make all final shortlisting and offer decisions.',
      ),
      (
        '7. Account suspension',
        'Accounts providing false academic records or violating placement rules will be suspended or removed.',
      ),
      (
        '8. Governing law',
        'These terms follow the laws of India, with jurisdiction in Vadodara, Gujarat.',
      ),
      (
        '9. Support',
        'Email: support@talentloq.app\n'
            'Address: Vadodara, Gujarat, India\n'
            'Last updated: October 2026',
      ),
    ];

    return AppScreenScaffold(
      title: 'Terms & conditions',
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
