/// Centralized domain & reserved original recruiter email configuration.
class AuthDomainConfig {
  AuthDomainConfig._();

  static const String _envRecruiterEmail =
      String.fromEnvironment('RECRUITER_EMAIL');

  /// Official university campus domains assigned the `student` role.
  static const List<String> studentDomains = <String>[
    'gsfcuniversity.ac.in',
  ];

  /// Substring token matching legacy campus subdomain variants.
  static const List<String> studentDomainKeywords = <String>[
    'gsfcuniversity',
  ];

  /// Original authorized recruiter email IDs recognized automatically without manual role UI.
  static Set<String> get reservedRecruiterEmails {
    final emails = <String>{
      'talentloq.recruiter@gmail.com',
      'telentloqrecruiter@gmail.com',
    };
    final configured = _envRecruiterEmail.trim().toLowerCase();
    if (configured.isNotEmpty) {
      emails.add(configured);
    }
    return emails;
  }

  /// Free consumer email providers that must not be treated as corporate recruiter domains.
  static const Set<String> freeEmailDomains = <String>{
    'gmail.com',
    'yahoo.com',
    'yahoo.co.in',
    'outlook.com',
    'hotmail.com',
    'live.com',
    'icloud.com',
    'me.com',
    'proton.me',
    'protonmail.com',
    'aol.com',
  };
}
