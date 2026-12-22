import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' hide Hmac;
import 'package:cryptography/cryptography.dart';

/// Authenticated backup envelope error surfaced without leaking secrets or
/// private plaintext contents.
class BackupCryptoException implements Exception {
  const BackupCryptoException(
    this.message, {
    this.isAuthenticationFailure = false,
  });

  final String message;
  final bool isAuthenticationFailure;

  @override
  String toString() => 'BackupCryptoException: $message';
}

/// Pure-Dart authenticated encryption codec matching the Phase 01 verified
/// cryptography specification (`PBKDF2-HMAC-SHA256`, 210,000 iterations,
/// 256-bit key, `AES-256-GCM`, 16-byte random salt, 12-byte random nonce).
///
/// Never stores plaintext passwords or derived keys in the envelope, and never
/// falls back silently to plaintext when encryption or decryption fails.
class BackupCryptoCodec {
  BackupCryptoCodec({Random? random}) : _random = random ?? Random.secure();

  static const String envelopeFormat = 'alt-backup-enc-v1';
  static const String kdfName = 'PBKDF2-HMAC-SHA256';
  static const String aeadName = 'AES-256-GCM';
  static const int kdfIterations = 210000;
  static const int keyBits = 256;
  static const int saltLengthBytes = 16;
  static const int nonceLengthBytes = 12;
  static const int minPassphraseLength = 8;

  final Random _random;
  final AesGcm _aesGcm = AesGcm.with256bits();

  /// Returns `true` when [rawText] parses as an encrypted backup envelope.
  static bool isEncryptedEnvelope(String rawText) {
    final trimmed = rawText.trimLeft();
    if (!trimmed.startsWith('{')) {
      return false;
    }
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is! Map<String, dynamic>) {
        return false;
      }
      return decoded['format'] == envelopeFormat ||
          decoded.containsKey('ciphertextB64') && decoded.containsKey('aead');
    } catch (_) {
      return false;
    }
  }

  /// Encrypts UTF-8 [plaintext] into an authenticated JSON envelope string
  /// using [passphrase]. Throws [BackupCryptoException] on invalid inputs.
  Future<String> encryptUtf8(
    String plaintext, {
    required String passphrase,
  }) async {
    if (passphrase.length < minPassphraseLength) {
      throw const BackupCryptoException(
        'Backup password must be at least 8 characters long.',
      );
    }

    final salt = _randomBytes(saltLengthBytes);
    final nonce = _randomBytes(nonceLengthBytes);
    final plainBytes = Uint8List.fromList(utf8.encode(plaintext));
    final plaintextSha256 = sha256.convert(plainBytes).toString();

    final secretKey = await _deriveKey(
      passphrase: passphrase,
      salt: salt,
      iterations: kdfIterations,
    );

    final secretBox = await _aesGcm.encrypt(
      plainBytes,
      secretKey: secretKey,
      nonce: nonce,
    );

    final envelope = <String, dynamic>{
      'format': envelopeFormat,
      'kdf': kdfName,
      'iterations': kdfIterations,
      'keyBits': keyBits,
      'aead': aeadName,
      'saltB64': base64Encode(salt),
      'nonceB64': base64Encode(secretBox.nonce),
      'macB64': base64Encode(secretBox.mac.bytes),
      'ciphertextB64': base64Encode(secretBox.cipherText),
      'plaintextSha256': plaintextSha256,
    };
    return jsonEncode(envelope);
  }

  /// Decrypts an authenticated JSON [envelopeJson] string with [passphrase]
  /// and verifies both the AES-GCM authentication tag and `plaintextSha256`.
  Future<String> decryptUtf8(
    String envelopeJson, {
    required String passphrase,
  }) async {
    if (passphrase.isEmpty) {
      throw const BackupCryptoException(
        'A backup password is required to unlock this encrypted backup.',
        isAuthenticationFailure: true,
      );
    }

    final dynamic decoded;
    try {
      decoded = jsonDecode(envelopeJson);
    } catch (_) {
      throw const BackupCryptoException(
        'Encrypted backup file is truncated or invalid JSON.',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const BackupCryptoException(
        'Encrypted backup envelope has an invalid top-level structure.',
      );
    }

    final format = decoded['format'] as String?;
    final kdf = decoded['kdf'] as String?;
    final aead = decoded['aead'] as String?;
    final iterations = (decoded['iterations'] as num?)?.toInt();
    final keyBitsValue = (decoded['keyBits'] as num?)?.toInt();

    if (format != envelopeFormat || kdf != kdfName || aead != aeadName) {
      throw const BackupCryptoException(
        'Unsupported or corrupted encrypted backup metadata.',
      );
    }
    if (iterations == null || iterations < kdfIterations) {
      throw const BackupCryptoException(
        'Encrypted backup KDF iteration count is invalid or weakened.',
      );
    }
    if (keyBitsValue != null && keyBitsValue != keyBits) {
      throw const BackupCryptoException(
        'Encrypted backup key length metadata is unsupported.',
      );
    }

    final salt = _decodeBase64Field(decoded['saltB64'], 'salt');
    final nonce = _decodeBase64Field(decoded['nonceB64'], 'nonce');
    final macBytes = _decodeBase64Field(decoded['macB64'], 'mac');
    final ciphertext = _decodeBase64Field(
      decoded['ciphertextB64'],
      'ciphertext',
    );
    final expectedSha = decoded['plaintextSha256'] as String?;

    if (salt.length != saltLengthBytes ||
        nonce.length != nonceLengthBytes ||
        macBytes.length != 16 ||
        ciphertext.isEmpty ||
        expectedSha == null ||
        expectedSha.length != 64) {
      throw const BackupCryptoException(
        'Encrypted backup metadata fields are incomplete or malformed.',
      );
    }

    final secretKey = await _deriveKey(
      passphrase: passphrase,
      salt: salt,
      iterations: iterations,
    );

    final List<int> clearBytes;
    try {
      clearBytes = await _aesGcm.decrypt(
        SecretBox(ciphertext, nonce: nonce, mac: Mac(macBytes)),
        secretKey: secretKey,
      );
    } catch (_) {
      throw const BackupCryptoException(
        'Decryption failed: wrong backup password or tampered/corrupted payload.',
        isAuthenticationFailure: true,
      );
    }

    final actualSha = sha256.convert(clearBytes).toString();
    if (actualSha != expectedSha) {
      throw const BackupCryptoException(
        'Decrypted backup failed SHA-256 integrity verification.',
      );
    }

    try {
      return utf8.decode(clearBytes);
    } catch (_) {
      throw const BackupCryptoException(
        'Decrypted backup payload is not valid UTF-8.',
      );
    }
  }

  Future<SecretKey> _deriveKey({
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

  Uint8List _decodeBase64Field(Object? raw, String fieldName) {
    if (raw is! String || raw.isEmpty) {
      throw BackupCryptoException(
        'Encrypted backup is missing required cryptographic field "$fieldName".',
      );
    }
    try {
      return Uint8List.fromList(base64Decode(raw));
    } catch (_) {
      throw BackupCryptoException(
        'Encrypted backup contains malformed base64 data for "$fieldName".',
      );
    }
  }

  Uint8List _randomBytes(int length) {
    return Uint8List.fromList(
      List<int>.generate(length, (_) => _random.nextInt(256)),
    );
  }
}
