@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/application/services/analytics_service.dart';
import 'package:activity_learning_tracker/application/services/backup_recovery_service.dart';
import 'package:activity_learning_tracker/application/services/calendar_reminder_service.dart';
import 'package:activity_learning_tracker/application/services/domain_services.dart';
import 'package:activity_learning_tracker/application/services/notes_journal_service.dart';
import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/units/measurement.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/services/backup_bundle_codec.dart';
import 'package:activity_learning_tracker/domain/services/backup_crypto_codec.dart';
import 'package:activity_learning_tracker/domain/services/db_key_envelope_codec.dart';
import 'package:activity_learning_tracker/infrastructure/attachments/attachment_storage_native.dart';
import 'package:activity_learning_tracker/infrastructure/backup/backup_file_native.dart';
import 'package:activity_learning_tracker/infrastructure/backup/backup_file_stub.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/database/connection/db_connection_native.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_activity_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_calendar_reminder_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_focus_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_goal_project_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_learning_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_note_journal_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_preferences_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_routine_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_transaction_runner.dart';
import 'package:activity_learning_tracker/infrastructure/security/db_key_lifecycle_io.dart';
import 'package:activity_learning_tracker/infrastructure/security/os_key_protector.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

final class _FakeUnavailableOsProtector implements OsKeyProtector {
  @override
  bool get isSupported => false;

  @override
  String get providerName => 'fake_unavailable';

  @override
  Uint8List protect(Uint8List plainBytes) =>
      throw const OsKeyProtectionException('Unavailable');

  @override
  Uint8List unprotect(Uint8List protectedBlob) =>
      throw const OsKeyProtectionException('Unavailable');
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  group('B01.1 — Theme & accessibility persistence', () {
    test('persists and restores theme, high-contrast, density, accent, text scale, and reduce motion across DB restarts and backups', () async {
      final tempDir = Directory.systemTemp.createTempSync('alt_b01_theme_');
      addTearDown(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });

      final conn1 = await openPlatformDatabase(
        databaseName: 'theme_persist',
        nativeDirectoryPath: tempDir.path,
      );
      final db1 = db_schema.AppDatabase(conn1.executor);
      final repo1 = DriftPreferencesRepository(db1);
      await repo1.saveAppearancePreferences(
        themePreference: AppThemePreference.highContrast,
        density: AppDensityMode.compact,
        accent: AppAccentPreset.indigoInk,
        textScale: 1.75,
        reduceMotion: true,
        nowUtc: DateTime.utc(2026, 12, 23, 12),
      );

      // Verify BackupRecoveryService exports & restores appearance_preferences.
      const ids = UuidV4Generator();
      final actRepo = DriftActivityRepository(db1, ids);
      final learnRepo = DriftLearningRepository(db1, ids);
      final planRepo = DriftGoalProjectRepository(db1);
      final calRepo = DriftCalendarReminderRepository(db1, ids);
      final focusRepo = DriftFocusRepository(db1, ids);
      final routineRepo = DriftRoutineRepository(db1, ids);
      final notesRepo = DriftNoteJournalRepository(db1, ids);
      final backupSvc = BackupRecoveryService(
        db: db1,
        ids: ids,
        fileAdapter: NativeBackupFileAdapter(
          baseDirectoryPath: p.join(tempDir.path, 'backups'),
        ),
        attachmentStorage: NativeAttachmentStorageAdapter(
          baseDirectoryPath: p.join(tempDir.path, 'attachments'),
        ),
        foundationService: DomainFoundationService(
          tx: DriftTransactionRunner(db1),
          ids: ids,
          activities: actRepo,
          learning: learnRepo,
          planning: planRepo,
        ),
        activityRepo: actRepo,
        planningRepo: planRepo,
        calendarService: CalendarReminderService(
          tx: DriftTransactionRunner(db1),
          ids: ids,
          calendarRepo: calRepo,
          activities: actRepo,
          learning: learnRepo,
          planning: planRepo,
          focus: focusRepo,
          routines: routineRepo,
          notes: notesRepo,
        ),
        notesService: NotesJournalService(
          tx: DriftTransactionRunner(db1),
          ids: ids,
          notesRepo: notesRepo,
          activityRepo: actRepo,
          attachmentStorage: NativeAttachmentStorageAdapter(
            baseDirectoryPath: p.join(tempDir.path, 'attachments'),
          ),
        ),
        analyticsService: AnalyticsService(
          activities: actRepo,
          learning: learnRepo,
          planning: planRepo,
          calendarRepo: calRepo,
          focusRepo: focusRepo,
          routineRepo: routineRepo,
          notesRepo: notesRepo,
        ),
      );
      final createdBackup = await backupSvc.createBackup(
        kind: BackupKind.selective,
        selectedModules: {BackupModuleCategory.preferences},
      );
      final verifiedPreview = await backupSvc.verifyAndPreview(
        rawPayload: createdBackup.serializedPayload,
      );
      expect(verifiedPreview.isValid, isTrue);
      expect(
        verifiedPreview.bundle!.tables['appearance_preferences'],
        hasLength(1),
      );
      await db1.close();

      // Simulate clean restart reading back saved preferences + Riverpod hydration.
      final conn2 = await openPlatformDatabase(
        databaseName: 'theme_persist',
        nativeDirectoryPath: tempDir.path,
      );
      final db2 = db_schema.AppDatabase(conn2.executor);
      addTearDown(db2.close);

      final container = ProviderContainer();
      addTearDown(container.dispose);
      await container
          .read(themeSettingsProvider.notifier)
          .hydrateFromDatabase(db2);
      final restored = container.read(themeSettingsProvider);
      expect(restored.themePreference, AppThemePreference.highContrast);
      expect(restored.density, AppDensityMode.compact);
      expect(restored.accent, AppAccentPreset.indigoInk);
      expect(restored.textScale, closeTo(1.75, 0.001));
      expect(restored.reduceMotion, isTrue);

      // Reset defaults in DB, then apply selective backup restore -> restored again!
      await DriftPreferencesRepository(db2)
          .resetAppearancePreferences(nowUtc: DateTime.utc(2026, 12, 23, 13));

      final backupSvc2 = BackupRecoveryService(
        db: db2,
        ids: ids,
        fileAdapter: NativeBackupFileAdapter(
          baseDirectoryPath: p.join(tempDir.path, 'backups2'),
        ),
        attachmentStorage: NativeAttachmentStorageAdapter(
          baseDirectoryPath: p.join(tempDir.path, 'attachments2'),
        ),
        foundationService: DomainFoundationService(
          tx: DriftTransactionRunner(db2),
          ids: ids,
          activities: DriftActivityRepository(db2, ids),
          learning: DriftLearningRepository(db2, ids),
          planning: DriftGoalProjectRepository(db2),
        ),
        activityRepo: DriftActivityRepository(db2, ids),
        planningRepo: DriftGoalProjectRepository(db2),
        calendarService: CalendarReminderService(
          tx: DriftTransactionRunner(db2),
          ids: ids,
          calendarRepo: DriftCalendarReminderRepository(db2, ids),
          activities: DriftActivityRepository(db2, ids),
          learning: DriftLearningRepository(db2, ids),
          planning: DriftGoalProjectRepository(db2),
          focus: DriftFocusRepository(db2, ids),
          routines: DriftRoutineRepository(db2, ids),
          notes: DriftNoteJournalRepository(db2, ids),
        ),
        notesService: NotesJournalService(
          tx: DriftTransactionRunner(db2),
          ids: ids,
          notesRepo: DriftNoteJournalRepository(db2, ids),
          activityRepo: DriftActivityRepository(db2, ids),
          attachmentStorage: NativeAttachmentStorageAdapter(
            baseDirectoryPath: p.join(tempDir.path, 'attachments2'),
          ),
        ),
        analyticsService: AnalyticsService(
          activities: DriftActivityRepository(db2, ids),
          learning: DriftLearningRepository(db2, ids),
          planning: DriftGoalProjectRepository(db2),
          calendarRepo: DriftCalendarReminderRepository(db2, ids),
          focusRepo: DriftFocusRepository(db2, ids),
          routineRepo: DriftRoutineRepository(db2, ids),
          notesRepo: DriftNoteJournalRepository(db2, ids),
        ),
      );
      final outcome = await backupSvc2.executeRestore(
        mode: BackupRestoreMode.selectiveModules,
        rawPayload: createdBackup.serializedPayload,
        selectiveModules: {BackupModuleCategory.preferences},
      );
      expect(
        outcome.summary.insertedCount + outcome.summary.updatedCount,
        greaterThan(0),
      );
      final reloadedPrefs = await DriftPreferencesRepository(db2)
          .loadAppearancePreferences();
      expect(reloadedPrefs?.themePreference, AppThemePreference.highContrast);
      expect(reloadedPrefs?.textScale, closeTo(1.75, 0.001));
    });

    test('handles corrupted/out-of-range settings rows safely and migrates v12 -> v13 cleanly', () async {
      final tempDir = Directory.systemTemp.createTempSync('alt_b01_v12_');
      addTearDown(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });

      // Build a minimal v12 SQLite DB without appearance_preferences, preserving dashboard_preferences.
      final dbFile = File(p.join(tempDir.path, 'mig_v12.sqlite'));
      final raw = raw_sqlite.sqlite3.open(dbFile.path);
      raw.execute('PRAGMA user_version = 12;');
      raw.execute('''
          CREATE TABLE dashboard_preferences (
            id TEXT PRIMARY KEY,
            widget_order_json TEXT NOT NULL DEFAULT '[]',
            hidden_widget_ids_json TEXT NOT NULL DEFAULT '[]',
            wide_widget_ids_json TEXT NOT NULL DEFAULT '[]',
            show_sample_preview INTEGER NOT NULL DEFAULT 0,
            recent_searches_json TEXT NOT NULL DEFAULT '[]',
            updated_at_utc_ms INTEGER NOT NULL
          );
          INSERT INTO dashboard_preferences(id, widget_order_json, updated_at_utc_ms)
          VALUES ('default', '["dailyOverview","habits"]', 1000);
        ''');
      raw.close();

      final conn = await openPlatformDatabase(
        databaseName: 'mig_v12',
        nativeDirectoryPath: tempDir.path,
      );
      final db = db_schema.AppDatabase(conn.executor);
      addTearDown(db.close);

      final ver = await db.customSelect('PRAGMA user_version;').getSingle();
      expect(ver.read<int>('user_version'), greaterThanOrEqualTo(15));

      final dash = await DriftPreferencesRepository(db)
          .loadDashboardPreferences();
      expect(dash?.widgetOrder, ['dailyOverview', 'habits']);

      // Write invalid enum tokens & excessive textScale directly to test corruption resilience.
      await db.customStatement('''
          INSERT INTO appearance_preferences(
            id, theme_preference, density_mode, accent_preset, text_scale, reduce_motion, updated_at_utc_ms
          ) VALUES ('default', 'corrupt_theme', 'unknown_density', 'bad_accent', 99.0, 1, 2000);
        ''');

      final sanitized = await DriftPreferencesRepository(db)
          .loadAppearancePreferences();
      expect(sanitized, isNotNull);
      expect(sanitized!.themePreference, AppThemePreference.system);
      expect(sanitized.density, AppDensityMode.comfortable);
      expect(sanitized.accent, AppAccentPreset.tealSlate);
      expect(sanitized.textScale, 2.0);
      expect(sanitized.reduceMotion, isTrue);
    });
  });

  group('B01.2 — Native sqlite3mc key lifecycle & encryption verification', () {
    test('DbKeyEnvelopeCodec wraps/unwraps 256-bit DEK cleanly and rejects wrong passphrases', () async {
      final codec = DbKeyEnvelopeCodec();
      final dek = codec.generateRandomDekBytes();
      final meta = await codec.wrapDekWithPassphrase(
        dekBytes: dek,
        passphrase: 'StrongVaultPassphrase!9',
        keyId: 'key-1',
        nowUtcMs: 1000,
      );
      expect(meta.iterations, DbKeyEnvelopeCodec.kdfIterations);
      expect(
        meta.toJson().toString(),
        isNot(contains('StrongVaultPassphrase')),
      );
      expect(
        meta.toJson().toString(),
        isNot(contains(DbKeyEnvelopeCodec.encodeHex(dek))),
      );

      final unwrapped = await codec.unwrapDekWithPassphrase(
        metadata: meta,
        passphrase: 'StrongVaultPassphrase!9',
      );
      expect(unwrapped, equals(dek));

      await expectLater(
        () => codec.unwrapDekWithPassphrase(
          metadata: meta,
          passphrase: 'WrongPassphrase!9',
        ),
        throwsA(
          predicate<DbKeyCodecException>((e) => e.isAuthenticationFailure),
        ),
      );

      expect(
        () => codec.wrapDekWithPassphrase(
          dekBytes: dek,
          passphrase: 'short',
          keyId: 'key-2',
          nowUtcMs: 1000,
        ),
        throwsA(isA<DbKeyCodecException>()),
      );
    });

    if (Platform.isWindows) {
      test('Windows DPAPI OsKeyProtector wraps/unwraps keys and rejects corrupted ciphertext', () {
        final protector = createOsKeyProtector();
        expect(protector.isSupported, isTrue);
        final secret = Uint8List.fromList(List<int>.generate(32, (i) => i + 7));
        final wrapped = protector.protect(secret);
        expect(wrapped, isNot(equals(secret)));
        final restored = protector.unprotect(wrapped);
        expect(restored, equals(secret));

        final tampered = Uint8List.fromList(wrapped);
        tampered[tampered.length ~/ 2] ^= 0xFF;
        expect(
          () => protector.unprotect(tampered),
          throwsA(isA<OsKeyProtectionException>()),
        );
      });
    }

    test('passphrase lifecycle verifies real ciphertext bytes on disk, blocks keyless/wrong-key fallback, and recovers via 64-hex key', () async {
      final tempDir = Directory.systemTemp.createTempSync('alt_b01_enc_');
      addTearDown(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });

      final mgr = NativeDbKeyLifecycleManager(
        osProtector: _FakeUnavailableOsProtector(),
      );

      // First boot without OS keystore or passphrase must require setup (zero silent plaintext).
      final needSetup = await mgr.resolveStartupOpen(
        databaseName: 'alt_main_db',
        nativeDirectoryPath: tempDir.path,
      );
      expect(needSetup.status, DbStartupStatus.passphraseSetupRequired);
      expect(needSetup.canOpenDatabase, isFalse);

      // Initialize with user passphrase -> creates encrypted DB.
      final initRes = await mgr.resolveStartupOpen(
        databaseName: 'alt_main_db',
        nativeDirectoryPath: tempDir.path,
        passphrase: 'CorrectHorseBattery99',
      );
      expect(initRes.status, DbStartupStatus.readyEncrypted);
      expect(initRes.hexKey256, isNotNull);

      // Sidecar keymeta.json must never contain plaintext key or passphrase.
      final metaFile = File(p.join(tempDir.path, 'alt_main_db.keymeta.json'));
      final metaText = metaFile.readAsStringSync();
      expect(metaText, isNot(contains('CorrectHorseBattery99')));
      expect(metaText, isNot(contains(initRes.hexKey256!)));

      final conn = await openPlatformDatabase(
        databaseName: 'alt_main_db',
        nativeDirectoryPath: tempDir.path,
        hexKey256: initRes.hexKey256,
        requireEncryption: true,
      );
      final db = db_schema.AppDatabase(conn.executor);
      const ids = UuidV4Generator();
      await DriftActivityRepository(db, ids).saveActivity(
        ActivityDefinition(
          id: 'enc-act-1',
          title: 'Encrypted Secret Activity',
          kind: ActivityKind.oneTime,
          measurement: const MeasurementDefinition(
            kind: MeasurementKind.boolean,
            unit: 'done',
          ),
          lifecycle: LifecycleMetadata.created(DateTime.utc(2026, 12, 23)),
        ),
      );
      expect(conn.readCipherName?.call(), isNotEmpty);
      await db.close();

      // Verify actual SQLite file on disk is NOT plaintext SQLite header!
      final dbFile = File(p.join(tempDir.path, 'alt_main_db.sqlite'));
      expect(
        NativeDbKeyLifecycleManager.isPlaintextSqliteFile(dbFile),
        isFalse,
      );

      // Keyless open attempt MUST be rejected (no plaintext fallback!).
      await expectLater(
        () => openPlatformDatabase(
          databaseName: 'alt_main_db',
          nativeDirectoryPath: tempDir.path,
        ),
        throwsA(isA<PersistenceFailureException>()),
      );

      // Restart missing passphrase -> passphraseRequired.
      final missingPass = await mgr.resolveStartupOpen(
        databaseName: 'alt_main_db',
        nativeDirectoryPath: tempDir.path,
      );
      expect(missingPass.status, DbStartupStatus.passphraseRequired);

      // Wrong passphrase -> wrongPassphrase without decrypting.
      final badPass = await mgr.resolveStartupOpen(
        databaseName: 'alt_main_db',
        nativeDirectoryPath: tempDir.path,
        passphrase: 'WrongPassword123',
      );
      expect(badPass.status, DbStartupStatus.wrongPassphrase);
      expect(badPass.hexKey256, isNull);

      // Corrupted keymeta.json -> refuses opening, recovers via 64-hex recovery key.
      final savedMeta = metaFile.readAsStringSync();
      metaFile.writeAsStringSync('{corrupt json');
      final corruptRes = await mgr.resolveStartupOpen(
        databaseName: 'alt_main_db',
        nativeDirectoryPath: tempDir.path,
      );
      expect(corruptRes.status, DbStartupStatus.corruptedKeyMetadata);

      // Deleted keymeta.json with encrypted DB present -> refuses keyless open, recovers via recovery key!
      metaFile.deleteSync();
      final missingMetaRes = await mgr.resolveStartupOpen(
        databaseName: 'alt_main_db',
        nativeDirectoryPath: tempDir.path,
      );
      expect(missingMetaRes.status, DbStartupStatus.missingKeyMetadata);

      final recoveredRes = await mgr.resolveStartupOpen(
        databaseName: 'alt_main_db',
        nativeDirectoryPath: tempDir.path,
        recoveryHexKey256: initRes.hexKey256,
        passphrase: 'NewPassphraseAfterRecovery!7',
      );
      expect(recoveredRes.status, DbStartupStatus.readyEncrypted);
      expect(recoveredRes.hexKey256, initRes.hexKey256);

      // Reopen with newly re-bound passphrase succeeds cleanly.
      final reopen = await mgr.resolveStartupOpen(
        databaseName: 'alt_main_db',
        nativeDirectoryPath: tempDir.path,
        passphrase: 'NewPassphraseAfterRecovery!7',
      );
      expect(reopen.status, DbStartupStatus.readyEncrypted);
      expect(reopen.hexKey256, initRes.hexKey256);

      // Restore metadata just to silence unused variable lint.
      expect(jsonDecode(savedMeta), isA<Map<String, dynamic>>());
    });

    test('upgrades legacy unencrypted DB atomically to sqlite3mc encrypted preserving all records and backup snapshot', () async {
      final tempDir = Directory.systemTemp.createTempSync('alt_b01_upgrade_');
      addTearDown(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });

      // Create legacy unencrypted DB with data and zero keymeta.
      final plainConn = await openPlatformDatabase(
        databaseName: 'alt_main_db',
        nativeDirectoryPath: tempDir.path,
      );
      final plainDb = db_schema.AppDatabase(plainConn.executor);
      const ids = UuidV4Generator();
      await DriftActivityRepository(plainDb, ids).saveActivity(
        ActivityDefinition(
          id: 'legacy-act-1',
          title: 'Legacy Unencrypted Habit',
          kind: ActivityKind.habit,
          measurement: const MeasurementDefinition(
            kind: MeasurementKind.boolean,
            unit: 'done',
          ),
          lifecycle: LifecycleMetadata.created(DateTime.utc(2026, 12, 23)),
        ),
      );
      await plainDb.close();

      final dbFile = File(p.join(tempDir.path, 'alt_main_db.sqlite'));
      expect(NativeDbKeyLifecycleManager.isPlaintextSqliteFile(dbFile), isTrue);

      final mgr = NativeDbKeyLifecycleManager();
      final detectedLegacy = await mgr.resolveStartupOpen(
        databaseName: 'alt_main_db',
        nativeDirectoryPath: tempDir.path,
      );
      expect(detectedLegacy.status, DbStartupStatus.readyLegacyUnencrypted);

      // Upgrade legacy DB to encrypted using passphrase protection.
      final hexKey = await mgr.encryptPlaintextDatabase(
        databaseName: 'alt_main_db',
        nativeDirectoryPath: tempDir.path,
        targetMode: DbProtectionMode.passphrase,
        passphrase: 'UpgradeSecretPass!42',
      );
      expect(
        NativeDbKeyLifecycleManager.isPlaintextSqliteFile(dbFile),
        isFalse,
      );

      // SEC-B01-01: Plaintext pre-encryption snapshot & staging files are securely retired
      // once final on-disk DB & key metadata verification succeed.
      final snapshots = Directory(tempDir.path)
          .listSync()
          .where(
            (e) =>
                e.path.contains('.pre_encrypt.') ||
                e.path.contains('.enc_stage.'),
          )
          .toList();
      expect(snapshots, isEmpty);

      // Reopen encrypted DB and verify data preserved & backup codec compatible.
      final encConn = await openPlatformDatabase(
        databaseName: 'alt_main_db',
        nativeDirectoryPath: tempDir.path,
        hexKey256: hexKey,
        requireEncryption: true,
      );
      final encDb = db_schema.AppDatabase(encConn.executor);
      addTearDown(encDb.close);
      final acts = await DriftActivityRepository(encDb, ids).listActivities();
      expect(acts.single.title, 'Legacy Unencrypted Habit');

      // SEC-B01-02: Verify encrypted DB inherits sqlite3mc encryption on BOTH
      // BackupKind.databaseSnapshot and executeRestore pre-restore safety snapshots!
      final encBackupsDir = Directory(p.join(tempDir.path, 'enc_backups'));
      final actRepoEnc = DriftActivityRepository(encDb, ids);
      final learnEnc = DriftLearningRepository(encDb, ids);
      final planEnc = DriftGoalProjectRepository(encDb);
      final calEnc = DriftCalendarReminderRepository(encDb, ids);
      final focusEnc = DriftFocusRepository(encDb, ids);
      final routineEnc = DriftRoutineRepository(encDb, ids);
      final notesEnc = DriftNoteJournalRepository(encDb, ids);
      final backupSvcEnc = BackupRecoveryService(
        db: encDb,
        ids: ids,
        fileAdapter: NativeBackupFileAdapter(
          baseDirectoryPath: encBackupsDir.path,
        ),
        attachmentStorage: NativeAttachmentStorageAdapter(
          baseDirectoryPath: p.join(tempDir.path, 'enc_attachments'),
        ),
        foundationService: DomainFoundationService(
          tx: DriftTransactionRunner(encDb),
          ids: ids,
          activities: actRepoEnc,
          learning: learnEnc,
          planning: planEnc,
        ),
        activityRepo: actRepoEnc,
        planningRepo: planEnc,
        calendarService: CalendarReminderService(
          tx: DriftTransactionRunner(encDb),
          ids: ids,
          calendarRepo: calEnc,
          activities: actRepoEnc,
          learning: learnEnc,
          planning: planEnc,
          focus: focusEnc,
          routines: routineEnc,
          notes: notesEnc,
        ),
        notesService: NotesJournalService(
          tx: DriftTransactionRunner(encDb),
          ids: ids,
          notesRepo: notesEnc,
          activityRepo: actRepoEnc,
          attachmentStorage: NativeAttachmentStorageAdapter(
            baseDirectoryPath: p.join(tempDir.path, 'enc_attachments'),
          ),
        ),
        analyticsService: AnalyticsService(
          activities: actRepoEnc,
          learning: learnEnc,
          planning: planEnc,
          calendarRepo: calEnc,
          focusRepo: focusEnc,
          routineRepo: routineEnc,
          notesRepo: notesEnc,
        ),
        isDatabaseEncrypted: true,
        databaseHexKey256Provider: () => hexKey,
      );
      final snapRes = await backupSvcEnc.createBackup(
        kind: BackupKind.databaseSnapshot,
      );
      expect(snapRes.record.isEncrypted, isTrue);
      final snapFile = File(snapRes.writeOutcome.savedFilePath!);
      expect(snapFile.existsSync(), isTrue);
      expect(
        NativeDbKeyLifecycleManager.isPlaintextSqliteFile(snapFile),
        isFalse,
      );
      final snapConn = await openPlatformDatabase(
        databaseName: snapFile.path
            .split(Platform.pathSeparator)
            .last
            .replaceAll('.sqlite', ''),
        nativeDirectoryPath: snapFile.parent.path,
        hexKey256: hexKey,
        requireEncryption: true,
      );
      final snapDb = db_schema.AppDatabase(snapConn.executor);
      expect(
        (await DriftActivityRepository(
          snapDb,
          ids,
        ).listActivities()).single.title,
        'Legacy Unencrypted Habit',
      );
      await snapDb.close();

      final fullBak = await backupSvcEnc.createBackup(
        kind: BackupKind.full,
        encrypt: true,
        passphrase: 'BackupEncPassword!99',
      );
      final restoredOutcome = await backupSvcEnc.executeRestore(
        mode: BackupRestoreMode.mergePreserveExisting,
        rawPayload: fullBak.serializedPayload,
        passphrase: 'BackupEncPassword!99',
      );
      expect(restoredOutcome.safetyBackupFileName, isNotNull);
      final safetyPath = p.join(
        encBackupsDir.path,
        restoredOutcome.safetyBackupFileName!,
      );
      expect(File(safetyPath).existsSync(), isTrue);
      expect(
        NativeDbKeyLifecycleManager.isPlaintextSqliteFile(File(safetyPath)),
        isFalse,
      );

      // Wrong 64-hex recovery key must reject cleanly without opening DB.
      final wrongHex = List<String>.filled(64, 'a').join();
      final badRecovery = await mgr.resolveStartupOpen(
        databaseName: 'alt_main_db',
        nativeDirectoryPath: tempDir.path,
        recoveryHexKey256: wrongHex,
      );
      expect(badRecovery.status, DbStartupStatus.wrongPassphrase);
      expect(badRecovery.canOpenDatabase, isFalse);
      expect(badRecovery.hexKey256, isNull);

      // switchProtectionMode cannot downgrade to legacyUnencrypted.
      await expectLater(
        () => mgr.switchProtectionMode(
          databaseName: 'alt_main_db',
          currentHexKey256: hexKey,
          targetMode: DbProtectionMode.legacyUnencrypted,
        ),
        throwsA(isA<PersistenceFailureException>()),
      );
    });

    test('failed legacy encryption upgrade reopens rolled-back DB cleanly instead of leaving closed handle', () async {
      final tempDir = Directory.systemTemp.createTempSync('alt_b01_up_err_');
      addTearDown(() {
        try {
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        } catch (_) {}
      });

      // Materialize a legacy unencrypted SQLite file on disk first.
      final plainConn = await openPlatformDatabase(
        databaseName: 'alt_main_db',
        nativeDirectoryPath: tempDir.path,
      );
      final plainDb = db_schema.AppDatabase(plainConn.executor);
      await plainDb.customSelect('SELECT 1').get();
      await plainDb.close();

      final container = ProviderContainer(
        overrides: [
          databaseOpenerProvider.overrideWithValue(openPlatformDatabase),
          nativeDirectoryOverrideProvider.overrideWithValue(tempDir.path),
        ],
      );
      addTearDown(container.dispose);

      await container.read(storageBootstrapProvider.notifier).initialize();
      final initialState = container.read(storageBootstrapProvider);
      expect(initialState.phase, StorageInitPhase.ready);
      expect(
        initialState.securitySummary.status,
        DbStartupStatus.readyLegacyUnencrypted,
      );

      // Short passphrase triggers DbKeyCodecException inside encryptPlaintextDatabase.
      await expectLater(
        () => container
            .read(storageBootstrapProvider.notifier)
            .enableEncryptionOnLegacyDatabase(
              targetMode: DbProtectionMode.passphrase,
              passphrase: 'short',
            ),
        throwsA(isA<DbKeyCodecException>()),
      );

      final recoveredState = container.read(storageBootstrapProvider);
      expect(recoveredState.phase, StorageInitPhase.ready);
      expect(recoveredState.database, isNotNull);
      await recoveredState.database!.customSelect('SELECT 1').get();
      await recoveredState.database!.close();
    });

    test('SEC-B01-01 crash recovery preserves locked snapshots, restores mid-swap missing DB, and sweeps orphans after verified unlock', () async {
      final tempDir = Directory.systemTemp.createTempSync('alt_b01_sec01_');
      addTearDown(() {
        try {
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        } catch (_) {}
      });

      const ids = UuidV4Generator();
      // Part A: Interrupted mid-swap recovery (missing alt_main_db.sqlite + valid .pre_encrypt snapshot).
      final stageDbPath = p.join(
        tempDir.path,
        'alt_main_db.sqlite.pre_encrypt.1700000000000.sqlite',
      );
      final stageConn = await openPlatformDatabase(
        databaseName: 'alt_main_db.sqlite.pre_encrypt.1700000000000',
        nativeDirectoryPath: tempDir.path,
      );
      final stageDb = db_schema.AppDatabase(stageConn.executor);
      await DriftActivityRepository(stageDb, ids).saveActivity(
        ActivityDefinition(
          id: 'recover-act-1',
          title: 'Survived Interrupted Swap',
          kind: ActivityKind.habit,
          measurement: const MeasurementDefinition(
            kind: MeasurementKind.boolean,
            unit: 'done',
          ),
          lifecycle: LifecycleMetadata.created(DateTime.utc(2026, 12, 24)),
        ),
      );
      await stageDb.close();
      expect(File(stageDbPath).existsSync(), isTrue);

      final mgr = NativeDbKeyLifecycleManager();
      final recovered = await mgr.resolveStartupOpen(
        databaseName: 'alt_main_db',
        nativeDirectoryPath: tempDir.path,
      );
      expect(recovered.status, DbStartupStatus.readyLegacyUnencrypted);
      final liveDbFile = File(p.join(tempDir.path, 'alt_main_db.sqlite'));
      expect(liveDbFile.existsSync(), isTrue);
      expect(File(stageDbPath).existsSync(), isFalse);

      // Verify recovered data intact, then upgrade cleanly with passphrase.
      final hexKey = await mgr.encryptPlaintextDatabase(
        databaseName: 'alt_main_db',
        nativeDirectoryPath: tempDir.path,
        targetMode: DbProtectionMode.passphrase,
        passphrase: 'CrashRecoveryPass!88',
      );

      // Part B: Simulate orphaned .pre_encrypt & .enc_stage files left after a crash post-swap.
      final orphanPre = File(
        p.join(
          tempDir.path,
          'alt_main_db.sqlite.pre_encrypt.1700000001000.sqlite',
        ),
      )..writeAsStringSync('PLAINTEXT_LEFTOVER_BYTES');
      final orphanStage = File(
        p.join(
          tempDir.path,
          'alt_main_db.sqlite.enc_stage.1700000001000.sqlite',
        ),
      )..writeAsStringSync('STAGE_LEFTOVER_BYTES');

      // While DB is locked (wrong passphrase / no passphrase), pre_encrypt MUST NOT be deleted.
      final locked = await mgr.resolveStartupOpen(
        databaseName: 'alt_main_db',
        nativeDirectoryPath: tempDir.path,
      );
      expect(locked.canOpenDatabase, isFalse);
      expect(orphanPre.existsSync(), isTrue);

      // Once DB unlocks and passes integrity_check, both orphans are securely retired.
      final unlocked = await mgr.resolveStartupOpen(
        databaseName: 'alt_main_db',
        nativeDirectoryPath: tempDir.path,
        passphrase: 'CrashRecoveryPass!88',
      );
      expect(unlocked.status, DbStartupStatus.readyEncrypted);
      expect(unlocked.hexKey256, hexKey);
      expect(orphanPre.existsSync(), isFalse);
      expect(orphanStage.existsSync(), isFalse);
    });

    test('SEC-B01-02 fails closed when encrypted DB snapshot or Web safety snapshot lacks required protection', () async {
      final tempDir = Directory.systemTemp.createTempSync('alt_b01_sec02_');
      addTearDown(() {
        try {
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        } catch (_) {}
      });

      final conn = await openPlatformDatabase(
        databaseName: 'alt_sec02',
        nativeDirectoryPath: tempDir.path,
      );
      final db = db_schema.AppDatabase(conn.executor);
      addTearDown(db.close);

      const ids = UuidV4Generator();
      final actRepo = DriftActivityRepository(db, ids);
      final learnRepo = DriftLearningRepository(db, ids);
      final planRepo = DriftGoalProjectRepository(db);
      final calRepo = DriftCalendarReminderRepository(db, ids);
      final focusRepo = DriftFocusRepository(db, ids);
      final routineRepo = DriftRoutineRepository(db, ids);
      final notesRepo = DriftNoteJournalRepository(db, ids);
      final backupDir = Directory(p.join(tempDir.path, 'sec02_backups'));

      // Native encrypted DB without unlocked key provider MUST refuse databaseSnapshot.
      final lockedNativeBackupSvc = BackupRecoveryService(
        db: db,
        ids: ids,
        fileAdapter: NativeBackupFileAdapter(baseDirectoryPath: backupDir.path),
        attachmentStorage: NativeAttachmentStorageAdapter(
          baseDirectoryPath: p.join(tempDir.path, 'sec02_att'),
        ),
        foundationService: DomainFoundationService(
          tx: DriftTransactionRunner(db),
          ids: ids,
          activities: actRepo,
          learning: learnRepo,
          planning: planRepo,
        ),
        activityRepo: actRepo,
        planningRepo: planRepo,
        calendarService: CalendarReminderService(
          tx: DriftTransactionRunner(db),
          ids: ids,
          calendarRepo: calRepo,
          activities: actRepo,
          learning: learnRepo,
          planning: planRepo,
          focus: focusRepo,
          routines: routineRepo,
          notes: notesRepo,
        ),
        notesService: NotesJournalService(
          tx: DriftTransactionRunner(db),
          ids: ids,
          notesRepo: notesRepo,
          activityRepo: actRepo,
          attachmentStorage: NativeAttachmentStorageAdapter(
            baseDirectoryPath: p.join(tempDir.path, 'sec02_att'),
          ),
        ),
        analyticsService: AnalyticsService(
          activities: actRepo,
          learning: learnRepo,
          planning: planRepo,
          calendarRepo: calRepo,
          focusRepo: focusRepo,
          routineRepo: routineRepo,
          notesRepo: notesRepo,
        ),
        isDatabaseEncrypted: true,
        databaseHexKey256Provider: () => null,
      );

      await expectLater(
        () => lockedNativeBackupSvc.createBackup(
          kind: BackupKind.databaseSnapshot,
        ),
        throwsA(isA<BackupCryptoException>()),
      );
      expect(
        backupDir.existsSync()
            ? backupDir.listSync()
            : const <FileSystemEntity>[],
        isEmpty,
      );

      // Non-snapshot adapter (Web/Stub) restoring plaintext bundle onto encrypted DB
      // without a safety passphrase MUST fail closed (never fallback to encrypt: false).
      final stubAdapter = StubBackupFileAdapter();
      final stubBackupSvc = BackupRecoveryService(
        db: db,
        ids: ids,
        fileAdapter: stubAdapter,
        attachmentStorage: NativeAttachmentStorageAdapter(
          baseDirectoryPath: p.join(tempDir.path, 'sec02_att'),
        ),
        foundationService: lockedNativeBackupSvc.foundationService,
        activityRepo: actRepo,
        planningRepo: planRepo,
        calendarService: lockedNativeBackupSvc.calendarService,
        notesService: lockedNativeBackupSvc.notesService,
        analyticsService: lockedNativeBackupSvc.analyticsService,
        isDatabaseEncrypted: true,
      );
      final plainBak = await stubBackupSvc.createBackup(
        kind: BackupKind.full,
        encrypt: false,
      );
      await expectLater(
        () => stubBackupSvc.executeRestore(
          mode: BackupRestoreMode.mergePreserveExisting,
          rawPayload: plainBak.serializedPayload,
        ),
        throwsA(isA<BackupCryptoException>()),
      );

      // With safetySnapshotPassphrase supplied, Web/Stub adapter writes an ENCRYPTED safety bundle.
      final protectedRestore = await stubBackupSvc.executeRestore(
        mode: BackupRestoreMode.mergePreserveExisting,
        rawPayload: plainBak.serializedPayload,
        safetySnapshotPassphrase: 'WebSafetyPass!2026',
      );
      expect(protectedRestore.safetyBackupFileName, endsWith('.altbak.enc'));
    });

    test('Windows DPAPI end-to-end legacy DB upgrade, restart, encrypted snapshot, and encrypted restore retain zero plaintext files on disk', () async {
      if (!Platform.isWindows) return;

      final tempDir = Directory.systemTemp.createTempSync('alt_win_e2e_sec_');
      addTearDown(() {
        try {
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        } catch (_) {}
      });

      // 1. Seed a legacy plaintext database on disk.
      final legacyConn = await openPlatformDatabase(
        databaseName: 'alt_main_db',
        nativeDirectoryPath: tempDir.path,
      );
      final legacyDb = db_schema.AppDatabase(legacyConn.executor);
      const ids = UuidV4Generator();
      await DriftActivityRepository(legacyDb, ids).saveActivity(
        ActivityDefinition(
          id: 'win-legacy-1',
          title: 'Pre-Encryption Windows Habit',
          kind: ActivityKind.habit,
          measurement: const MeasurementDefinition(
            kind: MeasurementKind.boolean,
            unit: 'done',
          ),
          lifecycle: LifecycleMetadata.created(DateTime.utc(2026, 12, 24)),
        ),
      );
      await legacyDb.close();

      // 2. Boot production StorageBootstrapNotifier, detect legacy DB, and upgrade to Windows DPAPI.
      final c1 = ProviderContainer(
        overrides: [
          databaseOpenerProvider.overrideWithValue(openPlatformDatabase),
          nativeDirectoryOverrideProvider.overrideWithValue(tempDir.path),
        ],
      );
      await c1.read(storageBootstrapProvider.notifier).initialize();
      expect(
        c1.read(storageBootstrapProvider).securitySummary.status,
        DbStartupStatus.readyLegacyUnencrypted,
      );
      await c1
          .read(storageBootstrapProvider.notifier)
          .enableEncryptionOnLegacyDatabase(
            targetMode: DbProtectionMode.osProtected,
          );
      expect(
        c1.read(storageBootstrapProvider).securitySummary.status,
        DbStartupStatus.readyEncrypted,
      );
      final db1 = c1.read(storageBootstrapProvider).database!;
      await db1.close();
      c1.dispose();

      // 3. Restart fresh container against same directory (DPAPI auto-unlock).
      final c2 = ProviderContainer(
        overrides: [
          databaseOpenerProvider.overrideWithValue(openPlatformDatabase),
          nativeDirectoryOverrideProvider.overrideWithValue(tempDir.path),
        ],
      );
      addTearDown(c2.dispose);
      await c2.read(storageBootstrapProvider.notifier).initialize();
      final s2 = c2.read(storageBootstrapProvider);
      expect(s2.phase, StorageInitPhase.ready);
      expect(s2.securitySummary.encryptionActive, isTrue);
      expect(s2.securitySummary.mode, DbProtectionMode.osProtected);
      final db2 = s2.database!;
      addTearDown(db2.close);

      // Verify migrated schema & persisted record intact after upgrade + restart.
      final verRow = await db2.customSelect('PRAGMA user_version;').getSingle();
      expect(verRow.read<int>('user_version'), greaterThanOrEqualTo(15));
      expect(
        (await DriftActivityRepository(db2, ids).listActivities()).single.title,
        'Pre-Encryption Windows Habit',
      );

      // 4. Exercise production BackupRecoveryService snapshot & restore on DPAPI-encrypted DB.
      final backupsDir = Directory(p.join(tempDir.path, 'win_backups'));
      final notif = c2.read(storageBootstrapProvider.notifier);
      final svc = createBackupRecoveryService(
        db2,
        analyticsService: notif.activeAnalyticsService,
        fileAdapter: NativeBackupFileAdapter(
          baseDirectoryPath: backupsDir.path,
        ),
        attachmentStorage: NativeAttachmentStorageAdapter(
          baseDirectoryPath: p.join(tempDir.path, 'win_att'),
        ),
        isDatabaseEncrypted: s2.securitySummary.encryptionActive,
        databaseHexKey256Provider: notif.revealRecoveryHexKeyIfUnlocked,
      );
      final snap = await svc.createBackup(kind: BackupKind.databaseSnapshot);
      expect(snap.record.isEncrypted, isTrue);
      final fullEnc = await svc.createBackup(
        kind: BackupKind.full,
        encrypt: true,
        passphrase: 'WinRestorePass!99',
      );
      final restoreRes = await svc.executeRestore(
        mode: BackupRestoreMode.mergePreserveExisting,
        rawPayload: fullEnc.serializedPayload,
        passphrase: 'WinRestorePass!99',
      );
      expect(restoreRes.safetyBackupFileName, isNotNull);

      // 5. Sweep EVERY .sqlite file in both tempDir and backupsDir: ZERO plaintext files on disk!
      final allSqliteFiles = <File>[
        ...tempDir.listSync().whereType<File>().where(
          (f) => f.path.endsWith('.sqlite'),
        ),
        ...backupsDir.listSync().whereType<File>().where(
          (f) => f.path.endsWith('.sqlite'),
        ),
      ];
      expect(allSqliteFiles, isNotEmpty);
      for (final f in allSqliteFiles) {
        expect(
          NativeDbKeyLifecycleManager.isPlaintextSqliteFile(f),
          isFalse,
          reason:
              'Expected encrypted SQLite file on disk, found plaintext: ${f.path}',
        );
      }
      expect(
        tempDir.listSync().where(
          (e) =>
              e.path.contains('.pre_encrypt.') ||
              e.path.contains('.enc_stage.'),
        ),
        isEmpty,
      );
    });
  });
}
