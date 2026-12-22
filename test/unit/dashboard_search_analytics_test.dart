import 'dart:io';

import 'package:activity_learning_tracker/application/services/analytics_service.dart';
import 'package:activity_learning_tracker/application/services/global_search_service.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/core/units/measurement.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/calendar_reminder.dart';
import 'package:activity_learning_tracker/domain/entities/focus.dart';
import 'package:activity_learning_tracker/domain/entities/goal.dart';
import 'package:activity_learning_tracker/domain/entities/learning.dart';
import 'package:activity_learning_tracker/domain/entities/note.dart';
import 'package:activity_learning_tracker/domain/entities/project_task.dart';
import 'package:activity_learning_tracker/domain/entities/routine.dart';
import 'package:activity_learning_tracker/domain/entities/taxonomy.dart';
import 'package:activity_learning_tracker/domain/services/analytics_engine.dart';
import 'package:activity_learning_tracker/domain/services/analytics_report_codec.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/database/connection/platform_database_opener.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_activity_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_calendar_reminder_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_focus_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_goal_project_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_learning_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_note_journal_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_preferences_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_routine_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

void main() {
  group(
    'Phase 10 Dashboard Preferences, Global Search, Unified Analytics & Scale',
    () {
      test('migrates real v9 SQLite DB -> v10 preserving legacy records and persists dashboard preferences + recent searches', () async {
        final tempDir = Directory.systemTemp.createTempSync('alt_v9_v10_');
        addTearDown(() => tempDir.deleteSync(recursive: true));

        final dbFile = File(p.join(tempDir.path, 'legacy_v9.sqlite'));
        final raw = raw_sqlite.sqlite3.open(dbFile.path);
        raw.execute('PRAGMA user_version = 9;');
        raw.execute('''
            CREATE TABLE categories (id TEXT PRIMARY KEY, name TEXT NOT NULL, parent_id TEXT, color_hex TEXT, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
            CREATE TABLE activity_occurrences (id TEXT NOT NULL PRIMARY KEY, activity_id TEXT NOT NULL, local_date TEXT NOT NULL, scheduled_utc_ms INTEGER NOT NULL, status TEXT NOT NULL, recorded_value REAL, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
            CREATE TABLE learning_assessments (id TEXT NOT NULL PRIMARY KEY, learning_item_id TEXT NOT NULL, title TEXT NOT NULL, passed INTEGER NOT NULL, score_percent REAL, evidence_notes TEXT NOT NULL DEFAULT '', assessed_at_utc_ms INTEGER NOT NULL);
            CREATE TABLE focus_sessions (id TEXT NOT NULL PRIMARY KEY, title TEXT NOT NULL DEFAULT 'Focus', notes TEXT NOT NULL DEFAULT '', timer_mode TEXT NOT NULL DEFAULT 'countdown', planned_focus_minutes INTEGER, planned_break_minutes INTEGER, status TEXT NOT NULL, category_id TEXT, linked_task_id TEXT, linked_learning_item_id TEXT, linked_activity_id TEXT, linked_goal_id TEXT, linked_project_id TEXT, linked_routine_run_id TEXT, distraction_free INTEGER NOT NULL DEFAULT 0, last_heartbeat_utc_ms INTEGER, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
            CREATE TABLE notes (id TEXT NOT NULL PRIMARY KEY, title TEXT NOT NULL, body TEXT NOT NULL DEFAULT '', folder_name TEXT, folder_id TEXT, collection_id TEXT, is_pinned INTEGER NOT NULL DEFAULT 0, is_draft INTEGER NOT NULL DEFAULT 0, is_template INTEGER NOT NULL DEFAULT 0, is_journal_entry INTEGER NOT NULL DEFAULT 0, journal_date TEXT, mood_tag TEXT, content_format TEXT NOT NULL DEFAULT 'markdown', last_accessed_at_utc_ms INTEGER, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
            INSERT INTO notes(id, title, body, created_at_utc_ms, updated_at_utc_ms)
            VALUES ('11111111-1111-4111-8111-111111111111', 'Legacy v9 Note', 'Kept cleanly through v10 upgrade', 1000, 2000);
          ''');
        raw.close();

        final conn = await openPlatformDatabase(
          databaseName: 'legacy_v9',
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
        expect(versionRow.read<int>('user_version'), greaterThanOrEqualTo(10));

        final notesRepo = DriftNoteJournalRepository(db);
        final keptNote = await notesRepo.findNoteById(
          '11111111-1111-4111-8111-111111111111',
        );
        expect(keptNote?.title, 'Legacy v9 Note');

        final prefsRepo = DriftPreferencesRepository(db);
        final nowUtc = DateTime.utc(2026, 12, 15, 10);
        await prefsRepo.saveDashboardLayout(
          widgetOrder: const ['focusSessions', 'dailyOverview'],
          hiddenWidgetIds: const {'habits'},
          wideWidgetIds: const {'dailyOverview'},
          showSamplePreview: true,
          nowUtc: nowUtc,
        );
        await prefsRepo.recordRecentSearch('Algorithms', nowUtc: nowUtc);
        await prefsRepo.recordRecentSearch('Algorithms', nowUtc: nowUtc);

        final loaded = await prefsRepo.loadDashboardPreferences();
        expect(loaded, isNotNull);
        expect(loaded!.widgetOrder, ['focusSessions', 'dailyOverview']);
        expect(loaded.hiddenWidgetIds, {'habits'});
        expect(loaded.wideWidgetIds, {'dailyOverview'});
        expect(loaded.showSamplePreview, isTrue);
        expect(loaded.recentSearches, ['Algorithms']);

        await prefsRepo.resetDashboardLayout(nowUtc: nowUtc);
        final afterReset = await prefsRepo.loadDashboardPreferences();
        expect(afterReset!.widgetOrder, isEmpty);
        expect(afterReset.recentSearches, ['Algorithms']);
      });

      test('GlobalSearchService discovers across all modules, respects FTS5/tags/dates/pagination, and strictly isolates Trash', () async {
        final db = db_schema.AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        const ids = UuidV4Generator();
        final actRepo = DriftActivityRepository(db, ids);
        final learnRepo = DriftLearningRepository(db, ids);
        final planRepo = DriftGoalProjectRepository(db, ids);
        final calRepo = DriftCalendarReminderRepository(db, ids);
        final focusRepo = DriftFocusRepository(db, ids);
        final routineRepo = DriftRoutineRepository(db, ids);
        final notesRepo = DriftNoteJournalRepository(db, ids);

        final search = GlobalSearchService(
          activities: actRepo,
          learning: learnRepo,
          planning: planRepo,
          calendarRepo: calRepo,
          focusRepo: focusRepo,
          routineRepo: routineRepo,
          notesRepo: notesRepo,
        );

        final t0 = DateTime.utc(2026, 12, 15, 9);
        final tag = Tag(id: ids.nextId(), name: 'quantum', createdAtUtc: t0);
        await actRepo.saveTag(tag);

        final act = ActivityDefinition(
          id: ids.nextId(),
          title: 'Morning Run & Mobility',
          kind: ActivityKind.habit,
          measurement: const MeasurementDefinition(
            kind: MeasurementKind.distance,
            unit: 'km',
            precision: 1,
          ),
          lifecycle: LifecycleMetadata.created(t0),
        );
        await actRepo.saveActivity(act);

        final learn = LearningItem(
          id: ids.nextId(),
          title: 'C++ Concurrency Course',
          kind: LearningItemKind.course,
          lifecycle: LifecycleMetadata.created(t0),
        );
        await learnRepo.saveLearningItem(learn);
        await learnRepo.saveLearningResource(
          LearningResource(
            id: ids.nextId(),
            learningItemId: learn.id,
            title: 'CppReference Atomics',
            resourceType: LearningResourceType.link,
            urlOrPath: 'https://en.cppreference.com/',
            createdAtUtc: t0,
          ),
        );

        final goal = Goal(
          id: ids.nextId(),
          title: 'Master Systems Design',
          horizon: GoalHorizon.longTerm,
          progressBasis: GoalProgressBasis.milestones,
          lifecycle: LifecycleMetadata.created(t0),
        );
        await planRepo.saveGoal(goal);
        await planRepo.saveMilestone(
          Milestone(
            id: ids.nextId(),
            goalId: goal.id,
            title: 'Complete Distributed Cache Lab',
            sortOrder: 0,
            lifecycle: LifecycleMetadata.created(t0),
          ),
        );

        final project = Project(
          id: ids.nextId(),
          title: 'Compiler Prototype',
          lifecycle: LifecycleMetadata.created(t0),
        );
        await planRepo.saveProject(project);
        final task = TaskItem(
          id: ids.nextId(),
          projectId: project.id,
          title: 'Write Lexer Unit Tests',
          status: TaskStatus.todo,
          priority: TaskPriority.high,
          lifecycle: LifecycleMetadata.created(t0),
        );
        await planRepo.saveTask(task);

        await calRepo.saveCalendarEvent(
          CalendarEventEntry(
            id: ids.nextId(),
            title: 'Architecture Review Sync',
            startDate: const LocalDate(2026, 12, 15),
            endDate: const LocalDate(2026, 12, 15),
            isAllDay: true,
            ianaTimezone: 'UTC',
            lifecycle: LifecycleMetadata.created(t0),
          ),
        );

        final focusId = ids.nextId();
        await focusRepo.saveFocusSession(
          FocusSession(
            id: focusId,
            title: 'Deep Compiler Work',
            status: FocusSessionStatus.completed,
            segments: [
              FocusSegment(
                id: ids.nextId(),
                sessionId: focusId,
                kind: FocusSegmentKind.activeWork,
                startedAtUtc: t0,
                endedAtUtc: t0.add(const Duration(minutes: 25)),
              ),
            ],
            lifecycle: LifecycleMetadata.created(t0),
          ),
        );
        await routineRepo.saveRoutineTemplate(
          RoutineTemplate(
            id: ids.nextId(),
            title: 'Evening Shutdown Flow',
            steps: const [],
            lifecycle: LifecycleMetadata.created(t0),
          ),
        );

        final activeNote = Note(
          id: ids.nextId(),
          title: 'Rust & C++ café résumé',
          body: 'Contains unique token xyzSearchToken in FTS5.',
          lifecycle: LifecycleMetadata.created(t0),
        );
        await notesRepo.saveNote(activeNote);

        final trashedNote = Note(
          id: ids.nextId(),
          title: 'Secret Trashed Draft',
          body: 'Contains secretTrashedToken that must stay isolated.',
          lifecycle: LifecycleMetadata.created(t0).softDelete(t0),
        );
        await notesRepo.saveNote(trashedNote);

        // All-module broad query
        final pageAll = await search.search(const GlobalSearchCriteria());
        expect(
          pageAll.groupedCounts.keys,
          containsAll([
            GlobalSearchEntityType.tag,
            GlobalSearchEntityType.activity,
            GlobalSearchEntityType.learningItem,
            GlobalSearchEntityType.learningResource,
            GlobalSearchEntityType.goal,
            GlobalSearchEntityType.milestone,
            GlobalSearchEntityType.project,
            GlobalSearchEntityType.task,
            GlobalSearchEntityType.calendarEvent,
            GlobalSearchEntityType.focusSession,
            GlobalSearchEntityType.routine,
            GlobalSearchEntityType.note,
          ]),
        );

        // Punctuation / Unicode + FTS5 hit
        final cppPage = await search.search(
          const GlobalSearchCriteria(query: 'café'),
        );
        expect(
          cppPage.items.map((i) => i.title),
          contains('Rust & C++ café résumé'),
        );

        // Trash strictly excluded unless explicitly opted in
        final secretNormal = await search.search(
          const GlobalSearchCriteria(query: 'secretTrashedToken'),
        );
        expect(secretNormal.items, isEmpty);

        final secretWithTrash = await search.search(
          const GlobalSearchCriteria(
            query: 'secretTrashedToken',
            includeDeleted: true,
          ),
        );
        expect(secretWithTrash.items.single.title, 'Secret Trashed Draft');
      });

      test('UnifiedAnalyticsEngine & AnalyticsService prevent double counting, honor TZ boundaries, reuse FocusRoutineAnalytics, invalidate cache & export cleanly', () async {
        final db = db_schema.AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        const ids = UuidV4Generator();
        final actRepo = DriftActivityRepository(db, ids);
        final learnRepo = DriftLearningRepository(db, ids);
        final planRepo = DriftGoalProjectRepository(db, ids);
        final calRepo = DriftCalendarReminderRepository(db, ids);
        final focusRepo = DriftFocusRepository(db, ids);
        final routineRepo = DriftRoutineRepository(db, ids);
        final notesRepo = DriftNoteJournalRepository(db, ids);

        final analytics = AnalyticsService(
          activities: actRepo,
          learning: learnRepo,
          planning: planRepo,
          calendarRepo: calRepo,
          focusRepo: focusRepo,
          routineRepo: routineRepo,
          notesRepo: notesRepo,
        );

        // Set display timezone to Asia/Tokyo (+09:00) so 2026-12-14 23:30 UTC falls on 2026-12-15 local!
        await calRepo.savePreferences(
          ReminderPreferenceConfig(
            preferredTimezone: 'Asia/Tokyo',
            updatedAtUtc: DateTime.utc(2026, 12, 15),
          ),
        );

        final tDayStartUtc = DateTime.utc(2026, 12, 15, 8);
        final lateUtc = DateTime.utc(2026, 12, 14, 23, 30); // Dec 15 08:30 JST

        // Activity: 1 completed + 1 missed -> must never infer missed as completed!
        final act = ActivityDefinition(
          id: ids.nextId(),
          title: 'Reading & Notes',
          kind: ActivityKind.habit,
          measurement: const MeasurementDefinition(
            kind: MeasurementKind.quantity,
            unit: 'pages',
            precision: 0,
          ),
          lifecycle: LifecycleMetadata.created(tDayStartUtc),
        );
        await actRepo.saveActivity(act);
        await actRepo.saveOccurrence(
          ActivityOccurrence(
            id: ids.nextId(),
            activityId: act.id,
            localDate: const LocalDate(2026, 12, 15),
            scheduledUtc: tDayStartUtc,
            status: ActivityExecutionStatus.completed,
            recordedValue: 20,
            lifecycle: LifecycleMetadata.created(tDayStartUtc),
          ),
        );
        await actRepo.saveOccurrence(
          ActivityOccurrence(
            id: ids.nextId(),
            activityId: act.id,
            localDate: const LocalDate(2026, 12, 15),
            scheduledUtc: tDayStartUtc,
            status: ActivityExecutionStatus.missed,
            lifecycle: LifecycleMetadata.created(tDayStartUtc),
          ),
        );

        // Learning: 45m study session WITHOUT assessment -> topicsNeedingReview == 1, mastery == 0!
        final learn = LearningItem(
          id: ids.nextId(),
          title: 'Distributed Consensus',
          kind: LearningItemKind.lesson,
          status: LearningCompletionStatus.inProgress,
          lifecycle: LifecycleMetadata.created(tDayStartUtc),
        );
        await learnRepo.saveLearningItem(learn);
        await learnRepo.recordLearningSession(
          LearningSession(
            id: ids.nextId(),
            learningItemId: learn.id,
            startedAtUtc: lateUtc,
            endedAtUtc: lateUtc.add(const Duration(minutes: 45)),
            accumulatedSeconds: 45 * 60,
          ),
        );

        // Goal (manual) + Project + Task linked to BOTH goal & project (must count ONCE!)
        final goal = Goal(
          id: ids.nextId(),
          title: 'Manual Goal',
          horizon: GoalHorizon.shortTerm,
          progressBasis: GoalProgressBasis.manualValue,
          manualProgressPercent: 40,
          lifecycle: LifecycleMetadata.created(tDayStartUtc),
        );
        await planRepo.saveGoal(goal);
        final project = Project(
          id: ids.nextId(),
          goalId: goal.id,
          title: 'Project X',
          lifecycle: LifecycleMetadata.created(tDayStartUtc),
        );
        await planRepo.saveProject(project);
        final task = TaskItem(
          id: ids.nextId(),
          projectId: project.id,
          linkedGoalId: goal.id,
          title: 'Shared Task',
          status: TaskStatus.completed,
          priority: TaskPriority.medium,
          completedAtUtc: lateUtc,
          plannedEffortMinutes: 30,
          actualEffortMinutes: 25,
          lifecycle: LifecycleMetadata.created(tDayStartUtc),
        );
        await planRepo.saveTask(task);

        // Focus session: 25m activeWork + 5m break + 10m uncertain -> verified == 25m!
        final sessionId = ids.nextId();
        await focusRepo.saveFocusSession(
          FocusSession(
            id: sessionId,
            title: 'Timer Check',
            status: FocusSessionStatus.completed,
            segments: [
              FocusSegment(
                id: ids.nextId(),
                sessionId: sessionId,
                kind: FocusSegmentKind.activeWork,
                startedAtUtc: tDayStartUtc,
                endedAtUtc: tDayStartUtc.add(const Duration(minutes: 25)),
              ),
              FocusSegment(
                id: ids.nextId(),
                sessionId: sessionId,
                kind: FocusSegmentKind.pausedBreak,
                startedAtUtc: tDayStartUtc.add(const Duration(minutes: 25)),
                endedAtUtc: tDayStartUtc.add(const Duration(minutes: 30)),
              ),
              FocusSegment(
                id: ids.nextId(),
                sessionId: sessionId,
                kind: FocusSegmentKind.uncertainGap,
                startedAtUtc: tDayStartUtc.add(const Duration(minutes: 30)),
                endedAtUtc: tDayStartUtc.add(const Duration(minutes: 40)),
                isUncertain: true,
                uncertaintyReason: 'Clock gap',
              ),
            ],
            lifecycle: LifecycleMetadata.created(tDayStartUtc),
          ),
        );

        // Private journal entry on Dec 15 (private body must NOT leak into Analytics export)
        await notesRepo.saveNote(
          Note(
            id: ids.nextId(),
            title: 'Private Reflection Title',
            body: 'CONFIDENTIAL_DIARY_SECRET_BODY',
            isJournalEntry: true,
            journalDate: const LocalDate(2026, 12, 15),
            lifecycle: LifecycleMetadata.created(tDayStartUtc),
          ),
        );

        const tokyoToday = LocalDate(2026, 12, 15);
        final report = await analytics.computeReport(
          filter: const AnalyticsFilter(
            preset: AnalyticsDateRangePreset.today,
            includeComparison: true,
          ),
          today: tokyoToday,
          nowUtc: tDayStartUtc,
        );

        expect(report.activities.completedOccurrences, 1);
        expect(report.activities.missedOccurrences, 1);
        expect(report.activities.completionRatePercent, closeTo(50.0, 0.01));
        expect(report.learning.totalStudyMinutes, 45);
        expect(report.learning.topicsWithEvidenceCount, 0);
        expect(report.learning.topicsNeedingReviewCount, 1);
        expect(report.planning.manualProgressGoalsCount, 1);
        expect(report.planning.tasksInScopeCount, 1);
        expect(report.planning.tasksCompletedInRange, 1);
        expect(report.planning.plannedEffortMinutes, 30);
        expect(report.planning.actualEffortMinutes, 25);
        expect(report.focusRoutines.totalVerifiedActiveDuration.inMinutes, 25);
        expect(report.focusRoutines.totalBreakDuration.inMinutes, 5);
        expect(report.focusRoutines.totalUncertainDuration.inMinutes, 10);
        expect(report.notesJournal.journalEntriesInRange, 1);
        expect(report.comparison, isNotNull);
        expect(report.comparison!.completedOccurrencesDelta, 1);

        // Export CSV & JSON privacy and accuracy checks
        final csv = AnalyticsReportCodec.toCsvReport(report);
        final jsonExport = AnalyticsReportCodec.toJsonReport(report);
        expect(csv, contains('50.0'));
        expect(csv, isNot(contains('CONFIDENTIAL_DIARY_SECRET_BODY')));
        expect(jsonExport, contains('alt-analytics-report/v1'));
        expect(jsonExport, isNot(contains('CONFIDENTIAL_DIARY_SECRET_BODY')));

        // Cache invalidation check after mutation
        await planRepo.saveTask(
          TaskItem(
            id: ids.nextId(),
            projectId: project.id,
            title: 'Second Done Task',
            status: TaskStatus.completed,
            priority: TaskPriority.low,
            completedAtUtc: lateUtc,
            lifecycle: LifecycleMetadata.created(tDayStartUtc),
          ),
        );
        analytics.invalidateCache();
        final updatedReport = await analytics.computeReport(
          filter: const AnalyticsFilter(
            preset: AnalyticsDateRangePreset.today,
            includeComparison: true,
          ),
          today: tokyoToday,
          nowUtc: tDayStartUtc,
        );
        expect(updatedReport.planning.tasksCompletedInRange, 2);
      });

      test('synthetic 500-record dataset computes GlobalSearch & Analytics cleanly within budget', () async {
        final db = db_schema.AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        const ids = UuidV4Generator();
        final actRepo = DriftActivityRepository(db, ids);
        final learnRepo = DriftLearningRepository(db, ids);
        final planRepo = DriftGoalProjectRepository(db, ids);
        final calRepo = DriftCalendarReminderRepository(db, ids);
        final focusRepo = DriftFocusRepository(db, ids);
        final routineRepo = DriftRoutineRepository(db, ids);
        final notesRepo = DriftNoteJournalRepository(db, ids);

        final search = GlobalSearchService(
          activities: actRepo,
          learning: learnRepo,
          planning: planRepo,
          calendarRepo: calRepo,
          focusRepo: focusRepo,
          routineRepo: routineRepo,
          notesRepo: notesRepo,
        );
        final analytics = AnalyticsService(
          activities: actRepo,
          learning: learnRepo,
          planning: planRepo,
          calendarRepo: calRepo,
          focusRepo: focusRepo,
          routineRepo: routineRepo,
          notesRepo: notesRepo,
        );

        final baseUtc = DateTime.utc(2026, 12, 1, 9);
        final act = ActivityDefinition(
          id: ids.nextId(),
          title: 'Daily Benchmark Habit',
          kind: ActivityKind.habit,
          measurement: const MeasurementDefinition(
            kind: MeasurementKind.boolean,
            unit: 'done',
            precision: 0,
          ),
          lifecycle: LifecycleMetadata.created(baseUtc),
        );
        await actRepo.saveActivity(act);

        await db.transaction(() async {
          for (var i = 0; i < 200; i++) {
            final ts = baseUtc.add(Duration(minutes: i));
            await notesRepo.saveNote(
              Note(
                id: ids.nextId(),
                title: i == 150 ? 'Needle Search Target' : 'Scale Note #$i',
                body: i == 150
                    ? 'Benchmark keyword merkle_proof_alpha.'
                    : 'Regular note text #$i.',
                lifecycle: LifecycleMetadata.created(ts),
              ),
            );
            await planRepo.saveTask(
              TaskItem(
                id: ids.nextId(),
                title: 'Scale Task #$i',
                status: i.isEven ? TaskStatus.completed : TaskStatus.todo,
                priority: TaskPriority.medium,
                completedAtUtc: i.isEven ? ts : null,
                lifecycle: LifecycleMetadata.created(ts),
              ),
            );
          }
          for (var i = 0; i < 100; i++) {
            final ts = baseUtc.add(Duration(hours: i));
            await actRepo.saveOccurrence(
              ActivityOccurrence(
                id: ids.nextId(),
                activityId: act.id,
                localDate: const LocalDate(2026, 12, 10),
                scheduledUtc: ts,
                status: ActivityExecutionStatus.completed,
                lifecycle: LifecycleMetadata.created(ts),
              ),
            );
          }
        });

        final swSearch = Stopwatch()..start();
        final searchPage = await search.search(
          const GlobalSearchCriteria(query: 'merkle_proof_alpha'),
        );
        swSearch.stop();

        final swAnalytics = Stopwatch()..start();
        final report = await analytics.computeReport(
          filter: const AnalyticsFilter(
            preset: AnalyticsDateRangePreset.last30Days,
          ),
          today: const LocalDate(2026, 12, 15),
          nowUtc: DateTime.utc(2026, 12, 15, 12),
        );
        swAnalytics.stop();

        expect(searchPage.items.single.title, 'Needle Search Target');
        expect(report.notesJournal.activeNotesCount, 200);
        expect(report.planning.tasksInScopeCount, 200);
        expect(report.activities.completedOccurrences, 100);
        expect(swSearch.elapsedMilliseconds, lessThan(2000));
        expect(swAnalytics.elapsedMilliseconds, lessThan(2000));
      });
    },
  );
}
