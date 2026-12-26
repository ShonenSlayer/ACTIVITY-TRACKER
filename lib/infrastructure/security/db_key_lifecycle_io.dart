import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/security/sensitive_data_redactor.dart';
import 'package:activity_learning_tracker/domain/services/db_key_envelope_codec.dart';
import 'package:activity_learning_tracker/infrastructure/database/connection/db_connection_native.dart';
import 'package:activity_learning_tracker/infrastructure/security/flutter_secure_storage_adapter.dart';
import 'package:activity_learning_tracker/infrastructure/security/os_key_protector.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

import 'db_key_lifecycle_stub.dart';
export 'db_key_lifecycle_stub.dart';

/// Native `sqlite3mc` key lifecycle manager enforcing:
/// - Zero hardcoded keys and zero plaintext key/passphrase storage.
/// - Automatic OS-protected key generation & unwrapping (Windows DPAPI) where available.
/// - PBKDF2-HMAC-SHA256 + AES-256-GCM passphrase fallback and explicit lock support.
/// - Legacy unencrypted DB detection without silent data loss or silent plaintext fallback.
/// - Atomic staged plaintext -> encrypted DB upgrade preserving pre-change recovery files.
final class NativeDbKeyLifecycleManager implements DbKeyLifecycleManager {
  NativeDbKeyLifecycleManager({
    OsKeyProtector? osProtector,
    SecureKeyStorageAdapter? secureVault,
    DbKeyEnvelopeCodec? codec,
    IdGenerator? ids,
  }) : _osProtector = osProtector ?? createOsKeyProtector(),
       _secureVault =
           secureVault ??
           (osProtector != null
               ? const UnavailableSecureKeyStorageAdapter()
               : PluginSecureKeyStorageAdapter()),
       _codec = codec ?? DbKeyEnvelopeCodec(),
       _ids = ids ?? const UuidV4Generator();

  static const String _vaultSecretPrefix = 'alt_db_vault_key_';

  final OsKeyProtector _osProtector;
  final SecureKeyStorageAdapter _secureVault;
  final DbKeyEnvelopeCodec _codec;
  final IdGenerator _ids;

  @override
  bool get isPlatformSupported => true;

  @override
  bool get isOsProtectorSupported =>
      _osProtector.isSupported || _secureVault.isHardwareOrOsKeystore;

  Future<bool> _isOsProtectionAvailable() async =>
      _osProtector.isSupported || await _secureVault.isAvailable();

  Future<DbKeyMetadata> _wrapOsProtectedMetadata({
    required Uint8List dek,
    required String keyId,
    required int nowUtcMs,
    int? createdAtUtcMs,
  }) async {
    if (_osProtector.isSupported) {
      final wrapped = _osProtector.protect(dek);
      return DbKeyMetadata(
        format: DbKeyMetadata.currentFormat,
        keyId: keyId,
        mode: DbProtectionMode.osProtected,
        cipher: 'sqlite3mc',
        keyBits: DbKeyEnvelopeCodec.keyBits,
        wrappedDekB64: base64Encode(wrapped),
        keyCheckSha256: DbKeyEnvelopeCodec.computeKeyCheckSha256(dek),
        createdAtUtcMs: createdAtUtcMs ?? nowUtcMs,
        updatedAtUtcMs: nowUtcMs,
        osProvider: _osProtector.providerName,
      );
    }
    if (await _secureVault.isAvailable()) {
      final vaultKey = _codec.generateRandomDekBytes();
      await _secureVault.writeSecret(
        '$_vaultSecretPrefix$keyId',
        base64Encode(vaultKey),
      );
      return _codec.wrapDekWithVaultKey(
        dekBytes: dek,
        vaultKeyBytes: vaultKey,
        keyId: keyId,
        osProvider: _secureVault.storageBackendName,
        nowUtcMs: nowUtcMs,
        createdAtUtcMs: createdAtUtcMs,
      );
    }
    throw const PersistenceFailureException(
      'OS-protected key storage is unavailable on this platform.',
    );
  }

  Future<Uint8List> _unwrapOsProtectedDek(DbKeyMetadata meta) async {
    final isVaultMetadata =
        meta.osProvider == _secureVault.storageBackendName ||
        (!_osProtector.isSupported &&
            meta.nonceB64 != null &&
            meta.macB64 != null);
    if (isVaultMetadata) {
      if (!await _secureVault.isAvailable()) {
        throw DbKeyCodecException(
          'OS secure keystore (${meta.osProvider ?? _secureVault.storageBackendName}) is unavailable.',
          isAuthenticationFailure: true,
        );
      }
      final b64 = await _secureVault.readSecret(
        '$_vaultSecretPrefix${meta.keyId}',
      );
      if (b64 == null || b64.isEmpty) {
        throw DbKeyCodecException(
          'OS secure keystore entry for key ${meta.keyId} is missing.',
          isAuthenticationFailure: true,
        );
      }
      final vaultKey = Uint8List.fromList(base64Decode(b64));
      return _codec.unwrapDekWithVaultKey(
        metadata: meta,
        vaultKeyBytes: vaultKey,
      );
    }
    if (_osProtector.isSupported) {
      final protectedBlob = base64Decode(meta.wrappedDekB64);
      final dek = _osProtector.unprotect(Uint8List.fromList(protectedBlob));
      DbKeyEnvelopeCodec.verifyKeyMatchesMetadata(dek, meta);
      return dek;
    }
    throw const DbKeyCodecException(
      'OS-protected key storage is unavailable on this host.',
      isAuthenticationFailure: true,
    );
  }

  File _dbFile(String dirPath, String databaseName) =>
      File(p.join(dirPath, '$databaseName.sqlite'));

  File _metaFile(String dirPath, String databaseName) =>
      File(p.join(dirPath, '$databaseName.keymeta.json'));

  @override
  Future<DbStartupResolution> resolveStartupOpen({
    required String databaseName,
    String? nativeDirectoryPath,
    String? passphrase,
    String? recoveryHexKey256,
  }) async {
    final dirPath = nativeDirectoryPath ?? resolveDefaultNativeDataDirectory();
    final dir = Directory(dirPath);
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    restrictPrivatePathPermissions(dir, isDirectory: true);

    final dbFile = _dbFile(dirPath, databaseName);
    final metaFile = _metaFile(dirPath, databaseName);
    final osSupported = await _isOsProtectionAvailable();

    if (metaFile.existsSync()) {
      final DbKeyMetadata meta;
      try {
        final raw = metaFile.readAsStringSync();
        final decoded = jsonDecode(raw);
        if (decoded is! Map<String, dynamic>) {
          throw const DbKeyCodecException(
            'Key metadata root must be JSON object.',
          );
        }
        meta = DbKeyMetadata.fromJson(decoded);
      } catch (e) {
        return DbStartupResolution(
          status: DbStartupStatus.corruptedKeyMetadata,
          mode: DbProtectionMode.passphrase,
          osKeyProtectorAvailable: osSupported,
          message:
              'Database key metadata is corrupted or unreadable (${SensitiveDataRedactor.redactError(e)}). '
              'Refusing unencrypted fallback; supply recovery key or restore a verified backup.',
        );
      }

      if (recoveryHexKey256 != null && recoveryHexKey256.trim().isNotEmpty) {
        try {
          final dek = DbKeyEnvelopeCodec.decodeHexKey256(recoveryHexKey256);
          DbKeyEnvelopeCodec.verifyKeyMatchesMetadata(dek, meta);
          final hex = DbKeyEnvelopeCodec.encodeHex(dek);
          if (dbFile.existsSync() && dbFile.lengthSync() > 0) {
            _verifyDatabaseOpensWithKey(dbFile, hex);
            _retireStagingArtifactsSafely(dir, databaseName: databaseName);
          } else {
            _retireOrphanStageFiles(dir, databaseName: databaseName);
          }
          return DbStartupResolution(
            status: DbStartupStatus.readyEncrypted,
            mode: meta.mode,
            osKeyProtectorAvailable: osSupported,
            hexKey256: hex,
            keyId: meta.keyId,
            message: 'Database unlocked via verified recovery key.',
          );
        } catch (e) {
          return DbStartupResolution(
            status: DbStartupStatus.wrongPassphrase,
            mode: meta.mode,
            osKeyProtectorAvailable: osSupported,
            keyId: meta.keyId,
            message: SensitiveDataRedactor.redactError(e),
          );
        }
      }

      if (meta.mode == DbProtectionMode.osProtected) {
        if (!osSupported) {
          return DbStartupResolution(
            status: DbStartupStatus.osKeyUnavailable,
            mode: meta.mode,
            osKeyProtectorAvailable: false,
            keyId: meta.keyId,
            message:
                'Database uses OS-protected encryption (${meta.osProvider ?? 'OS keychain'}) '
                'unavailable on this host. Provide your recovery key or restore an encrypted backup.',
          );
        }
        try {
          final dek = await _unwrapOsProtectedDek(meta);
          final hex = DbKeyEnvelopeCodec.encodeHex(dek);
          if (dbFile.existsSync() && dbFile.lengthSync() > 0) {
            _verifyDatabaseOpensWithKey(dbFile, hex);
            _retireStagingArtifactsSafely(dir, databaseName: databaseName);
          } else {
            _retireOrphanStageFiles(dir, databaseName: databaseName);
          }
          return DbStartupResolution(
            status: DbStartupStatus.readyEncrypted,
            mode: DbProtectionMode.osProtected,
            osKeyProtectorAvailable: true,
            hexKey256: hex,
            keyId: meta.keyId,
            message:
                'Unlocked via ${meta.osProvider ?? (_osProtector.isSupported ? _osProtector.providerName : _secureVault.storageBackendName)}.',
          );
        } catch (e) {
          return DbStartupResolution(
            status: DbStartupStatus.osKeyUnavailable,
            mode: DbProtectionMode.osProtected,
            osKeyProtectorAvailable: osSupported,
            keyId: meta.keyId,
            message:
                'OS-protected key could not be unlocked (${SensitiveDataRedactor.redactError(e)}). '
                'Refusing plaintext fallback.',
          );
        }
      }

      // Passphrase mode.
      if (passphrase == null || passphrase.isEmpty) {
        return DbStartupResolution(
          status: DbStartupStatus.passphraseRequired,
          mode: DbProtectionMode.passphrase,
          osKeyProtectorAvailable: osSupported,
          keyId: meta.keyId,
          message: 'Enter your database passphrase to unlock local encrypted storage.',
        );
      }

      try {
        final dek = await _codec.unwrapDekWithPassphrase(
          metadata: meta,
          passphrase: passphrase,
        );
        final hex = DbKeyEnvelopeCodec.encodeHex(dek);
        if (dbFile.existsSync() && dbFile.lengthSync() > 0) {
          _verifyDatabaseOpensWithKey(dbFile, hex);
          _retireStagingArtifactsSafely(dir, databaseName: databaseName);
        } else {
          _retireOrphanStageFiles(dir, databaseName: databaseName);
        }
        return DbStartupResolution(
          status: DbStartupStatus.readyEncrypted,
          mode: DbProtectionMode.passphrase,
          osKeyProtectorAvailable: osSupported,
          hexKey256: hex,
          keyId: meta.keyId,
          message: 'Database unlocked with passphrase.',
        );
      } catch (e) {
        return DbStartupResolution(
          status: DbStartupStatus.wrongPassphrase,
          mode: DbProtectionMode.passphrase,
          osKeyProtectorAvailable: osSupported,
          keyId: meta.keyId,
          message: SensitiveDataRedactor.redactError(e),
        );
      }
    }

    // No `.keymeta.json` sidecar found. Check for interrupted pre-swap upgrade first.
    if (!dbFile.existsSync() || dbFile.lengthSync() == 0) {
      final recoveredLegacy = _tryRecoverInterruptedPlaintextSnapshot(
        dir,
        dbFile,
        databaseName: databaseName,
      );
      if (recoveredLegacy) {
        return DbStartupResolution(
          status: DbStartupStatus.readyLegacyUnencrypted,
          mode: DbProtectionMode.legacyUnencrypted,
          osKeyProtectorAvailable: osSupported,
          message:
              'Recovered pre-encryption database after an interrupted upgrade. '
              'Retry enabling encryption in Settings.',
        );
      }
      _retireOrphanStageFiles(dir, databaseName: databaseName);
    }

    // Inspect existing database file cleanly.
    if (dbFile.existsSync() && dbFile.lengthSync() > 0) {
      if (hasPlaintextSqliteHeader(dbFile)) {
        if (_verifyPlaintextDatabaseIntegrity(dbFile)) {
          _retireStagingArtifactsSafely(dir, databaseName: databaseName);
        }
        return DbStartupResolution(
          status: DbStartupStatus.readyLegacyUnencrypted,
          mode: DbProtectionMode.legacyUnencrypted,
          osKeyProtectorAvailable: osSupported,
          message:
              'Pre-existing unencrypted SQLite database detected. '
              'Enable encryption in Settings or Data Management.',
        );
      }
      if (recoveryHexKey256 != null && recoveryHexKey256.trim().isNotEmpty) {
        try {
          final dek = DbKeyEnvelopeCodec.decodeHexKey256(recoveryHexKey256);
          final hex = DbKeyEnvelopeCodec.encodeHex(dek);
          _verifyDatabaseOpensWithKey(dbFile, hex);
          _retireStagingArtifactsSafely(dir, databaseName: databaseName);
          final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
          if (osSupported) {
            final meta = await _wrapOsProtectedMetadata(
              dek: dek,
              keyId: _ids.nextId(),
              nowUtcMs: nowMs,
            );
            _writeMetadataAtomically(metaFile, meta);
            return DbStartupResolution(
              status: DbStartupStatus.readyEncrypted,
              mode: DbProtectionMode.osProtected,
              osKeyProtectorAvailable: true,
              hexKey256: hex,
              keyId: meta.keyId,
              message: 'Recovered encrypted database and re-bound OS key protection.',
            );
          }
          if (passphrase != null &&
              passphrase.length >= DbKeyEnvelopeCodec.minPassphraseLength) {
            final meta = await _codec.wrapDekWithPassphrase(
              dekBytes: dek,
              passphrase: passphrase,
              keyId: _ids.nextId(),
              nowUtcMs: nowMs,
            );
            _writeMetadataAtomically(metaFile, meta);
            return DbStartupResolution(
              status: DbStartupStatus.readyEncrypted,
              mode: DbProtectionMode.passphrase,
              osKeyProtectorAvailable: false,
              hexKey256: hex,
              keyId: meta.keyId,
              message: 'Recovered encrypted database with new passphrase protection.',
            );
          }
          return DbStartupResolution(
            status: DbStartupStatus.readyEncrypted,
            mode: DbProtectionMode.passphrase,
            osKeyProtectorAvailable: osSupported,
            hexKey256: hex,
            message: 'Unlocked encrypted database with recovery key.',
          );
        } catch (e) {
          return DbStartupResolution(
            status: DbStartupStatus.wrongPassphrase,
            mode: DbProtectionMode.passphrase,
            osKeyProtectorAvailable: osSupported,
            message: SensitiveDataRedactor.redactError(e),
          );
        }
      }
      return DbStartupResolution(
        status: DbStartupStatus.missingKeyMetadata,
        mode: DbProtectionMode.passphrase,
        osKeyProtectorAvailable: osSupported,
        message:
            'Encrypted database exists without key metadata (${p.basename(metaFile.path)}). '
            'Provide your 64-hex recovery key or restore a verified backup.',
      );
    }

    // Clean first-run DB creation: ALWAYS require encryption (`osProtected` or `passphrase`).
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    final keyId = _ids.nextId();
    if (passphrase != null && passphrase.isNotEmpty) {
      if (passphrase.length < DbKeyEnvelopeCodec.minPassphraseLength) {
        return DbStartupResolution(
          status: DbStartupStatus.passphraseSetupRequired,
          mode: DbProtectionMode.passphrase,
          osKeyProtectorAvailable: osSupported,
          message: 'Passphrase must be at least 8 characters long.',
        );
      }
      final dek = _codec.generateRandomDekBytes();
      final meta = await _codec.wrapDekWithPassphrase(
        dekBytes: dek,
        passphrase: passphrase,
        keyId: keyId,
        nowUtcMs: nowMs,
      );
      _writeMetadataAtomically(metaFile, meta);
      return DbStartupResolution(
        status: DbStartupStatus.readyEncrypted,
        mode: DbProtectionMode.passphrase,
        osKeyProtectorAvailable: osSupported,
        hexKey256: DbKeyEnvelopeCodec.encodeHex(dek),
        keyId: keyId,
        message:
            'Initialized passphrase-protected SQLite3MultipleCiphers database.',
      );
    }

    if (osSupported) {
      final dek = _codec.generateRandomDekBytes();
      final meta = await _wrapOsProtectedMetadata(
        dek: dek,
        keyId: keyId,
        nowUtcMs: nowMs,
      );
      _writeMetadataAtomically(metaFile, meta);
      return DbStartupResolution(
        status: DbStartupStatus.readyEncrypted,
        mode: DbProtectionMode.osProtected,
        osKeyProtectorAvailable: true,
        hexKey256: DbKeyEnvelopeCodec.encodeHex(dek),
        keyId: keyId,
        message: 'Initialized OS-protected SQLite3MultipleCiphers database.',
      );
    }

    return const DbStartupResolution(
      status: DbStartupStatus.passphraseSetupRequired,
      mode: DbProtectionMode.passphrase,
      osKeyProtectorAvailable: false,
      message:
          'OS keystore is unavailable on this host. Set an encryption passphrase '
          '(minimum 8 characters) to create your encrypted local database.',
    );
  }

  @override
  Future<DbStartupResolution> switchProtectionMode({
    required String databaseName,
    required String currentHexKey256,
    required DbProtectionMode targetMode,
    String? nativeDirectoryPath,
    String? newPassphrase,
  }) async {
    if (targetMode == DbProtectionMode.legacyUnencrypted) {
      throw const PersistenceFailureException(
        'Downgrading an encrypted production database back to unencrypted mode '
        'via key lifecycle is blocked; export an explicit backup if portability is needed.',
      );
    }

    final dirPath = nativeDirectoryPath ?? resolveDefaultNativeDataDirectory();
    final metaFile = _metaFile(dirPath, databaseName);
    final dek = DbKeyEnvelopeCodec.decodeHexKey256(currentHexKey256);
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    var existingKeyId = _ids.nextId();
    var createdAt = nowMs;

    if (metaFile.existsSync()) {
      final decoded = jsonDecode(metaFile.readAsStringSync());
      if (decoded is Map<String, dynamic>) {
        final existing = DbKeyMetadata.fromJson(decoded);
        DbKeyEnvelopeCodec.verifyKeyMatchesMetadata(dek, existing);
        existingKeyId = existing.keyId;
        createdAt = existing.createdAtUtcMs;
      }
    }

    final osSupported = await _isOsProtectionAvailable();
    final DbKeyMetadata updatedMeta;
    if (targetMode == DbProtectionMode.osProtected) {
      if (!osSupported) {
        throw const PersistenceFailureException(
          'OS-protected key storage is unavailable on this platform.',
        );
      }
      updatedMeta = await _wrapOsProtectedMetadata(
        dek: dek,
        keyId: existingKeyId,
        nowUtcMs: nowMs,
        createdAtUtcMs: createdAt,
      );
    } else {
      final pass = newPassphrase ?? '';
      updatedMeta = await _codec.wrapDekWithPassphrase(
        dekBytes: dek,
        passphrase: pass,
        keyId: existingKeyId,
        nowUtcMs: nowMs,
        createdAtUtcMs: createdAt,
      );
    }

    _writeMetadataAtomically(metaFile, updatedMeta);
    return DbStartupResolution(
      status: DbStartupStatus.readyEncrypted,
      mode: targetMode,
      osKeyProtectorAvailable: osSupported,
      hexKey256: DbKeyEnvelopeCodec.encodeHex(dek),
      keyId: existingKeyId,
      message: 'Updated database key protection to ${targetMode.label}.',
    );
  }

  /// Atomically converts an unencrypted legacy SQLite database into a verified
  /// `sqlite3mc`-encrypted database, preserving a pre-encryption recovery copy.
  ///
  /// The caller MUST close any active [AppDatabase] handle before calling this
  /// method and reopen using the returned 64-character hex key afterwards.
  @override
  Future<String> encryptPlaintextDatabase({
    required String databaseName,
    required DbProtectionMode targetMode,
    String? nativeDirectoryPath,
    String? passphrase,
  }) async {
    if (targetMode == DbProtectionMode.legacyUnencrypted) {
      throw const PersistenceFailureException(
        'Target protection mode must be osProtected or passphrase.',
      );
    }
    if (targetMode == DbProtectionMode.osProtected &&
        !(await _isOsProtectionAvailable())) {
      throw const PersistenceFailureException(
        'OS-protected key storage is unavailable on this platform.',
      );
    }
    if (targetMode == DbProtectionMode.passphrase &&
        (passphrase == null ||
            passphrase.length < DbKeyEnvelopeCodec.minPassphraseLength)) {
      throw const DbKeyCodecException(
        'Database passphrase must be at least 8 characters long.',
      );
    }

    final dirPath = nativeDirectoryPath ?? resolveDefaultNativeDataDirectory();
    final dbFile = _dbFile(dirPath, databaseName);
    final metaFile = _metaFile(dirPath, databaseName);
    if (!dbFile.existsSync()) {
      throw PersistenceFailureException(
        'Cannot encrypt missing database file ${p.basename(dbFile.path)}.',
      );
    }
    if (!hasPlaintextSqliteHeader(dbFile)) {
      throw const PersistenceFailureException(
        'Database file is not an unencrypted SQLite file; refusing double-encryption.',
      );
    }

    final dek = _codec.generateRandomDekBytes();
    final hexKey = DbKeyEnvelopeCodec.encodeHex(dek);
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    final keyId = _ids.nextId();

    final DbKeyMetadata meta;
    if (targetMode == DbProtectionMode.osProtected) {
      meta = await _wrapOsProtectedMetadata(
        dek: dek,
        keyId: keyId,
        nowUtcMs: nowMs,
      );
    } else {
      meta = await _codec.wrapDekWithPassphrase(
        dekBytes: dek,
        passphrase: passphrase!,
        keyId: keyId,
        nowUtcMs: nowMs,
      );
    }

    final stagePlainPath = '${dbFile.path}.pre_encrypt.$nowMs.sqlite';
    final stageEncryptedPath = '${dbFile.path}.enc_stage.$nowMs.sqlite';

    final stagePlain = File(stagePlainPath);
    final stageEnc = File(stageEncryptedPath);

    try {
      // 1. Capture clean WAL-consolidated plaintext snapshot before mutating anything.
      final srcRaw = raw_sqlite.sqlite3.open(dbFile.path);
      try {
        final escapedPlain = stagePlainPath.replaceAll("'", "''");
        srcRaw.execute("VACUUM INTO '$escapedPlain';");
      } finally {
        srcRaw.close();
      }
      restrictPrivatePathPermissions(stagePlain);

      stagePlain.copySync(stageEncryptedPath);
      restrictPrivatePathPermissions(stageEnc);

      // 2. Apply sqlite3mc encryption via PRAGMA rekey on isolated staging copy.
      final rekeyRaw = raw_sqlite.sqlite3.open(stageEncryptedPath);
      try {
        final cipherRows = rekeyRaw.select('PRAGMA cipher;');
        final cipher = cipherRows.isNotEmpty
            ? cipherRows.first.values.first?.toString()
            : null;
        if (cipher == null || cipher.isEmpty) {
          throw const PersistenceFailureException(
            'SQLite3MultipleCiphers unavailable during encryption upgrade.',
          );
        }
        rekeyRaw.execute('PRAGMA rekey = "x\'$hexKey\'";');
      } finally {
        rekeyRaw.close();
      }

      // 3. Independently verify staged encrypted bytes & integrity check before swap.
      if (hasPlaintextSqliteHeader(stageEnc)) {
        throw const PersistenceFailureException(
          'Encrypted database staging verification failed: plaintext header remained.',
        );
      }
      _verifyDatabaseOpensWithKey(stageEnc, hexKey);

      // 4. Write metadata atomically, swap staged encrypted DB into place, remove WAL/SHM remnants.
      _writeMetadataAtomically(metaFile, meta);
      final walFile = File('${dbFile.path}-wal');
      final shmFile = File('${dbFile.path}-shm');
      if (walFile.existsSync()) secureDeleteFile(walFile);
      if (shmFile.existsSync()) secureDeleteFile(shmFile);
      if (dbFile.existsSync()) dbFile.deleteSync();
      stageEnc.renameSync(dbFile.path);
      restrictPrivatePathPermissions(dbFile);

      // 5. Post-swap independent verification of the final on-disk DB AND key envelope
      // BEFORE securely retiring the temporary pre-encryption plaintext snapshot.
      if (hasPlaintextSqliteHeader(dbFile)) {
        throw const PersistenceFailureException(
          'Post-swap verification failed: plaintext header remained on disk.',
        );
      }
      _verifyDatabaseOpensWithKey(dbFile, hexKey);
      await _verifyMetadataUnwrapsToKey(
        metaFile,
        hexKey,
        passphrase: passphrase,
      );

      secureDeleteFile(stagePlain);
      _retireStagingArtifactsSafely(dbFile.parent, databaseName: databaseName);
      return hexKey;
    } catch (_) {
      secureDeleteFile(stageEnc);
      // Restore plaintext safety snapshot if main dbFile is missing or no longer valid plaintext.
      if ((!dbFile.existsSync() || !hasPlaintextSqliteHeader(dbFile)) &&
          stagePlain.existsSync() &&
          _verifyPlaintextDatabaseIntegrity(stagePlain)) {
        try {
          stagePlain.copySync(dbFile.path);
          restrictPrivatePathPermissions(dbFile);
          if (metaFile.existsSync()) {
            secureDeleteFile(metaFile);
          }
        } catch (_) {}
      }
      // Retire stagePlain ONLY after confirming rolled-back dbFile is intact plaintext;
      // otherwise preserve stagePlain so user data is never lost on a partial failure.
      if (dbFile.existsSync() &&
          hasPlaintextSqliteHeader(dbFile) &&
          _verifyPlaintextDatabaseIntegrity(dbFile)) {
        if (metaFile.existsSync()) {
          secureDeleteFile(metaFile);
        }
        secureDeleteFile(stagePlain);
      }
      rethrow;
    }
  }

  static bool isPlaintextSqliteFile(File file) =>
      hasPlaintextSqliteHeader(file);

  void _verifyDatabaseOpensWithKey(File file, String hexKey256) {
    final check = raw_sqlite.sqlite3.open(file.path);
    try {
      final cipherRows = check.select('PRAGMA cipher;');
      final cipher = cipherRows.isNotEmpty
          ? cipherRows.first.values.first?.toString()
          : null;
      if (cipher == null || cipher.isEmpty) {
        throw const PersistenceFailureException(
          'SQLite3MultipleCiphers unavailable during key verification.',
        );
      }
      check.execute('PRAGMA key = "x\'$hexKey256\'";');
      final rows = check.select('PRAGMA integrity_check;');
      final ok =
          rows.length == 1 &&
          (rows.first.values.first?.toString().toLowerCase() == 'ok');
      if (!ok) {
        throw const PersistenceFailureException(
          'Encrypted database failed PRAGMA integrity_check.',
        );
      }
    } finally {
      check.close();
    }
  }

  bool _verifyPlaintextDatabaseIntegrity(File file) {
    if (!hasPlaintextSqliteHeader(file)) return false;
    try {
      final check = raw_sqlite.sqlite3.open(
        file.path,
        mode: raw_sqlite.OpenMode.readOnly,
      );
      try {
        final rows = check.select('PRAGMA integrity_check;');
        return rows.length == 1 &&
            rows.first.values.first?.toString().toLowerCase() == 'ok';
      } finally {
        check.close();
      }
    } catch (_) {
      return false;
    }
  }

  Future<void> _verifyMetadataUnwrapsToKey(
    File metaFile,
    String expectedHexKey256, {
    String? passphrase,
  }) async {
    final decoded = jsonDecode(metaFile.readAsStringSync());
    if (decoded is! Map<String, dynamic>) {
      throw const DbKeyCodecException(
        'Key metadata verification failed: root is not a JSON object.',
      );
    }
    final reloaded = DbKeyMetadata.fromJson(decoded);
    final Uint8List dek;
    if (reloaded.mode == DbProtectionMode.osProtected) {
      dek = await _unwrapOsProtectedDek(reloaded);
    } else {
      dek = await _codec.unwrapDekWithPassphrase(
        metadata: reloaded,
        passphrase: passphrase ?? '',
      );
    }
    if (DbKeyEnvelopeCodec.encodeHex(dek).toLowerCase() !=
        expectedHexKey256.toLowerCase()) {
      throw const DbKeyCodecException(
        'Reloaded metadata key envelope did not match active database key.',
      );
    }
  }

  bool _tryRecoverInterruptedPlaintextSnapshot(
    Directory dir,
    File dbFile, {
    required String databaseName,
  }) {
    if (!dir.existsSync()) return false;
    final prefix = '$databaseName.sqlite.pre_encrypt.';
    final candidates = dir.listSync().whereType<File>().where((f) {
      final name = p.basename(f.path);
      return name.startsWith(prefix) && name.endsWith('.sqlite');
    }).toList()..sort((a, b) => b.path.compareTo(a.path));
    for (final candidate in candidates) {
      if (_verifyPlaintextDatabaseIntegrity(candidate)) {
        candidate.copySync(dbFile.path);
        restrictPrivatePathPermissions(dbFile);
        if (_verifyPlaintextDatabaseIntegrity(dbFile)) {
          _retireStagingArtifactsSafely(dir, databaseName: databaseName);
          return true;
        }
      }
    }
    return false;
  }

  void _retireOrphanStageFiles(Directory dir, {required String databaseName}) {
    if (!dir.existsSync()) return;
    final stagePrefix = '$databaseName.sqlite.enc_stage.';
    for (final entity in dir.listSync().whereType<File>()) {
      final name = p.basename(entity.path);
      if (name.startsWith(stagePrefix) && name.endsWith('.sqlite')) {
        secureDeleteFile(entity);
      }
    }
  }

  void _retireStagingArtifactsSafely(
    Directory dir, {
    required String databaseName,
  }) {
    if (!dir.existsSync()) return;
    final prePrefix = '$databaseName.sqlite.pre_encrypt.';
    final stagePrefix = '$databaseName.sqlite.enc_stage.';
    for (final entity in dir.listSync().whereType<File>()) {
      final name = p.basename(entity.path);
      if ((name.startsWith(prePrefix) || name.startsWith(stagePrefix)) &&
          name.endsWith('.sqlite')) {
        secureDeleteFile(entity);
      }
    }
  }

  void _writeMetadataAtomically(File target, DbKeyMetadata meta) {
    final temp = File(
      '${target.path}.part.$pid.${DateTime.now().microsecondsSinceEpoch}',
    );
    try {
      final pretty = const JsonEncoder.withIndent('  ').convert(meta.toJson());
      temp.writeAsStringSync(pretty, flush: true);
      restrictPrivatePathPermissions(temp);
      if (target.existsSync()) {
        target.deleteSync();
      }
      temp.renameSync(target.path);
      restrictPrivatePathPermissions(target);
    } catch (_) {
      if (temp.existsSync()) {
        try {
          secureDeleteFile(temp);
        } catch (_) {}
      }
      rethrow;
    }
  }
}

DbKeyLifecycleManager createDbKeyLifecycleManager() =>
    NativeDbKeyLifecycleManager();
