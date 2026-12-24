import 'dart:typed_data';

/// Thrown when OS-protected key wrapping or unwrapping fails.
final class OsKeyProtectionException implements Exception {
  const OsKeyProtectionException(this.message);

  final String message;

  @override
  String toString() => 'OsKeyProtectionException: $message';
}

/// Platform interface for OS-backed key protection (DPAPI on Windows).
abstract interface class OsKeyProtector {
  bool get isSupported;
  String get providerName;

  Uint8List protect(Uint8List plainBytes);
  Uint8List unprotect(Uint8List protectedBlob);
}

OsKeyProtector createOsKeyProtector() => const _StubOsKeyProtector();

final class _StubOsKeyProtector implements OsKeyProtector {
  const _StubOsKeyProtector();

  @override
  bool get isSupported => false;

  @override
  String get providerName => 'unsupported';

  @override
  Uint8List protect(Uint8List plainBytes) =>
      throw const OsKeyProtectionException(
        'OS key protection is not supported on this platform.',
      );

  @override
  Uint8List unprotect(Uint8List protectedBlob) =>
      throw const OsKeyProtectionException(
        'OS key protection is not supported on this platform.',
      );
}
