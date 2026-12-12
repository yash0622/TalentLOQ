import 'package:flutter_test/flutter_test.dart';
import 'package:talentloq/core/auth/role_resolver.dart';

void main() {
  group('RoleResolver email classification & role resolution', () {
    test('detects original authorized recruiter emails cleanly', () {
      expect(
        RoleResolver.classifyEmail('talentloq.recruiter@gmail.com'),
        EmailRoleCategory.reservedRecruiter,
      );
      expect(
        RoleResolver.classifyEmail('  TELENTLOQRECRUITER@GMAIL.COM '),
        EmailRoleCategory.reservedRecruiter,
      );
      expect(RoleResolver.resolveRole('talentloq.recruiter@gmail.com'), 'recruiter');
      expect(RoleResolver.isReservedRecruiterEmail('talentloq.recruiter@gmail.com'), isTrue);
    });

    test('detects campus student emails', () {
      expect(
        RoleResolver.classifyEmail('22bt0401@gsfcuniversity.ac.in'),
        EmailRoleCategory.studentCampus,
      );
      expect(RoleResolver.isStudentEmail('22bt0401@gsfcuniversity.ac.in'), isTrue);
      expect(RoleResolver.resolveRole('22bt0401@gsfcuniversity.ac.in'), 'student');
    });

    test('detects corporate work email domains as recruiter', () {
      expect(
        RoleResolver.classifyEmail('talent@acme-robotics.com'),
        EmailRoleCategory.corporateRecruiter,
      );
      expect(RoleResolver.resolveRole('talent@acme-robotics.com'), 'recruiter');
    });

    test('treats free-provider emails with safe student default', () {
      for (final free in const [
        'alex@gmail.com',
        'alex@yahoo.com',
        'alex@outlook.com',
        'alex@hotmail.com',
      ]) {
        expect(RoleResolver.classifyEmail(free), EmailRoleCategory.freeProvider);
        expect(RoleResolver.isStudentEmail(free), isFalse);
        expect(RoleResolver.resolveRole(free), 'student');
      }
    });

    test('returns invalid for malformed addresses', () {
      expect(RoleResolver.classifyEmail('not-an-email'), EmailRoleCategory.invalid);
      expect(RoleResolver.resolveRole('not-an-email'), 'student');
    });
  });
}
