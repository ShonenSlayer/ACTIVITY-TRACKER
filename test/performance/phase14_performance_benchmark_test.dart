@TestOn('vm')
library;

import 'dart:io';

import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/application/services/analytics_service.dart';
import 'package:activity_learning_tracker/application/services/backup_recovery_service.dart';
import 'package:activity_learning_tracker/application/services/calendar_reminder_service.dart';
import 'package:activity_learning_tracker/application/services/domain_services.dart';
import 'package:activity_learning_tracker/application/services/global_search_service.dart';
import 'package:activity_learning_tracker/application/services/notes_journal_service.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/core/units/measurement.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/automation.dart';
import 'package:activity_learning_tracker/domain/entities/calendar_reminder.dart';
import 'package:activity_learning_tracker/domain/entities/focus.dart';
import 'package:activity_learning_tracker/domain/entities/goal.dart';
import 'package:activity_learning_tracker/domain/entities/learning.dart';
import 'package:activity_learning_tracker/domain/entities/note.dart';
import 'package:activity_learning_tracker/domain/entities/project_task.dart';
import 'package:activity_learning_tracker/domain/services/analytics_engine.dart';
import 'package:activity_learning_tracker/domain/services/backup_bundle_codec.dart';
import 'package:activity_learning_tracker/infrastructure/attachments/attachment_storage_native.dart';
import 'package:activity_learning_tracker/infrastructure/backup/backup_file_native.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/database/connection/db_connection_native.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_activity_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_ai_automation_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_calendar_reminder_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_focus_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_goal_project_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_learning_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_note_journal_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_routine_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_transaction_runner.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  test('Phase 14A/14C reproducible scale & cold/warm startup benchmark (~3,000 records)', () async {
    final tempDir = Directory.systemTemp.createTempSync('alt_p14_bench_');
    final openDbs = <db_schema.AppDatabase>[];
    addTearDown(() async {
      for (final d in openDbs.reversed) {
        await d.close();
      }
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    const ids = UuidV4Generator();
    final baseUtc = DateTime.utc(2026, 12, 1, 9);
    const benchToday = LocalDate(2026, 12, 15);
    final benchNowUtc = DateTime.utc(2026, 12, 15, 12);
    final rssStartMb = ProcessInfo.currentRss / (1024 * 1024);

    // 1. Cold vs warm empty DB open
    final swColdOpen = Stopwatch()..start();
    final coldConn = await openPlatformDatabase(
      databaseName: 'alt_main_db',
      nativeDirectoryPath: tempDir.path,
    );
    final coldDb = db_schema.AppDatabase(coldConn.executor);
    openDbs.add(coldDb);
    await coldDb.customSelect('SELECT 1;').getSingle();
    swColdOpen.stop();
    await coldDb.close();

    final swWarmOpen = Stopwatch()..start();
    final warmConn = await openPlatformDatabase(
      databaseName: 'alt_main_db',
      nativeDirectoryPath: tempDir.path,
    );
    final db = db_schema.AppDatabase(warmConn.executor);
    openDbs.add(db);
    await db.customSelect('SELECT 1;').getSingle();
    swWarmOpen.stop();

    // 2. Empty cold StorageBootstrapNotifier.initialize()
    final containerEmpty = ProviderContainer(
      overrides: [
        databaseOpenerProvider.overrideWithValue(
          ({required databaseName, nativeDirectoryPath, hexKey256}) =>
              openPlatformDatabase(
                databaseName: 'empty_boot_db',
                nativeDirectoryPath: tempDir.path,
              ),
        ),
      ],
    );
    final swEmptyBoot = Stopwatch()..start();
    await containerEmpty.read(storageBootstrapProvider.notifier).initialize();
    swEmptyBoot.stop();
    expect(
      containerEmpty.read(storageBootstrapProvider).phase,
      StorageInitPhase.ready,
    );
    containerEmpty.dispose();

    // 3. Seed realistic multi-year scale dataset (~3,075 records across modules)
    final actRepo = DriftActivityRepository(db, ids);
    final learnRepo = DriftLearningRepository(db, ids);
    final planRepo = DriftGoalProjectRepository(db);
    final calRepo = DriftCalendarReminderRepository(db, ids);
    final focusRepo = DriftFocusRepository(db, ids);
    final notesRepo = DriftNoteJournalRepository(db, ids);
    final aiAutoRepo = DriftAiAutomationRepository(db);

    final swSeed = Stopwatch()..start();
    await db.transaction(() async {
      final activityIds = <String>[];
      for (var i = 0; i < 30; i++) {
        final id = ids.nextId();
        activityIds.add(id);
        await actRepo.saveActivity(
          ActivityDefinition(
            id: id,
            title: 'Scale Habit #$i',
            kind: ActivityKind.habit,
            measurement: const MeasurementDefinition(
              kind: MeasurementKind.duration,
              unit: 'min',
              precision: 0,
            ),
            lifecycle: LifecycleMetadata.created(baseUtc),
          ),
        );
      }
      for (var i = 0; i < 1000; i++) {
        final actId = activityIds[i % activityIds.length];
        final ts = baseUtc.add(Duration(hours: i % 300));
        final day = LocalDate(2026, 12, (i % 15) + 1);
        final occId = ids.nextId();
        await actRepo.saveOccurrence(
          ActivityOccurrence(
            id: occId,
            activityId: actId,
            localDate: day,
            scheduledUtc: ts,
            status: i % 5 == 0
                ? ActivityExecutionStatus.missed
                : ActivityExecutionStatus.completed,
            recordedValue: 20,
            lifecycle: LifecycleMetadata.created(ts),
          ),
        );
        if (i < 600) {
          await actRepo.recordCompletionEvent(
            ActivityCompletionEvent(
              id: ids.nextId(),
              occurrenceId: occId,
              activityId: actId,
              completedAtUtc: ts,
              numericValue: 20,
              unitSnapshot: 'min',
              titleSnapshot: 'Scale Habit #${i % 30}',
            ),
          );
        }
      }

      final learningIds = <String>[];
      for (var i = 0; i < 50; i++) {
        final id = ids.nextId();
        learningIds.add(id);
        await learnRepo.saveLearningItem(
          LearningItem(
            id: id,
            title: i == 25 ? 'Distributed Systems Benchmark' : 'Topic #$i',
            kind: LearningItemKind.topic,
            status: i.isEven
                ? LearningCompletionStatus.inProgress
                : LearningCompletionStatus.completed,
            masteryEvidenceCount: i % 3,
            estimatedMinutes: 45,
            lifecycle: LifecycleMetadata.created(baseUtc),
          ),
        );
      }
      for (var i = 0; i < 300; i++) {
        final itemId = learningIds[i % learningIds.length];
        final ts = baseUtc.add(Duration(hours: i));
        await learnRepo.saveLearningSession(
          LearningSession(
            id: ids.nextId(),
            learningItemId: itemId,
            startedAtUtc: ts,
            endedAtUtc: ts.add(const Duration(minutes: 30)),
            accumulatedSeconds: 1800,
            status: LearningSessionStatus.completed,
            isRevision: i % 4 == 0,
          ),
        );
      }

      final goalIds = <String>[];
      for (var i = 0; i < 25; i++) {
        final gId = ids.nextId();
        goalIds.add(gId);
        await planRepo.saveGoal(
          Goal(
            id: gId,
            title: 'Scale Goal #$i',
            horizon: GoalHorizon.longTerm,
            progressBasis: GoalProgressBasis.milestones,
            status: GoalStatus.active,
            lifecycle: LifecycleMetadata.created(baseUtc),
          ),
        );
      }
      final projIds = <String>[];
      for (var i = 0; i < 25; i++) {
        final pId = ids.nextId();
        projIds.add(pId);
        await planRepo.saveProject(
          Project(
            id: pId,
            goalId: goalIds[i],
            title: 'Scale Project #$i',
            status: ProjectStatus.active,
            lifecycle: LifecycleMetadata.created(baseUtc),
          ),
        );
      }
      for (var i = 0; i < 500; i++) {
        final ts = baseUtc.add(Duration(minutes: i * 15));
        await planRepo.saveTask(
          TaskItem(
            id: ids.nextId(),
            projectId: projIds[i % projIds.length],
            linkedGoalId: goalIds[i % goalIds.length],
            title: i == 420 ? 'Needle Task Benchmark Alpha' : 'Task #$i',
            status: i % 3 == 0 ? TaskStatus.completed : TaskStatus.todo,
            priority: TaskPriority.medium,
            scheduledDate: benchToday,
            deadlineUtc: i % 10 == 0
                ? benchNowUtc.subtract(const Duration(hours: 2))
                : benchNowUtc.add(const Duration(days: 5)),
            plannedEffortMinutes: 30,
            completedAtUtc: i % 3 == 0 ? ts : null,
            lifecycle: LifecycleMetadata.created(ts),
          ),
        );
      }

      for (var i = 0; i < 100; i++) {
        final day = LocalDate(2026, 12, (i % 28) + 1);
        await calRepo.saveCalendarEvent(
          CalendarEventEntry(
            id: ids.nextId(),
            title: 'Calendar Event #$i',
            startDate: day,
            endDate: day,
            isAllDay: false,
            ianaTimezone: 'UTC',
            startWallTime: const LocalWallTime(10, 0),
            endWallTime: const LocalWallTime(11, 0),
            lifecycle: LifecycleMetadata.created(baseUtc),
          ),
        );
      }
      for (var i = 0; i < 150; i++) {
        final sched = benchNowUtc.add(Duration(hours: i + 1));
        await calRepo.saveReminder(
          ReminderRecord(
            id: ids.nextId(),
            title: 'Reminder #$i',
            category: ReminderCategory.activity,
            activityId: activityIds[i % activityIds.length],
            triggerType: ReminderTriggerType.exactDateTime,
            exactScheduledUtc: sched,
            scheduledForUtc: sched,
            effectiveDeliveryUtc: sched,
            deduplicationKey: 'bench-rem-$i',
            deliveryStatus: i < 5
                ? ReminderDeliveryStatus.missed
                : ReminderDeliveryStatus.scheduled,
            lifecycle: LifecycleMetadata.created(baseUtc),
          ),
        );
      }

      for (var i = 0; i < 200; i++) {
        final ts = baseUtc.add(Duration(hours: i));
        final fId = ids.nextId();
        await focusRepo.saveFocusSession(
          FocusSession(
            id: fId,
            title: 'Focus Sprint #$i',
            status: FocusSessionStatus.completed,
            plannedFocusMinutes: 25,
            segments: [
              FocusSegment(
                id: ids.nextId(),
                sessionId: fId,
                kind: FocusSegmentKind.activeWork,
                startedAtUtc: ts,
                endedAtUtc: ts.add(const Duration(minutes: 25)),
              ),
            ],
            lifecycle: LifecycleMetadata.created(ts),
          ),
        );
      }

      for (var i = 0; i < 200; i++) {
        final ts = baseUtc.add(Duration(minutes: i * 10));
        await notesRepo.saveNote(
          Note(
            id: ids.nextId(),
            title: i == 175
                ? 'Phase 14 Scale Verification Note'
                : 'Scale Note #$i',
            body: i == 175
                ? 'Contains searchable token benchmark_fts_needle across 200 indexed notes.'
                : 'Body content for benchmark scale note $i covering habits and projects.',
            isJournalEntry: i % 3 == 0,
            journalDate: i % 3 == 0 ? LocalDate(2026, 12, (i % 15) + 1) : null,
            lifecycle: LifecycleMetadata.created(ts),
          ),
        );
      }

      final ruleId = ids.nextId();
      await aiAutoRepo.saveRule(
        AutomationRule(
          id: ruleId,
          name: 'Scale Retention Rule',
          triggerType: AutomationTriggerType.recurringInterval,
          triggerConfig: const {'intervalHours': 24},
          actionType: AutomationActionType.showInAppMessage,
          actionConfig: const {'message': 'Check in'},
          createdAtUtcMs: baseUtc.millisecondsSinceEpoch,
          updatedAtUtcMs: baseUtc.millisecondsSinceEpoch,
        ),
      );
      for (var i = 0; i < 250; i++) {
        await aiAutoRepo.tryClaimExecution(
          AutomationExecutionRecord(
            id: ids.nextId(),
            ruleId: ruleId,
            ruleVersionAtExecution: 1,
            idempotencyKey: 'bench-exec-$i',
            triggerSource: 'scheduled',
            status: AutomationExecutionStatus.succeeded,
            executedAtUtcMs: baseUtc
                .add(Duration(minutes: i))
                .millisecondsSinceEpoch,
            completedAtUtcMs: baseUtc
                .add(Duration(minutes: i, seconds: 1))
                .millisecondsSinceEpoch,
          ),
        );
      }
    });
    swSeed.stop();

    // Measure Dashboard / StorageBootstrap initialization on seeded 3,000+ record DB
    await db.close();
    final scaleContainer = ProviderContainer(
      overrides: [
        databaseOpenerProvider.overrideWithValue(
          ({required databaseName, nativeDirectoryPath, hexKey256}) =>
              openPlatformDatabase(
                databaseName: 'alt_main_db',
                nativeDirectoryPath: tempDir.path,
              ),
        ),
      ],
    );
    final swSeededBoot = Stopwatch()..start();
    await scaleContainer.read(storageBootstrapProvider.notifier).initialize();
    swSeededBoot.stop();
    final seededState = scaleContainer.read(storageBootstrapProvider);
    expect(seededState.phase, StorageInitPhase.ready);
    expect(seededState.persistedActivityCount, 30);
    final swRefresh = Stopwatch()..start();
    await scaleContainer
        .read(storageBootstrapProvider.notifier)
        .refreshMetrics();
    swRefresh.stop();
    scaleContainer.dispose();

    // Reopen DB handle directly for service-level benchmarks
    final reopenConn = await openPlatformDatabase(
      databaseName: 'alt_main_db',
      nativeDirectoryPath: tempDir.path,
    );
    final benchDb = db_schema.AppDatabase(reopenConn.executor);
    addTearDown(benchDb.close);

    final bAct = DriftActivityRepository(benchDb, ids);
    final bLearn = DriftLearningRepository(benchDb, ids);
    final bPlan = DriftGoalProjectRepository(benchDb);
    final bCal = DriftCalendarReminderRepository(benchDb, ids);
    final bFocus = DriftFocusRepository(benchDb, ids);
    final bRoutine = DriftRoutineRepository(benchDb, ids);
    final bNotes = DriftNoteJournalRepository(benchDb, ids);
    final analytics = AnalyticsService(
      activities: bAct,
      learning: bLearn,
      planning: bPlan,
      calendarRepo: bCal,
      focusRepo: bFocus,
      routineRepo: bRoutine,
      notesRepo: bNotes,
    );
    final search = GlobalSearchService(
      activities: bAct,
      learning: bLearn,
      planning: bPlan,
      calendarRepo: bCal,
      focusRepo: bFocus,
      routineRepo: bRoutine,
      notesRepo: bNotes,
    );
    final calService = CalendarReminderService(
      tx: DriftTransactionRunner(benchDb),
      ids: ids,
      calendarRepo: bCal,
      activities: bAct,
      learning: bLearn,
      planning: bPlan,
      focus: bFocus,
      routines: bRoutine,
      notes: bNotes,
    );
    final foundation = DomainFoundationService(
      tx: DriftTransactionRunner(benchDb),
      ids: ids,
      activities: bAct,
      learning: bLearn,
      planning: bPlan,
    );
    final notesSvc = NotesJournalService(
      tx: DriftTransactionRunner(benchDb),
      ids: ids,
      notesRepo: bNotes,
      activityRepo: bAct,
      attachmentStorage: NativeAttachmentStorageAdapter(
        baseDirectoryPath: p.join(tempDir.path, 'attachments'),
      ),
    );
    final backupSvc = BackupRecoveryService(
      db: benchDb,
      ids: ids,
      fileAdapter: NativeBackupFileAdapter(
        baseDirectoryPath: p.join(tempDir.path, 'backups'),
      ),
      attachmentStorage: NativeAttachmentStorageAdapter(
        baseDirectoryPath: p.join(tempDir.path, 'attachments'),
      ),
      foundationService: foundation,
      activityRepo: bAct,
      planningRepo: bPlan,
      calendarService: calService,
      notesService: notesSvc,
      analyticsService: analytics,
    );

    final swAnalyticsCold = Stopwatch()..start();
    await analytics.computeReport(
      filter: const AnalyticsFilter(
        preset: AnalyticsDateRangePreset.last30Days,
      ),
      today: benchToday,
      nowUtc: benchNowUtc,
    );
    swAnalyticsCold.stop();

    final swAnalyticsWarm = Stopwatch()..start();
    await analytics.computeReport(
      filter: const AnalyticsFilter(
        preset: AnalyticsDateRangePreset.last30Days,
      ),
      today: benchToday,
      nowUtc: benchNowUtc,
    );
    swAnalyticsWarm.stop();

    final swInsights = Stopwatch()..start();
    await analytics.computeAttentionInsights(
      today: benchToday,
      nowUtc: benchNowUtc,
    );
    swInsights.stop();

    final swSearchFts = Stopwatch()..start();
    final ftsHit = await search.search(
      const GlobalSearchCriteria(query: 'benchmark_fts_needle'),
    );
    swSearchFts.stop();
    expect(ftsHit.items.length, 1);

    final swSearchCross = Stopwatch()..start();
    final taskHit = await search.search(
      const GlobalSearchCriteria(query: 'Scale'),
    );
    swSearchCross.stop();
    expect(taskHit.totalCount, greaterThan(50));

    final swCalProj = Stopwatch()..start();
    final calProjected = await calService.projectRange(
      rangeStart: const LocalDate(2026, 12, 1),
      rangeEnd: const LocalDate(2026, 12, 31),
      displayTimezone: 'UTC',
      nowUtc: benchNowUtc,
    );
    swCalProj.stop();
    expect(calProjected, isNotEmpty);

    final swBackupFull = Stopwatch()..start();
    final plainBackup = await backupSvc.createBackup(kind: BackupKind.full);
    swBackupFull.stop();

    final swBackupVerify = Stopwatch()..start();
    final verified = await backupSvc.verifyAndPreview(
      filePath: plainBackup.record.filePath,
    );
    swBackupVerify.stop();
    expect(verified.isValid, isTrue);

    final swBackupEnc = Stopwatch()..start();
    final encBackup = await backupSvc.createBackup(
      kind: BackupKind.full,
      encrypt: true,
      passphrase: 'Bench-Release-Password-2026!',
    );
    swBackupEnc.stop();

    final swBackupRestore = Stopwatch()..start();
    final restored = await backupSvc.executeRestore(
      mode: BackupRestoreMode.replaceAll,
      filePath: encBackup.record.filePath,
      passphrase: 'Bench-Release-Password-2026!',
    );
    swBackupRestore.stop();
    expect(restored.summary.insertedCount, greaterThan(1000));

    // v11 -> v12 migration timing check
    final migDir = Directory.systemTemp.createTempSync('alt_p14_mig_');
    addTearDown(() {
      if (migDir.existsSync()) migDir.deleteSync(recursive: true);
    });
    final v11File = File(p.join(migDir.path, 'mig_v11.sqlite'));
    final raw = raw_sqlite.sqlite3.open(v11File.path);
    raw.execute('PRAGMA user_version = 11;');
    raw.execute('''
        CREATE TABLE notes (id TEXT NOT NULL PRIMARY KEY, title TEXT NOT NULL, body TEXT NOT NULL DEFAULT '', folder_name TEXT, folder_id TEXT, collection_id TEXT, is_pinned INTEGER NOT NULL DEFAULT 0, is_draft INTEGER NOT NULL DEFAULT 0, is_template INTEGER NOT NULL DEFAULT 0, is_journal_entry INTEGER NOT NULL DEFAULT 0, journal_date TEXT, mood_tag TEXT, content_format TEXT NOT NULL DEFAULT 'markdown', last_accessed_at_utc_ms INTEGER, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
        INSERT INTO notes(id, title, body, created_at_utc_ms, updated_at_utc_ms)
        VALUES ('11111111-1111-4111-8111-111111111111', 'Upgrade Note', 'Keep me', 1000, 2000);
      ''');
    raw.close();
    final swMig11to12 = Stopwatch()..start();
    final migConn = await openPlatformDatabase(
      databaseName: 'mig_v11',
      nativeDirectoryPath: migDir.path,
    );
    final migDb = db_schema.AppDatabase(migConn.executor);
    await migDb.customSelect('PRAGMA integrity_check;').getSingle();
    swMig11to12.stop();
    await migDb.close();

    // Verify bounded automation execution history retention (<= 100 per rule)
    final retainedExecs = await DriftAiAutomationRepository(benchDb)
        .listExecutions(limit: 200);
    expect(
      retainedExecs.length,
      DriftAiAutomationRepository.maxPersistedExecutionsPerRule,
    );

    final rssEndMb = ProcessInfo.currentRss / (1024 * 1024);
    final sqliteSizeKb =
        File(p.join(tempDir.path, 'alt_main_db.sqlite')).lengthSync() / 1024;

    // Print machine-readable benchmark telemetry for documentation
    // ignore: avoid_print
    print(
      'BENCH_METRICS | '
      'coldOpenMs=${swColdOpen.elapsedMilliseconds} '
      'warmOpenMs=${swWarmOpen.elapsedMilliseconds} '
      'emptyBootMs=${swEmptyBoot.elapsedMilliseconds} '
      'seedMs=${swSeed.elapsedMilliseconds} '
      'seededBootMs=${swSeededBoot.elapsedMilliseconds} '
      'seededRefreshMs=${swRefresh.elapsedMilliseconds} '
      'analyticsColdMs=${swAnalyticsCold.elapsedMilliseconds} '
      'analyticsWarmMs=${swAnalyticsWarm.elapsedMilliseconds} '
      'insightsMs=${swInsights.elapsedMilliseconds} '
      'searchFtsMs=${swSearchFts.elapsedMilliseconds} '
      'searchCrossMs=${swSearchCross.elapsedMilliseconds} '
      'calProjMs=${swCalProj.elapsedMilliseconds} '
      'backupPlainMs=${swBackupFull.elapsedMilliseconds} '
      'backupVerifyMs=${swBackupVerify.elapsedMilliseconds} '
      'backupEncMs=${swBackupEnc.elapsedMilliseconds} '
      'backupRestoreMs=${swBackupRestore.elapsedMilliseconds} '
      'mig11to12Ms=${swMig11to12.elapsedMilliseconds} '
      'sqliteKB=${sqliteSizeKb.toStringAsFixed(1)} '
      'backupBytes=${plainBackup.record.sizeBytes} '
      'rssStartMB=${rssStartMb.toStringAsFixed(1)} '
      'rssEndMB=${rssEndMb.toStringAsFixed(1)}',
    );
  });
}
