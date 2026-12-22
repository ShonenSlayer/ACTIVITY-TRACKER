import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto_pkg;
import 'package:cryptography/cryptography.dart';
import 'package:sqlite3/sqlite3.dart';

/// Generates a random 256-bit key as lowercase hex (64 chars).
String generate256BitHexKey() {
  final rng = Random.secure();
  final bytes = List<int>.generate(32, (_) => rng.nextInt(256));
  return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}

/// Opens a native SQLite3MultipleCiphers database and verifies encryption is active.
Database openEncryptedDatabase({
  required String path,
  required String hexKey256,
}) {
  if (!RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(hexKey256)) {
    throw ArgumentError('Key must be a 64-char hex string.');
  }

  final db = sqlite3.open(path);
  try {
    // Verify we loaded SQLite3MultipleCiphers (`PRAGMA cipher` non-empty) rather than
    // silently falling back to unencrypted OS SQLite.
    final cipherRows = db.select('PRAGMA cipher;');
    if (cipherRows.isEmpty ||
        (cipherRows.first.values.first?.toString().isEmpty ?? true)) {
      throw StateError(
        'SQLite3MultipleCiphers is not active (PRAGMA cipher empty).',
      );
    }

    // Use raw key hex literal ("x'...'") to bypass KDF overhead for 256-bit OS-stored keys.
    db.execute('PRAGMA key = "x\'$hexKey256\'";');
    db.execute('PRAGMA foreign_keys = ON;');
    return db;
  } catch (_) {
    db.close();
    rethrow;
  }
}

/// Rotates an open encrypted database to a new 256-bit hex key.
void rotateDatabaseKey({required Database db, required String newHexKey256}) {
  if (!RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(newHexKey256)) {
    throw ArgumentError('Key must be a 64-char hex string.');
  }
  db.execute('PRAGMA rekey = "x\'$newHexKey256\'";');
}

/// Encrypted backup envelope using PBKDF2-HMAC-SHA256 + AES-256-GCM + SHA-256 plaintext hash.
final class EncryptedBackupService {
  static const int kdfIterations = 210000;
  static final AesGcm _aead = AesGcm.with256bits();
  static final Pbkdf2 _kdf = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: kdfIterations,
    bits: 256,
  );

  Future<Map<String, Object?>> encryptBackup({
    required Uint8List plaintextBytes,
    required String passphrase,
  }) async {
    final rng = Random.secure();
    final salt = Uint8List.fromList(
      List<int>.generate(16, (_) => rng.nextInt(256)),
    );
    final nonce = Uint8List.fromList(
      List<int>.generate(12, (_) => rng.nextInt(256)),
    );

    final key = await _kdf.deriveKeyFromPassword(
      password: passphrase,
      nonce: salt,
    );
    final secretBox = await _aead.encrypt(
      plaintextBytes,
      secretKey: key,
      nonce: nonce,
    );

    final plaintextSha256 = crypto_pkg.sha256
        .convert(plaintextBytes)
        .toString();
    return {
      'format': 'alt-backup-enc-v1',
      'kdf': 'PBKDF2-HMAC-SHA256',
      'iterations': kdfIterations,
      'aead': 'AES-256-GCM',
      'saltB64': base64Encode(salt),
      'nonceB64': base64Encode(secretBox.nonce),
      'macB64': base64Encode(secretBox.mac.bytes),
      'ciphertextB64': base64Encode(secretBox.cipherText),
      'plaintextSha256': plaintextSha256,
    };
  }

  Future<Uint8List> decryptBackup({
    required Map<String, Object?> envelope,
    required String passphrase,
  }) async {
    final salt = base64Decode(envelope['saltB64']! as String);
    final nonce = base64Decode(envelope['nonceB64']! as String);
    final macBytes = base64Decode(envelope['macB64']! as String);
    final cipherText = base64Decode(envelope['ciphertextB64']! as String);
    final expectedHash = envelope['plaintextSha256']! as String;

    final key = await _kdf.deriveKeyFromPassword(
      password: passphrase,
      nonce: salt,
    );

    final box = SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes));
    final clear = Uint8List.fromList(await _aead.decrypt(box, secretKey: key));
    final actualHash = crypto_pkg.sha256.convert(clear).toString();
    if (actualHash != expectedHash) {
      throw StateError(
        'Decrypted backup failed SHA-256 manifest verification.',
      );
    }
    return clear;
  }
}
