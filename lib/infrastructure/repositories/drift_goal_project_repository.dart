import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/goal.dart';
import 'package:activity_learning_tracker/domain/entities/project_task.dart';
import 'package:activity_learning_tracker/domain/entities/system_records.dart';
import 'package:activity_learning_tracker/domain/entities/taxonomy.dart';
import 'package:activity_learning_tracker/domain/repositories/repositories.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/repositories/drift_helpers.dart';
import 'package:drift/drift.dart';

final class DriftGoalProjectRepository implements GoalProjectRepository {
  const DriftGoalProjectRepository(
    this.db, [
    this.ids = const UuidV4Generator(),
  ]);

  final db_schema.AppDatabase db;
  final IdGenerator ids;

  @override
  Future<void> saveGoal(Goal goal) async {
    await db.transaction(() async {
      final existing = await (db.select(
        db.goals,
      )..where((t) => t.id.equals(goal.id))).getSingleOrNull();
      DriftRepositoryHelpers.verifyOptimisticVersion(
        existingVersion: existing?.version,
        incomingVersion: goal.lifecycle.version,
        entityLabel: 'Goal(${goal.id})',
      );

      await db
          .into(db.goals)
          .insertOnConflictUpdate(
            db_schema.GoalsCompanion.insert(
              id: goal.id,
              title: goal.title,
              description: Value(goal.description),
              notes: Value(goal.notes),
              categoryId: Value(goal.categoryId),
              horizon: goal.horizon.name,
              priority: Value(goal.priority.name),
              status: Value(goal.status.name),
              progressBasis: goal.progressBasis.name,
              startDate: Value(goal.startDate?.toIsoDate()),
              targetDate: Value(goal.targetDate?.toIsoDate()),
              completedAtUtcMs: Value(
                goal.completedAtUtc?.millisecondsSinceEpoch,
              ),
              manualProgressPercent: Value(goal.manualProgressPercent),
              targetNumericValue: Value(goal.targetNumericValue),
              currentNumericValue: Value(goal.currentNumericValue),
              measurementUnit: Value(goal.measurementUnit),
              isTemplate: Value(goal.isTemplate),
              version: Value(goal.lifecycle.version),
              createdAtUtcMs:
                  goal.lifecycle.createdAtUtc.millisecondsSinceEpoch,
              updatedAtUtcMs:
                  goal.lifecycle.updatedAtUtc.millisecondsSinceEpoch,
              archivedAtUtcMs: Value(
                goal.lifecycle.archivedAtUtc?.millisecondsSinceEpoch,
              ),
              deletedAtUtcMs: Value(
                goal.lifecycle.deletedAtUtc?.millisecondsSinceEpoch,
              ),
            ),
          );

      await DriftRepositoryHelpers.appendChangeJournal(
        db: db,
        ids: ids,
        entityType: 'Goal',
        entityId: goal.id,
        operation: existing == null
            ? ChangeOperation.insert
            : ChangeOperation.update,
        entityVersion: goal.lifecycle.version,
        changedAtUtc: goal.lifecycle.updatedAtUtc,
      );
    });
  }

  @override
  Future<Goal?> findGoalById(String id) async {
    final r = await (db.select(
      db.goals,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return r == null ? null : _mapGoal(r);
  }

  @override
  Future<List<Goal>> listGoals({
    bool includeArchived = false,
    bool includeDeleted = false,
    bool templatesOnly = false,
  }) async {
    final query = db.select(db.goals)
      ..orderBy([(t) => OrderingTerm(expression: t.createdAtUtcMs)]);
    if (!includeDeleted) {
      query.where((t) => t.deletedAtUtcMs.isNull());
    }
    if (!includeArchived) {
      query.where((t) => t.archivedAtUtcMs.isNull());
    }
    if (templatesOnly) {
      query.where((t) => t.isTemplate.equals(true));
    }
    final rows = await query.get();
    return rows.map(_mapGoal).toList();
  }

  @override
  Future<void> deleteGoalPermanently(String id) async {
    await db.transaction(() async {
      await (db.delete(db.goals)..where((t) => t.id.equals(id))).go();
      await DriftRepositoryHelpers.appendAuditEvent(
        db: db,
        ids: ids,
        eventType: 'goal.purged',
        entityType: 'Goal',
        entityId: id,
        summary: 'Permanently purged Goal $id',
        occurredAtUtc: DateTime.now().toUtc(),
      );
    });
  }

  @override
  Future<void> saveMilestone(Milestone milestone) async {
    await db.transaction(() async {
      final existing = await (db.select(
        db.milestones,
      )..where((t) => t.id.equals(milestone.id))).getSingleOrNull();
      DriftRepositoryHelpers.verifyOptimisticVersion(
        existingVersion: existing?.version,
        incomingVersion: milestone.lifecycle.version,
        entityLabel: 'Milestone(${milestone.id})',
      );
      await db
          .into(db.milestones)
          .insertOnConflictUpdate(
            db_schema.MilestonesCompanion.insert(
              id: milestone.id,
              goalId: Value(milestone.goalId),
              projectId: Value(milestone.projectId),
              title: milestone.title,
              description: Value(milestone.description),
              notes: Value(milestone.notes),
              sortOrder: milestone.sortOrder,
              targetDate: Value(milestone.targetDate?.toIsoDate()),
              completedAtUtcMs: Value(
                milestone.completedAtUtc?.millisecondsSinceEpoch,
              ),
              version: Value(milestone.lifecycle.version),
              createdAtUtcMs:
                  milestone.lifecycle.createdAtUtc.millisecondsSinceEpoch,
              updatedAtUtcMs:
                  milestone.lifecycle.updatedAtUtc.millisecondsSinceEpoch,
              archivedAtUtcMs: Value(
                milestone.lifecycle.archivedAtUtc?.millisecondsSinceEpoch,
              ),
              deletedAtUtcMs: Value(
                milestone.lifecycle.deletedAtUtc?.millisecondsSinceEpoch,
              ),
            ),
          );
    });
  }

  @override
  Future<List<Milestone>> listMilestonesForGoal(String goalId) async {
    final rows =
        await (db.select(db.milestones)
              ..where((t) => t.goalId.equals(goalId))
              ..orderBy([(t) => OrderingTerm(expression: t.sortOrder)]))
            .get();
    return rows.map(_mapMilestone).toList();
  }

  @override
  Future<List<Milestone>> listMilestonesForProject(String projectId) async {
    final rows =
        await (db.select(db.milestones)
              ..where((t) => t.projectId.equals(projectId))
              ..orderBy([(t) => OrderingTerm(expression: t.sortOrder)]))
            .get();
    return rows.map(_mapMilestone).toList();
  }

  @override
  Future<List<Milestone>> listAllMilestones({
    bool includeArchived = false,
    bool includeDeleted = false,
  }) async {
    final query = db.select(db.milestones)
      ..orderBy([(t) => OrderingTerm(expression: t.sortOrder)]);
    if (!includeDeleted) {
      query.where((t) => t.deletedAtUtcMs.isNull());
    }
    if (!includeArchived) {
      query.where((t) => t.archivedAtUtcMs.isNull());
    }
    final rows = await query.get();
    return rows.map(_mapMilestone).toList();
  }

  @override
  Future<void> deleteMilestonePermanently(String id) async {
    await (db.delete(db.milestones)..where((t) => t.id.equals(id))).go();
  }

  @override
  Future<void> addGoalEvidence(GoalEvidenceRecord record) async {
    await db.transaction(() async {
      await db
          .into(db.goalProgressEvents)
          .insertOnConflictUpdate(
            db_schema.GoalProgressEventsCompanion.insert(
              id: record.id,
              goalId: record.goalId,
              evidenceKind: record.evidenceKind.name,
              title: record.title,
              projectId: Value(record.projectId),
              taskId: Value(record.taskId),
              activityId: Value(record.activityId),
              learningItemId: Value(record.learningItemId),
              numericDelta: Value(record.numericDelta),
              progressPercentSnapshot: Value(record.progressPercentSnapshot),
              notes: Value(record.notes),
              recordedAtUtcMs: record.recordedAtUtc.millisecondsSinceEpoch,
            ),
          );
    });
  }

  @override
  Future<List<GoalEvidenceRecord>> listGoalEvidence(String goalId) async {
    final rows =
        await (db.select(db.goalProgressEvents)
              ..where((t) => t.goalId.equals(goalId))
              ..orderBy([
                (t) => OrderingTerm(
                  expression: t.recordedAtUtcMs,
                  mode: OrderingMode.desc,
                ),
              ]))
            .get();
    return rows
        .map(
          (r) => GoalEvidenceRecord(
            id: r.id,
            goalId: r.goalId,
            evidenceKind: GoalEvidenceKind.values.byName(r.evidenceKind),
            title: r.title,
            projectId: r.projectId,
            taskId: r.taskId,
            activityId: r.activityId,
            learningItemId: r.learningItemId,
            numericDelta: r.numericDelta,
            progressPercentSnapshot: r.progressPercentSnapshot,
            notes: r.notes,
            recordedAtUtc: DateTime.fromMillisecondsSinceEpoch(
              r.recordedAtUtcMs,
              isUtc: true,
            ),
          ),
        )
        .toList();
  }

  @override
  Future<void> saveProject(Project project) async {
    await db.transaction(() async {
      final existing = await (db.select(
        db.projects,
      )..where((t) => t.id.equals(project.id))).getSingleOrNull();
      DriftRepositoryHelpers.verifyOptimisticVersion(
        existingVersion: existing?.version,
        incomingVersion: project.lifecycle.version,
        entityLabel: 'Project(${project.id})',
      );

      await db
          .into(db.projects)
          .insertOnConflictUpdate(
            db_schema.ProjectsCompanion.insert(
              id: project.id,
              title: project.title,
              description: Value(project.description),
              notes: Value(project.notes),
              goalId: Value(project.goalId),
              categoryId: Value(project.categoryId),
              priority: Value(project.priority.name),
              status: Value(project.status.name),
              startDate: Value(project.startDate?.toIsoDate()),
              deadlineDate: Value(project.deadlineDate?.toIsoDate()),
              completedAtUtcMs: Value(
                project.completedAtUtc?.millisecondsSinceEpoch,
              ),
              plannedEffortMinutes: Value(project.plannedEffortMinutes),
              actualEffortMinutes: Value(project.actualEffortMinutes),
              version: Value(project.lifecycle.version),
              createdAtUtcMs:
                  project.lifecycle.createdAtUtc.millisecondsSinceEpoch,
              updatedAtUtcMs:
                  project.lifecycle.updatedAtUtc.millisecondsSinceEpoch,
              archivedAtUtcMs: Value(
                project.lifecycle.archivedAtUtc?.millisecondsSinceEpoch,
              ),
              deletedAtUtcMs: Value(
                project.lifecycle.deletedAtUtc?.millisecondsSinceEpoch,
              ),
            ),
          );

      await DriftRepositoryHelpers.appendChangeJournal(
        db: db,
        ids: ids,
        entityType: 'Project',
        entityId: project.id,
        operation: existing == null
            ? ChangeOperation.insert
            : ChangeOperation.update,
        entityVersion: project.lifecycle.version,
        changedAtUtc: project.lifecycle.updatedAtUtc,
      );
    });
  }

  @override
  Future<Project?> findProjectById(String id) async {
    final r = await (db.select(
      db.projects,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return r == null ? null : _mapProject(r);
  }

  @override
  Future<List<Project>> listProjects({
    bool includeArchived = false,
    bool includeDeleted = false,
  }) async {
    final query = db.select(db.projects)
      ..orderBy([(t) => OrderingTerm(expression: t.createdAtUtcMs)]);
    if (!includeDeleted) {
      query.where((t) => t.deletedAtUtcMs.isNull());
    }
    if (!includeArchived) {
      query.where((t) => t.archivedAtUtcMs.isNull());
    }
    final rows = await query.get();
    return rows.map(_mapProject).toList();
  }

  @override
  Future<void> deleteProjectPermanently(String id) async {
    await db.transaction(() async {
      await (db.delete(db.projects)..where((t) => t.id.equals(id))).go();
      await DriftRepositoryHelpers.appendAuditEvent(
        db: db,
        ids: ids,
        eventType: 'project.purged',
        entityType: 'Project',
        entityId: id,
        summary: 'Permanently purged Project $id',
        occurredAtUtc: DateTime.now().toUtc(),
      );
    });
  }

  @override
  Future<void> saveTask(TaskItem task) async {
    await db.transaction(() async {
      final existing = await (db.select(
        db.tasks,
      )..where((t) => t.id.equals(task.id))).getSingleOrNull();
      DriftRepositoryHelpers.verifyOptimisticVersion(
        existingVersion: existing?.version,
        incomingVersion: task.lifecycle.version,
        entityLabel: 'TaskItem(${task.id})',
      );

      await db
          .into(db.tasks)
          .insertOnConflictUpdate(
            db_schema.TasksCompanion.insert(
              id: task.id,
              projectId: Value(task.projectId),
              parentTaskId: Value(task.parentTaskId),
              title: task.title,
              description: Value(task.description),
              notes: Value(task.notes),
              categoryId: Value(task.categoryId),
              status: task.status.name,
              priority: task.priority.name,
              scheduledDate: Value(task.scheduledDate?.toIsoDate()),
              startDate: Value(task.startDate?.toIsoDate()),
              deadlineUtcMs: Value(task.deadlineUtc?.millisecondsSinceEpoch),
              recurrenceRuleId: Value(task.recurrenceRuleId),
              linkedGoalId: Value(task.linkedGoalId),
              linkedActivityId: Value(task.linkedActivityId),
              linkedLearningItemId: Value(task.linkedLearningItemId),
              plannedEffortMinutes: Value(task.plannedEffortMinutes),
              actualEffortMinutes: Value(task.actualEffortMinutes),
              completedAtUtcMs: Value(
                task.completedAtUtc?.millisecondsSinceEpoch,
              ),
              sortOrder: Value(task.sortOrder),
              version: Value(task.lifecycle.version),
              createdAtUtcMs:
                  task.lifecycle.createdAtUtc.millisecondsSinceEpoch,
              updatedAtUtcMs:
                  task.lifecycle.updatedAtUtc.millisecondsSinceEpoch,
              archivedAtUtcMs: Value(
                task.lifecycle.archivedAtUtc?.millisecondsSinceEpoch,
              ),
              deletedAtUtcMs: Value(
                task.lifecycle.deletedAtUtc?.millisecondsSinceEpoch,
              ),
            ),
          );

      await DriftRepositoryHelpers.appendChangeJournal(
        db: db,
        ids: ids,
        entityType: 'TaskItem',
        entityId: task.id,
        operation: existing == null
            ? ChangeOperation.insert
            : ChangeOperation.update,
        entityVersion: task.lifecycle.version,
        changedAtUtc: task.lifecycle.updatedAtUtc,
      );
    });
  }

  @override
  Future<TaskItem?> findTaskById(String id) async {
    final r = await (db.select(
      db.tasks,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return r == null ? null : _mapTask(r);
  }

  @override
  Future<List<TaskItem>> listTasks({
    bool includeArchived = false,
    bool includeDeleted = false,
  }) async {
    final query = db.select(db.tasks)
      ..orderBy([
        (t) => OrderingTerm(expression: t.sortOrder),
        (t) => OrderingTerm(expression: t.createdAtUtcMs),
      ]);
    if (!includeDeleted) {
      query.where((t) => t.deletedAtUtcMs.isNull());
    }
    if (!includeArchived) {
      query.where((t) => t.archivedAtUtcMs.isNull());
    }
    final rows = await query.get();
    return rows.map(_mapTask).toList();
  }

  @override
  Future<List<TaskItem>> listTasksForProject(String projectId) async {
    final rows =
        await (db.select(db.tasks)
              ..where(
                (t) =>
                    t.projectId.equals(projectId) & t.deletedAtUtcMs.isNull(),
              )
              ..orderBy([(t) => OrderingTerm(expression: t.sortOrder)]))
            .get();
    return rows.map(_mapTask).toList();
  }

  @override
  Future<List<TaskItem>> listSubtasks(String parentTaskId) async {
    final rows =
        await (db.select(db.tasks)
              ..where(
                (t) =>
                    t.parentTaskId.equals(parentTaskId) &
                    t.deletedAtUtcMs.isNull(),
              )
              ..orderBy([(t) => OrderingTerm(expression: t.sortOrder)]))
            .get();
    return rows.map(_mapTask).toList();
  }

  @override
  Future<void> deleteTaskPermanently(String id) async {
    await db.transaction(() async {
      await (db.delete(db.tasks)..where((t) => t.id.equals(id))).go();
      await DriftRepositoryHelpers.appendAuditEvent(
        db: db,
        ids: ids,
        eventType: 'task.purged',
        entityType: 'TaskItem',
        entityId: id,
        summary: 'Permanently purged TaskItem $id',
        occurredAtUtc: DateTime.now().toUtc(),
      );
    });
  }

  @override
  Future<void> addTaskDependency(TaskDependency dependency) {
    return db
        .into(db.taskDependencies)
        .insert(
          db_schema.TaskDependenciesCompanion.insert(
            id: dependency.id,
            taskId: dependency.taskId,
            dependsOnTaskId: dependency.dependsOnTaskId,
            createdAtUtcMs: dependency.createdAtUtc.millisecondsSinceEpoch,
          ),
        );
  }

  @override
  Future<void> removeTaskDependency(String dependencyId) async {
    await (db.delete(
      db.taskDependencies,
    )..where((t) => t.id.equals(dependencyId))).go();
  }

  @override
  Future<List<TaskDependency>> listAllTaskDependencies() async {
    final rows = await db.select(db.taskDependencies).get();
    return rows
        .map(
          (r) => TaskDependency(
            id: r.id,
            taskId: r.taskId,
            dependsOnTaskId: r.dependsOnTaskId,
            createdAtUtc: DateTime.fromMillisecondsSinceEpoch(
              r.createdAtUtcMs,
              isUtc: true,
            ),
          ),
        )
        .toList();
  }

  @override
  Future<void> recordTaskCompletion(TaskCompletionEvent event) async {
    await db
        .into(db.taskCompletionEvents)
        .insert(
          db_schema.TaskCompletionEventsCompanion.insert(
            id: event.id,
            taskId: event.taskId,
            completedAtUtcMs: event.completedAtUtc.millisecondsSinceEpoch,
            titleSnapshot: event.titleSnapshot,
            actualEffortMinutes: Value(event.actualEffortMinutes),
            notesSnapshot: Value(event.notesSnapshot),
          ),
        );
  }

  @override
  Future<List<TaskCompletionEvent>> listTaskCompletionEvents({
    String? taskId,
  }) async {
    final query = db.select(db.taskCompletionEvents)
      ..orderBy([
        (t) => OrderingTerm(
          expression: t.completedAtUtcMs,
          mode: OrderingMode.desc,
        ),
      ]);
    if (taskId != null) {
      query.where((t) => t.taskId.equals(taskId));
    }
    final rows = await query.get();
    return rows
        .map(
          (r) => TaskCompletionEvent(
            id: r.id,
            taskId: r.taskId,
            completedAtUtc: DateTime.fromMillisecondsSinceEpoch(
              r.completedAtUtcMs,
              isUtc: true,
            ),
            titleSnapshot: r.titleSnapshot,
            actualEffortMinutes: r.actualEffortMinutes,
            notesSnapshot: r.notesSnapshot,
          ),
        )
        .toList();
  }

  @override
  Future<void> recordTaskCorrection(TaskCorrection correction) async {
    await db.transaction(() async {
      await db
          .into(db.taskCorrections)
          .insert(
            db_schema.TaskCorrectionsCompanion.insert(
              id: correction.id,
              taskId: correction.taskId,
              previousStatus: correction.previousStatus.name,
              correctedStatus: correction.correctedStatus.name,
              previousActualMinutes: Value(correction.previousActualMinutes),
              correctedActualMinutes: Value(correction.correctedActualMinutes),
              reason: correction.reason,
              correctedAtUtcMs:
                  correction.correctedAtUtc.millisecondsSinceEpoch,
            ),
          );
      await DriftRepositoryHelpers.appendAuditEvent(
        db: db,
        ids: ids,
        eventType: 'task.corrected',
        entityType: 'TaskItem',
        entityId: correction.taskId,
        summary:
            '${correction.previousStatus.name} -> ${correction.correctedStatus.name}: ${correction.reason}',
        occurredAtUtc: correction.correctedAtUtc,
      );
    });
  }

  @override
  Future<List<TaskCorrection>> listTaskCorrections(String taskId) async {
    final rows =
        await (db.select(db.taskCorrections)
              ..where((t) => t.taskId.equals(taskId))
              ..orderBy([
                (t) => OrderingTerm(
                  expression: t.correctedAtUtcMs,
                  mode: OrderingMode.desc,
                ),
              ]))
            .get();
    return rows
        .map(
          (r) => TaskCorrection(
            id: r.id,
            taskId: r.taskId,
            previousStatus: TaskStatus.values.byName(r.previousStatus),
            correctedStatus: TaskStatus.values.byName(r.correctedStatus),
            previousActualMinutes: r.previousActualMinutes,
            correctedActualMinutes: r.correctedActualMinutes,
            reason: r.reason,
            correctedAtUtc: DateTime.fromMillisecondsSinceEpoch(
              r.correctedAtUtcMs,
              isUtc: true,
            ),
          ),
        )
        .toList();
  }

  @override
  Future<void> setTaskTags({
    required String taskId,
    required List<String> tagIds,
    required DateTime nowUtc,
  }) async {
    await db.transaction(() async {
      await (db.delete(
        db.taskTags,
      )..where((t) => t.taskId.equals(taskId))).go();
      for (final tagId in tagIds.toSet()) {
        await db
            .into(db.taskTags)
            .insert(
              db_schema.TaskTagsCompanion.insert(
                id: ids.nextId(),
                taskId: taskId,
                tagId: tagId,
                createdAtUtcMs: nowUtc.toUtc().millisecondsSinceEpoch,
              ),
            );
      }
    });
  }

  @override
  Future<List<Tag>> listTagsForTask(String taskId) async {
    final joined = await (db.select(db.taskTags).join([
      innerJoin(db.tags, db.tags.id.equalsExp(db.taskTags.tagId)),
    ])..where(db.taskTags.taskId.equals(taskId))).get();
    return joined.map((row) {
      final t = row.readTable(db.tags);
      return Tag(
        id: t.id,
        name: t.name,
        createdAtUtc: DateTime.fromMillisecondsSinceEpoch(
          t.createdAtUtcMs,
          isUtc: true,
        ),
      );
    }).toList();
  }

  @override
  Future<void> savePlanningResource(PlanningResource resource) async {
    await db
        .into(db.planningResources)
        .insertOnConflictUpdate(
          db_schema.PlanningResourcesCompanion.insert(
            id: resource.id,
            goalId: Value(resource.goalId),
            projectId: Value(resource.projectId),
            taskId: Value(resource.taskId),
            title: resource.title,
            resourceType: resource.resourceType.name,
            urlOrPath: resource.urlOrPath,
            notes: Value(resource.notes),
            createdAtUtcMs: resource.createdAtUtc.millisecondsSinceEpoch,
          ),
        );
  }

  @override
  Future<List<PlanningResource>> listPlanningResources({
    String? goalId,
    String? projectId,
    String? taskId,
  }) async {
    final query = db.select(db.planningResources)
      ..orderBy([
        (t) =>
            OrderingTerm(expression: t.createdAtUtcMs, mode: OrderingMode.desc),
      ]);
    if (goalId != null) {
      query.where((t) => t.goalId.equals(goalId));
    }
    if (projectId != null) {
      query.where((t) => t.projectId.equals(projectId));
    }
    if (taskId != null) {
      query.where((t) => t.taskId.equals(taskId));
    }
    final rows = await query.get();
    return rows
        .map(
          (r) => PlanningResource(
            id: r.id,
            goalId: r.goalId,
            projectId: r.projectId,
            taskId: r.taskId,
            title: r.title,
            resourceType: PlanningResourceType.values.byName(r.resourceType),
            urlOrPath: r.urlOrPath,
            notes: r.notes,
            createdAtUtc: DateTime.fromMillisecondsSinceEpoch(
              r.createdAtUtcMs,
              isUtc: true,
            ),
          ),
        )
        .toList();
  }

  @override
  Future<void> deletePlanningResource(String id) async {
    await (db.delete(db.planningResources)..where((t) => t.id.equals(id))).go();
  }

  Goal _mapGoal(db_schema.Goal r) {
    return Goal(
      id: r.id,
      title: r.title,
      description: r.description,
      notes: r.notes,
      categoryId: r.categoryId,
      horizon: GoalHorizon.values.byName(r.horizon),
      priority: GoalPriority.values.byName(r.priority),
      status: GoalStatus.values.byName(r.status),
      progressBasis: GoalProgressBasis.values.byName(r.progressBasis),
      startDate: r.startDate == null ? null : LocalDate.parse(r.startDate!),
      targetDate: r.targetDate == null ? null : LocalDate.parse(r.targetDate!),
      completedAtUtc: r.completedAtUtcMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              r.completedAtUtcMs!,
              isUtc: true,
            ),
      manualProgressPercent: r.manualProgressPercent,
      targetNumericValue: r.targetNumericValue,
      currentNumericValue: r.currentNumericValue,
      measurementUnit: r.measurementUnit,
      isTemplate: r.isTemplate,
      lifecycle: DriftRepositoryHelpers.lifecycleFromColumns(
        createdAtUtcMs: r.createdAtUtcMs,
        updatedAtUtcMs: r.updatedAtUtcMs,
        archivedAtUtcMs: r.archivedAtUtcMs,
        deletedAtUtcMs: r.deletedAtUtcMs,
        version: r.version,
      ),
    );
  }

  Milestone _mapMilestone(db_schema.Milestone r) {
    return Milestone(
      id: r.id,
      goalId: r.goalId,
      projectId: r.projectId,
      title: r.title,
      description: r.description,
      notes: r.notes,
      sortOrder: r.sortOrder,
      targetDate: r.targetDate == null ? null : LocalDate.parse(r.targetDate!),
      completedAtUtc: r.completedAtUtcMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              r.completedAtUtcMs!,
              isUtc: true,
            ),
      lifecycle: DriftRepositoryHelpers.lifecycleFromColumns(
        createdAtUtcMs: r.createdAtUtcMs,
        updatedAtUtcMs: r.updatedAtUtcMs,
        archivedAtUtcMs: r.archivedAtUtcMs,
        deletedAtUtcMs: r.deletedAtUtcMs,
        version: r.version,
      ),
    );
  }

  Project _mapProject(db_schema.Project r) {
    return Project(
      id: r.id,
      title: r.title,
      description: r.description,
      notes: r.notes,
      goalId: r.goalId,
      categoryId: r.categoryId,
      priority: TaskPriority.values.byName(r.priority),
      status: ProjectStatus.values.byName(r.status),
      startDate: r.startDate == null ? null : LocalDate.parse(r.startDate!),
      deadlineDate: r.deadlineDate == null
          ? null
          : LocalDate.parse(r.deadlineDate!),
      completedAtUtc: r.completedAtUtcMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              r.completedAtUtcMs!,
              isUtc: true,
            ),
      plannedEffortMinutes: r.plannedEffortMinutes,
      actualEffortMinutes: r.actualEffortMinutes,
      lifecycle: DriftRepositoryHelpers.lifecycleFromColumns(
        createdAtUtcMs: r.createdAtUtcMs,
        updatedAtUtcMs: r.updatedAtUtcMs,
        archivedAtUtcMs: r.archivedAtUtcMs,
        deletedAtUtcMs: r.deletedAtUtcMs,
        version: r.version,
      ),
    );
  }

  TaskItem _mapTask(db_schema.Task r) {
    return TaskItem(
      id: r.id,
      projectId: r.projectId,
      parentTaskId: r.parentTaskId,
      title: r.title,
      description: r.description,
      notes: r.notes,
      categoryId: r.categoryId,
      status: TaskStatus.values.byName(r.status),
      priority: TaskPriority.values.byName(r.priority),
      scheduledDate: r.scheduledDate == null
          ? null
          : LocalDate.parse(r.scheduledDate!),
      startDate: r.startDate == null ? null : LocalDate.parse(r.startDate!),
      deadlineUtc: r.deadlineUtcMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(r.deadlineUtcMs!, isUtc: true),
      recurrenceRuleId: r.recurrenceRuleId,
      linkedGoalId: r.linkedGoalId,
      linkedActivityId: r.linkedActivityId,
      linkedLearningItemId: r.linkedLearningItemId,
      plannedEffortMinutes: r.plannedEffortMinutes,
      actualEffortMinutes: r.actualEffortMinutes,
      completedAtUtc: r.completedAtUtcMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              r.completedAtUtcMs!,
              isUtc: true,
            ),
      sortOrder: r.sortOrder,
      lifecycle: DriftRepositoryHelpers.lifecycleFromColumns(
        createdAtUtcMs: r.createdAtUtcMs,
        updatedAtUtcMs: r.updatedAtUtcMs,
        archivedAtUtcMs: r.archivedAtUtcMs,
        deletedAtUtcMs: r.deletedAtUtcMs,
        version: r.version,
      ),
    );
  }

  @override
  Future<List<TaskCorrection>> listAllTaskCorrections() async {
    final rows = await (db.select(
      db.taskCorrections,
    )..orderBy([(t) => OrderingTerm.desc(t.correctedAtUtcMs)])).get();
    return rows
        .map(
          (r) => TaskCorrection(
            id: r.id,
            taskId: r.taskId,
            previousStatus: TaskStatus.values.byName(r.previousStatus),
            correctedStatus: TaskStatus.values.byName(r.correctedStatus),
            previousActualMinutes: r.previousActualMinutes,
            correctedActualMinutes: r.correctedActualMinutes,
            reason: r.reason,
            correctedAtUtc: DateTime.fromMillisecondsSinceEpoch(
              r.correctedAtUtcMs,
              isUtc: true,
            ),
          ),
        )
        .toList();
  }

  @override
  Future<Map<String, List<String>>> listAllTaskTagIds() async {
    final rows = await db.select(db.taskTags).get();
    final map = <String, List<String>>{};
    for (final r in rows) {
      map.putIfAbsent(r.taskId, () => <String>[]).add(r.tagId);
    }
    return map;
  }
}
