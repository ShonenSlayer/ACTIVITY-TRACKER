/// Centralized pure-Dart redactor ensuring OS user home paths, encryption
/// passphrases, raw 256-bit keys, and verbose stack internals never leak into
/// UI status banners, logs, or persisted failure diagnostics.
abstract final class SensitiveDataRedactor {
  static String redactText(String input, {int maxLength = 220}) {
    var safe = input.replaceAll('\u0000', '').trim();
    if (safe.isEmpty) {
      return 'An unexpected local error occurred.';
    }

    // Redact Windows/macOS/Linux user directory prefixes.
    safe = safe.replaceAll(
      RegExp(r'[A-Za-z]:\\Users\\[^\\/:*?"<>|\r\n]+', caseSensitive: false),
      '<local-user>',
    );
    safe = safe.replaceAll(RegExp(r'/(Users|home)/[^/\s]+'), '/<local-user>');

    // Redact 64-hex raw database keys or secret tokens.
    safe = safe.replaceAll(RegExp(r'\b[0-9a-fA-F]{64}\b'), '<redacted-hex>');

    // Redact key=value / passphrase=... / key:... patterns.
    safe = safe.replaceAllMapped(
      RegExp(
        r'(passphrase|password|hexKey256|secret|token)\s*[:=]\s*\S+',
        caseSensitive: false,
      ),
      (m) => '${m.group(1)}=<redacted>',
    );

    if (safe.length > maxLength) {
      safe = '${safe.substring(0, maxLength)}...';
    }
    return safe;
  }

  static String redactError(Object error) {
    return redactText(error.toString());
  }
}
