@TestOn('vm')
library;

import 'dart:io';

import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/application/services/domain_services.dart';
import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/core/units/measurement.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/services/analytics_engine.dart';
import 'package:activity_learning_tracker/domain/services/backup_bundle_codec.dart';
import 'package:activity_learning_tracker/infrastructure/attachments/attachment_storage_native.dart';
import 'package:activity_learning_tracker/infrastructure/backup/backup_file_native.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/database/connection/db_connection_native.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_activity_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_goal_project_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_learning_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_transaction_runner.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;
import 'package:timezone/data/latest.dart' as tz_data;

void main() {
  tz_data.initializeTimeZones();
  const ids = UuidV4Generator();

  DomainFoundationService buildService(db_schema.AppDatabase db) {
    return DomainFoundationService(
      tx: DriftTransactionRunner(db),
      ids: ids,
      activities: DriftActivityRepository(db, ids),
      learning: DriftLearningRepository(db, ids),
      planning: DriftGoalProjectRepository(db),
    );
  }

  ActivityDefinition makeReadingActivity(DateTime nowUtc, {String? id}) {
    return ActivityDefinition(
      id: id ?? ids.nextId(),
      title: 'Deep Reading',
      kind: ActivityKind.habit,
      measurement: const MeasurementDefinition(
        kind: MeasurementKind.duration,
        unit: 'min',
        targetValue: 30,
      ),
      lifecycle: LifecycleMetadata.created(nowUtc),
    );
  }

  group('Batch B03 — REQ-ACT-08 ActivitySession Crash Recovery', () {
    test('Pause, resume, heartbeat, finish, cancel, and duration isolation work deterministically across midnight/DST boundary', () async {
      final db = db_schema.AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = DriftActivityRepository(db, ids);
      final service = buildService(db);

      final t0 = DateTime.utc(2026, 11, 1, 23, 50); // Crosses UTC midnight
      final activity = makeReadingActivity(t0);
      await repo.saveActivity(activity);

      // Start session with planned duration & idempotency key
      final started = await service.startActivitySession(
        activityId: activity.id,
        nowUtc: t0,
        plannedDurationMinutes: 30,
        timezoneName: 'America/New_York',
        idempotencyKey: 'start_read_1',
      );
      expect(started.status, ActivitySessionStatus.active);
      expect(started.titleSnapshot, 'Deep Reading');
      expect(started.plannedDurationMinutes, 30);

      // Duplicate idempotent start returns identical session
      final idemStart = await service.startActivitySession(
        activityId: activity.id,
        nowUtc: t0.add(const Duration(seconds: 5)),
        idempotencyKey: 'start_read_1',
      );
      expect(idemStart.id, started.id);

      // Another start without matching idempotency fails while session is open
      await expectLater(
        () => service.startActivitySession(
          activityId: activity.id,
          nowUtc: t0.add(const Duration(minutes: 1)),
        ),
        throwsA(isA<InvalidStateTransitionException>()),
      );

      // Heartbeat after 5m updates verified timestamp safely
      final tHb = t0.add(const Duration(minutes: 5));
      final hb = await service.recordActivitySessionHeartbeat(
        sessionId: started.id,
        nowUtc: tHb,
      );
      expect(hb.verifiedActiveDurationAt(tHb).inMinutes, 5);

      // Pause at t0 + 12m (crosses midnight UTC -> 00:02)
      final tPause = t0.add(const Duration(minutes: 12));
      final paused = await service.pauseActivitySession(
        sessionId: started.id,
        nowUtc: tPause,
      );
      expect(paused.status, ActivitySessionStatus.paused);
      expect(paused.accumulatedActiveSeconds, 12 * 60);
      expect(
        paused
            .verifiedActiveDurationAt(tPause.add(const Duration(minutes: 30)))
            .inMinutes,
        12,
      );

      // Duplicate start blocked while paused too
      await expectLater(
        () => service.startActivitySession(
          activityId: activity.id,
          nowUtc: tPause.add(const Duration(minutes: 1)),
        ),
        throwsA(isA<InvalidStateTransitionException>()),
      );

      // Resume after 8m pause
      final tResume = tPause.add(const Duration(minutes: 8));
      final resumed = await service.resumeActivitySession(
        sessionId: started.id,
        nowUtc: tResume,
      );
      expect(resumed.status, ActivitySessionStatus.active);
      expect(resumed.accumulatedPausedSeconds, 8 * 60);

      // Stop & complete after 10 more active minutes -> 22m active, 8m paused, 30m elapsed wall
      final tEnd = tResume.add(const Duration(minutes: 10));
      final finished = await service.stopActivitySession(
        sessionId: started.id,
        nowUtc: tEnd,
        completeOccurrence: true,
        localDate: const LocalDate(2026, 11, 2),
      );
      expect(finished.status, ActivitySessionStatus.completed);
      expect(finished.accumulatedActiveSeconds, 22 * 60);
      expect(finished.accumulatedPausedSeconds, 8 * 60);
      expect(finished.elapsedWallDurationAt(tEnd).inMinutes, 30);

      final transitions = await repo.listSessionTransitions(started.id);
      expect(
        transitions.map((t) => t.kind),
        containsAll([
          ActivitySessionTransitionKind.started,
          ActivitySessionTransitionKind.paused,
          ActivitySessionTransitionKind.resumed,
          ActivitySessionTransitionKind.recoveredFinish,
        ]),
      );

      final rec = await service.computeActivityReconciliation(
        today: const LocalDate(2026, 11, 2),
      );
      expect(rec.totalTrackedSessionDuration.inMinutes, 22);
      expect(rec.completedTodayCount, 1);

      // Cancelled session is excluded from verified reconciliation & analytics
      final cancelledStart = await service.startActivitySession(
        activityId: activity.id,
        nowUtc: tEnd.add(const Duration(minutes: 1)),
      );
      final cancelled = await service.cancelActivitySession(
        sessionId: cancelledStart.id,
        nowUtc: tEnd.add(const Duration(minutes: 6)),
        note: 'Accidental tap',
      );
      expect(cancelled.status, ActivitySessionStatus.cancelled);

      // Cancelled sessions cannot be manually corrected, and blank idempotency keys never collide
      await expectLater(
        () => service.correctActivitySessionDuration(
          sessionId: cancelled.id,
          newActiveSeconds: 120,
          reason: 'Should fail',
          nowUtc: tEnd.add(const Duration(minutes: 7)),
        ),
        throwsA(isA<InvalidStateTransitionException>()),
      );
      final blank1 = await service.startActivitySession(
        activityId: activity.id,
        nowUtc: tEnd.add(const Duration(minutes: 8)),
        idempotencyKey: '   ',
      );
      await service.cancelActivitySession(
        sessionId: blank1.id,
        nowUtc: tEnd.add(const Duration(minutes: 9)),
      );
      final blank2 = await service.startActivitySession(
        activityId: activity.id,
        nowUtc: tEnd.add(const Duration(minutes: 10)),
        idempotencyKey: '   ',
      );
      expect(blank2.id, isNot(blank1.id));
      await service.cancelActivitySession(
        sessionId: blank2.id,
        nowUtc: tEnd.add(const Duration(minutes: 11)),
      );

      final recAfterCancel = await service.computeActivityReconciliation(
        today: const LocalDate(2026, 11, 2),
      );
      expect(recAfterCancel.totalTrackedSessionDuration.inMinutes, 22);

      final engineReport = UnifiedAnalyticsEngine.compute(
        filter: const AnalyticsFilter(preset: AnalyticsDateRangePreset.allTime),
        today: const LocalDate(2026, 11, 2),
        nowUtc: tEnd.add(const Duration(minutes: 6)),
        activities: [activity],
        activitySessions: await repo.listAllSessions(),
      );
      expect(engineReport.activities.activeSessionMinutes, 22);
    });

    test('Crash recovery on startup marks stale active timers as needsRecovery without silently counting gap, is idempotent, and handles paused timers + clock regression + archived parents', () async {
      final db = db_schema.AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = DriftActivityRepository(db, ids);
      final service = buildService(db);

      final t0 = DateTime.utc(2026, 12, 20, 8, 0);
      final actA = makeReadingActivity(t0);
      final actB = ActivityDefinition(
        id: ids.nextId(),
        title: 'Guitar Practice',
        kind: ActivityKind.oneTime,
        measurement: const MeasurementDefinition(
          kind: MeasurementKind.duration,
          unit: 'min',
        ),
        lifecycle: LifecycleMetadata.created(t0),
      );
      final actArchived = ActivityDefinition(
        id: ids.nextId(),
        title: 'Archived Walk',
        kind: ActivityKind.oneTime,
        measurement: const MeasurementDefinition(
          kind: MeasurementKind.duration,
          unit: 'min',
        ),
        lifecycle: LifecycleMetadata.created(t0),
      );
      await repo.saveActivity(actA);
      await repo.saveActivity(actB);
      await repo.saveActivity(actArchived);

      // Act A: started 08:00, heartbeat at 08:15, crash at 08:15, reboot at 09:00
      final sA = await service.startActivitySession(
        activityId: actA.id,
        nowUtc: t0,
      );
      await service.recordActivitySessionHeartbeat(
        sessionId: sA.id,
        nowUtc: t0.add(const Duration(minutes: 15)),
      );

      // Act B: paused cleanly before crash -> should remain paused across restart
      final sB = await service.startActivitySession(
        activityId: actB.id,
        nowUtc: t0,
      );
      await service.pauseActivitySession(
        sessionId: sB.id,
        nowUtc: t0.add(const Duration(minutes: 10)),
      );

      // Act Archived: started 08:20 while active, then parent archived before reboot
      final sArch = await service.startActivitySession(
        activityId: actArchived.id,
        nowUtc: t0.add(const Duration(minutes: 20)),
      );
      await repo.saveActivity(
        actArchived.copyWith(
          lifecycle: actArchived.lifecycle.archive(
            t0.add(const Duration(minutes: 25)),
          ),
        ),
      );
      // Starting a new timer on an already-archived activity is disallowed
      await expectLater(
        () => service.startActivitySession(
          activityId: actArchived.id,
          nowUtc: t0.add(const Duration(minutes: 26)),
        ),
        throwsA(isA<InvalidStateTransitionException>()),
      );

      // Simulate app restart at 09:00 UTC
      final rebootUtc = t0.add(const Duration(hours: 1));
      final recoveredFirst = await service
          .recoverInterruptedActivitySessionsOnStartup(rebootUtc);
      expect(recoveredFirst, 2); // sA and sArch; NOT sB (paused)

      // Calling startup recovery again is completely idempotent
      final recoveredSecond = await service
          .recoverInterruptedActivitySessionsOnStartup(
            rebootUtc.add(const Duration(seconds: 5)),
          );
      expect(recoveredSecond, 0);

      final loadedA = await repo.findActivitySessionById(sA.id);
      expect(loadedA?.status, ActivitySessionStatus.needsRecovery);
      expect(
        loadedA?.accumulatedActiveSeconds,
        15 * 60,
      ); // ONLY verified pre-hb!
      expect(loadedA?.uncertainGapSeconds, 45 * 60); // 09:00 - 08:15!

      final loadedB = await repo.findActivitySessionById(sB.id);
      expect(loadedB?.status, ActivitySessionStatus.paused);

      // Clock jump backward before anchor on pure active session -> 0 uncertain gap
      final backClock = sA.detectCrashOrInterruption(
        t0.subtract(const Duration(minutes: 30)),
      );
      expect(backClock.uncertainGapSeconds, 0);
      expect(backClock.interruptionReason, contains('Clock skew'));

      // Finish archived session discarding gap -> succeeds cleanly without crashing
      final archResolved = await service.resolveRecoveredActivitySession(
        sessionId: sArch.id,
        resolution: ActivitySessionRecoveryResolution.discardedGap,
        nowUtc: rebootUtc.add(const Duration(minutes: 1)),
        completeOccurrence: true,
        localDate: const LocalDate(2026, 12, 20),
      );
      expect(archResolved.status, ActivitySessionStatus.completed);
      expect(archResolved.accumulatedActiveSeconds, 0);

      // Manual correction validation rejects empty reason
      await expectLater(
        () => service.resolveRecoveredActivitySession(
          sessionId: sA.id,
          resolution: ActivitySessionRecoveryResolution.manualCorrected,
          nowUtc: rebootUtc,
          manualActiveSeconds: 1200,
          correctionReason: '   ',
        ),
        throwsA(isA<ValidationException>()),
      );

      // Resume discarding gap -> restarts active with 15m verified & 0 gap
      final resumedA = await service.resolveRecoveredActivitySession(
        sessionId: sA.id,
        resolution: ActivitySessionRecoveryResolution.continuedActive,
        nowUtc: rebootUtc.add(const Duration(minutes: 2)),
      );
      expect(resumedA.status, ActivitySessionStatus.active);
      expect(resumedA.accumulatedActiveSeconds, 15 * 60);
      expect(resumedA.uncertainGapSeconds, 0);

      // Stop 5m later -> 20m total verified
      final completedA = await service.stopActivitySession(
        sessionId: sA.id,
        nowUtc: rebootUtc.add(const Duration(minutes: 7)),
      );
      expect(completedA.accumulatedActiveSeconds, 20 * 60);

      // Explicit manual duration correction writes immutable audit row
      final corrRes = await service.correctActivitySessionDuration(
        sessionId: sA.id,
        newActiveSeconds: 25 * 60,
        reason: 'Logged extra 5m textbook notes',
        nowUtc: rebootUtc.add(const Duration(minutes: 8)),
      );
      expect(corrRes.session.correctedActiveSeconds, 25 * 60);
      expect(corrRes.session.verifiedActiveDurationAt(rebootUtc).inMinutes, 25);
      expect(
        (await repo.listSessionCorrections(sA.id)).single.reason,
        'Logged extra 5m textbook notes',
      );

      // Explicit confirm gap flow on a fresh interrupted session
      final sConfirm = await service.startActivitySession(
        activityId: actA.id,
        nowUtc: rebootUtc.add(const Duration(minutes: 10)),
      );
      await service.recordActivitySessionHeartbeat(
        sessionId: sConfirm.id,
        nowUtc: rebootUtc.add(const Duration(minutes: 20)),
      );
      await service.recoverInterruptedActivitySessionsOnStartup(
        rebootUtc.add(const Duration(minutes: 35)),
      );
      final confirmed = await service.resolveRecoveredActivitySession(
        sessionId: sConfirm.id,
        resolution: ActivitySessionRecoveryResolution.confirmedActive,
        nowUtc: rebootUtc.add(const Duration(minutes: 36)),
      );
      expect(confirmed.status, ActivitySessionStatus.completed);
      expect(confirmed.accumulatedActiveSeconds, 25 * 60); // 10m + 15m gap
    });

    test('Optimistic concurrency check and corrupted DB session row normalization handle anomalies safely', () async {
      final db = db_schema.AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = DriftActivityRepository(db, ids);
      final service = buildService(db);

      final t0 = DateTime.utc(2026, 12, 21, 10, 0);
      final act = makeReadingActivity(t0);
      await repo.saveActivity(act);
      final s = await service.startActivitySession(
        activityId: act.id,
        nowUtc: t0,
      );
      final paused = await service.pauseActivitySession(
        sessionId: s.id,
        nowUtc: t0.add(const Duration(minutes: 5)),
      );

      // Stale save attempt with old version throws ConcurrencyConflictException
      await expectLater(
        () => repo.saveActivitySession(s.copyWith(notesSnapshot: 'stale')),
        throwsA(isA<ConcurrencyConflictException>()),
      );
      expect(paused.version, greaterThan(s.version));

      // Inject invalid status token & negative seconds directly into SQLite
      const corruptUuid = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
      await db.customStatement(
        'INSERT INTO activity_sessions('
        'id, activity_id, started_at_utc_ms, ended_at_utc_ms, '
        'title_snapshot, status, accumulated_active_seconds, '
        'accumulated_paused_seconds, uncertain_gap_seconds, '
        'corrected_active_seconds, version, updated_at_utc_ms) '
        "VALUES ('$corruptUuid', '${act.id}', 1000, 5000, 'Corrupt Row', "
        "'unknown_status', -50, -20, -10, -5, 1, 5000);",
      );
      final loaded = await repo.findActivitySessionById(corruptUuid);
      expect(loaded, isNotNull);
      expect(loaded!.status, ActivitySessionStatus.completed);
      expect(loaded.accumulatedActiveSeconds, 0);
      expect(loaded.accumulatedPausedSeconds, 0);
      expect(loaded.uncertainGapSeconds, 0);
      expect(loaded.correctedActiveSeconds, 0);
    });

    test('Schema v14 -> v15 migration backfills legacy active & completed sessions cleanly with integrity OK', () async {
      final tempDir = Directory.systemTemp.createTempSync('alt_v14_v15_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      const actId = '11111111-1111-4111-8111-111111111111';
      const doneId = '22222222-2222-4222-8222-222222222222';
      const openId = '33333333-3333-4333-8333-333333333333';

      final dbFile = File(p.join(tempDir.path, 'legacy_v14.sqlite'));
      final raw = raw_sqlite.sqlite3.open(dbFile.path);
      raw.execute('''
          CREATE TABLE activity_definitions (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            description TEXT NOT NULL DEFAULT '',
            kind TEXT NOT NULL,
            measurement_kind TEXT NOT NULL,
            measurement_unit TEXT NOT NULL,
            measurement_precision INTEGER NOT NULL DEFAULT 0,
            measurement_min REAL NOT NULL DEFAULT 0,
            measurement_max REAL,
            measurement_target REAL,
            target_direction TEXT NOT NULL,
            display_format TEXT NOT NULL DEFAULT '{value} {unit}',
            category_id TEXT,
            recurrence_rule_id TEXT,
            status TEXT NOT NULL,
            is_template INTEGER NOT NULL DEFAULT 0,
            version INTEGER NOT NULL DEFAULT 1,
            created_at_utc_ms INTEGER NOT NULL,
            updated_at_utc_ms INTEGER NOT NULL,
            archived_at_utc_ms INTEGER,
            deleted_at_utc_ms INTEGER
          );
          CREATE TABLE activity_sessions (
            id TEXT PRIMARY KEY,
            activity_id TEXT NOT NULL,
            started_at_utc_ms INTEGER NOT NULL,
            ended_at_utc_ms INTEGER,
            notes_snapshot TEXT NOT NULL DEFAULT ''
          );
          INSERT INTO activity_definitions(id, title, kind, measurement_kind, measurement_unit, target_direction, status, created_at_utc_ms, updated_at_utc_ms)
          VALUES ('$actId', 'Legacy Timer Activity', 'habit', 'duration', 'min', 'atLeast', 'planned', 1000, 1000);
          INSERT INTO activity_sessions(id, activity_id, started_at_utc_ms, ended_at_utc_ms, notes_snapshot)
          VALUES ('$doneId', '$actId', 1000000, 1900000, 'Finished before v15');
          INSERT INTO activity_sessions(id, activity_id, started_at_utc_ms, ended_at_utc_ms, notes_snapshot)
          VALUES ('$openId', '$actId', 2000000, NULL, 'Still active before upgrade');
          PRAGMA user_version = 14;
        ''');
      raw.close();

      final db = db_schema.AppDatabase(NativeDatabase(dbFile));
      addTearDown(db.close);

      expect(db.schemaVersion, greaterThanOrEqualTo(15));
      final tables = await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type='table' AND name IN "
            "('activity_session_transitions', 'activity_session_corrections');",
          )
          .get();
      expect(tables.length, 2);

      final repo = DriftActivityRepository(db, ids);
      final done = await repo.findActivitySessionById(doneId);
      expect(done?.status, ActivitySessionStatus.completed);
      expect(done?.accumulatedActiveSeconds, 900);

      final open = await repo.findActivitySessionById(openId);
      expect(open?.status, ActivitySessionStatus.active);
      expect(open?.lastResumedAtUtc?.millisecondsSinceEpoch, 2000000);

      final integrity = await db
          .customSelect('PRAGMA integrity_check;')
          .getSingle();
      expect(integrity.data.values.first, 'ok');
      final fks = await db.customSelect('PRAGMA foreign_key_check;').get();
      expect(fks, isEmpty);
    });

    test('Windows sqlite3mc encrypted DB + .altbak.enc Backup/Restore preserves B03 sessions, transitions, and corrections', () async {
      if (!Platform.isWindows) return;
      final tempDir = Directory.systemTemp.createTempSync('alt_b03_enc_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          try {
            tempDir.deleteSync(recursive: true);
          } catch (_) {}
        }
      });

      final c1 = ProviderContainer(
        overrides: [
          databaseOpenerProvider.overrideWithValue(openPlatformDatabase),
          nativeDirectoryOverrideProvider.overrideWithValue(tempDir.path),
        ],
      );
      addTearDown(c1.dispose);
      await c1.read(storageBootstrapProvider.notifier).initialize();
      final s1 = c1.read(storageBootstrapProvider);
      expect(s1.phase, StorageInitPhase.ready);
      expect(s1.securitySummary.encryptionActive, isTrue);

      final db1 = s1.database!;
      final repo1 = DriftActivityRepository(db1, ids);
      final svc1 = buildService(db1);
      final t0 = DateTime.utc(2026, 12, 22, 12, 0);
      final act = makeReadingActivity(t0);
      await repo1.saveActivity(act);
      final sess = await svc1.startActivitySession(
        activityId: act.id,
        nowUtc: t0,
      );
      await svc1.pauseActivitySession(
        sessionId: sess.id,
        nowUtc: t0.add(const Duration(minutes: 6)),
      );
      await svc1.correctActivitySessionDuration(
        sessionId: sess.id,
        newActiveSeconds: 420,
        reason: 'Verified stopwatch',
        nowUtc: t0.add(const Duration(minutes: 7)),
      );

      final backupsDir = Directory(p.join(tempDir.path, 'b03_backups'));
      final notif1 = c1.read(storageBootstrapProvider.notifier);
      final backupSvc1 = createBackupRecoveryService(
        db1,
        analyticsService: notif1.activeAnalyticsService,
        fileAdapter: NativeBackupFileAdapter(
          baseDirectoryPath: backupsDir.path,
        ),
        attachmentStorage: NativeAttachmentStorageAdapter(
          baseDirectoryPath: p.join(tempDir.path, 'b03_att'),
        ),
        isDatabaseEncrypted: s1.securitySummary.encryptionActive,
        databaseHexKey256Provider: notif1.revealRecoveryHexKeyIfUnlocked,
      );
      final exported = await backupSvc1.createBackup(
        kind: BackupKind.full,
        encrypt: true,
        passphrase: 'b03-strong-backup-pass!',
      );

      // Wipe session tables completely, then restore and verify exact transitions & corrections return
      await db1.delete(db1.activitySessionCorrections).go();
      await db1.delete(db1.activitySessionTransitions).go();
      await db1.delete(db1.activitySessions).go();
      final restoreResult = await backupSvc1.executeRestore(
        rawPayload: exported.serializedPayload,
        mode: BackupRestoreMode.replaceAll,
        passphrase: 'b03-strong-backup-pass!',
      );
      expect(restoreResult.safetyBackupFileName, isNotNull);

      final restoredSession = await repo1.findActivitySessionById(sess.id);
      expect(restoredSession?.status, ActivitySessionStatus.completed);
      expect(restoredSession?.correctedActiveSeconds, 420);
      expect(
        (await repo1.listSessionTransitions(sess.id)).length,
        greaterThanOrEqualTo(2),
      );
      expect(
        (await repo1.listSessionCorrections(sess.id)).single.reason,
        'Verified stopwatch',
      );
      await db1.close();
    });
  });
}
