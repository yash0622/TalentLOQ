import '../config/auth_domain_config.dart';

/// Email-based role classification returned by [RoleResolver].
enum EmailRoleCategory {
  reservedRecruiter,
  studentCampus,
  corporateRecruiter,
  freeProvider,
  invalid,
}

/// Single source of truth for resolving user role hints from email without manual UI selectors.
/// Note: The backend enforces authoritative role determination and stores the canonical role in JWT/DB.
class RoleResolver {
  RoleResolver._();

  static String normalizeEmail(String email) => email.trim().toLowerCase();

  static String? extractDomain(String email) {
    final clean = normalizeEmail(email);
    final atIndex = clean.lastIndexOf('@');
    if (atIndex <= 0 || atIndex == clean.length - 1) return null;
    final domain = clean.substring(atIndex + 1);
    if (!domain.contains('.')) return null;
    return domain;
  }

  static EmailRoleCategory classifyEmail(String email) {
    final clean = normalizeEmail(email);
    final domain = extractDomain(clean);
    if (domain == null) return EmailRoleCategory.invalid;

    if (AuthDomainConfig.reservedRecruiterEmails.contains(clean)) {
      return EmailRoleCategory.reservedRecruiter;
    }

    if (isStudentEmail(clean)) {
      return EmailRoleCategory.studentCampus;
    }

    if (AuthDomainConfig.freeEmailDomains.contains(domain)) {
      return EmailRoleCategory.freeProvider;
    }

    return EmailRoleCategory.corporateRecruiter;
  }

  static bool isReservedRecruiterEmail(String email) =>
      AuthDomainConfig.reservedRecruiterEmails.contains(normalizeEmail(email));

  static bool isStudentEmail(String email) {
    final clean = normalizeEmail(email);
    final domain = extractDomain(clean);
    if (domain == null) return false;
    for (final studentDomain in AuthDomainConfig.studentDomains) {
      if (domain == studentDomain || domain.endsWith('.$studentDomain')) {
        return true;
      }
    }
    for (final kw in AuthDomainConfig.studentDomainKeywords) {
      if (domain.contains(kw)) return true;
    }
    return false;
  }

  /// Resolves `'recruiter'` for authorized original recruiter emails or corporate work domains,
  /// and defaults to `'student'` for campus and free-provider emails (matching backend default).
  static String resolveRole(String email) {
    switch (classifyEmail(email)) {
      case EmailRoleCategory.reservedRecruiter:
      case EmailRoleCategory.corporateRecruiter:
        return 'recruiter';
      case EmailRoleCategory.studentCampus:
      case EmailRoleCategory.freeProvider:
      case EmailRoleCategory.invalid:
        return 'student';
    }
  }
}
