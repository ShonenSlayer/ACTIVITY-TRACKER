import 'dart:io';

import 'package:activity_learning_tracker/application/services/calendar_reminder_service.dart';
import 'package:activity_learning_tracker/application/services/focus_routine_service.dart';
import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/calendar_reminder.dart';
import 'package:activity_learning_tracker/domain/entities/focus.dart';
import 'package:activity_learning_tracker/domain/entities/project_task.dart';
import 'package:activity_learning_tracker/domain/entities/routine.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/database/connection/platform_database_opener.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_activity_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_calendar_reminder_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_focus_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_goal_project_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_learning_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_routine_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_transaction_runner.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

void main() {
  group(
    'Phase 08 Focus & Routines domain, migration, recovery & integration',
    () {
      test('migrates real v7 SQLite database -> v8 preserving legacy focus/reminder rows and adding v8 tables', () async {
        final tempDir = Directory.systemTemp.createTempSync('alt_v7_v8_');
        addTearDown(() => tempDir.deleteSync(recursive: true));

        final dbFile = File(p.join(tempDir.path, 'legacy_v7.sqlite'));
        final raw = raw_sqlite.sqlite3.open(dbFile.path);
        raw.execute('PRAGMA user_version = 7;');
        raw.execute('''
          CREATE TABLE recurrence_rules (id TEXT PRIMARY KEY, frequency TEXT NOT NULL, interval INTEGER NOT NULL, start_local_date TEXT NOT NULL, wall_time TEXT NOT NULL, iana_timezone TEXT NOT NULL, until_local_date TEXT, max_occurrences INTEGER, by_weekdays_json TEXT NOT NULL DEFAULT '[]', by_month_day INTEGER, by_nth_weekday_nth INTEGER, by_nth_weekday_day INTEGER, excluded_dates_json TEXT NOT NULL DEFAULT '[]');
          CREATE TABLE focus_sessions (id TEXT NOT NULL PRIMARY KEY, status TEXT NOT NULL, linked_task_id TEXT, linked_learning_item_id TEXT, last_heartbeat_utc_ms INTEGER, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
          CREATE TABLE focus_segments (id TEXT NOT NULL PRIMARY KEY, session_id TEXT NOT NULL REFERENCES focus_sessions(id) ON DELETE CASCADE, kind TEXT NOT NULL, started_at_utc_ms INTEGER NOT NULL, ended_at_utc_ms INTEGER, is_uncertain INTEGER NOT NULL DEFAULT 0, uncertainty_reason TEXT);
          CREATE TABLE reminders (id TEXT NOT NULL PRIMARY KEY, title TEXT NOT NULL, category TEXT NOT NULL DEFAULT 'general', trigger_type TEXT NOT NULL, offset_minutes_before INTEGER, exact_scheduled_utc_ms INTEGER, scheduled_for_utc_ms INTEGER NOT NULL, effective_delivery_utc_ms INTEGER NOT NULL, deferred_by_quiet_hours INTEGER NOT NULL DEFAULT 0, delivery_status TEXT NOT NULL DEFAULT 'scheduled', deduplication_key TEXT NOT NULL, snoozed_until_utc_ms INTEGER, delivered_at_utc_ms INTEGER, dismissed_at_utc_ms INTEGER, last_evaluated_utc_ms INTEGER, calendar_event_id TEXT, activity_id TEXT, learning_item_id TEXT, goal_id TEXT, milestone_id TEXT, project_id TEXT, task_id TEXT, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
          INSERT INTO focus_sessions(id, status, last_heartbeat_utc_ms, created_at_utc_ms, updated_at_utc_ms)
          VALUES ('11111111-1111-4111-8111-111111111111', 'completed', 2000, 1000, 2000);
          INSERT INTO focus_segments(id, session_id, kind, started_at_utc_ms, ended_at_utc_ms)
          VALUES ('22222222-2222-4222-8222-222222222222', '11111111-1111-4111-8111-111111111111', 'activeWork', 1000, 601000);
        ''');
        raw.close();

        final conn = await openPlatformDatabase(
          databaseName: 'legacy_v7',
          nativeDirectoryPath: tempDir.path,
        );
        final db = db_schema.AppDatabase(conn.executor);
        addTearDown(db.close);

        final integrity = await db
            .customSelect('PRAGMA integrity_check;')
            .getSingle();
        expect(integrity.data.values.first, 'ok');

        final versionRow = await db
            .customSelect('PRAGMA user_version;')
            .getSingle();
        expect(versionRow.read<int>('user_version'), greaterThanOrEqualTo(8));

        final focusCols = await db
            .customSelect("PRAGMA table_info('focus_sessions');")
            .get();
        expect(
          focusCols.any((c) => c.read<String>('name') == 'timer_mode'),
          isTrue,
        );
        final remCols = await db
            .customSelect("PRAGMA table_info('reminders');")
            .get();
        expect(
          remCols.any((c) => c.read<String>('name') == 'routine_template_id'),
          isTrue,
        );

        final focusRepo = DriftFocusRepository(db);
        final migrated = await focusRepo.findFocusSessionById(
          '11111111-1111-4111-8111-111111111111',
        );
        expect(migrated, isNotNull);
        expect(migrated!.title, 'Focus Session');
        expect(migrated.verifiedActiveDuration, const Duration(minutes: 10));
      });

      test('FocusSession enforces transitions, breaks, duplicate lock, clock skew, interruption recovery, corrections, and linked item safety', () async {
        final db = db_schema.AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);

        const ids = UuidV4Generator();
        final focusRepo = DriftFocusRepository(db, ids);
        final routineRepo = DriftRoutineRepository(db, ids);
        final actRepo = DriftActivityRepository(db, ids);
        final learnRepo = DriftLearningRepository(db, ids);
        final planRepo = DriftGoalProjectRepository(db, ids);
        final service = FocusRoutineService(
          tx: DriftTransactionRunner(db),
          ids: ids,
          focusRepo: focusRepo,
          routineRepo: routineRepo,
          activities: actRepo,
          learning: learnRepo,
          planning: planRepo,
        );

        final t0 = DateTime.utc(2026, 12, 14, 9, 0);
        final taskId = ids.nextId();
        await planRepo.saveTask(
          TaskItem(
            id: taskId,
            title: 'Write Focus Engine',
            status: TaskStatus.todo,
            priority: TaskPriority.high,
            lifecycle: LifecycleMetadata.created(t0),
          ),
        );

        // Start first session
        final s1 = await service.startFocusSession(
          nowUtc: t0,
          title: 'Morning Sprint',
          plannedFocusMinutes: 25,
          plannedBreakMinutes: 5,
          linkedTaskId: taskId,
        );

        // Duplicate active session blocked
        await expectLater(
          service.startFocusSession(nowUtc: t0.add(const Duration(minutes: 1))),
          throwsA(isA<DuplicateActiveSessionException>()),
        );

        // Pause -> Start Break (10m active, 5m break) -> Resume -> Pause with clock skew
        await service.pauseFocusSession(
          sessionId: s1.id,
          nowUtc: t0.add(const Duration(minutes: 10)),
          monotonicDelta: const Duration(minutes: 10),
          startBreak: true,
        );
        await service.resumeFocusSession(
          s1.id,
          t0.add(const Duration(minutes: 15)),
        );

        // Simulated wall-clock jump (1 hour wall vs 5 min monotonic) marks segment uncertain!
        final skewed = await service.pauseFocusSession(
          sessionId: s1.id,
          nowUtc: t0.add(const Duration(hours: 1, minutes: 15)),
          monotonicDelta: const Duration(minutes: 5),
        );
        expect(skewed.verifiedActiveDuration, const Duration(minutes: 10));
        expect(skewed.breakDuration, const Duration(minutes: 5));
        expect(skewed.uncertainDuration, const Duration(hours: 1));

        final finished = await service.finishFocusSession(
          sessionId: s1.id,
          nowUtc: t0.add(const Duration(hours: 1, minutes: 16)),
        );
        expect(finished.status, FocusSessionStatus.completed);

        // Invalid transition after completed
        await expectLater(
          service.pauseFocusSession(
            sessionId: s1.id,
            nowUtc: t0.add(const Duration(hours: 1, minutes: 17)),
          ),
          throwsA(isA<InvalidStateTransitionException>()),
        );

        // Optimistic concurrency rejects stale version
        await expectLater(
          focusRepo.saveFocusSession(s1),
          throwsA(isA<ConcurrencyConflictException>()),
        );

        // Manual correction preserves breaks and records audit log
        final corrected = await service.applyManualCorrection(
          sessionId: s1.id,
          newVerifiedSeconds: 20 * 60,
          reason: 'Confirmed post-skew work interval',
          nowUtc: t0.add(const Duration(hours: 1, minutes: 20)),
        );
        expect(
          corrected.session.verifiedActiveDuration,
          const Duration(minutes: 20),
        );
        expect(corrected.session.breakDuration, const Duration(minutes: 5));
        final corrHistory = await focusRepo.listFocusCorrections(
          sessionId: s1.id,
        );
        expect(corrHistory.single.reason, 'Confirmed post-skew work interval');

        // Interruption / crash recovery preserves heartbeat verified work & flags gap
        final s2 = await service.startFocusSession(
          nowUtc: t0.add(const Duration(hours: 2)),
          title: 'Afternoon Block',
        );
        await service.heartbeatFocusSession(
          s2.id,
          t0.add(const Duration(hours: 2, minutes: 12)),
        );
        final recCount = await service.recoverInterruptedFocusOnStartup(
          t0.add(const Duration(hours: 4)),
        );
        expect(recCount, 1);
        final recovered = await focusRepo.findFocusSessionById(s2.id);
        expect(recovered!.status, FocusSessionStatus.needsRecovery);
        expect(recovered.verifiedActiveDuration, const Duration(minutes: 12));
        expect(
          recovered.uncertainDuration,
          const Duration(hours: 1, minutes: 48),
        );

        // Discard gap -> finish
        await service.resolveRecoveredFocusSession(
          sessionId: s2.id,
          confirmUncertainAsActive: false,
          nowUtc: t0.add(const Duration(hours: 4, seconds: 5)),
        );
        final done2 = await service.finishFocusSession(
          sessionId: s2.id,
          nowUtc: t0.add(const Duration(hours: 4, minutes: 1)),
        );
        expect(done2.verifiedActiveDuration, const Duration(minutes: 12));

        // Permanently deleting linked Task sets linkedTaskId null & keeps FocusSession intact
        await planRepo.deleteTaskPermanently(taskId);
        final afterTaskDelete = await focusRepo.findFocusSessionById(s1.id);
        expect(afterTaskDelete, isNotNull);
        expect(afterTaskDelete!.linkedTaskId, isNull);
      });

      test('Routines preserve run snapshots across template edits, recover interruptions cleanly, never auto-complete tasks, and integrate Calendar, Reminders & Insights', () async {
        final db = db_schema.AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);

        const ids = UuidV4Generator();
        final focusRepo = DriftFocusRepository(db, ids);
        final routineRepo = DriftRoutineRepository(db, ids);
        final actRepo = DriftActivityRepository(db, ids);
        final learnRepo = DriftLearningRepository(db, ids);
        final planRepo = DriftGoalProjectRepository(db, ids);
        final calRepo = DriftCalendarReminderRepository(db, ids);
        final service = FocusRoutineService(
          tx: DriftTransactionRunner(db),
          ids: ids,
          focusRepo: focusRepo,
          routineRepo: routineRepo,
          activities: actRepo,
          learning: learnRepo,
          planning: planRepo,
        );
        final calService = CalendarReminderService(
          tx: DriftTransactionRunner(db),
          ids: ids,
          calendarRepo: calRepo,
          activities: actRepo,
          learning: learnRepo,
          planning: planRepo,
          focus: focusRepo,
          routines: routineRepo,
        );

        final t0 = DateTime.utc(2026, 12, 14, 8, 0);
        final linkedTaskId = ids.nextId();
        await planRepo.saveTask(
          TaskItem(
            id: linkedTaskId,
            title: 'Draft Architecture Spec',
            status: TaskStatus.todo,
            priority: TaskPriority.medium,
            lifecycle: LifecycleMetadata.created(t0),
          ),
        );

        final routineId = ids.nextId();
        final ruleId = ids.nextId();
        final routine = RoutineTemplate(
          id: routineId,
          title: 'Deep Morning Workflow',
          isTemplate: true,
          lifecycle: LifecycleMetadata.created(t0),
          steps: [
            RoutineStep(
              id: ids.nextId(),
              routineTemplateId: routineId,
              sortOrder: 0,
              title: 'Prepare Desk',
              stepKind: RoutineStepKind.preparation,
              estimatedMinutes: 5,
            ),
            RoutineStep(
              id: ids.nextId(),
              routineTemplateId: routineId,
              sortOrder: 1,
              title: 'Draft Architecture Spec',
              stepKind: RoutineStepKind.task,
              estimatedMinutes: 30,
              taskId: linkedTaskId,
            ),
            RoutineStep(
              id: ids.nextId(),
              routineTemplateId: routineId,
              sortOrder: 2,
              title: 'Optional Stretch',
              stepKind: RoutineStepKind.breakStep,
              estimatedMinutes: 5,
              isOptional: true,
            ),
          ],
        );

        final savedRoutine = await service
            .saveRoutineTemplateWithOptionalRecurrence(
              template: routine,
              scheduleRule: RecurrenceRule(
                id: ruleId,
                frequency: RecurrenceFrequency.daily,
                interval: 1,
                startLocalDate: const LocalDate(2026, 12, 14),
                wallTime: const LocalWallTime(8, 0),
                ianaTimezone: 'UTC',
                untilLocalDate: const LocalDate(2026, 12, 15),
              ),
            );

        // Schedule reminder attached directly to the routine
        final remRes = await calService.scheduleReminder(
          title: 'Start Morning Routine',
          category: ReminderCategory.activity,
          triggerType: ReminderTriggerType.exactDateTime,
          targetEventUtc: DateTime.utc(2026, 12, 15, 8, 0),
          exactScheduledUtc: DateTime.utc(2026, 12, 15, 7, 50),
          nowUtc: t0,
          routineTemplateId: routineId,
        );
        expect(remRes.reminder, isNotNull);

        // Start Routine Run + launch linked focus timer from step 2
        var run = await service.startRoutineRun(
          templateId: routineId,
          nowUtc: t0,
        );
        // Second simultaneous active run rejected
        await expectLater(
          service.startRoutineRun(templateId: routineId, nowUtc: t0),
          throwsA(isA<DuplicateActiveSessionException>()),
        );

        // Edit template DURING active run -> recorded run keeps snapshot untouched!
        await service.saveRoutineTemplateWithOptionalRecurrence(
          template: savedRoutine.copyWith(
            title: 'Renamed Template V2',
            lifecycle: savedRoutine.lifecycle.touch(
              t0.add(const Duration(minutes: 2)),
            ),
          ),
        );

        // Simulate abrupt restart -> recovery freezes run safely at startedAt/heartbeat
        final recoveredRuns = await service.recoverInterruptedRoutinesOnStartup(
          t0.add(const Duration(hours: 2)),
        );
        expect(recoveredRuns, 1);
        run = (await routineRepo.findRoutineRunById(run.id))!;
        expect(run.status, RoutineRunStatus.needsRecovery);
        expect(run.titleSnapshot, 'Deep Morning Workflow');

        // Resume, reorder steps 1 & 2, complete step 0 & step 1, skip optional step 2, finish
        run = await service.resumeRoutineRun(
          run.id,
          t0.add(const Duration(hours: 2, minutes: 1)),
        );
        run = await service.completeRoutineStep(
          runId: run.id,
          stepRunId: run.steps[0].id,
          nowUtc: t0.add(const Duration(hours: 2, minutes: 5)),
        );
        final launched = await service.launchFocusForRoutineStep(
          runId: run.id,
          stepRunId: run.steps[1].id,
          nowUtc: t0.add(const Duration(hours: 2, minutes: 6)),
        );
        expect(launched.session.linkedTaskId, linkedTaskId);
        await service.finishFocusSession(
          sessionId: launched.session.id,
          nowUtc: t0.add(const Duration(hours: 2, minutes: 36)),
        );
        run = await service.completeRoutineStep(
          runId: run.id,
          stepRunId: run.steps[1].id,
          nowUtc: t0.add(const Duration(hours: 2, minutes: 36)),
        );
        run = await service.skipRoutineStep(
          runId: run.id,
          stepRunId: run.steps[2].id,
          nowUtc: t0.add(const Duration(hours: 2, minutes: 37)),
        );
        run = await service.completeRoutineRun(
          run.id,
          t0.add(const Duration(hours: 2, minutes: 38)),
        );
        expect(run.completedStepsCount, 2);
        expect(run.skippedStepsCount, 1);

        // Linked Task remains TaskStatus.todo (never auto-completed!)
        final linkedTaskAfter = await planRepo.findTaskById(linkedTaskId);
        expect(linkedTaskAfter!.status, TaskStatus.todo);

        // Calendar projects scheduled routine (Dec 14 & Dec 15), completed run, & completed focus session
        final projected = await calService.projectRange(
          rangeStart: const LocalDate(2026, 12, 14),
          rangeEnd: const LocalDate(2026, 12, 15),
          displayTimezone: 'UTC',
          nowUtc: t0,
        );
        expect(
          projected
              .where((p) => p.sourceModule == CalendarSourceModule.routine)
              .length,
          greaterThanOrEqualTo(3),
        );
        expect(
          projected.any(
            (p) =>
                p.sourceModule == CalendarSourceModule.focus &&
                p.timeSemantics == CalendarTimeSemantics.actualCompletion,
          ),
          isTrue,
        );

        // Deterministic analytics reconciliation
        final insights = await service.computeInsights();
        expect(insights.completedSessionsCount, 1);
        expect(
          insights.totalVerifiedActiveDuration,
          const Duration(minutes: 30),
        );
        expect(insights.completedRoutineRuns, 1);
        expect(insights.totalRoutineStepsSkipped, 1);
        expect(insights.impliesMasteryOrProductivity, isFalse);

        // Archiving routine cancels its attached pending reminder on reconciliation
        await service.setRoutineArchiveState(
          templateId: routineId,
          archive: true,
          nowUtc: t0.add(const Duration(hours: 3)),
        );
        final recon = await calService.reconcileAndRecover(
          t0.add(const Duration(hours: 3)),
        );
        expect(recon.cancelledCompleted, 1);
      });
    },
  );
}
