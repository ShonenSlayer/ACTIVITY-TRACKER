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

    // Redact Bearer tokens & key=value / passphrase=... / apiKey=... patterns.
    safe = safe.replaceAll(
      RegExp(r'\bBearer\s+\S+', caseSensitive: false),
      'Bearer <redacted>',
    );
    safe = safe.replaceAllMapped(
      RegExp(
        r'(passphrase|password|hexKey256|apiKey|api_key|secret|token|key)\s*[:=]\s*("[^"]*"|'
        r"'[^']*'"
        r'|\S+)',
        caseSensitive: false,
      ),
      (m) => m.group(2) == '<redacted-hex>'
          ? '${m.group(1)}=<redacted-hex>'
          : '${m.group(1)}=<redacted>',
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
