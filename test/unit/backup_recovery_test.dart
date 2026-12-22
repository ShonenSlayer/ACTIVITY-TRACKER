import 'dart:convert';
import 'dart:io';

import 'package:activity_learning_tracker/application/services/analytics_service.dart';
import 'package:activity_learning_tracker/application/services/backup_recovery_service.dart';
import 'package:activity_learning_tracker/application/services/calendar_reminder_service.dart';
import 'package:activity_learning_tracker/application/services/domain_services.dart';
import 'package:activity_learning_tracker/application/services/notes_journal_service.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/core/units/measurement.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/goal.dart';
import 'package:activity_learning_tracker/domain/entities/project_task.dart';
import 'package:activity_learning_tracker/domain/entities/taxonomy.dart';
import 'package:activity_learning_tracker/domain/services/backup_bundle_codec.dart';
import 'package:activity_learning_tracker/domain/services/backup_crypto_codec.dart';
import 'package:activity_learning_tracker/domain/services/csv_portability_codec.dart';
import 'package:activity_learning_tracker/infrastructure/attachments/attachment_storage_native.dart';
import 'package:activity_learning_tracker/infrastructure/backup/backup_file_native.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/database/connection/db_connection_native.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_activity_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_backup_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_calendar_reminder_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_focus_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_goal_project_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_learning_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_note_journal_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_routine_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_transaction_runner.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

class _TestEnv {
  _TestEnv({
    required this.tempDir,
    required this.db,
    required this.fileAdapter,
    required this.attachmentStorage,
    required this.service,
    required this.activityRepo,
    required this.learningRepo,
    required this.planningRepo,
    required this.notesService,
    required this.foundation,
  });

  final Directory tempDir;
  final db_schema.AppDatabase db;
  final NativeBackupFileAdapter fileAdapter;
  final NativeAttachmentStorageAdapter attachmentStorage;
  final BackupRecoveryService service;
  final DriftActivityRepository activityRepo;
  final DriftLearningRepository learningRepo;
  final DriftGoalProjectRepository planningRepo;
  final NotesJournalService notesService;
  final DomainFoundationService foundation;

  Future<void> dispose() async {
    await db.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  }
}

Future<_TestEnv> _openEnv(String prefix) async {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final tempDir = Directory.systemTemp.createTempSync(prefix);
  final conn = await openPlatformDatabase(
    databaseName: 'backup_test_db',
    nativeDirectoryPath: tempDir.path,
  );
  final db = db_schema.AppDatabase(conn.executor);
  const ids = UuidV4Generator();
  final tx = DriftTransactionRunner(db);
  final activityRepo = DriftActivityRepository(db, ids);
  final learningRepo = DriftLearningRepository(db, ids);
  final planningRepo = DriftGoalProjectRepository(db, ids);
  final calendarRepo = DriftCalendarReminderRepository(db, ids);
  final focusRepo = DriftFocusRepository(db, ids);
  final routineRepo = DriftRoutineRepository(db, ids);
  final notesRepo = DriftNoteJournalRepository(db, ids);

  final fileAdapter = NativeBackupFileAdapter(
    baseDirectoryPath: p.join(tempDir.path, 'backups'),
  );
  final attachmentStorage = NativeAttachmentStorageAdapter(
    baseDirectoryPath: p.join(tempDir.path, 'attachments'),
  );

  final foundation = DomainFoundationService(
    tx: tx,
    ids: ids,
    activities: activityRepo,
    learning: learningRepo,
    planning: planningRepo,
  );
  final calendarService = CalendarReminderService(
    tx: tx,
    ids: ids,
    calendarRepo: calendarRepo,
    activities: activityRepo,
    learning: learningRepo,
    planning: planningRepo,
    focus: focusRepo,
    routines: routineRepo,
    notes: notesRepo,
  );
  final notesService = NotesJournalService(
    tx: tx,
    ids: ids,
    notesRepo: notesRepo,
    activityRepo: activityRepo,
    attachmentStorage: attachmentStorage,
  );
  final analyticsService = AnalyticsService(
    activities: activityRepo,
    learning: learningRepo,
    planning: planningRepo,
    calendarRepo: calendarRepo,
    focusRepo: focusRepo,
    routineRepo: routineRepo,
    notesRepo: notesRepo,
  );
  final service = BackupRecoveryService(
    db: db,
    ids: ids,
    fileAdapter: fileAdapter,
    attachmentStorage: attachmentStorage,
    foundationService: foundation,
    activityRepo: activityRepo,
    planningRepo: planningRepo,
    calendarService: calendarService,
    notesService: notesService,
    analyticsService: analyticsService,
  );

  return _TestEnv(
    tempDir: tempDir,
    db: db,
    fileAdapter: fileAdapter,
    attachmentStorage: attachmentStorage,
    service: service,
    activityRepo: activityRepo,
    learningRepo: learningRepo,
    planningRepo: planningRepo,
    notesService: notesService,
    foundation: foundation,
  );
}

void main() {
  test(
    'Schema migration v10 -> v11 creates backup tables and indexes cleanly',
    () async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      final dir = Directory.systemTemp.createTempSync('alt_mig_v10_v11_');
      addTearDown(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        if (dir.existsSync()) {
          dir.deleteSync(recursive: true);
        }
      });
      final dbPath = p.join(dir.path, 'legacy_v10.sqlite');
      final raw = raw_sqlite.sqlite3.open(dbPath);
      raw.execute('PRAGMA user_version = 10;');
      raw.execute(
        'CREATE TABLE categories (id TEXT NOT NULL PRIMARY KEY, name TEXT NOT NULL, parent_id TEXT, color_hex TEXT NOT NULL DEFAULT "#000000", created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, version INTEGER NOT NULL DEFAULT 1);',
      );
      raw.execute(
        "INSERT INTO categories(id, name, created_at_utc_ms, updated_at_utc_ms) VALUES ('c1', 'Legacy Cat', 1000, 1000);",
      );
      raw.close();

      final conn = await openPlatformDatabase(
        databaseName: 'legacy_v10',
        nativeDirectoryPath: dir.path,
      );
      final db = db_schema.AppDatabase(conn.executor);
      addTearDown(db.close);

      final rows = await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type='table' AND name IN ('backup_records', 'backup_preferences');",
          )
          .get();
      expect(rows.map((r) => r.read<String>('name')).toSet(), {
        'backup_records',
        'backup_preferences',
      });
      final cats = await db.customSelect('SELECT name FROM categories;').get();
      expect(cats.single.read<String>('name'), 'Legacy Cat');
      expect(db.schemaVersion, greaterThanOrEqualTo(11));
    },
  );

  test('Full backup & replaceAll restore preserves hierarchy, FTS, and disk attachments with automatic pre-restore safety snapshot', () async {
    final env = await _openEnv('alt_p11_full_');
    addTearDown(env.dispose);

    final now = DateTime.utc(2026, 12, 18, 9, 0);
    const ids = UuidV4Generator();
    final catParentId = ids.nextId();
    final catChildId = ids.nextId();
    final actId = ids.nextId();
    final goalId = ids.nextId();
    final parentTaskId = ids.nextId();
    final childTaskId = ids.nextId();

    // Seed self-referential Category hierarchy & Activity
    await env.activityRepo.saveCategory(
      Category(
        id: catParentId,
        name: 'Engineering',
        lifecycle: LifecycleMetadata.created(now),
      ),
    );
    await env.activityRepo.saveCategory(
      Category(
        id: catChildId,
        name: 'Systems',
        parentId: catParentId,
        lifecycle: LifecycleMetadata.created(now),
      ),
    );
    await env.foundation.saveActivityBundle(
      activity: ActivityDefinition(
        id: actId,
        title: 'Deep Reading',
        categoryId: catChildId,
        kind: ActivityKind.habit,
        measurement: const MeasurementDefinition(
          kind: MeasurementKind.duration,
          unit: 'min',
          targetValue: 30,
        ),
        lifecycle: LifecycleMetadata.created(now),
      ),
      nowUtc: now,
    );

    // Seed Goal + Parent/Child self-FK Task
    await env.planningRepo.saveGoal(
      Goal(
        id: goalId,
        title: 'Ship Reliable Backups',
        horizon: GoalHorizon.shortTerm,
        progressBasis: GoalProgressBasis.milestones,
        status: GoalStatus.active,
        lifecycle: LifecycleMetadata.created(now),
      ),
    );
    await env.foundation.saveTaskBundle(
      task: TaskItem(
        id: parentTaskId,
        title: 'Parent Task',
        status: TaskStatus.inProgress,
        priority: TaskPriority.high,
        linkedGoalId: goalId,
        linkedActivityId: actId,
        lifecycle: LifecycleMetadata.created(now),
      ),
      nowUtc: now,
    );
    await env.foundation.saveTaskBundle(
      task: TaskItem(
        id: childTaskId,
        title: 'Child Subtask',
        parentTaskId: parentTaskId,
        status: TaskStatus.todo,
        priority: TaskPriority.medium,
        lifecycle: LifecycleMetadata.created(now),
      ),
      nowUtc: now,
    );

    // Seed Note + disk Attachment (valid PNG header)
    final note = await env.notesService.saveNoteWithHistory(
      title: 'Recovery Design Architecture',
      body: 'Verify PBKDF2 and SHA-256 atomic writes',
      nowUtc: now,
    );
    final pngBytes = <int>[
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, // PNG magic bytes
      1, 2, 3, 4, 5, 6, 7, 8,
    ];
    final attachment = await env.notesService.attachBytesToNote(
      noteId: note.id,
      rawFileName: 'diagram.png',
      mimeType: 'image/png',
      bytes: pngBytes,
      nowUtc: now,
    );

    // 1. Create Full Backup
    final backupResult = await env.service.createBackup(kind: BackupKind.full);
    expect(backupResult.record.status, 'verified');
    expect(backupResult.record.attachmentCount, 1);
    expect(
      await env.fileAdapter.fileExists(backupResult.record.filePath!),
      isTrue,
    );

    // Ensure no leftover .part temporary files exist
    final backupDirEntries = Directory(p.dirname(backupResult.record.filePath!))
        .listSync();
    expect(backupDirEntries.any((f) => f.path.contains('.part.')), isFalse);

    // Also verify Database-Only VACUUM INTO snapshot
    final snapshotResult = await env.service.createBackup(
      kind: BackupKind.databaseSnapshot,
    );
    expect(snapshotResult.record.backupKind, 'databaseSnapshot');
    final rawSnap = raw_sqlite.sqlite3.open(snapshotResult.record.filePath!);
    final snapCheck = rawSnap.select('PRAGMA integrity_check;');
    expect(snapCheck.first.values.first, 'ok');
    rawSnap.close();

    // 2. Wipe active records & delete attachment file from disk
    await env.db.customStatement('DELETE FROM attachments;');
    await env.attachmentStorage.deleteFile(attachment.relativeStoragePath);
    expect(
      await env.attachmentStorage.fileExists(attachment.relativeStoragePath),
      isFalse,
    );
    await env.db.customStatement('DELETE FROM notes;');
    await env.db.customStatement('DELETE FROM tasks;');
    await env.db.customStatement('DELETE FROM goals;');
    await env.db.customStatement('DELETE FROM activity_definitions;');
    await env.db.customStatement('DELETE FROM categories;');

    // 3. Execute Full Replacement Restore from saved backup file
    final restoreOutcome = await env.service.executeRestore(
      mode: BackupRestoreMode.replaceAll,
      filePath: backupResult.record.filePath,
    );
    expect(restoreOutcome.safetyBackupFileName, isNotNull);
    expect(restoreOutcome.restoredAttachmentsCount, 1);

    // 4. Verify all restored data, FTS index, and binary disk bytes
    final restoredActivities = await env.activityRepo.listActivities();
    expect(restoredActivities.single.title, 'Deep Reading');
    final restoredTasks = await env.planningRepo.listTasks();
    expect(restoredTasks.length, 2);

    final restoredBytes = await env.attachmentStorage.readBytes(
      attachment.relativeStoragePath,
    );
    expect(restoredBytes, pngBytes);

    final ftsIds = await env.notesService.notesRepo.searchNoteIds('atomic');
    expect(ftsIds, [note.id]);

    final diag = await env.service.runDiagnostics();
    expect(diag.integrityPassed, isTrue);
    expect(diag.foreignKeyViolationCount, 0);
    expect(diag.missingAttachmentIds, isEmpty);
  });

  test('AES-256-GCM encryption hides plaintext, rejects wrong password & tampering, and never falls back to plaintext', () async {
    final env = await _openEnv('alt_p11_crypto_');
    addTearDown(env.dispose);

    final now = DateTime.utc(2026, 12, 18, 10, 0);
    await env.notesService.saveNoteWithHistory(
      title: 'TOP_SECRET_JOURNAL_HEADING',
      body: 'Sensitive personal journal entry',
      nowUtc: now,
    );

    // Weak/empty passphrase refused without writing plaintext
    await expectLater(
      () => env.service.createBackup(
        kind: BackupKind.full,
        encrypt: true,
        passphrase: 'short',
      ),
      throwsA(isA<BackupCryptoException>()),
    );

    final encryptedRes = await env.service.createBackup(
      kind: BackupKind.full,
      encrypt: true,
      passphrase: 'StrongPassphrase!2026',
    );
    expect(encryptedRes.record.isEncrypted, isTrue);
    expect(
      encryptedRes.serializedPayload.contains('TOP_SECRET_JOURNAL_HEADING'),
      isFalse,
    );
    expect(
      encryptedRes.serializedPayload.contains('StrongPassphrase!2026'),
      isFalse,
    );

    // Missing password fails clearly
    final missingPw = await env.service.verifyAndPreview(
      rawPayload: encryptedRes.serializedPayload,
    );
    expect(missingPw.isValid, isFalse);

    // Wrong password rejected cleanly
    final wrongPw = await env.service.verifyAndPreview(
      rawPayload: encryptedRes.serializedPayload,
      passphrase: 'WrongPassphrase!2026',
    );
    expect(wrongPw.isValid, isFalse);
    expect(wrongPw.errors.single, contains('wrong backup password'));

    // Tampered ciphertext rejected via GCM authentication tag
    final envJson =
        jsonDecode(encryptedRes.serializedPayload) as Map<String, dynamic>;
    final ctBytes = base64Decode(envJson['ciphertextB64'] as String);
    ctBytes[0] ^= 0xFF;
    envJson['ciphertextB64'] = base64Encode(ctBytes);
    final tamperedRes = await env.service.verifyAndPreview(
      rawPayload: jsonEncode(envJson),
      passphrase: 'StrongPassphrase!2026',
    );
    expect(tamperedRes.isValid, isFalse);

    // Valid password passes SHA-256 + GCM verification
    final validRes = await env.service.verifyAndPreview(
      rawPayload: encryptedRes.serializedPayload,
      passphrase: 'StrongPassphrase!2026',
    );
    expect(validRes.isValid, isTrue);
    expect(validRes.manifest!.totalRecordCount, greaterThan(0));
  });

  test('Bundle verification rejects hash tampering, path traversal, future schema, unknown tables, and truncated payloads', () async {
    final env = await _openEnv('alt_p11_tamper_');
    addTearDown(env.dispose);

    final now = DateTime.utc(2026, 12, 18, 11, 0);
    await env.notesService.saveNoteWithHistory(
      title: 'Integrity Seed',
      body: 'Payload',
      nowUtc: now,
    );
    final res = await env.service.createBackup(kind: BackupKind.full);
    final base = jsonDecode(res.serializedPayload) as Map<String, dynamic>;

    // 1. Truncated JSON
    final trunc = await env.service.verifyAndPreview(
      rawPayload: res.serializedPayload.substring(0, 30),
    );
    expect(trunc.isValid, isFalse);

    // 2. Modified row data without updating table SHA-256
    final tamperedRow =
        jsonDecode(res.serializedPayload) as Map<String, dynamic>;
    final tablesMap = tamperedRow['tables'] as Map<String, dynamic>;
    final notesRows = (tablesMap['notes'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    notesRows.first['title'] = 'FORGED';
    final hashFail = await env.service.verifyAndPreview(
      rawPayload: jsonEncode(tamperedRow),
    );
    expect(hashFail.isValid, isFalse);
    expect(hashFail.errors.single, contains('SHA-256'));

    // 3. Future schema version refused
    final futureSchema =
        jsonDecode(res.serializedPayload) as Map<String, dynamic>;
    (futureSchema['manifest'] as Map<String, dynamic>)['schemaVersion'] = 999;
    final schemaFail = await env.service.verifyAndPreview(
      rawPayload: jsonEncode(futureSchema),
    );
    expect(schemaFail.isValid, isFalse);
    expect(schemaFail.errors.single, contains('v999'));

    // 4. Unexpected rogue table refused
    final rogueTable =
        jsonDecode(res.serializedPayload) as Map<String, dynamic>;
    (rogueTable['tables'] as Map<String, dynamic>)['evil_table'] = <Object>[];
    final rogueFail = await env.service.verifyAndPreview(
      rawPayload: jsonEncode(rogueTable),
    );
    expect(rogueFail.isValid, isFalse);

    // 5. Attachment path traversal refused at codec decode
    final traversalJson =
        jsonDecode(res.serializedPayload) as Map<String, dynamic>;
    final attsList = traversalJson['attachments'] as List<dynamic>;
    attsList.add(<String, dynamic>{
      'attachmentId': 'att-evil',
      'safeFileName': '../../evil.exe',
      'mimeType': 'application/octet-stream',
      'sizeBytes': 1,
      'sha256Hex': sha256.convert([1]).toString(),
      'availability': 'metadata_only_web',
    });
    expect(
      () =>
          const BackupBundleCodec().decodeAndVerify(jsonEncode(traversalJson)),
      throwsA(isA<BackupBundleException>()),
    );
    expect(base['manifest'], isNotNull);
  });

  test('Selective backup never pulls excluded private Notes and explicitly discloses unresolved cross-module refs', () async {
    final env = await _openEnv('alt_p11_selective_');
    addTearDown(env.dispose);

    final now = DateTime.utc(2026, 12, 18, 12, 0);
    const ids = UuidV4Generator();
    final actId = ids.nextId();
    final taskId = ids.nextId();

    await env.foundation.saveActivityBundle(
      activity: ActivityDefinition(
        id: actId,
        title: 'Private Habit',
        kind: ActivityKind.habit,
        measurement: const MeasurementDefinition(
          kind: MeasurementKind.boolean,
          unit: 'done',
        ),
        lifecycle: LifecycleMetadata.created(now),
      ),
      nowUtc: now,
    );
    await env.foundation.saveTaskBundle(
      task: TaskItem(
        id: taskId,
        title: 'Public Project Task',
        status: TaskStatus.todo,
        priority: TaskPriority.medium,
        linkedActivityId: actId,
        lifecycle: LifecycleMetadata.created(now),
      ),
      nowUtc: now,
    );
    await env.notesService.saveNoteWithHistory(
      title: 'Private Excluded Diary',
      body: 'Should NOT appear in selective tasks backup',
      nowUtc: now,
    );

    // Require explicit deps blocks when linkedActivityId targets excluded Activities module
    await expectLater(
      () => env.service.createBackup(
        kind: BackupKind.selective,
        selectedModules: {BackupModuleCategory.goalsAndProjects},
        dependencyPolicy: BackupDependencyPolicy.requireExplicitDependencies,
      ),
      throwsA(isA<BackupBundleException>()),
    );

    // Preserve with disclosure clears foreign ref and keeps private modules absent
    final sel = await env.service.createBackup(
      kind: BackupKind.selective,
      selectedModules: {BackupModuleCategory.goalsAndProjects},
      dependencyPolicy: BackupDependencyPolicy.preserveWithDisclosure,
    );
    expect(sel.serializedPayload.contains('Private Excluded Diary'), isFalse);
    expect(sel.manifest!.unresolvedReferences.length, 1);
    expect(
      sel.manifest!.unresolvedReferences.single.targetModule,
      BackupModuleCategory.activities,
    );
  });

  test('Merge modes (preserveExisting vs mergeUpdateNewer) and failed staged rollback preserve active DB', () async {
    final env = await _openEnv('alt_p11_merge_');
    addTearDown(env.dispose);

    final t1 = DateTime.utc(2026, 12, 18, 8, 0);
    final t2 = DateTime.utc(2026, 12, 18, 12, 0);
    const ids = UuidV4Generator();
    final taskId = ids.nextId();
    final backupOnlyTaskId = ids.nextId();

    final taskV2 = TaskItem(
      id: taskId,
      title: 'Task Updated In Backup',
      status: TaskStatus.todo,
      priority: TaskPriority.urgent,
      lifecycle: LifecycleMetadata.created(t2),
    );
    final taskBackupOnly = TaskItem(
      id: backupOnlyTaskId,
      title: 'New From Backup',
      status: TaskStatus.todo,
      priority: TaskPriority.low,
      lifecycle: LifecycleMetadata.created(t2),
    );
    await env.foundation.saveTaskBundle(task: taskV2, nowUtc: t2);
    await env.foundation.saveTaskBundle(task: taskBackupOnly, nowUtc: t2);
    final newerBackup = await env.service.createBackup(kind: BackupKind.full);

    // Revert local DB to older version of taskId + remove backupOnlyTaskId
    await env.db.customStatement(
      "DELETE FROM tasks WHERE id = '$backupOnlyTaskId';",
    );
    await env.db.customStatement(
      "UPDATE tasks SET title = 'Local Older Title', updated_at_utc_ms = ${t1.millisecondsSinceEpoch} WHERE id = '$taskId';",
    );

    // 1. mergePreserveExisting inserts missing row & preserves local row
    await env.service.executeRestore(
      mode: BackupRestoreMode.mergePreserveExisting,
      rawPayload: newerBackup.serializedPayload,
    );
    var localTask = await env.planningRepo.findTaskById(taskId);
    expect(localTask!.title, 'Local Older Title');
    expect(await env.planningRepo.findTaskById(backupOnlyTaskId), isNotNull);

    // 2. mergeUpdateNewer updates conflicting row because backup updated_at > local
    await env.service.executeRestore(
      mode: BackupRestoreMode.mergeUpdateNewer,
      rawPayload: newerBackup.serializedPayload,
    );
    localTask = await env.planningRepo.findTaskById(taskId);
    expect(localTask!.title, 'Task Updated In Backup');

    // 3. Forced staged restore failure (invalid column) rolls back atomically
    final tampered =
        jsonDecode(newerBackup.serializedPayload) as Map<String, dynamic>;
    final tamperedTables = tampered['tables'] as Map<String, dynamic>;
    final firstTaskRow = (tamperedTables['tasks'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .first;
    final badRow = Map<String, dynamic>.from(firstTaskRow);
    badRow['bogus_injected_col'] = 'fail';
    final tableList = <Map<String, dynamic>>[badRow];
    final tamperedManifest = tampered['manifest'] as Map<String, dynamic>;
    final countsMap =
        tamperedManifest['tableRecordCounts'] as Map<String, dynamic>;
    countsMap['tasks'] = 1;
    tamperedManifest['totalRecordCount'] =
        (tamperedManifest['totalRecordCount'] as int) - 1;

    final repo = DriftBackupRepository(env.db);
    final badBundle = BackupBundle(
      manifest: BackupManifest.fromJson(tamperedManifest),
      tables: <String, List<Map<String, dynamic>>>{'tasks': tableList},
      attachments: const [],
    );
    await expectLater(
      () => repo.applyRestore(
        bundle: badBundle,
        mode: BackupRestoreMode.replaceAll,
      ),
      throwsA(isA<BackupBundleException>()),
    );
    // Confirm original data was NOT wiped after staged failure
    final stillThere = await env.planningRepo.findTaskById(taskId);
    expect(stillThere?.title, 'Task Updated In Backup');
  });

  test('Auto-backup retention prunes only older auto-backups and preserves last verified + manual + safety backups', () async {
    final env = await _openEnv('alt_p11_ret_');
    addTearDown(env.dispose);

    final manual = await env.service.createBackup(kind: BackupKind.full);
    await env.service.savePreferences(
      BackupPreferencesEntry(
        id: 'default',
        autoBackupEnabled: true,
        autoBackupIntervalHours: 0,
        retentionCount: 2,
        defaultEncrypt: false,
        updatedAtUtcMs: DateTime.now().toUtc().millisecondsSinceEpoch,
      ),
    );

    final autoPaths = <String>[];
    for (var i = 0; i < 4; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 15));
      final res = await env.service.createBackup(
        kind: BackupKind.full,
        isAutoBackup: true,
      );
      autoPaths.add(res.record.filePath!);
    }

    // Manual backup MUST remain untouched
    expect(await env.fileAdapter.fileExists(manual.record.filePath!), isTrue);
    // Oldest 2 auto-backups MUST be pruned while newest 2 remain intact
    expect(await env.fileAdapter.fileExists(autoPaths[0]), isFalse);
    expect(await env.fileAdapter.fileExists(autoPaths[1]), isFalse);
    expect(await env.fileAdapter.fileExists(autoPaths[2]), isTrue);
    expect(await env.fileAdapter.fileExists(autoPaths[3]), isTrue);
  });

  test('CSV & ICS portable export/import validates rows, detects duplicates, and neutralizes formula prefixes', () async {
    final env = await _openEnv('alt_p11_csv_');
    addTearDown(env.dispose);

    final now = DateTime.utc(2026, 12, 18, 14, 0);
    const ids = UuidV4Generator();
    await env.foundation.saveTaskBundle(
      task: TaskItem(
        id: ids.nextId(),
        title: 'Existing Formula =1+1',
        status: TaskStatus.todo,
        priority: TaskPriority.high,
        lifecycle: LifecycleMetadata.created(now),
      ),
      nowUtc: now,
    );

    final exported = await env.service.exportTasksCsv();
    expect(exported.content, contains('Existing Formula =1+1'));
    expect(CsvPortabilityCodec.escapeCell('=CMD()'), "'=CMD()");

    final preview = await env.service.previewCsvImport(
      entityType: 'task',
      csvText:
          'title,priority,scheduled_date\n'
          'Existing Formula =1+1,high,2026-12-21\n'
          'Brand New CSV Task,medium,2026-12-22\n'
          'Bad Date Task,low,not-a-date\n',
    );
    expect(preview.validCount, 2);
    expect(preview.duplicateCount, 1);
    expect(preview.invalidCount, 1);

    final imported = await env.service.commitCsvImport(
      preview: preview,
      policy: CsvImportConflictPolicy.skipDuplicates,
    );
    expect(imported, 1);

    final ics = await env.service.exportCalendarIcs(
      rangeStart: const LocalDate(2026, 12, 1),
      rangeEnd: const LocalDate(2026, 12, 31),
    );
    expect(ics.content, contains('BEGIN:VCALENDAR'));
  });

  test('Performance & scale: 500-record full backup + SHA-256 verification + restore finishes rapidly', () async {
    final env = await _openEnv('alt_p11_perf_');
    addTearDown(env.dispose);

    final now = DateTime.utc(2026, 12, 18, 15, 0);
    const ids = UuidV4Generator();
    await env.db.transaction(() async {
      for (var i = 0; i < 500; i++) {
        await env.planningRepo.saveTask(
          TaskItem(
            id: ids.nextId(),
            title: 'Scale Task #$i',
            status: TaskStatus.todo,
            priority: TaskPriority.medium,
            lifecycle: LifecycleMetadata.created(now),
          ),
        );
      }
    });

    final sw = Stopwatch()..start();
    final backup = await env.service.createBackup(kind: BackupKind.full);
    final verified = await env.service.verifyAndPreview(
      filePath: backup.record.filePath,
    );
    expect(verified.isValid, isTrue);
    expect(verified.manifest!.totalRecordCount, greaterThanOrEqualTo(500));

    final restore = await env.service.executeRestore(
      mode: BackupRestoreMode.replaceAll,
      filePath: backup.record.filePath,
    );
    sw.stop();
    expect(restore.summary.insertedCount, greaterThanOrEqualTo(500));
    expect(sw.elapsedMilliseconds, lessThan(10000));
  });
}
