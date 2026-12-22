import 'dart:io';

import 'package:activity_learning_tracker/application/services/calendar_reminder_service.dart';
import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/core/units/measurement.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/calendar_reminder.dart';
import 'package:activity_learning_tracker/domain/entities/focus.dart';
import 'package:activity_learning_tracker/domain/entities/project_task.dart';
import 'package:activity_learning_tracker/domain/services/ics_codec.dart';
import 'package:activity_learning_tracker/domain/services/notification_policy_engine.dart';
import 'package:activity_learning_tracker/domain/services/recurrence_engine.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/database/connection/platform_database_opener.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_activity_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_calendar_reminder_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_focus_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_goal_project_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_learning_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_transaction_runner.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

void main() {
  group('Phase 07 Calendar, Recurrence, Timezone/DST, Reminders & ICS', () {
    test('migrates real v6 SQLite database -> v7 preserving legacy rows and adding Phase 07 tables', () async {
      final tempDir = Directory.systemTemp.createTempSync('alt_v6_v7_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final dbFile = File(p.join(tempDir.path, 'legacy_v6.sqlite'));
      final raw = raw_sqlite.sqlite3.open(dbFile.path);
      raw.execute('PRAGMA user_version = 6;');
      raw.execute('''
          CREATE TABLE recurrence_rules (id TEXT PRIMARY KEY, frequency TEXT NOT NULL, interval INTEGER NOT NULL, start_local_date TEXT NOT NULL, wall_time TEXT NOT NULL, iana_timezone TEXT NOT NULL, until_local_date TEXT, by_weekdays_json TEXT NOT NULL DEFAULT '[]', by_month_day INTEGER, by_nth_weekday_nth INTEGER, by_nth_weekday_day INTEGER, excluded_dates_json TEXT NOT NULL DEFAULT '[]');
          CREATE TABLE tasks (id TEXT NOT NULL PRIMARY KEY, project_id TEXT, parent_task_id TEXT, title TEXT NOT NULL, description TEXT NOT NULL DEFAULT '', notes TEXT NOT NULL DEFAULT '', status TEXT NOT NULL, priority TEXT NOT NULL, category_id TEXT, recurrence_rule_id TEXT, scheduled_date TEXT, start_date TEXT, deadline_utc_ms INTEGER, planned_effort_minutes INTEGER, actual_effort_minutes INTEGER, completed_at_utc_ms INTEGER, sort_order INTEGER NOT NULL DEFAULT 0, is_template INTEGER NOT NULL DEFAULT 0, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
          CREATE TABLE goals (id TEXT NOT NULL PRIMARY KEY, title TEXT NOT NULL, description TEXT NOT NULL DEFAULT '', notes TEXT NOT NULL DEFAULT '', horizon TEXT NOT NULL, status TEXT NOT NULL, priority TEXT NOT NULL, progress_basis TEXT NOT NULL, category_id TEXT, target_numeric_value REAL, current_numeric_value REAL NOT NULL DEFAULT 0, measurement_unit TEXT, manual_progress_percent REAL, start_date TEXT, target_date TEXT, completed_at_utc_ms INTEGER, is_template INTEGER NOT NULL DEFAULT 0, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
          CREATE TABLE projects (id TEXT NOT NULL PRIMARY KEY, title TEXT NOT NULL, description TEXT NOT NULL DEFAULT '', notes TEXT NOT NULL DEFAULT '', goal_id TEXT, category_id TEXT, status TEXT NOT NULL, priority TEXT NOT NULL, start_date TEXT, deadline_utc_ms INTEGER, completed_at_utc_ms INTEGER, is_template INTEGER NOT NULL DEFAULT 0, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
          INSERT INTO recurrence_rules(id, frequency, interval, start_local_date, wall_time, iana_timezone)
          VALUES ('rule-1', 'daily', 1, '2026-12-01', '09:00', 'UTC');
          INSERT INTO tasks(id, title, status, priority, scheduled_date, created_at_utc_ms, updated_at_utc_ms)
          VALUES ('task-1', 'Existing Task', 'todo', 'medium', '2026-12-10', 1000, 1000);
        ''');
      raw.close();

      final conn = await openPlatformDatabase(
        databaseName: 'legacy_v6',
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
      expect(versionRow.read<int>('user_version'), greaterThanOrEqualTo(7));

      final cols = await db
          .customSelect("PRAGMA table_info('recurrence_rules');")
          .get();
      expect(
        cols.any((c) => c.read<String>('name') == 'max_occurrences'),
        isTrue,
      );

      final legacyTask = await db
          .customSelect("SELECT title FROM tasks WHERE id = 'task-1';")
          .getSingle();
      expect(legacyTask.read<String>('title'), 'Existing Task');

      final calRepo = DriftCalendarReminderRepository(db);
      final prefs = await calRepo.loadPreferences();
      expect(prefs.weekStartWeekday, DateTime.monday);
    });

    test('RecurrenceEngine handles weekdays, month-end/leap-year clamping, maxOccurrences, and DST transitions', () {
      // 1. Weekdays pattern skips Sat/Sun
      final weekdayRule = RecurrenceRule(
        id: '11111111-1111-4111-8111-111111111111',
        frequency: RecurrenceFrequency.weekdays,
        interval: 1,
        startLocalDate: const LocalDate(2026, 12, 11), // Friday
        wallTime: const LocalWallTime(9, 0),
        ianaTimezone: 'UTC',
        maxOccurrences: 3,
      );
      final weekdayOccs = RecurrenceEngine.generateOccurrences(
        rule: weekdayRule,
        rangeStart: const LocalDate(2026, 12, 11),
        rangeEnd: const LocalDate(2026, 12, 20),
      );
      expect(weekdayOccs.map((o) => o.localDate), [
        const LocalDate(2026, 12, 11), // Fri
        const LocalDate(2026, 12, 14), // Mon
        const LocalDate(2026, 12, 15), // Tue (capped at maxOccurrences=3)
      ]);

      // 2. Leap year yearly rule clamps Feb 29 -> Feb 28 in non-leap years
      final leapRule = RecurrenceRule(
        id: '22222222-2222-4222-8222-222222222222',
        frequency: RecurrenceFrequency.yearly,
        interval: 1,
        startLocalDate: const LocalDate(2024, 2, 29),
        wallTime: const LocalWallTime(10, 0),
        ianaTimezone: 'UTC',
      );
      final yearlyOccs = RecurrenceEngine.generateOccurrences(
        rule: leapRule,
        rangeStart: const LocalDate(2025, 1, 1),
        rangeEnd: const LocalDate(2028, 12, 31),
      );
      expect(yearlyOccs.map((o) => o.localDate), [
        const LocalDate(2025, 2, 28),
        const LocalDate(2026, 2, 28),
        const LocalDate(2027, 2, 28),
        const LocalDate(2028, 2, 29),
      ]);

      // 3. Monthly month-end clamping (Jan 31 -> Feb 28 -> Mar 31)
      final monthEndRule = RecurrenceRule(
        id: '33333333-3333-4333-8333-333333333333',
        frequency: RecurrenceFrequency.monthly,
        interval: 1,
        startLocalDate: const LocalDate(2026, 1, 31),
        wallTime: const LocalWallTime(12, 0),
        ianaTimezone: 'UTC',
        byMonthDay: 31,
      );
      final monthOccs = RecurrenceEngine.generateOccurrences(
        rule: monthEndRule,
        rangeStart: const LocalDate(2026, 1, 1),
        rangeEnd: const LocalDate(2026, 4, 30),
      );
      expect(monthOccs.map((o) => o.localDate), [
        const LocalDate(2026, 1, 31),
        const LocalDate(2026, 2, 28),
        const LocalDate(2026, 3, 31),
        const LocalDate(2026, 4, 30),
      ]);

      // 4. DST spring-forward gap & fall-back fold in America/New_York
      final dstSpring = RecurrenceRule(
        id: '44444444-4444-4444-8444-444444444444',
        frequency: RecurrenceFrequency.daily,
        interval: 1,
        startLocalDate: const LocalDate(2026, 3, 7),
        wallTime: const LocalWallTime(2, 30),
        ianaTimezone: 'America/New_York',
      );
      final springOccs = RecurrenceEngine.generateOccurrences(
        rule: dstSpring,
        rangeStart: const LocalDate(2026, 3, 7),
        rangeEnd: const LocalDate(2026, 3, 9),
      );
      expect(
        springOccs[1].dstAdjustment,
        DstAdjustment.skippedGapShiftedForward,
      );

      final dstFold = RecurrenceRule(
        id: '55555555-5555-4555-8555-555555555555',
        frequency: RecurrenceFrequency.daily,
        interval: 1,
        startLocalDate: const LocalDate(2026, 10, 31),
        wallTime: const LocalWallTime(1, 30),
        ianaTimezone: 'America/New_York',
      );
      final foldOccs = RecurrenceEngine.generateOccurrences(
        rule: dstFold,
        rangeStart: const LocalDate(2026, 10, 31),
        rangeEnd: const LocalDate(2026, 11, 2),
      );
      expect(foldOccs[1].dstAdjustment, DstAdjustment.ambiguousFoldFirstOffset);
    });

    test('CalendarReminderService projects canonical entities without duplication, detects overlaps, handles recurring scope edits, reminders, and ICS preview/security', () async {
      final db = db_schema.AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      const ids = UuidV4Generator();
      final actRepo = DriftActivityRepository(db, ids);
      final learnRepo = DriftLearningRepository(db, ids);
      final planRepo = DriftGoalProjectRepository(db);
      final focusRepo = DriftFocusRepository(db);
      final calRepo = DriftCalendarReminderRepository(db);
      final service = CalendarReminderService(
        tx: DriftTransactionRunner(db),
        ids: ids,
        calendarRepo: calRepo,
        activities: actRepo,
        learning: learnRepo,
        planning: planRepo,
        focus: focusRepo,
      );
      final nowUtc = DateTime.utc(2026, 12, 14, 12, 0);

      // Configure Quiet Hours 22:00 - 07:00 UTC + unsupported fallback permission
      await calRepo.savePreferences(
        ReminderPreferenceConfig(
          updatedAtUtc: nowUtc,
          weekStartWeekday: DateTime.sunday,
          preferredTimezone: 'UTC',
          quietHoursEnabled: true,
          quietHoursStartMinutes: 22 * 60,
          quietHoursEndMinutes: 7 * 60,
          permissionStatus: ReminderPermissionStatus.unsupported,
        ),
      );

      // Create Activity + Daily Recurrence Rule
      final actRuleId = ids.nextId();
      await actRepo.saveRecurrenceRule(
        RecurrenceRule(
          id: actRuleId,
          frequency: RecurrenceFrequency.daily,
          interval: 1,
          startLocalDate: const LocalDate(2026, 12, 14),
          wallTime: const LocalWallTime(14, 0),
          ianaTimezone: 'UTC',
          untilLocalDate: const LocalDate(2026, 12, 16),
        ),
      );
      final actId = ids.nextId();
      await actRepo.saveActivity(
        ActivityDefinition(
          id: actId,
          title: 'Evening Study Block',
          kind: ActivityKind.recurring,
          measurement: const MeasurementDefinition(
            kind: MeasurementKind.duration,
            unit: 'min',
          ),
          recurrenceRuleId: actRuleId,
          lifecycle: LifecycleMetadata.created(nowUtc),
        ),
      );

      // Overlapping standalone timed event at 14:15 UTC on 2026-12-14
      final evId = ids.nextId();
      final evRuleId = ids.nextId();
      await actRepo.saveRecurrenceRule(
        RecurrenceRule(
          id: evRuleId,
          frequency: RecurrenceFrequency.daily,
          interval: 1,
          startLocalDate: const LocalDate(2026, 12, 14),
          wallTime: const LocalWallTime(14, 15),
          ianaTimezone: 'UTC',
          untilLocalDate: const LocalDate(2026, 12, 16),
        ),
      );
      final evEntry = CalendarEventEntry(
        id: evId,
        title: 'Team Sync',
        startDate: const LocalDate(2026, 12, 14),
        endDate: const LocalDate(2026, 12, 14),
        isAllDay: false,
        startWallTime: const LocalWallTime(14, 15),
        endWallTime: const LocalWallTime(15, 0),
        ianaTimezone: 'UTC',
        recurrenceRuleId: evRuleId,
        lifecycle: LifecycleMetadata.created(nowUtc),
      );
      await calRepo.saveCalendarEvent(evEntry);

      // Task with distinct ScheduledDate AND DeadlineUtc + FocusSession actual completion
      final taskId = ids.nextId();
      final task = TaskItem(
        id: taskId,
        title: 'Write Migration Report',
        status: TaskStatus.todo,
        priority: TaskPriority.high,
        scheduledDate: const LocalDate(2026, 12, 14),
        deadlineUtc: DateTime.utc(2026, 12, 15, 17, 0),
        lifecycle: LifecycleMetadata.created(nowUtc),
      );
      await planRepo.saveTask(task);

      final focusId = ids.nextId();
      await focusRepo.saveFocusSession(
        FocusSession(
          id: focusId,
          status: FocusSessionStatus.completed,
          segments: [
            FocusSegment(
              id: ids.nextId(),
              sessionId: focusId,
              kind: FocusSegmentKind.activeWork,
              startedAtUtc: DateTime.utc(2026, 12, 14, 9, 0),
              endedAtUtc: DateTime.utc(2026, 12, 14, 9, 30),
            ),
          ],
          lifecycle: LifecycleMetadata.created(nowUtc),
        ),
      );

      final projected = await service.projectRange(
        rangeStart: const LocalDate(2026, 12, 14),
        rangeEnd: const LocalDate(2026, 12, 15),
        displayTimezone: 'UTC',
        nowUtc: nowUtc,
      );

      // Overlap detected between Activity (14:00) & Team Sync (14:15) on 2026-12-14
      final overlappingOn14 = projected
          .where(
            (p) =>
                p.localDate == const LocalDate(2026, 12, 14) && p.isOverlapping,
          )
          .toList();
      expect(overlappingOn14.length, greaterThanOrEqualTo(2));

      // Task scheduled vs deadline distinction
      final taskScheduled = projected.where(
        (p) =>
            p.sourceId == taskId &&
            p.timeSemantics == CalendarTimeSemantics.scheduled,
      );
      final taskDeadline = projected.where(
        (p) =>
            p.sourceId == taskId &&
            p.timeSemantics == CalendarTimeSemantics.deadline,
      );
      expect(taskScheduled.single.localDate, const LocalDate(2026, 12, 14));
      expect(taskDeadline.single.localDate, const LocalDate(2026, 12, 15));

      // Focus session actual completion
      expect(
        projected.any(
          (p) =>
              p.sourceId == focusId &&
              p.timeSemantics == CalendarTimeSemantics.actualCompletion,
        ),
        isTrue,
      );

      // This-and-Future split preserves Dec 14 series at 14:15 & creates Dec 15+ series at 16:00
      await service.editRecurringEventThisAndFuture(
        event: evEntry,
        splitFromDate: const LocalDate(2026, 12, 15),
        newWallTime: const LocalWallTime(16, 0),
        newInterval: 1,
        nowUtc: nowUtc,
      );
      final afterSplit = await service.projectRange(
        rangeStart: const LocalDate(2026, 12, 14),
        rangeEnd: const LocalDate(2026, 12, 15),
        displayTimezone: 'UTC',
        nowUtc: nowUtc,
      );
      final sync14 = afterSplit.singleWhere(
        (p) =>
            p.title == 'Team Sync' &&
            p.localDate == const LocalDate(2026, 12, 14),
      );
      final sync15 = afterSplit.singleWhere(
        (p) =>
            p.title == 'Team Sync' &&
            p.localDate == const LocalDate(2026, 12, 15),
      );
      expect(sync14.startWallTime, const LocalWallTime(14, 15));
      expect(sync15.startWallTime, const LocalWallTime(16, 0));

      // Reminder scheduling: quiet hours deferral at 23:00 UTC -> shifts to 07:00 next day
      final r1 = await service.scheduleReminder(
        title: 'Late Night Study Alert',
        category: ReminderCategory.studySession,
        triggerType: ReminderTriggerType.exactDateTime,
        targetEventUtc: DateTime.utc(2026, 12, 15, 0, 0),
        exactScheduledUtc: DateTime.utc(2026, 12, 14, 23, 0),
        nowUtc: nowUtc,
        taskId: taskId,
      );
      expect(r1.reminder, isNotNull);
      expect(r1.decision.deferredByQuietHours, isTrue);
      expect(r1.decision.inAppFallbackOnly, isTrue);
      expect(
        r1.reminder!.effectiveDeliveryUtc,
        DateTime.utc(2026, 12, 15, 7, 0),
      );

      // Duplicate prevention on identical target + minute bucket
      final rDup = await service.scheduleReminder(
        title: 'Duplicate Alert',
        category: ReminderCategory.studySession,
        triggerType: ReminderTriggerType.exactDateTime,
        targetEventUtc: DateTime.utc(2026, 12, 15, 0, 0),
        exactScheduledUtc: DateTime.utc(2026, 12, 14, 23, 0),
        nowUtc: nowUtc,
        taskId: taskId,
      );
      expect(rDup.reminder, isNull);
      expect(rDup.decision.reason, 'duplicate_reminder');

      // Restart / clock-jump missed recovery when nowUtc advances past 2026-12-15 07:05
      final recovered = await service.reconcileAndRecover(
        DateTime.utc(2026, 12, 15, 7, 5),
      );
      expect(recovered.markedMissed, 1);

      // Snooze moves missed reminder back to snoozed
      await service.snoozeReminder(
        reminderId: r1.reminder!.id,
        duration: const Duration(minutes: 30),
        nowUtc: DateTime.utc(2026, 12, 15, 7, 5),
      );
      final snoozed = (await calRepo.listReminders()).singleWhere(
        (r) => r.id == r1.reminder!.id,
      );
      expect(snoozed.deliveryStatus, ReminderDeliveryStatus.snoozed);

      // Completion-aware auto-cancellation when underlying task finishes
      await planRepo.saveTask(
        task.copyWith(
          status: TaskStatus.completed,
          completedAtUtc: DateTime.utc(2026, 12, 15, 7, 10),
        ),
      );
      final afterTaskDone = await service.reconcileAndRecover(
        DateTime.utc(2026, 12, 15, 7, 10),
      );
      expect(afterTaskDone.cancelledCompleted, 1);
      final cancelled = (await calRepo.listReminders()).singleWhere(
        (r) => r.id == r1.reminder!.id,
      );
      expect(cancelled.deliveryStatus, ReminderDeliveryStatus.cancelled);

      // ICS Export -> Preview Import -> Commit + security checks
      final icsText = IcsCodec.exportEvents(
        afterSplit.where((p) => p.title == 'Team Sync').toList(),
      );
      final preview = IcsCodec.parseWithPreview(
        rawIcs: icsText,
        ids: ids,
        defaultTimezone: 'UTC',
        nowUtc: nowUtc,
      );
      expect(preview.hasErrors, isFalse);
      expect(preview.validEvents.length, 2);

      // Direct NotificationPolicyEngine checks: category opt-out & denied permission fallback
      final disabledCatDecision = NotificationPolicyEngine.evaluateSchedule(
        requestedUtc: DateTime.utc(2026, 12, 15, 12, 0),
        category: ReminderCategory.general,
        dedupKey: 'k-cat',
        activeDedupKeys: const {},
        preferences: ReminderPreferenceConfig(
          updatedAtUtc: nowUtc,
          enabledCategories: {ReminderCategory.deadline},
          permissionStatus: ReminderPermissionStatus.denied,
        ),
      );
      expect(disabledCatDecision.allowed, isFalse);
      expect(disabledCatDecision.reason, 'category_disabled_general');

      final deniedFallbackDecision = NotificationPolicyEngine.evaluateSchedule(
        requestedUtc: DateTime.utc(2026, 12, 15, 12, 0),
        category: ReminderCategory.deadline,
        dedupKey: 'k-ok',
        activeDedupKeys: const {},
        preferences: ReminderPreferenceConfig(
          updatedAtUtc: nowUtc,
          quietHoursEnabled: false,
          enabledCategories: {ReminderCategory.deadline},
          permissionStatus: ReminderPermissionStatus.denied,
        ),
      );
      expect(deniedFallbackDecision.allowed, isTrue);
      expect(deniedFallbackDecision.inAppFallbackOnly, isTrue);
      expect(deniedFallbackDecision.reason, 'in_app_fallback_denied');

      // Forbidden NUL control char triggers SecurityValidationException
      expect(
        () => IcsCodec.parseWithPreview(
          rawIcs: 'BEGIN:VCALENDAR\u0000END:VCALENDAR',
          ids: ids,
          defaultTimezone: 'UTC',
          nowUtc: nowUtc,
        ),
        throwsA(isA<SecurityValidationException>()),
      );
    });
  });
}
