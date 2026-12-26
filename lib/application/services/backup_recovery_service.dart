import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../core/identifiers/id_generator.dart';
import '../../core/lifecycle/lifecycle_metadata.dart';
import '../../core/security/sensitive_data_redactor.dart';
import '../../core/time/local_date.dart';
import '../../core/units/measurement.dart';
import '../../domain/entities/activity.dart';
import '../../domain/entities/project_task.dart';
import '../../domain/repositories/repositories.dart';
import '../../domain/services/analytics_engine.dart';
import '../../domain/services/analytics_report_codec.dart';
import '../../domain/services/backup_bundle_codec.dart';
import '../../domain/services/backup_crypto_codec.dart';
import '../../domain/services/csv_portability_codec.dart';
import '../../domain/services/ics_codec.dart';
import '../../infrastructure/attachments/attachment_storage_adapter.dart';
import '../../infrastructure/backup/backup_file_adapter.dart';
import '../../infrastructure/database/app_database.dart' show AppDatabase;
import '../../infrastructure/repositories/drift_backup_repository.dart';
import 'analytics_service.dart';
import 'calendar_reminder_service.dart';
import 'domain_services.dart';
import 'notes_journal_service.dart';

/// Result returned after creating a backup or portable export.
class BackupCreationResult {
  const BackupCreationResult({
    required this.record,
    required this.writeOutcome,
    required this.serializedPayload,
    this.manifest,
  });

  final BackupRecordEntry record;
  final BackupWriteOutcome writeOutcome;
  final String serializedPayload;
  final BackupManifest? manifest;
}

/// Result returned after creating a portable CSV/ICS/MD/JSON export.
class PortableExportArtifact {
  const PortableExportArtifact({
    required this.outcome,
    required this.content,
    required this.disclosure,
  });

  final BackupWriteOutcome outcome;
  final String content;
  final String disclosure;
}

/// Result returned after executing a validated restore operation.
class BackupRestoreOutcome {
  const BackupRestoreOutcome({
    required this.safetyBackupFileName,
    required this.summary,
    required this.restoredAttachmentsCount,
    required this.skippedMissingAttachmentsCount,
  });

  final String? safetyBackupFileName;
  final AppliedRestoreSummary summary;
  final int restoredAttachmentsCount;
  final int skippedMissingAttachmentsCount;
}

/// Coordinates Full Backups, Selective Backups, Database Snapshots, Encrypted
/// Verification/Restore Preview, Pre-Restore Safety Snapshots, Portable
/// Exports/Imports, Auto-Backup Policy, and Integrity Diagnostics.
class BackupRecoveryService {
  BackupRecoveryService({
    required AppDatabase db,
    required this.ids,
    required this.fileAdapter,
    required this.attachmentStorage,
    required this.foundationService,
    required this.activityRepo,
    required this.planningRepo,
    required this.calendarService,
    required this.notesService,
    required this.analyticsService,
    this.bundleCodec = const BackupBundleCodec(),
    BackupCryptoCodec? cryptoCodec,
    this.csvCodec = const CsvPortabilityCodec(),
    this.applicationVersion = '1.0.0+1',
    this.isDatabaseEncrypted = false,
    this.databaseHexKey256Provider,
  }) : _db = db,
       _backupRepo = DriftBackupRepository(db),
       _cryptoCodec = cryptoCodec ?? BackupCryptoCodec();

  final AppDatabase _db;
  final IdGenerator ids;
  final DriftBackupRepository _backupRepo;
  final BackupFileAdapter fileAdapter;
  final AttachmentStorageAdapter attachmentStorage;
  final DomainFoundationService foundationService;
  final ActivityRepository activityRepo;
  final GoalProjectRepository planningRepo;
  final CalendarReminderService calendarService;
  final NotesJournalService notesService;
  final AnalyticsService analyticsService;
  final BackupBundleCodec bundleCodec;
  final BackupCryptoCodec _cryptoCodec;
  final CsvPortabilityCodec csvCodec;
  final String applicationVersion;
  final bool isDatabaseEncrypted;
  final String? Function()? databaseHexKey256Provider;

  Future<BackupPreferencesEntry> getPreferences() =>
      _backupRepo.getPreferences();

  Future<void> savePreferences(BackupPreferencesEntry prefs) =>
      _backupRepo.savePreferences(prefs);

  Future<List<BackupRecordEntry>> listHistory({int limit = 50}) =>
      _backupRepo.listBackupHistory(limit: limit);

  /// Creates either a full `alt-backup/v1` bundle, a selective module bundle,
  /// or a native SQLite `VACUUM INTO` snapshot (`databaseSnapshot`).
  Future<BackupCreationResult> createBackup({
    required BackupKind kind,
    Set<BackupModuleCategory>? selectedModules,
    BackupDependencyPolicy dependencyPolicy =
        BackupDependencyPolicy.preserveWithDisclosure,
    bool encrypt = false,
    String? passphrase,
    String? targetDirectory,
    bool isAutoBackup = false,
    bool triggerBrowserDownload = true,
  }) async {
    final now = DateTime.now().toUtc();
    final nowMs = now.millisecondsSinceEpoch;
    final recordId = ids.nextId();
    final stamp = _fileTimestamp(now);
    final prefs = await _backupRepo.getPreferences();
    final effectiveDir = targetDirectory ?? prefs.customDestinationDir;

    try {
      if (kind == BackupKind.databaseSnapshot) {
        final activeHex = databaseHexKey256Provider?.call();
        final shouldEncryptSnapshot = isDatabaseEncrypted || encrypt;
        if (shouldEncryptSnapshot && (activeHex == null || activeHex.isEmpty)) {
          throw const BackupCryptoException(
            'Database snapshot encryption requires an unlocked 256-bit database key; '
            'refusing unencrypted SQLite snapshot fallback. Use Full Encrypted Backup (.altbak.enc) instead.',
          );
        }
        final fileName = 'activity_tracker_snapshot_$stamp.sqlite';
        final outcome = await fileAdapter.writeSqliteSnapshot(
          db: _db,
          fileName: fileName,
          targetDirectory: effectiveDir,
          hexKey256: shouldEncryptSnapshot ? activeHex : null,
          requireEncryptedOutput: shouldEncryptSnapshot,
        );
        final entry = BackupRecordEntry(
          id: recordId,
          backupKind: BackupKind.databaseSnapshot.wireValue,
          fileName: outcome.fileName,
          filePath: outcome.savedFilePath,
          isEncrypted: shouldEncryptSnapshot,
          isAutoBackup: false,
          schemaVersionAtCreation: _db.schemaVersion,
          bundleFormatVersion: 'sqlite-vacuum-into',
          sizeBytes: outcome.sizeBytes,
          recordCount: 0,
          attachmentCount: 0,
          includedModules: const <String>[],
          manifestSha256: '',
          status: 'verified',
          notes: shouldEncryptSnapshot
              ? 'Encrypted SQLite3MultipleCiphers snapshot (external disk attachments excluded).'
              : 'Database-only SQLite snapshot (external disk attachments excluded).',
          createdAtUtcMs: nowMs,
          verifiedAtUtcMs: nowMs,
        );
        await _backupRepo.recordBackupHistory(entry);
        await _backupRepo.savePreferences(
          prefs.copyWith(
            lastSuccessfulBackupAtUtcMs: nowMs,
            clearLastBackupError: true,
            updatedAtUtcMs: nowMs,
          ),
        );
        return BackupCreationResult(
          record: entry,
          writeOutcome: outcome,
          serializedPayload: '',
        );
      }

      if (kind == BackupKind.portableExport) {
        throw ArgumentError(
          'Use specific portable export methods for Markdown, CSV, JSON, or ICS.',
        );
      }

      if (encrypt && (passphrase == null || passphrase.isEmpty)) {
        throw const BackupCryptoException(
          'An encryption password (minimum 8 characters) is required when backup encryption is enabled.',
        );
      }

      final modules = kind == BackupKind.full
          ? BackupModuleCategory.values.toSet()
          : (selectedModules == null || selectedModules.isEmpty
                ? throw ArgumentError(
                    'Select at least one module for a selective backup.',
                  )
                : selectedModules);

      final tableNames = <String>{
        for (final table in BackupBundleCodec.topologicalTableOrder)
          if (modules.contains(BackupBundleCodec.tableToModule[table])) table,
      };

      final snapshot = await _backupRepo.exportTablesSnapshot(
        tableNames: tableNames,
      );

      final attachmentPayloads = <BackupAttachmentPayload>[];
      if (modules.contains(BackupModuleCategory.attachments)) {
        final attachmentRows = snapshot['attachments'] ?? const [];
        for (final row in attachmentRows) {
          final id = row['id']?.toString() ?? '';
          final rawName = row['file_name']?.toString() ?? 'attachment.bin';
          final safeName = _sanitizeEntryName(rawName, fallbackId: id);
          final mimeType =
              row['mime_type']?.toString() ?? 'application/octet-stream';
          final declaredSize = (row['size_bytes'] as num?)?.toInt() ?? 0;
          final declaredSha = row['sha256_hex']?.toString() ?? '';
          final storagePath = row['relative_storage_path']?.toString();

          if (!attachmentStorage.supportsLocalDiskFiles ||
              storagePath == null ||
              storagePath.isEmpty ||
              storagePath.startsWith('web://')) {
            attachmentPayloads.add(
              BackupAttachmentPayload(
                attachmentId: id,
                safeFileName: safeName,
                mimeType: mimeType,
                sizeBytes: declaredSize,
                sha256Hex: declaredSha.isNotEmpty
                    ? declaredSha
                    : sha256.convert(utf8.encode(id)).toString(),
                availability: 'metadata_only_web',
                note: 'Binary file payload unavailable from this storage adapter.',
              ),
            );
            continue;
          }

          final bytes = await attachmentStorage.readBytes(storagePath);
          if (bytes == null) {
            attachmentPayloads.add(
              BackupAttachmentPayload(
                attachmentId: id,
                safeFileName: safeName,
                mimeType: mimeType,
                sizeBytes: declaredSize,
                sha256Hex: declaredSha.isNotEmpty
                    ? declaredSha
                    : sha256.convert(utf8.encode(id)).toString(),
                availability: 'missing_on_disk',
                note: 'Referenced attachment file missing from local disk.',
              ),
            );
            continue;
          }

          final digest = sha256.convert(bytes).toString();
          attachmentPayloads.add(
            BackupAttachmentPayload(
              attachmentId: id,
              safeFileName: safeName,
              mimeType: mimeType,
              sizeBytes: bytes.length,
              sha256Hex: digest,
              availability: 'embedded',
              contentBase64: base64Encode(bytes),
            ),
          );
        }
      }

      final bundle = bundleCodec.buildBundle(
        bundleId: recordId,
        backupKind: kind,
        applicationVersion: applicationVersion,
        schemaVersion: _db.schemaVersion,
        createdAtUtcMs: nowMs,
        sourcePlatform: fileAdapter.platformDescription,
        selectedModules: modules,
        dependencyPolicy: dependencyPolicy,
        rawTables: snapshot,
        attachments: attachmentPayloads,
        willEncrypt: encrypt,
        encryptionInfo: encrypt
            ? const <String, dynamic>{
                'format': BackupCryptoCodec.envelopeFormat,
                'kdf': BackupCryptoCodec.kdfName,
                'iterations': BackupCryptoCodec.kdfIterations,
                'aead': BackupCryptoCodec.aeadName,
              }
            : null,
      );

      final plainBundleJson = jsonEncode(bundle.toJson());
      // Never fall back to plaintext when encryption is requested.
      final outputText = encrypt
          ? await _cryptoCodec.encryptUtf8(
              plainBundleJson,
              passphrase: passphrase!,
            )
          : plainBundleJson;

      final prefix = isAutoBackup
          ? 'auto_backup'
          : (kind == BackupKind.full ? 'full_backup' : 'selective_backup');
      final ext = encrypt ? '.altbak.enc' : '.altbak';
      final shortId = recordId.replaceAll('-', '').substring(0, 6);
      final fileName = '${prefix}_${stamp}_$shortId$ext';

      final writeOutcome = await fileAdapter.writeBackupText(
        fileName: fileName,
        content: outputText,
        targetDirectory: effectiveDir,
        triggerDownload: triggerBrowserDownload,
      );

      final entry = BackupRecordEntry(
        id: recordId,
        backupKind: kind.wireValue,
        fileName: writeOutcome.fileName,
        filePath: writeOutcome.savedFilePath,
        isEncrypted: encrypt,
        isAutoBackup: isAutoBackup,
        schemaVersionAtCreation: _db.schemaVersion,
        bundleFormatVersion: BackupBundleCodec.currentBundleFormatVersion,
        sizeBytes: writeOutcome.sizeBytes,
        recordCount: bundle.manifest.totalRecordCount,
        attachmentCount: bundle.manifest.attachmentCount,
        includedModules: bundle.manifest.includedModules
            .map((e) => e.wireValue)
            .toList(growable: false),
        manifestSha256: bundle.manifest.payloadSha256,
        status: 'verified',
        notes: encrypt
            ? 'Encrypted with AES-256-GCM (PBKDF2-HMAC-SHA256).'
            : 'Unencrypted local backup bundle.',
        createdAtUtcMs: nowMs,
        verifiedAtUtcMs: nowMs,
      );
      await _backupRepo.recordBackupHistory(entry);
      await _backupRepo.savePreferences(
        prefs.copyWith(
          lastAutoBackupAtUtcMs: isAutoBackup
              ? nowMs
              : prefs.lastAutoBackupAtUtcMs,
          lastSuccessfulBackupAtUtcMs: nowMs,
          clearLastBackupError: true,
          updatedAtUtcMs: nowMs,
        ),
      );

      if (isAutoBackup) {
        await _enforceRetention(prefs);
      }

      return BackupCreationResult(
        record: entry,
        writeOutcome: writeOutcome,
        serializedPayload: outputText,
        manifest: bundle.manifest,
      );
    } catch (err) {
      final safeMessage = err is BackupCryptoException
          ? err.message
          : 'Backup failed: ${err.runtimeType}';
      await _backupRepo.recordBackupHistory(
        BackupRecordEntry(
          id: recordId,
          backupKind: kind.wireValue,
          fileName: 'failed_${kind.wireValue}_$stamp',
          isEncrypted: encrypt,
          isAutoBackup: isAutoBackup,
          schemaVersionAtCreation: _db.schemaVersion,
          bundleFormatVersion: BackupBundleCodec.currentBundleFormatVersion,
          sizeBytes: 0,
          recordCount: 0,
          attachmentCount: 0,
          includedModules: const <String>[],
          manifestSha256: '',
          status: 'failed',
          failureReason: safeMessage,
          notes: '',
          createdAtUtcMs: nowMs,
        ),
      );
      await _backupRepo.savePreferences(
        prefs.copyWith(lastBackupError: safeMessage, updatedAtUtcMs: nowMs),
      );
      rethrow;
    }
  }

  /// Validates and previews a serialized backup payload (from file path or raw
  /// text) without mutating the live database.
  Future<BackupVerificationResult> verifyAndPreview({
    String? rawPayload,
    String? filePath,
    String? passphrase,
    Set<BackupModuleCategory>? selectiveRestoreModules,
  }) async {
    final String loadedText;
    try {
      if (rawPayload != null && rawPayload.trim().isNotEmpty) {
        loadedText = rawPayload;
      } else if (filePath != null && filePath.trim().isNotEmpty) {
        loadedText = await fileAdapter.readBackupText(filePath);
      } else {
        return const BackupVerificationResult(
          isValid: false,
          integrityNote: 'No backup payload or file path provided.',
          errors: <String>[
            'Provide a backup file path or paste bundle content.',
          ],
        );
      }
    } catch (e) {
      return BackupVerificationResult(
        isValid: false,
        integrityNote: 'Unable to read backup source.',
        errors: <String>[SensitiveDataRedactor.redactError(e)],
      );
    }

    var jsonText = loadedText;
    if (BackupCryptoCodec.isEncryptedEnvelope(loadedText)) {
      if (passphrase == null || passphrase.isEmpty) {
        return const BackupVerificationResult(
          isValid: false,
          integrityNote: 'Backup is encrypted with AES-256-GCM. Enter its password to unlock and verify.',
          errors: <String>['Backup password required.'],
        );
      }
      try {
        jsonText = await _cryptoCodec.decryptUtf8(
          loadedText,
          passphrase: passphrase,
        );
      } on BackupCryptoException catch (e) {
        return BackupVerificationResult(
          isValid: false,
          integrityNote: 'Decryption failed before verification (active database unchanged).',
          errors: <String>[e.message],
        );
      }
    }

    final BackupBundle bundle;
    try {
      bundle = bundleCodec.decodeAndVerify(
        jsonText,
        maxSupportedSchemaVersion: _db.schemaVersion,
      );
    } on BackupBundleException catch (e) {
      return BackupVerificationResult(
        isValid: false,
        integrityNote: 'SHA-256 or structural manifest validation failed.',
        errors: <String>[e.message],
      );
    }

    final conflicts = await _backupRepo.inspectRestoreConflicts(
      bundle,
      selectiveModules: selectiveRestoreModules,
    );

    var missingDisk = 0;
    var metaOnly = 0;
    for (final att in bundle.attachments) {
      if (att.availability == 'missing_on_disk') {
        missingDisk++;
      } else if (att.availability == 'metadata_only_web') {
        metaOnly++;
      }
    }

    final warnings = <String>[
      if (bundle.manifest.unresolvedReferences.isNotEmpty)
        '${bundle.manifest.unresolvedReferences.length} cross-module reference group(s) pointed to excluded modules.',
      if (missingDisk > 0)
        '$missingDisk attachment(s) were missing on disk when this backup was created.',
      if (metaOnly > 0)
        '$metaOnly attachment(s) contain metadata only (binary bytes unavailable on Web).',
      if (!bundle.manifest.isEncrypted)
        'This backup is unencrypted plaintext JSON.',
    ];

    return BackupVerificationResult(
      isValid: true,
      integrityNote:
          'SHA-256 verified (${bundle.manifest.totalRecordCount} records). '
          'Note: SHA-256 verifies integrity relative to the manifest, not creator provenance.',
      manifest: bundle.manifest,
      bundle: bundle,
      warnings: warnings,
      existingConflictCount: conflicts.existingConflicts,
      newRecordCount: conflicts.newRecords,
      missingAttachmentsOnDisk: missingDisk,
      metadataOnlyAttachments: metaOnly,
    );
  }

  /// Restores a verified backup after first creating an automatic pre-restore
  /// safety snapshot preserving at-rest encryption whenever active.
  Future<BackupRestoreOutcome> executeRestore({
    required BackupRestoreMode mode,
    String? rawPayload,
    String? filePath,
    String? passphrase,
    String? safetySnapshotPassphrase,
    Set<BackupModuleCategory>? selectiveModules,
  }) async {
    final preview = await verifyAndPreview(
      rawPayload: rawPayload,
      filePath: filePath,
      passphrase: passphrase,
      selectiveRestoreModules: mode == BackupRestoreMode.selectiveModules
          ? selectiveModules
          : null,
    );
    if (!preview.isValid || preview.bundle == null) {
      throw BackupBundleException(
        preview.errors.isEmpty
            ? preview.integrityNote
            : preview.errors.join(' '),
        failedComponent: 'restore.verification',
      );
    }

    final bundle = preview.bundle!;
    final now = DateTime.now().toUtc();
    final nowMs = now.millisecondsSinceEpoch;
    final requiresEncryptedSafety =
        isDatabaseEncrypted || bundle.manifest.isEncrypted;
    final activeHex = databaseHexKey256Provider?.call();
    final safetyPass =
        (safetySnapshotPassphrase != null &&
            safetySnapshotPassphrase.trim().isNotEmpty)
        ? safetySnapshotPassphrase
        : ((passphrase != null && passphrase.isNotEmpty) ? passphrase : null);

    // 1. Always create a pre-restore safety snapshot before modifying DB.
    // Never fall back to plaintext (`encrypt: false` or unkeyed VACUUM INTO)
    // when the live DB is encrypted or the incoming backup is encrypted.
    final String safetyFileName;
    if (requiresEncryptedSafety) {
      if (fileAdapter.supportsDatabaseSnapshot &&
          isDatabaseEncrypted &&
          activeHex != null &&
          activeHex.isNotEmpty) {
        final outcome = await fileAdapter.writeSqliteSnapshot(
          db: _db,
          fileName: 'pre_restore_safety_${_fileTimestamp(now)}.sqlite',
          hexKey256: activeHex,
          requireEncryptedOutput: true,
        );
        safetyFileName = outcome.fileName;
        await _backupRepo.recordBackupHistory(
          BackupRecordEntry(
            id: ids.nextId(),
            backupKind: 'preRestoreSafety',
            fileName: outcome.fileName,
            filePath: outcome.savedFilePath,
            isEncrypted: true,
            isAutoBackup: false,
            schemaVersionAtCreation: _db.schemaVersion,
            bundleFormatVersion: 'sqlite-vacuum-into',
            sizeBytes: outcome.sizeBytes,
            recordCount: 0,
            attachmentCount: 0,
            includedModules: const <String>[],
            manifestSha256: '',
            status: 'verified',
            notes:
                'Automatic encrypted pre-restore safety snapshot (sqlite3mc).',
            createdAtUtcMs: nowMs,
            verifiedAtUtcMs: nowMs,
          ),
        );
      } else if (safetyPass != null) {
        final safety = await createBackup(
          kind: BackupKind.full,
          encrypt: true,
          passphrase: safetyPass,
          isAutoBackup: false,
          triggerBrowserDownload: false,
        );
        safetyFileName = safety.record.fileName;
      } else {
        throw const BackupCryptoException(
          'Cannot create a protected pre-restore safety snapshot without an active '
          'database encryption key or >= 8 char safety passphrase; aborting restore '
          'to avoid plaintext snapshot exposure.',
        );
      }
    } else if (fileAdapter.supportsDatabaseSnapshot) {
      final outcome = await fileAdapter.writeSqliteSnapshot(
        db: _db,
        fileName: 'pre_restore_safety_${_fileTimestamp(now)}.sqlite',
      );
      safetyFileName = outcome.fileName;
      await _backupRepo.recordBackupHistory(
        BackupRecordEntry(
          id: ids.nextId(),
          backupKind: 'preRestoreSafety',
          fileName: outcome.fileName,
          filePath: outcome.savedFilePath,
          isEncrypted: false,
          isAutoBackup: false,
          schemaVersionAtCreation: _db.schemaVersion,
          bundleFormatVersion: 'sqlite-vacuum-into',
          sizeBytes: outcome.sizeBytes,
          recordCount: 0,
          attachmentCount: 0,
          includedModules: const <String>[],
          manifestSha256: '',
          status: 'verified',
          notes: 'Automatic pre-restore safety snapshot.',
          createdAtUtcMs: nowMs,
          verifiedAtUtcMs: nowMs,
        ),
      );
    } else {
      final safety = await createBackup(
        kind: BackupKind.full,
        encrypt: false,
        isAutoBackup: false,
        triggerBrowserDownload: false,
      );
      safetyFileName = safety.record.fileName;
    }

    // 2. Apply atomic staged database restore.
    final summary = await _backupRepo.applyRestore(
      bundle: bundle,
      mode: mode,
      selectiveModules: selectiveModules,
    );

    // 3. Restore embedded attachment payloads safely to local disk where supported.
    var restoredAttachments = 0;
    var skippedMissingAttachments = 0;
    if (attachmentStorage.supportsLocalDiskFiles &&
        bundle.attachments.isNotEmpty &&
        (mode != BackupRestoreMode.selectiveModules ||
            (selectiveModules?.contains(BackupModuleCategory.attachments) ??
                false))) {
      final attRows = bundle.tables['attachments'] ?? const [];
      final storagePathById = <String, String>{
        for (final row in attRows)
          if (row['id'] != null && row['relative_storage_path'] != null)
            row['id'].toString(): row['relative_storage_path'].toString(),
      };
      for (final att in bundle.attachments) {
        if (att.availability != 'embedded' || att.contentBase64 == null) {
          skippedMissingAttachments++;
          continue;
        }
        final relPath = storagePathById[att.attachmentId];
        if (relPath == null ||
            relPath.isEmpty ||
            relPath.startsWith('web://')) {
          skippedMissingAttachments++;
          continue;
        }
        final bytes = base64Decode(att.contentBase64!);
        if (sha256.convert(bytes).toString() != att.sha256Hex) {
          throw BackupBundleException(
            'Restored attachment "${att.attachmentId}" failed SHA-256 check.',
            failedComponent: 'restore.attachments',
          );
        }
        final ok = await attachmentStorage.storeBytes(
          relativeStoragePath: relPath,
          bytes: bytes,
        );
        if (ok) {
          restoredAttachments++;
        } else {
          skippedMissingAttachments++;
        }
      }
    }

    // 4. Record restore event & invalidate analytics cache.
    await _backupRepo.recordBackupHistory(
      BackupRecordEntry(
        id: ids.nextId(),
        backupKind: bundle.manifest.backupKind.wireValue,
        fileName: 'restored_${bundle.manifest.bundleId}',
        isEncrypted: bundle.manifest.isEncrypted,
        isAutoBackup: false,
        schemaVersionAtCreation: bundle.manifest.schemaVersion,
        bundleFormatVersion: bundle.manifest.bundleFormatVersion,
        sizeBytes: 0,
        recordCount: summary.insertedCount + summary.updatedCount,
        attachmentCount: restoredAttachments,
        includedModules: bundle.manifest.includedModules
            .map((e) => e.wireValue)
            .toList(growable: false),
        manifestSha256: bundle.manifest.payloadSha256,
        status: 'restored',
        notes:
            'Mode=${mode.wireValue}; inserted=${summary.insertedCount}, '
            'updated=${summary.updatedCount}, skipped=${summary.skippedCount}. '
            'Safety=$safetyFileName',
        createdAtUtcMs: nowMs,
        verifiedAtUtcMs: nowMs,
      ),
    );
    analyticsService.invalidateCache();

    return BackupRestoreOutcome(
      safetyBackupFileName: safetyFileName,
      summary: summary,
      restoredAttachmentsCount: restoredAttachments,
      skippedMissingAttachmentsCount: skippedMissingAttachments,
    );
  }

  /// Runs opt-in scheduled auto-backup if enabled and due since
  /// `lastAutoBackupAtUtcMs`. Never blocks startup or throws uncaught errors.
  Future<BackupCreationResult?> runAutoBackupIfDue({
    DateTime? nowUtc,
    String? passphrase,
  }) async {
    final prefs = await _backupRepo.getPreferences();
    if (!prefs.autoBackupEnabled || !fileAdapter.supportsLocalBackupDirectory) {
      return null;
    }
    if (prefs.defaultEncrypt && (passphrase == null || passphrase.isEmpty)) {
      return null;
    }
    final now = (nowUtc ?? DateTime.now().toUtc()).millisecondsSinceEpoch;
    final last = prefs.lastAutoBackupAtUtcMs;
    final intervalMs = prefs.autoBackupIntervalHours * 3600 * 1000;
    if (last != null && (now - last) < intervalMs) {
      return null;
    }
    return createBackup(
      kind: BackupKind.full,
      encrypt: prefs.defaultEncrypt,
      passphrase: passphrase,
      isAutoBackup: true,
      triggerBrowserDownload: false,
    );
  }

  Future<DatabaseDiagnosticsSummary> runDiagnostics() async {
    return _backupRepo.runIntegrityDiagnostics(
      attachmentFileExists: (relPath) async {
        if (!attachmentStorage.supportsLocalDiskFiles) {
          return true;
        }
        return (await attachmentStorage.fileExists(relPath)) ?? false;
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Portable Exports & Validated Imports
  // ---------------------------------------------------------------------------

  Future<PortableExportArtifact> exportActivitiesCsv({
    bool triggerBrowserDownload = true,
  }) async {
    final items = await activityRepo.listActivities(includeArchived: true);
    final csv = csvCodec.exportActivitiesCsv(items);
    final outcome = await fileAdapter.writeBackupText(
      fileName:
          'activities_export_${_fileTimestamp(DateTime.now().toUtc())}.csv',
      content: csv,
      triggerDownload: triggerBrowserDownload,
      mimeType: 'text/csv',
    );
    return PortableExportArtifact(
      outcome: outcome,
      content: csv,
      disclosure:
          'Portable CSV export (${items.length} activities). Excludes attachments, '
          'recurrence overrides, and custom-field schemas.',
    );
  }

  Future<PortableExportArtifact> exportTasksCsv({
    bool triggerBrowserDownload = true,
  }) async {
    final tasks = await planningRepo.listTasks(includeArchived: true);
    final csv = csvCodec.exportTasksCsv(tasks);
    final outcome = await fileAdapter.writeBackupText(
      fileName: 'tasks_export_${_fileTimestamp(DateTime.now().toUtc())}.csv',
      content: csv,
      triggerDownload: triggerBrowserDownload,
      mimeType: 'text/csv',
    );
    return PortableExportArtifact(
      outcome: outcome,
      content: csv,
      disclosure:
          'Portable CSV export (${tasks.length} tasks). Excludes subtask links, '
          'dependencies, and attachments.',
    );
  }

  Future<PortableExportArtifact> exportNotesBundle({
    required NoteExportFormat format,
    bool triggerBrowserDownload = true,
  }) async {
    final allNotes = await notesService.notesRepo.listNotes(
      includeArchived: true,
    );
    final noteIds = [for (final n in allNotes) n.id];
    final content = format == NoteExportFormat.pdf
        ? latin1.decode(
            await notesService.exportNotesPdfBytes(noteIds: noteIds),
          )
        : await notesService.exportNotes(noteIds: noteIds, format: format);
    final ext = switch (format) {
      NoteExportFormat.plainText => 'txt',
      NoteExportFormat.markdown => 'md',
      NoteExportFormat.json => 'json',
      NoteExportFormat.html => 'html',
      NoteExportFormat.pdf => 'pdf',
    };
    final mime = switch (format) {
      NoteExportFormat.json => 'application/json',
      NoteExportFormat.pdf => 'application/pdf',
      NoteExportFormat.html => 'text/html',
      NoteExportFormat.markdown => 'text/markdown',
      NoteExportFormat.plainText => 'text/plain',
    };
    final outcome = await fileAdapter.writeBackupText(
      fileName: 'notes_export_${_fileTimestamp(DateTime.now().toUtc())}.$ext',
      content: content,
      triggerDownload: triggerBrowserDownload,
      mimeType: mime,
    );
    return PortableExportArtifact(
      outcome: outcome,
      content: content,
      disclosure:
          'Portable Notes export (${allNotes.length} notes in $ext). Binary attachments '
          'require a Full Application Backup (.altbak).',
    );
  }

  Future<PortableExportArtifact> exportCalendarIcs({
    required LocalDate rangeStart,
    required LocalDate rangeEnd,
    bool triggerBrowserDownload = true,
  }) async {
    final prefs = await calendarService.calendarRepo.loadPreferences();
    final projected = await calendarService.projectRange(
      rangeStart: rangeStart,
      rangeEnd: rangeEnd,
      displayTimezone: prefs.preferredTimezone,
      nowUtc: DateTime.now().toUtc(),
    );
    final ics = IcsCodec.exportEvents(projected);
    final outcome = await fileAdapter.writeBackupText(
      fileName: 'calendar_export_${_fileTimestamp(DateTime.now().toUtc())}.ics',
      content: ics,
      triggerDownload: triggerBrowserDownload,
      mimeType: 'text/calendar',
    );
    return PortableExportArtifact(
      outcome: outcome,
      content: ics,
      disclosure:
          'Portable RFC 5545 ICS calendar export (${projected.length} entries).',
    );
  }

  Future<PortableExportArtifact> exportAnalyticsReport({
    required AnalyticsDateRangePreset preset,
    required bool asCsv,
    bool triggerBrowserDownload = true,
  }) async {
    final nowUtc = DateTime.now().toUtc();
    final nowLocal = nowUtc.toLocal();
    final today = LocalDate(nowLocal.year, nowLocal.month, nowLocal.day);
    final report = await analyticsService.computeReport(
      filter: AnalyticsFilter(preset: preset),
      today: today,
      nowUtc: nowUtc,
    );
    final content = asCsv
        ? AnalyticsReportCodec.toCsvReport(report)
        : AnalyticsReportCodec.toJsonReport(report);
    final ext = asCsv ? 'csv' : 'json';
    final outcome = await fileAdapter.writeBackupText(
      fileName:
          'analytics_export_${_fileTimestamp(DateTime.now().toUtc())}.$ext',
      content: content,
      triggerDownload: triggerBrowserDownload,
      mimeType: asCsv ? 'text/csv' : 'application/json',
    );
    return PortableExportArtifact(
      outcome: outcome,
      content: content,
      disclosure:
          'Portable Analytics summary (${preset.name}) in ${ext.toUpperCase()}.',
    );
  }

  Future<CsvImportPreviewResult> previewCsvImport({
    required String csvText,
    required String entityType,
  }) async {
    if (entityType == 'activity') {
      final existing = await activityRepo.listActivities(
        includeArchived: true,
        includeDeleted: true,
      );
      return csvCodec.previewImport(
        csvText: csvText,
        expectedEntityType: 'activity',
        existingIds: existing.map((e) => e.id).toSet(),
        existingNormalizedTitles: existing
            .map((e) => e.title.trim().toLowerCase())
            .toSet(),
      );
    }
    final existing = await planningRepo.listTasks(
      includeArchived: true,
      includeDeleted: true,
    );
    return csvCodec.previewImport(
      csvText: csvText,
      expectedEntityType: 'task',
      existingIds: {for (final t in existing) t.id},
      existingNormalizedTitles: {
        for (final t in existing) t.title.trim().toLowerCase(),
      },
    );
  }

  Future<int> commitCsvImport({
    required CsvImportPreviewResult preview,
    required CsvImportConflictPolicy policy,
  }) async {
    final now = DateTime.now().toUtc();
    var imported = 0;
    for (final row in preview.rows) {
      if (!row.isValid) {
        continue;
      }
      if (row.isDuplicate && policy == CsvImportConflictPolicy.skipDuplicates) {
        continue;
      }
      final newId = ids.nextId();
      final title = row.isDuplicate ? '${row.title} (Imported)' : row.title;
      if (preview.entityType == 'activity') {
        await foundationService.saveActivityBundle(
          activity: ActivityDefinition(
            id: newId,
            title: title,
            description: row.notes ?? '',
            kind: ActivityKind.oneTime,
            measurement: const MeasurementDefinition(
              kind: MeasurementKind.boolean,
              unit: 'done',
            ),
            status: ActivityExecutionStatus.planned,
            lifecycle: LifecycleMetadata.created(now),
          ),
          nowUtc: now,
        );
      } else {
        LocalDate? scheduled;
        if (row.scheduledDate != null && row.scheduledDate!.isNotEmpty) {
          try {
            scheduled = LocalDate.parse(row.scheduledDate!);
          } catch (_) {
            scheduled = null;
          }
        }
        await foundationService.saveTaskBundle(
          task: TaskItem(
            id: newId,
            title: title,
            notes: row.notes ?? '',
            status: TaskStatus.todo,
            priority: _parsePriority(row.priority),
            scheduledDate: scheduled,
            lifecycle: LifecycleMetadata.created(now),
          ),
          nowUtc: now,
        );
      }
      imported++;
    }
    analyticsService.invalidateCache();
    return imported;
  }

  Future<void> _enforceRetention(BackupPreferencesEntry prefs) async {
    final autoBackups = await _backupRepo.listAutoBackupsNewestFirst();
    final allHistory = await _backupRepo.listBackupHistory(limit: 200);
    final protectedPaths = <String>{
      for (final r in allHistory)
        if (!r.isAutoBackup && r.filePath != null) r.filePath!,
    };
    await fileAdapter.enforceAutoBackupRetention(
      autoBackupPathsOrderedNewestFirst: [
        for (final r in autoBackups)
          if (r.filePath != null) r.filePath!,
      ],
      keepCount: prefs.retentionCount,
      protectedPaths: protectedPaths,
    );
  }

  static TaskPriority _parsePriority(String? raw) {
    for (final p in TaskPriority.values) {
      if (p.name.toLowerCase() == raw?.trim().toLowerCase()) {
        return p;
      }
    }
    return TaskPriority.medium;
  }

  static String _sanitizeEntryName(String raw, {required String fallbackId}) {
    final cleaned = raw.replaceAll(RegExp(r'[\\/:*?"<>|\u0000]'), '_').trim();
    return cleaned.isEmpty ? '$fallbackId.bin' : cleaned;
  }

  static String _fileTimestamp(DateTime utc) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${utc.year}${two(utc.month)}${two(utc.day)}_'
        '${two(utc.hour)}${two(utc.minute)}${two(utc.second)}Z';
  }
}
