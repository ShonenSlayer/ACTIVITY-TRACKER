import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/domain/entities/routine.dart';
import 'package:activity_learning_tracker/domain/repositories/repositories.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/repositories/drift_helpers.dart';
import 'package:drift/drift.dart';

final class DriftRoutineRepository implements RoutineRepository {
  const DriftRoutineRepository(this.db, [this.ids = const UuidV4Generator()]);

  final db_schema.AppDatabase db;
  final IdGenerator ids;

  @override
  Future<void> saveRoutineTemplate(RoutineTemplate template) async {
    await db.transaction(() async {
      final existing = await (db.select(
        db.routineTemplates,
      )..where((t) => t.id.equals(template.id))).getSingleOrNull();
      DriftRepositoryHelpers.verifyOptimisticVersion(
        existingVersion: existing?.version,
        incomingVersion: template.lifecycle.version,
        entityLabel: 'RoutineTemplate(${template.id})',
      );

      await db
          .into(db.routineTemplates)
          .insertOnConflictUpdate(
            db_schema.RoutineTemplatesCompanion.insert(
              id: template.id,
              title: template.title,
              description: Value(template.description),
              notes: Value(template.notes),
              categoryId: Value(template.categoryId),
              recurrenceRuleId: Value(template.recurrenceRuleId),
              ianaTimezone: Value(template.ianaTimezone),
              isTemplate: Value(template.isTemplate),
              version: Value(template.lifecycle.version),
              createdAtUtcMs:
                  template.lifecycle.createdAtUtc.millisecondsSinceEpoch,
              updatedAtUtcMs:
                  template.lifecycle.updatedAtUtc.millisecondsSinceEpoch,
              archivedAtUtcMs: Value(
                template.lifecycle.archivedAtUtc?.millisecondsSinceEpoch,
              ),
              deletedAtUtcMs: Value(
                template.lifecycle.deletedAtUtc?.millisecondsSinceEpoch,
              ),
            ),
          );

      await (db.delete(
        db.routineSteps,
      )..where((t) => t.routineTemplateId.equals(template.id))).go();
      for (var i = 0; i < template.steps.length; i++) {
        final s = template.steps[i];
        await db
            .into(db.routineSteps)
            .insert(
              db_schema.RoutineStepsCompanion.insert(
                id: s.id,
                routineTemplateId: template.id,
                sortOrder: i,
                title: s.title,
                description: Value(s.description),
                stepKind: s.stepKind.name,
                estimatedMinutes: Value(s.estimatedMinutes),
                isOptional: Value(s.isOptional),
                activityId: Value(s.activityId),
                learningItemId: Value(s.learningItemId),
                taskId: Value(s.taskId),
                focusPresetId: Value(s.focusPresetId),
              ),
            );
      }
    });
  }

  @override
  Future<RoutineTemplate?> findRoutineTemplateById(String id) async {
    final row = await (db.select(
      db.routineTemplates,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (row == null) return null;
    return _hydrateTemplate(row);
  }

  @override
  Future<List<RoutineTemplate>> listRoutineTemplates({
    bool includeArchived = false,
    bool includeDeleted = false,
  }) async {
    final q = db.select(db.routineTemplates);
    if (!includeDeleted) {
      q.where((t) => t.deletedAtUtcMs.isNull());
    }
    if (!includeArchived) {
      q.where((t) => t.archivedAtUtcMs.isNull());
    }
    q.orderBy([(t) => OrderingTerm(expression: t.createdAtUtcMs)]);
    final rows = await q.get();
    final res = <RoutineTemplate>[];
    for (final r in rows) {
      res.add(await _hydrateTemplate(r));
    }
    return res;
  }

  @override
  Future<void> deleteRoutineTemplatePermanently(String id) async {
    await db.transaction(() async {
      await (db.delete(
        db.routineTemplates,
      )..where((t) => t.id.equals(id))).go();
      await DriftRepositoryHelpers.appendAuditEvent(
        db: db,
        ids: ids,
        eventType: 'routine_template.purged',
        entityType: 'RoutineTemplate',
        entityId: id,
        summary: 'Permanently purged RoutineTemplate $id',
        occurredAtUtc: DateTime.now().toUtc(),
      );
    });
  }

  @override
  Future<void> saveRoutineRun(RoutineRun run) async {
    await db.transaction(() async {
      final existing = await (db.select(
        db.routineRuns,
      )..where((t) => t.id.equals(run.id))).getSingleOrNull();
      DriftRepositoryHelpers.verifyOptimisticVersion(
        existingVersion: existing?.version,
        incomingVersion: run.lifecycle.version,
        entityLabel: 'RoutineRun(${run.id})',
      );

      await db
          .into(db.routineRuns)
          .insertOnConflictUpdate(
            db_schema.RoutineRunsCompanion.insert(
              id: run.id,
              routineTemplateId: Value(run.routineTemplateId),
              titleSnapshot: run.titleSnapshot,
              status: run.status.name,
              startedAtUtcMs: run.startedAtUtc.millisecondsSinceEpoch,
              endedAtUtcMs: Value(run.endedAtUtc?.millisecondsSinceEpoch),
              lastHeartbeatUtcMs: Value(
                run.lastHeartbeatUtc?.millisecondsSinceEpoch,
              ),
              currentStepIndex: Value(run.currentStepIndex),
              notes: Value(run.notes),
              version: Value(run.lifecycle.version),
              createdAtUtcMs: run.lifecycle.createdAtUtc.millisecondsSinceEpoch,
              updatedAtUtcMs: run.lifecycle.updatedAtUtc.millisecondsSinceEpoch,
              archivedAtUtcMs: Value(
                run.lifecycle.archivedAtUtc?.millisecondsSinceEpoch,
              ),
              deletedAtUtcMs: Value(
                run.lifecycle.deletedAtUtc?.millisecondsSinceEpoch,
              ),
            ),
          );

      await (db.delete(
        db.routineStepRuns,
      )..where((t) => t.routineRunId.equals(run.id))).go();
      for (var i = 0; i < run.steps.length; i++) {
        final s = run.steps[i];
        await db
            .into(db.routineStepRuns)
            .insert(
              db_schema.RoutineStepRunsCompanion.insert(
                id: s.id,
                routineRunId: run.id,
                sourceStepId: Value(s.sourceStepId),
                stepOrder: i,
                titleSnapshot: s.titleSnapshot,
                stepKind: s.stepKind.name,
                estimatedMinutes: Value(s.estimatedMinutes),
                isOptional: Value(s.isOptional),
                activityId: Value(s.activityId),
                learningItemId: Value(s.learningItemId),
                taskId: Value(s.taskId),
                linkedFocusSessionId: Value(s.linkedFocusSessionId),
                status: s.status.name,
                accumulatedActiveSeconds: Value(s.accumulatedActiveSeconds),
                lastResumedAtUtcMs: Value(
                  s.lastResumedAtUtc?.millisecondsSinceEpoch,
                ),
                completedAtUtcMs: Value(
                  s.completedAtUtc?.millisecondsSinceEpoch,
                ),
                notes: Value(s.notes),
              ),
            );
      }
    });
  }

  @override
  Future<RoutineRun?> findRoutineRunById(String id) async {
    final row = await (db.select(
      db.routineRuns,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (row == null) return null;
    return _hydrateRun(row);
  }

  @override
  Future<List<RoutineRun>> listActiveRoutineRuns() async {
    final rows =
        await (db.select(db.routineRuns)..where(
              (t) =>
                  t.deletedAtUtcMs.isNull() &
                  (t.status.equals(RoutineRunStatus.active.name) |
                      t.status.equals(RoutineRunStatus.paused.name) |
                      t.status.equals(RoutineRunStatus.needsRecovery.name)),
            ))
            .get();
    final res = <RoutineRun>[];
    for (final r in rows) {
      res.add(await _hydrateRun(r));
    }
    return res;
  }

  @override
  Future<List<RoutineRun>> listAllRoutineRuns({
    bool includeArchived = false,
    bool includeDeleted = false,
  }) async {
    final q = db.select(db.routineRuns);
    if (!includeDeleted) {
      q.where((t) => t.deletedAtUtcMs.isNull());
    }
    if (!includeArchived) {
      q.where((t) => t.archivedAtUtcMs.isNull());
    }
    q.orderBy([(t) => OrderingTerm.desc(t.startedAtUtcMs)]);
    final rows = await q.get();
    final res = <RoutineRun>[];
    for (final r in rows) {
      res.add(await _hydrateRun(r));
    }
    return res;
  }

  @override
  Future<void> deleteRoutineRunPermanently(String id) async {
    await db.transaction(() async {
      await (db.delete(db.routineRuns)..where((t) => t.id.equals(id))).go();
    });
  }

  Future<RoutineTemplate> _hydrateTemplate(db_schema.RoutineTemplate r) async {
    final stepRows =
        await (db.select(db.routineSteps)
              ..where((t) => t.routineTemplateId.equals(r.id))
              ..orderBy([(t) => OrderingTerm(expression: t.sortOrder)]))
            .get();
    return RoutineTemplate(
      id: r.id,
      title: r.title,
      description: r.description,
      notes: r.notes,
      categoryId: r.categoryId,
      recurrenceRuleId: r.recurrenceRuleId,
      ianaTimezone: r.ianaTimezone,
      isTemplate: r.isTemplate,
      lifecycle: DriftRepositoryHelpers.lifecycleFromColumns(
        createdAtUtcMs: r.createdAtUtcMs,
        updatedAtUtcMs: r.updatedAtUtcMs,
        archivedAtUtcMs: r.archivedAtUtcMs,
        deletedAtUtcMs: r.deletedAtUtcMs,
        version: r.version,
      ),
      steps: stepRows
          .map(
            (s) => RoutineStep(
              id: s.id,
              routineTemplateId: s.routineTemplateId,
              sortOrder: s.sortOrder,
              title: s.title,
              description: s.description,
              stepKind: RoutineStepKind.values.byName(s.stepKind),
              estimatedMinutes: s.estimatedMinutes,
              isOptional: s.isOptional,
              activityId: s.activityId,
              learningItemId: s.learningItemId,
              taskId: s.taskId,
              focusPresetId: s.focusPresetId,
            ),
          )
          .toList(),
    );
  }

  Future<RoutineRun> _hydrateRun(db_schema.RoutineRun r) async {
    final stepRows =
        await (db.select(db.routineStepRuns)
              ..where((t) => t.routineRunId.equals(r.id))
              ..orderBy([(t) => OrderingTerm(expression: t.stepOrder)]))
            .get();

    DateTime? utcMs(int? v) =>
        v == null ? null : DateTime.fromMillisecondsSinceEpoch(v, isUtc: true);

    return RoutineRun(
      id: r.id,
      routineTemplateId: r.routineTemplateId,
      titleSnapshot: r.titleSnapshot,
      status: RoutineRunStatus.values.byName(r.status),
      startedAtUtc: DateTime.fromMillisecondsSinceEpoch(
        r.startedAtUtcMs,
        isUtc: true,
      ),
      endedAtUtc: utcMs(r.endedAtUtcMs),
      lastHeartbeatUtc: utcMs(r.lastHeartbeatUtcMs),
      currentStepIndex: r.currentStepIndex,
      notes: r.notes,
      lifecycle: DriftRepositoryHelpers.lifecycleFromColumns(
        createdAtUtcMs: r.createdAtUtcMs,
        updatedAtUtcMs: r.updatedAtUtcMs,
        archivedAtUtcMs: r.archivedAtUtcMs,
        deletedAtUtcMs: r.deletedAtUtcMs,
        version: r.version,
      ),
      steps: stepRows
          .map(
            (s) => RoutineStepRun(
              id: s.id,
              routineRunId: s.routineRunId,
              sourceStepId: s.sourceStepId,
              stepOrder: s.stepOrder,
              titleSnapshot: s.titleSnapshot,
              stepKind: RoutineStepKind.values.byName(s.stepKind),
              estimatedMinutes: s.estimatedMinutes,
              isOptional: s.isOptional,
              activityId: s.activityId,
              learningItemId: s.learningItemId,
              taskId: s.taskId,
              linkedFocusSessionId: s.linkedFocusSessionId,
              status: RoutineStepRunStatus.values.byName(s.status),
              accumulatedActiveSeconds: s.accumulatedActiveSeconds,
              lastResumedAtUtc: utcMs(s.lastResumedAtUtcMs),
              completedAtUtc: utcMs(s.completedAtUtcMs),
              notes: s.notes,
            ),
          )
          .toList(),
    );
  }
}
