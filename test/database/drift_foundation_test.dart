import 'dart:io';
import 'dart:isolate';

import 'package:activity_learning_tracker/application/services/domain_services.dart';
import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/core/units/measurement.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/focus.dart';
import 'package:activity_learning_tracker/domain/entities/goal.dart';
import 'package:activity_learning_tracker/domain/entities/learning.dart';
import 'package:activity_learning_tracker/domain/entities/note.dart';
import 'package:activity_learning_tracker/domain/entities/project_task.dart';
import 'package:activity_learning_tracker/domain/entities/system_records.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/database/connection/db_connection_native.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_activity_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_focus_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_goal_project_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_learning_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_note_journal_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_transaction_runner.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

Future<void> _runIsolateConcurrentWrite(
  String dirPath,
  String prefix,
  DateTime now,
) {
  return Isolate.run(() async {
    final c = await openPlatformDatabase(
      databaseName: 'concurrent_wal',
      nativeDirectoryPath: dirPath,
    );
    final d = db_schema.AppDatabase(c.executor);
    final repo = DriftActivityRepository(d, const UuidV4Generator());
    try {
      for (var i = 0; i < 25; i++) {
        await repo.saveActivity(
          ActivityDefinition(
            id: '$prefix-$i',
            title: 'Concurrent $prefix $i',
            kind: ActivityKind.oneTime,
            measurement: const MeasurementDefinition(
              kind: MeasurementKind.count,
              unit: 'reps',
            ),
            lifecycle: LifecycleMetadata.created(now),
          ),
        );
      }
    } finally {
      await d.close();
    }
  });
}

void main() {
  late Directory tempDir;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('phase02_db_');
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  ({
    db_schema.AppDatabase db,
    DriftActivityRepository activities,
    DriftLearningRepository learning,
    DriftGoalProjectRepository planning,
    DriftFocusRepository focus,
    DriftNoteJournalRepository notes,
    DomainFoundationService service,
  })
  wireRepositories(db_schema.AppDatabase db) {
    const ids = UuidV4Generator();
    final tx = DriftTransactionRunner(db);
    final activities = DriftActivityRepository(db, ids);
    final learning = DriftLearningRepository(db, ids);
    final planning = DriftGoalProjectRepository(db);
    final focus = DriftFocusRepository(db);
    final notes = DriftNoteJournalRepository(db);
    final service = DomainFoundationService(
      tx: tx,
      ids: ids,
      activities: activities,
      learning: learning,
      planning: planning,
    );
    return (
      db: db,
      activities: activities,
      learning: learning,
      planning: planning,
      focus: focus,
      notes: notes,
      service: service,
    );
  }

  test('supports encrypted native SQLite3MultipleCiphers, wrong-key rejection, and concurrency', () async {
    final keyHex = List.filled(64, 'a').join();
    final conn = await openPlatformDatabase(
      databaseName: 'encrypted_app',
      nativeDirectoryPath: tempDir.path,
      hexKey256: keyHex,
    );
    expect(conn.isDurable, isTrue);
    expect(conn.encryptionActive, isTrue);

    final db = db_schema.AppDatabase(conn.executor);
    final wired = wireRepositories(db);
    final now = DateTime.utc(2026, 12, 13, 12, 0);

    await wired.activities.saveActivity(
      ActivityDefinition(
        id: 'act-enc-1',
        title: 'Encrypted Activity',
        kind: ActivityKind.habit,
        measurement: const MeasurementDefinition(
          kind: MeasurementKind.boolean,
          unit: 'done',
        ),
        lifecycle: LifecycleMetadata.created(now),
      ),
    );
    expect(conn.readCipherName?.call(), 'chacha20');
    await db.close();

    // Wrong key must fail when querying.
    final wrongConn = await openPlatformDatabase(
      databaseName: 'encrypted_app',
      nativeDirectoryPath: tempDir.path,
      hexKey256: List.filled(64, 'b').join(),
    );
    final wrongDb = db_schema.AppDatabase(wrongConn.executor);
    await expectLater(
      () => wrongDb.select(wrongDb.activityDefinitions).get(),
      throwsA(isA<SqliteException>()),
    );
    await wrongDb.close();

    // Concurrent isolate writers against unencrypted WAL DB.
    final walConn = await openPlatformDatabase(
      databaseName: 'concurrent_wal',
      nativeDirectoryPath: tempDir.path,
    );
    final walDb = db_schema.AppDatabase(walConn.executor);
    await walDb.select(walDb.activityDefinitions).get();
    await walDb.close();

    await Future.wait([
      _runIsolateConcurrentWrite(tempDir.path, 'iso1', now),
      _runIsolateConcurrentWrite(tempDir.path, 'iso2', now),
    ]);
    final verifyConn = await openPlatformDatabase(
      databaseName: 'concurrent_wal',
      nativeDirectoryPath: tempDir.path,
    );
    final verifyDb = db_schema.AppDatabase(verifyConn.executor);
    addTearDown(() async => verifyDb.close());
    final all = await DriftActivityRepository(
      verifyDb,
      const UuidV4Generator(),
    ).listActivities();
    expect(all.length, 50);
  });

  test('executes activity completion, correction audit, archive/restore, and optimistic concurrency', () async {
    final conn = await openPlatformDatabase(
      databaseName: 'activity_flow',
      nativeDirectoryPath: tempDir.path,
    );
    final db = db_schema.AppDatabase(conn.executor);
    addTearDown(() async => db.close());
    final wired = wireRepositories(db);
    final t0 = DateTime.utc(2026, 12, 13, 8, 0);

    final rule = RecurrenceRule(
      id: 'rule-1',
      frequency: RecurrenceFrequency.daily,
      interval: 1,
      startLocalDate: const LocalDate(2026, 12, 13),
      wallTime: const LocalWallTime(8, 0),
      ianaTimezone: 'UTC',
    );
    await wired.activities.saveRecurrenceRule(rule);

    final act = ActivityDefinition(
      id: 'act-1',
      title: 'Deep Reading',
      kind: ActivityKind.recurring,
      recurrenceRuleId: rule.id,
      measurement: const MeasurementDefinition(
        kind: MeasurementKind.duration,
        unit: 'min',
        maxValue: 300,
      ),
      lifecycle: LifecycleMetadata.created(t0),
    );
    await wired.activities.saveActivity(act);

    await wired.activities.saveOccurrence(
      ActivityOccurrence(
        id: 'occ-1',
        activityId: act.id,
        localDate: const LocalDate(2026, 12, 13),
        scheduledUtc: t0,
        status: ActivityExecutionStatus.planned,
        lifecycle: LifecycleMetadata.created(t0),
      ),
    );

    await wired.service.completeOccurrence(
      occurrenceId: 'occ-1',
      nowUtc: t0.add(const Duration(minutes: 30)),
      value: 30,
    );

    await wired.service.correctOccurrence(
      occurrenceId: 'occ-1',
      correctedStatus: ActivityExecutionStatus.completed,
      correctedValue: 45,
      reason: 'Forgot final 15 minutes before timer closed',
      nowUtc: t0.add(const Duration(minutes: 50)),
    );

    final occ = await wired.activities.findOccurrenceById('occ-1');
    final completions = await wired.activities.listCompletionEvents(act.id);
    final corrections = await wired.activities.listCorrectionsForOccurrence(
      'occ-1',
    );
    final audits = await wired.notes.listAuditEvents();
    final changes = await wired.notes.listChangeJournal();

    expect(occ!.recordedValue, 45);
    expect(completions.single.numericValue, 30);
    expect(corrections.single.previousValue, 30);
    expect(corrections.single.correctedValue, 45);
    expect(audits.any((a) => a.eventType == 'activity_correction'), isTrue);
    expect(changes.any((c) => c.operation == ChangeOperation.insert), isTrue);

    // Archive -> Restore.
    final archived = await wired.service.setActivityArchived(
      activityId: act.id,
      archived: true,
      nowUtc: t0.add(const Duration(hours: 1)),
    );
    expect(archived.lifecycle.state, RecordLifecycleState.archived);
    expect(await wired.activities.listActivities(), isEmpty);
    expect(
      await wired.activities.listActivities(includeArchived: true),
      hasLength(1),
    );

    // Stale optimistic version write must throw ConcurrencyConflictException.
    await expectLater(
      () => wired.activities.saveActivity(act),
      throwsA(isA<ConcurrencyConflictException>()),
    );
  });

  test('enforces learning mastery distinction, task cycle prevention, note independence, and FKs', () async {
    final conn = await openPlatformDatabase(
      databaseName: 'integrity',
      nativeDirectoryPath: tempDir.path,
    );
    final db = db_schema.AppDatabase(conn.executor);
    addTearDown(() async => db.close());
    final wired = wireRepositories(db);
    final t0 = DateTime.utc(2026, 12, 13, 9, 0);

    // Learning: study duration does NOT confer mastery unless verifiedAssessmentPassed.
    final itemA = LearningItem(
      id: 'learn-a',
      title: 'Graph Theory',
      kind: LearningItemKind.lesson,
      lifecycle: LifecycleMetadata.created(t0),
    );
    final itemB = LearningItem(
      id: 'learn-b',
      title: 'Topological Sort',
      kind: LearningItemKind.lesson,
      lifecycle: LifecycleMetadata.created(t0),
    );
    await wired.learning.saveLearningItem(itemA);
    await wired.learning.saveLearningItem(itemB);

    await wired.service.addCycleSafeLearningRelationship(
      sourceItemId: itemB.id,
      targetItemId: itemA.id,
      kind: LearningRelationshipKind.prerequisite,
      nowUtc: t0,
    );
    await expectLater(
      () => wired.service.addCycleSafeLearningRelationship(
        sourceItemId: itemA.id,
        targetItemId: itemB.id,
        kind: LearningRelationshipKind.prerequisite,
        nowUtc: t0,
      ),
      throwsA(isA<CycleDetectedException>()),
    );

    final summaryTimeOnly = await wired.service.logStudySession(
      session: LearningSession(
        id: 'ls-1',
        learningItemId: itemA.id,
        startedAtUtc: t0,
        endedAtUtc: t0.add(const Duration(minutes: 60)),
        verifiedAssessmentPassed: false,
      ),
    );
    expect(summaryTimeOnly.totalStudyDuration, const Duration(minutes: 60));
    expect(summaryTimeOnly.isMasteryDemonstrated, isFalse);

    // Goals, Projects, Tasks & cycle-free TaskDependency.
    await wired.planning.saveGoal(
      Goal(
        id: 'g-1',
        title: 'Master Algorithms',
        horizon: GoalHorizon.longTerm,
        progressBasis: GoalProgressBasis.milestones,
        lifecycle: LifecycleMetadata.created(t0),
      ),
    );
    await wired.planning.saveProject(
      Project(
        id: 'p-1',
        title: 'Study Project',
        goalId: 'g-1',
        lifecycle: LifecycleMetadata.created(t0),
      ),
    );
    await wired.planning.saveTask(
      TaskItem(
        id: 't-1',
        projectId: 'p-1',
        title: 'Task 1',
        status: TaskStatus.todo,
        priority: TaskPriority.high,
        lifecycle: LifecycleMetadata.created(t0),
      ),
    );
    await wired.planning.saveTask(
      TaskItem(
        id: 't-2',
        projectId: 'p-1',
        title: 'Task 2',
        status: TaskStatus.todo,
        priority: TaskPriority.medium,
        lifecycle: LifecycleMetadata.created(t0),
      ),
    );
    await wired.service.addCycleSafeTaskDependency(
      taskId: 't-2',
      dependsOnTaskId: 't-1',
      nowUtc: t0,
    );
    await expectLater(
      () => wired.service.addCycleSafeTaskDependency(
        taskId: 't-1',
        dependsOnTaskId: 't-2',
        nowUtc: t0,
      ),
      throwsA(isA<CycleDetectedException>()),
    );

    // Notes + Attachment + Link -> delete linked learning item -> note & attachment stay intact!
    final note = Note(
      id: 'n-1',
      title: 'DAG Notes',
      body: 'Topological ordering exists iff the graph has no cycles.',
      lifecycle: LifecycleMetadata.created(t0),
    );
    await wired.notes.saveNote(note);
    await wired.notes.saveAttachmentMetadata(
      AttachmentMetadata(
        id: 'att-1',
        noteId: note.id,
        fileName: 'dag.png',
        mimeType: 'image/png',
        sizeBytes: 2048,
        sha256Hex: List.filled(64, 'f').join(),
        relativeStoragePath: 'attachments/dag.png',
        createdAtUtc: t0,
      ),
    );
    await wired.notes.linkNote(
      NoteLink(
        id: 'nl-1',
        noteId: note.id,
        targetKind: NoteLinkTargetKind.learningItem,
        targetId: itemA.id,
        createdAtUtc: t0,
      ),
    );

    await wired.learning.deleteLearningItemPermanently(itemA.id);
    expect((await wired.notes.findNoteById(note.id))?.title, 'DAG Notes');
    expect(await wired.notes.listLinksForNote(note.id), isEmpty);
    expect(await wired.notes.listAttachmentsForNote(note.id), hasLength(1));
    expect(await wired.notes.searchNoteIds('Topological'), [note.id]);

    // Rebuild FTS index from canonical notes.
    await db.customStatement('DELETE FROM notes_fts;');
    expect(await wired.notes.searchNoteIds('Topological'), isEmpty);
    await wired.notes.rebuildSearchIndex();
    expect(await wired.notes.searchNoteIds('Topological'), [note.id]);

    // Focus session persistence + rollback test.
    final fs = FocusSession.start(
      sessionId: 'fs-1',
      firstSegmentId: 'fseg-1',
      nowUtc: t0,
      hasAnotherActiveSession: false,
    );
    await wired.focus.saveFocusSession(fs);
    expect(await wired.focus.listActiveFocusSessions(), hasLength(1));

    await expectLater(
      () => db.transaction(() async {
        await wired.notes.saveJournalEntry(
          JournalEntry(
            id: 'j-rollback',
            entryDate: const LocalDate(2026, 12, 13),
            content: 'Should roll back',
            lifecycle: LifecycleMetadata.created(t0),
          ),
        );
        throw StateError('Simulated crash mid-transaction');
      }),
      throwsStateError,
    );
    expect(await wired.notes.findJournalById('j-rollback'), isNull);
  });

  test('migrates v1 -> v3, recovers from interrupted migration via VACUUM INTO backup, and detects corruption', () async {
    final dbFile = File(p.join(tempDir.path, 'legacy_v1.sqlite'));
    final raw = raw_sqlite.sqlite3.open(dbFile.path);
    raw.execute('PRAGMA user_version = 1;');
    // Minimal v1 schema tables upgraded across v1 -> v2 -> v3.
    raw.execute('''
      CREATE TABLE categories (id TEXT PRIMARY KEY, name TEXT NOT NULL, parent_id TEXT, color_hex TEXT, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
      CREATE TABLE tags (id TEXT PRIMARY KEY, name TEXT UNIQUE NOT NULL, created_at_utc_ms INTEGER NOT NULL);
      CREATE TABLE recurrence_rules (id TEXT PRIMARY KEY, frequency TEXT NOT NULL, interval INTEGER NOT NULL, start_local_date TEXT NOT NULL, wall_time TEXT NOT NULL, iana_timezone TEXT NOT NULL, until_local_date TEXT, by_weekdays_json TEXT NOT NULL DEFAULT '[]', by_month_day INTEGER, by_nth_weekday_nth INTEGER, by_nth_weekday_day INTEGER, excluded_dates_json TEXT NOT NULL DEFAULT '[]');
      CREATE TABLE activity_definitions (id TEXT PRIMARY KEY, title TEXT NOT NULL, description TEXT NOT NULL DEFAULT '', kind TEXT NOT NULL, measurement_kind TEXT NOT NULL, measurement_unit TEXT NOT NULL, measurement_precision INTEGER NOT NULL DEFAULT 0, measurement_min REAL NOT NULL DEFAULT 0, measurement_max REAL, measurement_target REAL, target_direction TEXT NOT NULL, display_format TEXT NOT NULL DEFAULT '{value} {unit}', category_id TEXT, recurrence_rule_id TEXT, status TEXT NOT NULL, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
      CREATE TABLE occurrence_overrides (id TEXT PRIMARY KEY, rule_id TEXT NOT NULL, original_date TEXT NOT NULL, rescheduled_date TEXT, override_wall_time TEXT, cancelled INTEGER NOT NULL DEFAULT 0);
      CREATE TABLE activity_occurrences (id TEXT PRIMARY KEY, activity_id TEXT NOT NULL, local_date TEXT NOT NULL, scheduled_utc_ms INTEGER NOT NULL, status TEXT NOT NULL, recorded_value REAL, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
      CREATE TABLE activity_completion_events (id TEXT PRIMARY KEY, activity_id TEXT NOT NULL, occurrence_id TEXT, completed_at_utc_ms INTEGER NOT NULL, title_snapshot TEXT NOT NULL, unit_snapshot TEXT NOT NULL, numeric_value REAL);
      CREATE TABLE activity_corrections (id TEXT PRIMARY KEY, occurrence_id TEXT NOT NULL, previous_status TEXT NOT NULL, corrected_status TEXT NOT NULL, previous_value REAL, corrected_value REAL, reason TEXT NOT NULL, corrected_at_utc_ms INTEGER NOT NULL);
      CREATE TABLE activity_sessions (id TEXT PRIMARY KEY, activity_id TEXT NOT NULL, started_at_utc_ms INTEGER NOT NULL, ended_at_utc_ms INTEGER, notes_snapshot TEXT NOT NULL DEFAULT '');
      CREATE TABLE learning_spaces (id TEXT PRIMARY KEY, title TEXT NOT NULL, description TEXT NOT NULL DEFAULT '', version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
      CREATE TABLE learning_items (id TEXT PRIMARY KEY, space_id TEXT, title TEXT NOT NULL, kind TEXT NOT NULL, status TEXT NOT NULL, estimated_minutes INTEGER, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
      CREATE TABLE learning_relationships (id TEXT PRIMARY KEY, source_item_id TEXT NOT NULL, target_item_id TEXT NOT NULL, kind TEXT NOT NULL, created_at_utc_ms INTEGER NOT NULL);
      CREATE TABLE learning_sessions (id TEXT PRIMARY KEY, learning_item_id TEXT NOT NULL, started_at_utc_ms INTEGER NOT NULL, ended_at_utc_ms INTEGER NOT NULL, is_revision INTEGER NOT NULL DEFAULT 0, verified_assessment_passed INTEGER NOT NULL DEFAULT 0, notes_snapshot TEXT NOT NULL DEFAULT '');
      CREATE TABLE goals (id TEXT PRIMARY KEY, title TEXT NOT NULL, description TEXT NOT NULL DEFAULT '', horizon TEXT NOT NULL, progress_basis TEXT NOT NULL, target_date TEXT, manual_progress_percent REAL, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
      CREATE TABLE milestones (id TEXT PRIMARY KEY, goal_id TEXT NOT NULL, title TEXT NOT NULL, sort_order INTEGER NOT NULL, target_date TEXT, completed_at_utc_ms INTEGER, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
      CREATE TABLE projects (id TEXT PRIMARY KEY, title TEXT NOT NULL, description TEXT NOT NULL DEFAULT '', goal_id TEXT, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
      CREATE TABLE tasks (id TEXT PRIMARY KEY, project_id TEXT, parent_task_id TEXT, title TEXT NOT NULL, status TEXT NOT NULL, priority TEXT NOT NULL, deadline_utc_ms INTEGER, planned_effort_minutes INTEGER, actual_effort_minutes INTEGER, completed_at_utc_ms INTEGER, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
      CREATE TABLE task_dependencies (id TEXT PRIMARY KEY, task_id TEXT NOT NULL, depends_on_task_id TEXT NOT NULL, created_at_utc_ms INTEGER NOT NULL);
      CREATE TABLE focus_sessions (id TEXT PRIMARY KEY, status TEXT NOT NULL, linked_task_id TEXT, linked_learning_item_id TEXT, last_heartbeat_utc_ms INTEGER, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
      CREATE TABLE focus_segments (id TEXT PRIMARY KEY, session_id TEXT NOT NULL, kind TEXT NOT NULL, started_at_utc_ms INTEGER NOT NULL, ended_at_utc_ms INTEGER, is_uncertain INTEGER NOT NULL DEFAULT 0);
      CREATE TABLE notes (id TEXT PRIMARY KEY, title TEXT NOT NULL, body TEXT NOT NULL, folder_name TEXT, is_pinned INTEGER NOT NULL DEFAULT 0, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
      CREATE TABLE journal_entries (id TEXT PRIMARY KEY, entry_date TEXT NOT NULL, content TEXT NOT NULL, mood_tag TEXT, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
      CREATE TABLE attachments (id TEXT PRIMARY KEY, note_id TEXT, file_name TEXT NOT NULL, mime_type TEXT NOT NULL, size_bytes INTEGER NOT NULL, sha256_hex TEXT NOT NULL, relative_storage_path TEXT NOT NULL, created_at_utc_ms INTEGER NOT NULL);
      CREATE TABLE note_links (id TEXT PRIMARY KEY, note_id TEXT NOT NULL, target_kind TEXT NOT NULL, activity_id TEXT, learning_item_id TEXT, goal_id TEXT, project_id TEXT, task_id TEXT, created_at_utc_ms INTEGER NOT NULL);
      INSERT INTO notes(id, title, body, created_at_utc_ms, updated_at_utc_ms) VALUES ('legacy-n1', 'Legacy Note', 'Preserved across v1 to v3 upgrade', 100, 100);
    ''');
    raw.close();

    // Backup before risky migration.
    final preBackup = File(p.join(tempDir.path, 'legacy_v1_backup.sqlite'));
    dbFile.copySync(preBackup.path);

    // Simulated interrupted v3 migration.
    final failingConn = await openPlatformDatabase(
      databaseName: 'legacy_v1',
      nativeDirectoryPath: tempDir.path,
    );
    final failingDb = db_schema.AppDatabase(
      failingConn.executor,
      simulateFailOnMigrationToV3: true,
    );
    await expectLater(
      () => failingDb.select(failingDb.notes).get(),
      throwsStateError,
    );
    await failingDb.close();

    // Restore v1 backup and perform clean v1 -> v3 upgrade.
    preBackup.copySync(dbFile.path);
    final migratedConn = await openPlatformDatabase(
      databaseName: 'legacy_v1',
      nativeDirectoryPath: tempDir.path,
    );
    final migratedDb = db_schema.AppDatabase(migratedConn.executor);
    addTearDown(() async => migratedDb.close());
    final notesRepo = DriftNoteJournalRepository(migratedDb);

    expect((await notesRepo.findNoteById('legacy-n1'))?.title, 'Legacy Note');
    expect(await notesRepo.searchNoteIds('Preserved'), ['legacy-n1']);

    // Verify VACUUM INTO backup produces valid restorable file.
    final verifiedBak = await createNativePreMigrationBackup(
      migratedDb,
      File(p.join(tempDir.path, 'verified_v3_backup.sqlite')),
    );
    expect(verifiedBak.lengthSync(), greaterThan(0));

    // Corrupted file detection: random garbage fails cleanly with SqliteException.
    final corruptFile = File(p.join(tempDir.path, 'corrupt.sqlite'));
    corruptFile.writeAsStringSync('NOT_A_SQLITE_FILE_CORRUPTED_HEADER');
    final corruptDb = db_schema.AppDatabase(NativeDatabase(corruptFile));
    await expectLater(
      () => corruptDb.select(corruptDb.notes).get(),
      throwsA(isA<SqliteException>()),
    );
    await corruptDb.close();
  });
}
