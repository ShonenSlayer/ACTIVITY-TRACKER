import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' hide Hmac;
import 'package:cryptography/cryptography.dart';

/// How the native SQLite3MultipleCiphers data encryption key (DEK) is protected.
enum DbProtectionMode {
  osProtected('os_protected', 'OS-Protected Keychain (Automatic Unlock)'),
  passphrase('passphrase', 'Passphrase-Protected Lock'),
  legacyUnencrypted('legacy_unencrypted', 'Unencrypted Legacy Database');

  const DbProtectionMode(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static DbProtectionMode? tryParse(String? raw) {
    for (final v in values) {
      if (v.wireValue == raw) return v;
    }
    return null;
  }
}

/// Persisted sidecar key-protection metadata (`<db>.keymeta.json`).
///
/// Stores ONLY ciphertext-wrapped DEKs or KDF salts and key-check digests —
/// NEVER raw encryption keys or user passphrases.
final class DbKeyMetadata {
  const DbKeyMetadata({
    required this.format,
    required this.keyId,
    required this.mode,
    required this.cipher,
    required this.keyBits,
    required this.wrappedDekB64,
    required this.keyCheckSha256,
    required this.createdAtUtcMs,
    required this.updatedAtUtcMs,
    this.kdf,
    this.iterations,
    this.saltB64,
    this.nonceB64,
    this.macB64,
    this.osProvider,
  });

  static const String currentFormat = 'alt-db-key/v1';

  final String format;
  final String keyId;
  final DbProtectionMode mode;
  final String cipher;
  final int keyBits;
  final String wrappedDekB64;
  final String keyCheckSha256;
  final int createdAtUtcMs;
  final int updatedAtUtcMs;
  final String? kdf;
  final int? iterations;
  final String? saltB64;
  final String? nonceB64;
  final String? macB64;
  final String? osProvider;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'format': format,
    'keyId': keyId,
    'mode': mode.wireValue,
    'cipher': cipher,
    'keyBits': keyBits,
    'wrappedDekB64': wrappedDekB64,
    'keyCheckSha256': keyCheckSha256,
    'createdAtUtcMs': createdAtUtcMs,
    'updatedAtUtcMs': updatedAtUtcMs,
    if (kdf != null) 'kdf': kdf,
    if (iterations != null) 'iterations': iterations,
    if (saltB64 != null) 'saltB64': saltB64,
    if (nonceB64 != null) 'nonceB64': nonceB64,
    if (macB64 != null) 'macB64': macB64,
    if (osProvider != null) 'osProvider': osProvider,
  };

  factory DbKeyMetadata.fromJson(Map<String, dynamic> json) {
    final format = json['format'];
    final keyId = json['keyId'];
    final mode = DbProtectionMode.tryParse(json['mode'] as String?);
    final cipher = json['cipher'];
    final keyBits = (json['keyBits'] as num?)?.toInt();
    final wrappedDekB64 = json['wrappedDekB64'];
    final keyCheckSha256 = json['keyCheckSha256'];
    final createdAtUtcMs = (json['createdAtUtcMs'] as num?)?.toInt();
    final updatedAtUtcMs = (json['updatedAtUtcMs'] as num?)?.toInt();

    if (format != currentFormat ||
        keyId is! String ||
        keyId.isEmpty ||
        mode == null ||
        mode == DbProtectionMode.legacyUnencrypted ||
        cipher is! String ||
        cipher.isEmpty ||
        keyBits != 256 ||
        wrappedDekB64 is! String ||
        wrappedDekB64.isEmpty ||
        keyCheckSha256 is! String ||
        keyCheckSha256.length != 64 ||
        createdAtUtcMs == null ||
        updatedAtUtcMs == null) {
      throw const DbKeyCodecException(
        'Database key metadata is malformed or uses an unsupported version.',
      );
    }

    return DbKeyMetadata(
      format: format as String,
      keyId: keyId,
      mode: mode,
      cipher: cipher,
      keyBits: keyBits!,
      wrappedDekB64: wrappedDekB64,
      keyCheckSha256: keyCheckSha256,
      createdAtUtcMs: createdAtUtcMs,
      updatedAtUtcMs: updatedAtUtcMs,
      kdf: json['kdf'] as String?,
      iterations: (json['iterations'] as num?)?.toInt(),
      saltB64: json['saltB64'] as String?,
      nonceB64: json['nonceB64'] as String?,
      macB64: json['macB64'] as String?,
      osProvider: json['osProvider'] as String?,
    );
  }
}

/// Thrown when key derivation, wrapping, unwrapping, or metadata validation fails.
final class DbKeyCodecException implements Exception {
  const DbKeyCodecException(
    this.message, {
    this.isAuthenticationFailure = false,
  });

  final String message;
  final bool isAuthenticationFailure;

  @override
  String toString() => 'DbKeyCodecException: $message';
}

/// Pure-Dart cryptographic helper managing random 256-bit DEK generation,
/// `PBKDF2-HMAC-SHA256` (`210,000` rounds) + `AES-256-GCM` passphrase wrapping,
/// and non-reversible key-check digests.
final class DbKeyEnvelopeCodec {
  DbKeyEnvelopeCodec({Random? random}) : _random = random ?? Random.secure();

  static const String kdfName = 'PBKDF2-HMAC-SHA256';
  static const int kdfIterations = 210000;
  static const int keyBits = 256;
  static const int keyBytes = 32;
  static const int saltBytes = 32;
  static const int nonceBytes = 12;
  static const int minPassphraseLength = 8;

  final Random _random;
  final AesGcm _aesGcm = AesGcm.with256bits();

  Uint8List generateRandomDekBytes() => Uint8List.fromList(
    List<int>.generate(keyBytes, (_) => _random.nextInt(256)),
  );

  static String encodeHex(Uint8List bytes) {
    final sb = StringBuffer();
    for (final b in bytes) {
      sb.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return sb.toString();
  }

  static Uint8List decodeHexKey256(String hexKey256) {
    final clean = hexKey256.trim().toLowerCase();
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(clean)) {
      throw const DbKeyCodecException(
        'Recovery key must be exactly 64 hexadecimal characters.',
      );
    }
    final out = Uint8List(keyBytes);
    for (var i = 0; i < keyBytes; i++) {
      out[i] = int.parse(clean.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return out;
  }

  static String computeKeyCheckSha256(Uint8List dekBytes) {
    if (dekBytes.length != keyBytes) {
      throw const DbKeyCodecException('Database key must be exactly 32 bytes.');
    }
    final hex = encodeHex(dekBytes);
    return sha256.convert(utf8.encode('alt-db-key-check-v1:$hex')).toString();
  }

  static void verifyKeyMatchesMetadata(
    Uint8List dekBytes,
    DbKeyMetadata metadata,
  ) {
    if (dekBytes.length != keyBytes ||
        computeKeyCheckSha256(dekBytes) != metadata.keyCheckSha256) {
      throw const DbKeyCodecException(
        'Database key failed cryptographic integrity check.',
        isAuthenticationFailure: true,
      );
    }
  }

  Future<DbKeyMetadata> wrapDekWithPassphrase({
    required Uint8List dekBytes,
    required String passphrase,
    required String keyId,
    required int nowUtcMs,
    int? createdAtUtcMs,
  }) async {
    if (dekBytes.length != keyBytes) {
      throw const DbKeyCodecException('Database key must be 32 bytes.');
    }
    if (passphrase.length < minPassphraseLength) {
      throw const DbKeyCodecException(
        'Database passphrase must be at least 8 characters long.',
      );
    }
    final salt = Uint8List.fromList(
      List<int>.generate(saltBytes, (_) => _random.nextInt(256)),
    );
    final nonce = Uint8List.fromList(
      List<int>.generate(nonceBytes, (_) => _random.nextInt(256)),
    );
    final kek = await _deriveKek(
      passphrase: passphrase,
      salt: salt,
      iterations: kdfIterations,
    );
    final box = await _aesGcm.encrypt(dekBytes, secretKey: kek, nonce: nonce);
    return DbKeyMetadata(
      format: DbKeyMetadata.currentFormat,
      keyId: keyId,
      mode: DbProtectionMode.passphrase,
      cipher: 'sqlite3mc',
      keyBits: keyBits,
      wrappedDekB64: base64Encode(box.cipherText),
      keyCheckSha256: computeKeyCheckSha256(dekBytes),
      createdAtUtcMs: createdAtUtcMs ?? nowUtcMs,
      updatedAtUtcMs: nowUtcMs,
      kdf: kdfName,
      iterations: kdfIterations,
      saltB64: base64Encode(salt),
      nonceB64: base64Encode(box.nonce),
      macB64: base64Encode(box.mac.bytes),
    );
  }

  Future<Uint8List> unwrapDekWithPassphrase({
    required DbKeyMetadata metadata,
    required String passphrase,
  }) async {
    if (metadata.mode != DbProtectionMode.passphrase) {
      throw const DbKeyCodecException(
        'Metadata is not configured for passphrase protection.',
      );
    }
    if (passphrase.isEmpty) {
      throw const DbKeyCodecException(
        'Passphrase is required to unlock this encrypted database.',
        isAuthenticationFailure: true,
      );
    }
    final iterations = metadata.iterations;
    if (metadata.kdf != kdfName ||
        iterations == null ||
        iterations < kdfIterations) {
      throw const DbKeyCodecException(
        'Passphrase key metadata uses invalid or weakened KDF parameters.',
      );
    }
    final salt = _decodeB64(
      metadata.saltB64,
      'saltB64',
      expectedLen: saltBytes,
    );
    final nonce = _decodeB64(
      metadata.nonceB64,
      'nonceB64',
      expectedLen: nonceBytes,
    );
    final macBytes = _decodeB64(metadata.macB64, 'macB64', expectedLen: 16);
    final ciphertext = _decodeB64(metadata.wrappedDekB64, 'wrappedDekB64');

    final kek = await _deriveKek(
      passphrase: passphrase,
      salt: salt,
      iterations: iterations,
    );
    final Uint8List clearDek;
    try {
      clearDek = Uint8List.fromList(
        await _aesGcm.decrypt(
          SecretBox(ciphertext, nonce: nonce, mac: Mac(macBytes)),
          secretKey: kek,
        ),
      );
    } catch (_) {
      throw const DbKeyCodecException(
        'Incorrect database passphrase or corrupted key metadata.',
        isAuthenticationFailure: true,
      );
    }
    verifyKeyMatchesMetadata(clearDek, metadata);
    return clearDek;
  }

  /// Wraps [dekBytes] with a 256-bit OS-vault wrapping key ([vaultKeyBytes])
  /// via AES-256-GCM for platforms backed by `SecureKeyStorageAdapter` (Android/Apple/Linux).
  Future<DbKeyMetadata> wrapDekWithVaultKey({
    required Uint8List dekBytes,
    required Uint8List vaultKeyBytes,
    required String keyId,
    required String osProvider,
    required int nowUtcMs,
    int? createdAtUtcMs,
  }) async {
    if (dekBytes.length != keyBytes || vaultKeyBytes.length != keyBytes) {
      throw const DbKeyCodecException(
        'Both database key and OS vault key must be 32 bytes.',
      );
    }
    final nonce = Uint8List.fromList(
      List<int>.generate(nonceBytes, (_) => _random.nextInt(256)),
    );
    final box = await _aesGcm.encrypt(
      dekBytes,
      secretKey: SecretKey(vaultKeyBytes),
      nonce: nonce,
    );
    return DbKeyMetadata(
      format: DbKeyMetadata.currentFormat,
      keyId: keyId,
      mode: DbProtectionMode.osProtected,
      cipher: 'sqlite3mc',
      keyBits: keyBits,
      wrappedDekB64: base64Encode(box.cipherText),
      keyCheckSha256: computeKeyCheckSha256(dekBytes),
      createdAtUtcMs: createdAtUtcMs ?? nowUtcMs,
      updatedAtUtcMs: nowUtcMs,
      nonceB64: base64Encode(box.nonce),
      macB64: base64Encode(box.mac.bytes),
      osProvider: osProvider,
    );
  }

  /// Unwraps a DEK previously sealed by [wrapDekWithVaultKey].
  Future<Uint8List> unwrapDekWithVaultKey({
    required DbKeyMetadata metadata,
    required Uint8List vaultKeyBytes,
  }) async {
    if (metadata.mode != DbProtectionMode.osProtected ||
        vaultKeyBytes.length != keyBytes) {
      throw const DbKeyCodecException(
        'Invalid OS-vault metadata or wrapping key length.',
        isAuthenticationFailure: true,
      );
    }
    final nonce = _decodeB64(
      metadata.nonceB64,
      'nonceB64',
      expectedLen: nonceBytes,
    );
    final macBytes = _decodeB64(metadata.macB64, 'macB64', expectedLen: 16);
    final ciphertext = _decodeB64(metadata.wrappedDekB64, 'wrappedDekB64');
    final Uint8List clearDek;
    try {
      clearDek = Uint8List.fromList(
        await _aesGcm.decrypt(
          SecretBox(ciphertext, nonce: nonce, mac: Mac(macBytes)),
          secretKey: SecretKey(vaultKeyBytes),
        ),
      );
    } catch (_) {
      throw const DbKeyCodecException(
        'OS vault key failed authentication or corrupted key metadata.',
        isAuthenticationFailure: true,
      );
    }
    verifyKeyMatchesMetadata(clearDek, metadata);
    return clearDek;
  }

  Future<SecretKey> _deriveKek({
    required String passphrase,
    required List<int> salt,
    required int iterations,
  }) {
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: keyBits,
    );
    return pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(passphrase)),
      nonce: salt,
    );
  }

  Uint8List _decodeB64(String? raw, String field, {int? expectedLen}) {
    if (raw == null || raw.isEmpty) {
      throw DbKeyCodecException(
        'Key metadata missing required field "$field".',
      );
    }
    try {
      final bytes = Uint8List.fromList(base64Decode(raw));
      if (expectedLen != null && bytes.length != expectedLen) {
        throw DbKeyCodecException(
          'Key metadata field "$field" has invalid length.',
        );
      }
      return bytes;
    } catch (e) {
      if (e is DbKeyCodecException) rethrow;
      throw DbKeyCodecException(
        'Key metadata field "$field" contains malformed base64 data.',
      );
    }
  }
}
