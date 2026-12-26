import 'package:activity_learning_tracker/core/errors/domain_errors.dart';

/// Shared pure-Dart validation helpers for identifiers, text, and attachments.
abstract final class InputValidators {
  static const int maxAttachmentBytes =
      25 * 1024 * 1024; // Aligned with 64 MiB base64 backup cap

  static String requireNonEmpty(
    String value, {
    required String field,
    int maxLength = 500,
  }) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw ValidationException('$field must not be empty.', field: field);
    }
    if (trimmed.length > maxLength) {
      throw ValidationException(
        '$field exceeds maximum length of $maxLength.',
        field: field,
      );
    }
    return trimmed;
  }

  static void requireUuid(String id, {String field = 'id'}) {
    final trimmed = id.trim();
    if (trimmed.isEmpty || trimmed.length > 64) {
      throw ValidationException('Invalid identifier for $field.', field: field);
    }
  }

  /// Validates an internal relative attachment path against traversal or control chars.
  static String validateSafeRelativeStoragePath(String relativePath) {
    final normalized = relativePath.replaceAll('\\', '/').trim();
    if (normalized.isEmpty ||
        normalized.startsWith('/') ||
        RegExp(r'^[a-zA-Z]:').hasMatch(normalized) ||
        normalized.contains('..') ||
        normalized.contains('\u0000')) {
      throw const SecurityValidationException(
        'Attachment storage path failed traversal/safety validation.',
      );
    }
    return normalized;
  }

  static const Set<String> blockedExecutableExtensions = <String>{
    '.exe',
    '.dll',
    '.bat',
    '.cmd',
    '.ps1',
    '.psm1',
    '.vbs',
    '.vbe',
    '.js',
    '.jse',
    '.msi',
    '.msp',
    '.scr',
    '.hta',
    '.com',
    '.pif',
    '.lnk',
    '.sh',
    '.jar',
  };

  /// Validates an untrusted attachment's filename extension and binary header
  /// magic bytes against executable payloads before writing to storage.
  static void validateAttachmentUpload({
    required String fileName,
    required List<int> bytes,
    int maxBytes = maxAttachmentBytes,
  }) {
    final lower = fileName.trim().toLowerCase();
    for (final ext in blockedExecutableExtensions) {
      if (lower.endsWith(ext)) {
        throw SecurityValidationException(
          'Executable or script attachment type "$ext" is blocked for safety.',
        );
      }
    }
    if (bytes.length > maxBytes) {
      throw SecurityValidationException(
        'Attachment exceeds ${maxBytes ~/ (1024 * 1024)} MiB size limit.',
      );
    }
    // Reject disguised PE/MZ (Windows EXE/DLL), ELF, or Mach-O binaries.
    if (bytes.length >= 2 && bytes[0] == 0x4D && bytes[1] == 0x5A) {
      throw const SecurityValidationException(
        'Executable PE/MZ binary headers are blocked for safety.',
      );
    }
    if (bytes.length >= 4 &&
        bytes[0] == 0x7F &&
        bytes[1] == 0x45 &&
        bytes[2] == 0x4C &&
        bytes[3] == 0x46) {
      throw const SecurityValidationException(
        'Executable ELF binary headers are blocked for safety.',
      );
    }
    if (bytes.length >= 4 &&
        ((bytes[0] == 0xCF &&
                bytes[1] == 0xFA &&
                bytes[2] == 0xED &&
                bytes[3] == 0xFE) ||
            (bytes[0] == 0xFE &&
                bytes[1] == 0xED &&
                bytes[2] == 0xFA &&
                bytes[3] == 0xCE))) {
      throw const SecurityValidationException(
        'Executable Mach-O binary headers are blocked for safety.',
      );
    }
  }

  /// Validates attachment size and SHA-256 hex format before persisting metadata.
  static void validateAttachmentMetadata({
    required String fileName,
    required String mimeType,
    required int sizeBytes,
    required String sha256Hex,
    required String relativeStoragePath,
  }) {
    requireNonEmpty(fileName, field: 'fileName', maxLength: 255);
    requireNonEmpty(mimeType, field: 'mimeType', maxLength: 120);
    if (sizeBytes < 0 || sizeBytes > maxAttachmentBytes) {
      throw const SecurityValidationException(
        'Attachment size is outside allowed bounds.',
      );
    }
    if (!RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(sha256Hex)) {
      throw const SecurityValidationException(
        'Attachment SHA-256 digest must be 64 hex characters.',
      );
    }
    validateSafeRelativeStoragePath(relativeStoragePath);
  }

  /// Validates resource URLs or local references against unsafe schemes and traversal.
  static String validateResourceLocation(
    String raw, {
    required bool requireHttpUrl,
    String field = 'resource.urlOrPath',
  }) {
    final trimmed = requireNonEmpty(raw, field: field);
    if (trimmed.contains('..') || trimmed.contains('\u0000')) {
      throw ValidationException(
        'Resource path cannot contain traversal or control sequences.',
        field: field,
      );
    }
    if (requireHttpUrl) {
      final uri = Uri.tryParse(trimmed);
      if (uri == null ||
          !uri.hasScheme ||
          (uri.scheme != 'https' && uri.scheme != 'http')) {
        throw ValidationException(
          'Web resources must use a valid http:// or https:// URL.',
          field: field,
        );
      }
    }
    return trimmed;
  }
}
