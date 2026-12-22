import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:encryption_poc/encryption_poc.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('poc03_enc_');
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('activates SQLite3MultipleCiphers, enforces key, rejects wrong key, and rotates key', () async {
    final dbPath = p.join(tempDir.path, 'encrypted.sqlite');
    final key1 = generate256BitHexKey();
    final key2 = generate256BitHexKey();

    final db = openEncryptedDatabase(path: dbPath, hexKey256: key1);
    final cipherName = db.select('PRAGMA cipher;').first.values.first;
    final mcVersion = db.select('SELECT sqlite_version() AS v;').first['v'];
    // ignore: avoid_print
    print('POC03_CIPHER=$cipherName SQLITE_VERSION=$mcVersion');

    try {
      db.execute(
        'CREATE TABLE secrets(id TEXT PRIMARY KEY, body TEXT NOT NULL);',
      );
      db.execute(
        "INSERT INTO secrets(id, body) VALUES ('s1', 'Private journal entry');",
      );
    } finally {
      db.close();
    }

    // Verify raw file on disk is NOT plaintext SQLite header ("SQLite format 3").
    final rawHeader = await File(dbPath).openRead(0, 16).first;
    expect(
      utf8.decode(rawHeader, allowMalformed: true),
      isNot(startsWith('SQLite format 3')),
    );

    // Wrong key must fail when querying.
    final wrongKey = generate256BitHexKey();
    final wrongDb = openEncryptedDatabase(path: dbPath, hexKey256: wrongKey);
    expect(
      () => wrongDb.select('SELECT * FROM secrets;'),
      throwsA(isA<SqliteException>()),
    );
    wrongDb.close();

    // Right key succeeds, then rotate key with PRAGMA rekey.
    final rightDb = openEncryptedDatabase(path: dbPath, hexKey256: key1);
    expect(
      rightDb.select('SELECT body FROM secrets;').single['body'],
      'Private journal entry',
    );
    rotateDatabaseKey(db: rightDb, newHexKey256: key2);
    rightDb.close();

    // Old key must now fail.
    final oldKeyDb = openEncryptedDatabase(path: dbPath, hexKey256: key1);
    expect(
      () => oldKeyDb.select('SELECT * FROM secrets;'),
      throwsA(isA<SqliteException>()),
    );
    oldKeyDb.close();

    // New key succeeds.
    final rotatedDb = openEncryptedDatabase(path: dbPath, hexKey256: key2);
    expect(
      rotatedDb.select('SELECT body FROM secrets;').single['body'],
      'Private journal entry',
    );
    rotatedDb.close();
  });

  test(
    'encrypts and verifies backup with PBKDF2-HMAC-SHA256 + AES-256-GCM',
    () async {
      final service = EncryptedBackupService();
      final payload = Uint8List.fromList(
        utf8.encode('{"notes":[{"id":"1","text":"secret"}]}'),
      );

      final envelope = await service.encryptBackup(
        plaintextBytes: payload,
        passphrase: 'correct-horse-battery-staple',
      );

      final decrypted = await service.decryptBackup(
        envelope: envelope,
        passphrase: 'correct-horse-battery-staple',
      );
      expect(decrypted, payload);

      // Wrong passphrase must fail authentication.
      await expectLater(
        () => service.decryptBackup(
          envelope: envelope,
          passphrase: 'wrong-passphrase',
        ),
        throwsException,
      );

      // Tampered ciphertext must fail authentication.
      final tampered = Map<String, Object?>.of(envelope);
      final rawCt = base64Decode(tampered['ciphertextB64']! as String);
      rawCt[0] ^= 0xff;
      tampered['ciphertextB64'] = base64Encode(rawCt);

      await expectLater(
        () => service.decryptBackup(
          envelope: tampered,
          passphrase: 'correct-horse-battery-staple',
        ),
        throwsException,
      );
    },
  );
}
