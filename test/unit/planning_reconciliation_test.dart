import 'dart:io';

import 'package:activity_learning_tracker/application/services/domain_services.dart';
import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/core/units/measurement.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/goal.dart';
import 'package:activity_learning_tracker/domain/entities/learning.dart';
import 'package:activity_learning_tracker/domain/entities/project_task.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/database/connection/platform_database_opener.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_activity_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_goal_project_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_learning_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_transaction_runner.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

void main() {
  group('Phase 06 schema v6 & Goals/Projects/Tasks reconciliation', () {
    test('migrates full v5 database -> v6 preserving goals, milestones, projects, and tasks', () async {
      final tempDir = Directory.systemTemp.createTempSync('alt_v5_v6_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final dbFile = File(p.join(tempDir.path, 'legacy_v5.sqlite'));
      final raw = raw_sqlite.sqlite3.open(dbFile.path);
      raw.execute('PRAGMA user_version = 5;');
      raw.execute('''
          CREATE TABLE categories (id TEXT PRIMARY KEY, name TEXT NOT NULL, parent_id TEXT, color_hex TEXT, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
          CREATE TABLE recurrence_rules (id TEXT PRIMARY KEY, frequency TEXT NOT NULL, interval INTEGER NOT NULL, start_local_date TEXT NOT NULL, wall_time TEXT NOT NULL, iana_timezone TEXT NOT NULL, until_local_date TEXT, by_weekdays_json TEXT NOT NULL DEFAULT '[]', by_month_day INTEGER, by_nth_weekday_nth INTEGER, by_nth_weekday_day INTEGER, excluded_dates_json TEXT NOT NULL DEFAULT '[]');
          CREATE TABLE activity_definitions (id TEXT PRIMARY KEY, title TEXT NOT NULL, description TEXT NOT NULL DEFAULT '', kind TEXT NOT NULL, measurement_kind TEXT NOT NULL, measurement_unit TEXT NOT NULL, measurement_precision INTEGER NOT NULL DEFAULT 0, measurement_min REAL NOT NULL DEFAULT 0, measurement_max REAL, measurement_target REAL, target_direction TEXT NOT NULL, display_format TEXT NOT NULL DEFAULT '{value} {unit}', category_id TEXT, recurrence_rule_id TEXT, status TEXT NOT NULL, is_template INTEGER NOT NULL DEFAULT 0, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
          CREATE TABLE learning_spaces (id TEXT PRIMARY KEY, title TEXT NOT NULL, description TEXT NOT NULL DEFAULT '', version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
          CREATE TABLE learning_items (id TEXT PRIMARY KEY, space_id TEXT, title TEXT NOT NULL, description TEXT NOT NULL DEFAULT '', summary_notes TEXT NOT NULL DEFAULT '', kind TEXT NOT NULL, custom_type_label TEXT, status TEXT NOT NULL, mastery_evidence_count INTEGER NOT NULL DEFAULT 0, estimated_minutes INTEGER, is_ordered INTEGER NOT NULL DEFAULT 1, is_template INTEGER NOT NULL DEFAULT 0, sort_order INTEGER NOT NULL DEFAULT 0, linked_goal_id TEXT, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
          CREATE TABLE goals (id TEXT NOT NULL PRIMARY KEY, title TEXT NOT NULL, description TEXT NOT NULL DEFAULT '', horizon TEXT NOT NULL, progress_basis TEXT NOT NULL, target_date TEXT, manual_progress_percent REAL, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
          CREATE TABLE milestones (id TEXT NOT NULL PRIMARY KEY, goal_id TEXT NOT NULL REFERENCES goals(id) ON DELETE CASCADE, title TEXT NOT NULL, sort_order INTEGER NOT NULL, target_date TEXT, completed_at_utc_ms INTEGER, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
          CREATE TABLE projects (id TEXT NOT NULL PRIMARY KEY, title TEXT NOT NULL, description TEXT NOT NULL DEFAULT '', goal_id TEXT REFERENCES goals(id) ON DELETE SET NULL, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
          CREATE TABLE tasks (id TEXT NOT NULL PRIMARY KEY, project_id TEXT REFERENCES projects(id) ON DELETE CASCADE, parent_task_id TEXT REFERENCES tasks(id) ON DELETE CASCADE, title TEXT NOT NULL, status TEXT NOT NULL, priority TEXT NOT NULL, deadline_utc_ms INTEGER, planned_effort_minutes INTEGER, actual_effort_minutes INTEGER, completed_at_utc_ms INTEGER, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
          CREATE TABLE task_dependencies (id TEXT NOT NULL PRIMARY KEY, task_id TEXT NOT NULL, depends_on_task_id TEXT NOT NULL, created_at_utc_ms INTEGER NOT NULL);
          CREATE TABLE change_journal_entries (id TEXT PRIMARY KEY, entity_type TEXT NOT NULL, entity_id TEXT NOT NULL, operation TEXT NOT NULL, entity_version INTEGER NOT NULL, changed_at_utc_ms INTEGER NOT NULL);
          CREATE TABLE audit_events (id TEXT PRIMARY KEY, event_type TEXT NOT NULL, entity_type TEXT NOT NULL, entity_id TEXT NOT NULL, summary TEXT NOT NULL, occurred_at_utc_ms INTEGER NOT NULL);

          INSERT INTO goals(id, title, horizon, progress_basis, target_date, created_at_utc_ms, updated_at_utc_ms)
          VALUES ('g-1', 'Ship Local Vault', 'longTerm', 'milestones', '2027-03-01', 1000, 1000);
          INSERT INTO milestones(id, goal_id, title, sort_order, created_at_utc_ms, updated_at_utc_ms)
          VALUES ('m-1', 'g-1', 'Draft Spec', 0, 1000, 1000);
          INSERT INTO projects(id, title, goal_id, created_at_utc_ms, updated_at_utc_ms)
          VALUES ('p-1', 'Core Engine', 'g-1', 1000, 1000);
          INSERT INTO tasks(id, project_id, title, status, priority, created_at_utc_ms, updated_at_utc_ms)
          VALUES ('t-1', 'p-1', 'Implement Keyring', 'todo', 'high', 1000, 1000);
        ''');
      raw.close();

      final conn = await openPlatformDatabase(
        databaseName: 'legacy_v5',
        nativeDirectoryPath: tempDir.path,
      );
      final db = db_schema.AppDatabase(conn.executor);
      addTearDown(db.close);

      final repo = DriftGoalProjectRepository(db);
      final g = await repo.findGoalById('g-1');
      expect(g?.title, 'Ship Local Vault');
      expect(g?.status, GoalStatus.active);
      final ms = await repo.listMilestonesForGoal('g-1');
      expect(ms.single.title, 'Draft Spec');
      final proj = await repo.findProjectById('p-1');
      expect(proj?.title, 'Core Engine');
      final tasks = await repo.listTasksForProject('p-1');
      expect(tasks.single.title, 'Implement Keyring');

      // Migrated milestones table supports standalone project milestones (goalId == null)
      await repo.saveMilestone(
        Milestone(
          id: 'm-proj',
          projectId: 'p-1',
          title: 'Alpha Ready',
          sortOrder: 0,
          lifecycle: LifecycleMetadata.created(DateTime.utc(2026, 12, 14)),
        ),
      );
      expect(
        (await repo.listMilestonesForProject('p-1')).single.title,
        'Alpha Ready',
      );
    });

    test('enforces non-double-counted goal progress, numeric vs manual distinction, template cloning, and optimistic concurrency', () async {
      final db = db_schema.AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      const ids = UuidV4Generator();
      final planningRepo = DriftGoalProjectRepository(db, ids);
      final service = DomainFoundationService(
        tx: DriftTransactionRunner(db),
        ids: ids,
        activities: DriftActivityRepository(db, ids),
        learning: DriftLearningRepository(db, ids),
        planning: planningRepo,
      );

      final t0 = DateTime.utc(2026, 12, 14, 9, 0);

      // 1. Numeric goal + history log + manual distinction
      final numericGoal = Goal(
        id: ids.nextId(),
        title: 'Read 10 Technical Books',
        horizon: GoalHorizon.longTerm,
        progressBasis: GoalProgressBasis.numericTarget,
        targetNumericValue: 10,
        currentNumericValue: 0,
        measurementUnit: 'books',
        lifecycle: LifecycleMetadata.created(t0),
      );
      await planningRepo.saveGoal(numericGoal);

      await service.recordGoalProgressUpdate(
        goalId: numericGoal.id,
        evidenceTitle: 'Finished DDIA',
        newCurrentNumericValue: 3,
        nowUtc: t0.add(const Duration(hours: 1)),
      );
      final summary = await service.evaluateGoalProgressSummary(numericGoal.id);
      expect(summary.percent, 30.0);
      expect(summary.isManual, isFalse);
      expect(summary.explanation, contains('books'));
      expect(summary.evidenceCount, 1);

      // Pause -> Resume -> Complete
      final paused = await service.setGoalLifecycle(
        goalId: numericGoal.id,
        status: GoalStatus.paused,
        nowUtc: t0.add(const Duration(hours: 2)),
      );
      expect(paused.status, GoalStatus.paused);
      final resumed = await service.setGoalLifecycle(
        goalId: numericGoal.id,
        status: GoalStatus.active,
        nowUtc: t0.add(const Duration(hours: 3)),
      );
      expect(resumed.status, GoalStatus.active);

      // Stale version write rejected cleanly
      await expectLater(
        () => planningRepo.saveGoal(numericGoal),
        throwsA(isA<ConcurrencyConflictException>()),
      );

      // 2. Manual goal explicitly identifies manual basis
      final manualGoal = Goal(
        id: ids.nextId(),
        title: 'Portfolio Polish',
        horizon: GoalHorizon.shortTerm,
        progressBasis: GoalProgressBasis.manualValue,
        manualProgressPercent: 40,
        lifecycle: LifecycleMetadata.created(t0),
      );
      await planningRepo.saveGoal(manualGoal);
      final manualEval = await service.evaluateGoalProgressSummary(
        manualGoal.id,
      );
      expect(manualEval.isManual, isTrue);
      expect(manualEval.explanation, contains('manual'));

      // 3. LinkedTasks goal deduplicates tasks shared across direct link, project, and evidence
      final linkedGoal = Goal(
        id: ids.nextId(),
        title: 'Release v1.0',
        horizon: GoalHorizon.longTerm,
        progressBasis: GoalProgressBasis.linkedTasks,
        lifecycle: LifecycleMetadata.created(t0),
      );
      await planningRepo.saveGoal(linkedGoal);
      final linkedProject = Project(
        id: ids.nextId(),
        title: 'Release Checklist Project',
        goalId: linkedGoal.id,
        lifecycle: LifecycleMetadata.created(t0),
      );
      await planningRepo.saveProject(linkedProject);

      final sharedTask = TaskItem(
        id: ids.nextId(),
        title: 'Write Docs & Tests',
        projectId: linkedProject.id,
        linkedGoalId: linkedGoal.id,
        status: TaskStatus.todo,
        priority: TaskPriority.high,
        lifecycle: LifecycleMetadata.created(t0),
      );
      final secondTask = TaskItem(
        id: ids.nextId(),
        title: 'Package Installer',
        projectId: linkedProject.id,
        status: TaskStatus.completed,
        priority: TaskPriority.medium,
        completedAtUtc: t0,
        lifecycle: LifecycleMetadata.created(t0),
      );
      await planningRepo.saveTask(sharedTask);
      await planningRepo.saveTask(secondTask);
      await planningRepo.addGoalEvidence(
        GoalEvidenceRecord(
          id: ids.nextId(),
          goalId: linkedGoal.id,
          evidenceKind: GoalEvidenceKind.taskLink,
          title: 'Linked shared task explicitly',
          taskId: sharedTask.id,
          recordedAtUtc: t0,
        ),
      );

      final dedupEval = await service.evaluateGoalProgressSummary(
        linkedGoal.id,
      );
      expect(dedupEval.uniqueLinkedTaskCount, 2); // NOT 3 or 4!
      expect(dedupEval.uniqueLinkedTaskCompletedCount, 1);
      expect(dedupEval.percent, 50.0);

      // 4. Goal template instantiation clones goal + milestones
      final tpl = Goal(
        id: ids.nextId(),
        title: 'Course Template Goal',
        horizon: GoalHorizon.shortTerm,
        progressBasis: GoalProgressBasis.milestones,
        isTemplate: true,
        lifecycle: LifecycleMetadata.created(t0),
      );
      await planningRepo.saveGoal(tpl);
      await planningRepo.saveMilestone(
        Milestone(
          id: ids.nextId(),
          goalId: tpl.id,
          title: 'Part 1 Complete',
          sortOrder: 0,
          lifecycle: LifecycleMetadata.created(t0),
        ),
      );
      final instantiated = await service.instantiateGoalFromTemplate(
        templateGoalId: tpl.id,
        titleOverride: 'Algorithms Fall 2026',
        nowUtc: t0.add(const Duration(hours: 4)),
      );
      expect(instantiated.isTemplate, isFalse);
      expect(instantiated.title, 'Algorithms Fall 2026');
      expect(
        (await planningRepo.listMilestonesForGoal(instantiated.id))
            .single
            .title,
        'Part 1 Complete',
      );
    });

    test('enforces subtask/dependency cycles, blocked execution, recurring task advancement, overdue math, corrections, resources & cross-module isolation', () async {
      final db = db_schema.AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      const ids = UuidV4Generator();
      final actRepo = DriftActivityRepository(db, ids);
      final learnRepo = DriftLearningRepository(db, ids);
      final planningRepo = DriftGoalProjectRepository(db, ids);
      final service = DomainFoundationService(
        tx: DriftTransactionRunner(db),
        ids: ids,
        activities: actRepo,
        learning: learnRepo,
        planning: planningRepo,
      );

      final t0 = DateTime.utc(2026, 12, 14, 9, 0);

      // Cross-module targets
      final activity = ActivityDefinition(
        id: ids.nextId(),
        title: 'Daily Code Practice',
        kind: ActivityKind.habit,
        measurement: const MeasurementDefinition(
          kind: MeasurementKind.boolean,
          unit: 'done',
        ),
        lifecycle: LifecycleMetadata.created(t0),
      );
      await actRepo.saveActivity(activity);
      final lesson = LearningItem(
        id: ids.nextId(),
        title: 'Distributed Consensus',
        kind: LearningItemKind.lesson,
        lifecycle: LifecycleMetadata.created(t0),
      );
      await learnRepo.saveLearningItem(lesson);

      // Standalone tasks + subtask hierarchy + cycle guard
      final taskA = TaskItem(
        id: ids.nextId(),
        title: 'Design Schema',
        status: TaskStatus.todo,
        priority: TaskPriority.high,
        plannedEffortMinutes: 60,
        deadlineUtc: DateTime.utc(
          2026,
          12,
          10,
          12,
        ), // overdue relative to Dec 14
        linkedActivityId: activity.id,
        linkedLearningItemId: lesson.id,
        lifecycle: LifecycleMetadata.created(t0),
      );
      final taskB = TaskItem(
        id: ids.nextId(),
        title: 'Implement Repo',
        status: TaskStatus.todo,
        priority: TaskPriority.medium,
        parentTaskId: taskA.id,
        plannedEffortMinutes: 90,
        lifecycle: LifecycleMetadata.created(t0),
      );
      await service.saveTaskBundle(task: taskA, nowUtc: t0);
      await service.saveTaskBundle(task: taskB, nowUtc: t0);

      expect(taskA.isOverdueAt(t0), isTrue);

      // Making taskA a subtask of its own child taskB must throw CycleDetectedException
      await expectLater(
        () => service.saveTaskBundle(
          task: taskA.copyWith(
            parentTaskId: taskB.id,
            lifecycle: taskA.lifecycle.touch(t0),
          ),
          nowUtc: t0,
        ),
        throwsA(isA<CycleDetectedException>()),
      );

      // Dependency: taskB depends on taskA
      await service.addCycleSafeTaskDependency(
        taskId: taskB.id,
        dependsOnTaskId: taskA.id,
        nowUtc: t0,
      );
      // Reverse dependency must fail with CycleDetectedException
      await expectLater(
        () => service.addCycleSafeTaskDependency(
          taskId: taskA.id,
          dependsOnTaskId: taskB.id,
          nowUtc: t0,
        ),
        throwsA(isA<CycleDetectedException>()),
      );
      // Duplicate dependency rejected
      await expectLater(
        () => service.addCycleSafeTaskDependency(
          taskId: taskB.id,
          dependsOnTaskId: taskA.id,
          nowUtc: t0,
        ),
        throwsA(isA<ValidationException>()),
      );

      // Completing blocked taskB while taskA is unfinished must fail
      await expectLater(
        () => service.completeTask(taskId: taskB.id, nowUtc: t0),
        throwsA(isA<InvalidStateTransitionException>()),
      );

      // Complete taskA -> does NOT falsely grant mastery on linked lesson!
      await service.completeTask(
        taskId: taskA.id,
        actualEffortMinutes: 55,
        nowUtc: t0,
      );
      expect(
        (await learnRepo.findLearningItemById(lesson.id))!.masteryEvidenceCount,
        0,
      );
      // Now taskB unblocks cleanly
      await service.completeTask(
        taskId: taskB.id,
        actualEffortMinutes: 80,
        nowUtc: t0,
      );

      // Audited correction
      final corrected = await service.correctTaskWithAudit(
        taskId: taskB.id,
        correctedStatus: TaskStatus.completed,
        correctedActualMinutes: 95,
        reason: 'Added edge-case unit test time',
        nowUtc: t0.add(const Duration(minutes: 30)),
      );
      expect(corrected.actualEffortMinutes, 95);
      expect(
        (await planningRepo.listTaskCorrections(taskB.id)).single.reason,
        'Added edge-case unit test time',
      );

      // Recurring task advances scheduledDate cleanly without auto-completing future days
      final ruleId = ids.nextId();
      final recurringTask = TaskItem(
        id: ids.nextId(),
        title: 'Weekly Backlog Triage',
        status: TaskStatus.todo,
        priority: TaskPriority.low,
        scheduledDate: const LocalDate(2026, 12, 14),
        recurrenceRuleId: ruleId,
        lifecycle: LifecycleMetadata.created(t0),
      );
      await service.saveTaskBundle(
        task: recurringTask,
        recurrenceRule: RecurrenceRule(
          id: ruleId,
          frequency: RecurrenceFrequency.weekly,
          interval: 1,
          startLocalDate: const LocalDate(2026, 12, 14),
          wallTime: const LocalWallTime(9, 0),
          ianaTimezone: 'UTC',
        ),
        nowUtc: t0,
      );
      final res = await service.completeTask(
        taskId: recurringTask.id,
        nowUtc: t0,
      );
      expect(res.nextScheduledDate, const LocalDate(2026, 12, 21));
      expect(res.updatedTask.status, TaskStatus.todo);
      expect(
        (await planningRepo.listTaskCompletionEvents(taskId: recurringTask.id)),
        hasLength(1),
      );

      // Deleting linked learning item clears task.linkedLearningItemId while preserving the task!
      await learnRepo.deleteLearningItemPermanently(lesson.id);
      final survivingTaskA = await planningRepo.findTaskById(taskA.id);
      expect(survivingTaskA, isNotNull);
      expect(survivingTaskA!.linkedLearningItemId, isNull);

      // PlanningResource security validation
      expect(
        () => PlanningResource(
          id: ids.nextId(),
          taskId: taskA.id,
          title: 'XSS Link',
          resourceType: PlanningResourceType.link,
          urlOrPath: 'javascript:alert(1)',
          createdAtUtc: t0,
        ),
        throwsA(isA<ValidationException>()),
      );
      expect(
        () => PlanningResource(
          id: ids.nextId(),
          taskId: taskA.id,
          title: 'Traversal',
          resourceType: PlanningResourceType.attachment,
          urlOrPath: '../secrets.txt',
          createdAtUtc: t0,
        ),
        throwsA(isA<ValidationException>()),
      );

      // Reconciliation & Trash/Restore/Purge
      final recon = await service.computePlanningReconciliation(
        today: const LocalDate(2026, 12, 14),
        nowUtc: t0,
      );
      expect(recon.completedTasksCount, 2);
      await service.setTaskLifecycle(
        taskId: taskA.id,
        trashed: true,
        nowUtc: t0,
      );
      await planningRepo.deleteTaskPermanently(taskA.id);
      expect(await planningRepo.findTaskById(taskA.id), isNull);
    });
  });
}
