import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talentloq/models/models.dart';
import 'package:talentloq/screens/recruiter/candidate_detail_screen.dart';

void main() {
  testWidgets('CandidateDetailScreen avoids narrow overflow, duplicate skills, and aligns action buttons',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final candidate = Candidate(
      id: 'cand_1',
      name: 'Chintan Sharma',
      roleTitle: 'AI/ML',
      avatarUrl: '',
      location: 'Vadodara',
      experience: 'Fresher',
      education: 'Computer Science & Engineering',
      matchScore: 10.0,
      skills: const ['Flutter', 'FastAPI', 'PyTorch'],
      bio: 'ML engineer',
      status: 'Under Review',
      cgpa: 7.13,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: CandidateDetailScreen(
          candidate: candidate,
          onBack: () {},
          onScheduleInterview: () {},
          onSendMessage: () {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Candidate Profile'), findsOneWidget);
    expect(find.text('10.0/10 Match'), findsOneWidget);
    expect(find.text('Pending Review'), findsOneWidget);
    expect(find.text('Verified Skills'), findsNothing);
    expect(find.text('Validation Control Dashboard'), findsNothing);
    expect(find.text('Setup Offer Package'), findsOneWidget);
    expect(find.text('Message'), findsOneWidget);
    expect(find.text('Schedule'), findsOneWidget);

    final validHeight = tester.getSize(find.widgetWithText(ElevatedButton, 'Mark Valid')).height;
    final notValidHeight = tester.getSize(find.widgetWithText(ElevatedButton, 'Not Valid')).height;
    expect(validHeight, closeTo(notValidHeight, 0.5));

    final messageHeight = tester.getSize(find.widgetWithText(OutlinedButton, 'Message')).height;
    final scheduleHeight = tester.getSize(find.widgetWithText(ElevatedButton, 'Schedule')).height;
    expect(messageHeight, closeTo(scheduleHeight, 0.5));
  });
}
