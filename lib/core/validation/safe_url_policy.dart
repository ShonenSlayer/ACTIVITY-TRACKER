/// Pure-Dart security policy validating external URLs before launching.
final class SafeUrlValidationResult {
  const SafeUrlValidationResult({
    required this.isAllowed,
    this.normalizedUri,
    this.isHighRisk = false,
    this.warningMessage,
    this.rejectionReason,
  });

  final bool isAllowed;
  final Uri? normalizedUri;
  final bool isHighRisk;
  final String? warningMessage;
  final String? rejectionReason;
}

/// Validates external URLs against unsafe schemes, control characters,
/// embedded credentials, and malformed hosts.
abstract final class SafeUrlPolicy {
  static const int maxUrlLength = 2048;

  static const Set<String> _blockedSchemes = <String>{
    'javascript',
    'data',
    'file',
    'vbscript',
    'blob',
    'about',
    'cmd',
    'ms-msdt',
    'shell',
    'content',
  };

  static SafeUrlValidationResult validateExternalUri(
    String raw, {
    bool allowHttp = true,
  }) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return const SafeUrlValidationResult(
        isAllowed: false,
        rejectionReason: 'URL cannot be empty.',
      );
    }
    if (trimmed.length > maxUrlLength) {
      return const SafeUrlValidationResult(
        isAllowed: false,
        rejectionReason: 'URL exceeds maximum length of 2048 characters.',
      );
    }
    for (final code in trimmed.codeUnits) {
      if (code < 0x20 || code == 0x7F) {
        return const SafeUrlValidationResult(
          isAllowed: false,
          rejectionReason: 'URL contains unsafe control characters.',
        );
      }
    }
    if (trimmed.contains(' ') ||
        trimmed.contains('\n') ||
        trimmed.contains('\r')) {
      return const SafeUrlValidationResult(
        isAllowed: false,
        rejectionReason: 'URL cannot contain spaces or line breaks.',
      );
    }

    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme) {
      return const SafeUrlValidationResult(
        isAllowed: false,
        rejectionReason:
            'URL must include an explicit https:// or http:// scheme.',
      );
    }

    final scheme = uri.scheme.toLowerCase();
    if (_blockedSchemes.contains(scheme) ||
        (scheme != 'https' && scheme != 'http')) {
      return SafeUrlValidationResult(
        isAllowed: false,
        rejectionReason:
            'Unsupported or unsafe URL scheme "$scheme:". Only HTTPS/HTTP links are permitted.',
      );
    }
    if (scheme == 'http' && !allowHttp) {
      return const SafeUrlValidationResult(
        isAllowed: false,
        rejectionReason: 'Unencrypted http:// links are disabled by policy.',
      );
    }
    if (uri.userInfo.isNotEmpty) {
      return const SafeUrlValidationResult(
        isAllowed: false,
        rejectionReason: 'URLs containing embedded username/password credentials are blocked.',
      );
    }
    final host = uri.host.trim();
    if (host.isEmpty || host.contains('..')) {
      return const SafeUrlValidationResult(
        isAllowed: false,
        rejectionReason: 'URL is missing a valid destination host.',
      );
    }

    final warnings = <String>[];
    if (scheme == 'http') {
      warnings.add(
        'Unencrypted HTTP link — traffic between your browser and host is not TLS-encrypted.',
      );
    }
    final isIpHost =
        RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(host) || host.contains(':');
    if (isIpHost || host.toLowerCase() == 'localhost') {
      warnings.add(
        'Direct IP / local host address ($host) — verify you trust this local target.',
      );
    }
    if (uri.hasPort && uri.port != 443 && uri.port != 80) {
      warnings.add('Non-standard port :${uri.port} detected.');
    }

    return SafeUrlValidationResult(
      isAllowed: true,
      normalizedUri: uri,
      isHighRisk: warnings.isNotEmpty,
      warningMessage: warnings.isEmpty ? null : warnings.join(' '),
    );
  }

  /// Redacts query strings & fragments when showing logs cleanly.
  static String redactForLog(Uri uri) => Uri(
    scheme: uri.scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: uri.path,
  ).toString();
}
