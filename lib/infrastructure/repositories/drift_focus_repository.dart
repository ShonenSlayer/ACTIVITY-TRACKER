import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/domain/entities/focus.dart';
import 'package:activity_learning_tracker/domain/repositories/repositories.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/repositories/drift_helpers.dart';
import 'package:drift/drift.dart';

final class DriftFocusRepository implements FocusRepository {
  const DriftFocusRepository(this.db, [this.ids = const UuidV4Generator()]);

  final db_schema.AppDatabase db;
  final IdGenerator ids;

  @override
  Future<void> saveFocusSession(FocusSession session) async {
    await db.transaction(() async {
      final existing = await (db.select(
        db.focusSessions,
      )..where((t) => t.id.equals(session.id))).getSingleOrNull();
      DriftRepositoryHelpers.verifyOptimisticVersion(
        existingVersion: existing?.version,
        incomingVersion: session.lifecycle.version,
        entityLabel: 'FocusSession(${session.id})',
      );

      await db
          .into(db.focusSessions)
          .insertOnConflictUpdate(
            db_schema.FocusSessionsCompanion.insert(
              id: session.id,
              title: Value(session.title),
              notes: Value(session.notes),
              timerMode: Value(session.timerMode.name),
              plannedFocusMinutes: Value(session.plannedFocusMinutes),
              plannedBreakMinutes: Value(session.plannedBreakMinutes),
              status: session.status.name,
              categoryId: Value(session.categoryId),
              linkedTaskId: Value(session.linkedTaskId),
              linkedLearningItemId: Value(session.linkedLearningItemId),
              linkedActivityId: Value(session.linkedActivityId),
              linkedGoalId: Value(session.linkedGoalId),
              linkedProjectId: Value(session.linkedProjectId),
              linkedRoutineRunId: Value(session.linkedRoutineRunId),
              distractionFree: Value(session.distractionFree),
              lastHeartbeatUtcMs: Value(
                session.lastHeartbeatUtc?.millisecondsSinceEpoch,
              ),
              version: Value(session.lifecycle.version),
              createdAtUtcMs:
                  session.lifecycle.createdAtUtc.millisecondsSinceEpoch,
              updatedAtUtcMs:
                  session.lifecycle.updatedAtUtc.millisecondsSinceEpoch,
              archivedAtUtcMs: Value(
                session.lifecycle.archivedAtUtc?.millisecondsSinceEpoch,
              ),
              deletedAtUtcMs: Value(
                session.lifecycle.deletedAtUtc?.millisecondsSinceEpoch,
              ),
            ),
          );

      // Synchronize child segments cleanly so manual corrections never leave stale fragments.
      await (db.delete(
        db.focusSegments,
      )..where((t) => t.sessionId.equals(session.id))).go();
      for (final seg in session.segments) {
        await db
            .into(db.focusSegments)
            .insert(
              db_schema.FocusSegmentsCompanion.insert(
                id: seg.id,
                sessionId: session.id,
                kind: seg.kind.name,
                startedAtUtcMs: seg.startedAtUtc.millisecondsSinceEpoch,
                endedAtUtcMs: Value(seg.endedAtUtc?.millisecondsSinceEpoch),
                isUncertain: Value(seg.isUncertain),
                uncertaintyReason: Value(seg.uncertaintyReason),
              ),
            );
      }
    });
  }

  @override
  Future<FocusSession?> findFocusSessionById(String id) async {
    final row = await (db.select(
      db.focusSessions,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (row == null) return null;
    return _hydrateSession(row);
  }

  @override
  Future<List<FocusSession>> listActiveFocusSessions() async {
    final rows =
        await (db.select(db.focusSessions)..where(
              (t) =>
                  t.deletedAtUtcMs.isNull() &
                  (t.status.equals(FocusSessionStatus.active.name) |
                      t.status.equals(FocusSessionStatus.paused.name) |
                      t.status.equals(FocusSessionStatus.needsRecovery.name)),
            ))
            .get();
    final result = <FocusSession>[];
    for (final row in rows) {
      result.add(await _hydrateSession(row));
    }
    return result;
  }

  @override
  Future<List<FocusSession>> listAllFocusSessions({
    bool includeArchived = false,
    bool includeDeleted = false,
  }) async {
    final q = db.select(db.focusSessions);
    if (!includeDeleted) {
      q.where((t) => t.deletedAtUtcMs.isNull());
    }
    if (!includeArchived) {
      q.where((t) => t.archivedAtUtcMs.isNull());
    }
    q.orderBy([(t) => OrderingTerm.desc(t.createdAtUtcMs)]);
    final rows = await q.get();
    final result = <FocusSession>[];
    for (final row in rows) {
      result.add(await _hydrateSession(row));
    }
    return result;
  }

  @override
  Future<void> deleteFocusSessionPermanently(String id) async {
    await db.transaction(() async {
      await (db.delete(db.focusSessions)..where((t) => t.id.equals(id))).go();
      await DriftRepositoryHelpers.appendAuditEvent(
        db: db,
        ids: ids,
        eventType: 'focus_session.purged',
        entityType: 'FocusSession',
        entityId: id,
        summary: 'Permanently purged FocusSession $id',
        occurredAtUtc: DateTime.now().toUtc(),
      );
    });
  }

  @override
  Future<void> saveFocusPreset(FocusPreset preset) async {
    await db.transaction(() async {
      final existing = await (db.select(
        db.focusPresets,
      )..where((t) => t.id.equals(preset.id))).getSingleOrNull();
      DriftRepositoryHelpers.verifyOptimisticVersion(
        existingVersion: existing?.version,
        incomingVersion: preset.lifecycle.version,
        entityLabel: 'FocusPreset(${preset.id})',
      );
      await db
          .into(db.focusPresets)
          .insertOnConflictUpdate(
            db_schema.FocusPresetsCompanion.insert(
              id: preset.id,
              name: preset.name,
              focusMinutes: preset.focusMinutes,
              shortBreakMinutes: preset.shortBreakMinutes,
              longBreakMinutes: preset.longBreakMinutes,
              sessionsBeforeLongBreak: preset.sessionsBeforeLongBreak,
              timerMode: Value(preset.timerMode.name),
              autoStartBreak: Value(preset.autoStartBreak),
              soundEnabled: Value(preset.soundEnabled),
              notificationsEnabled: Value(preset.notificationsEnabled),
              isDefault: Value(preset.isDefault),
              version: Value(preset.lifecycle.version),
              createdAtUtcMs:
                  preset.lifecycle.createdAtUtc.millisecondsSinceEpoch,
              updatedAtUtcMs:
                  preset.lifecycle.updatedAtUtc.millisecondsSinceEpoch,
              archivedAtUtcMs: Value(
                preset.lifecycle.archivedAtUtc?.millisecondsSinceEpoch,
              ),
              deletedAtUtcMs: Value(
                preset.lifecycle.deletedAtUtc?.millisecondsSinceEpoch,
              ),
            ),
          );
    });
  }

  @override
  Future<FocusPreset?> findFocusPresetById(String id) async {
    final row = await (db.select(
      db.focusPresets,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _mapPreset(row);
  }

  @override
  Future<List<FocusPreset>> listFocusPresets({
    bool includeArchived = false,
    bool includeDeleted = false,
  }) async {
    final q = db.select(db.focusPresets);
    if (!includeDeleted) {
      q.where((t) => t.deletedAtUtcMs.isNull());
    }
    if (!includeArchived) {
      q.where((t) => t.archivedAtUtcMs.isNull());
    }
    q.orderBy([(t) => OrderingTerm(expression: t.createdAtUtcMs)]);
    final rows = await q.get();
    return rows.map(_mapPreset).toList();
  }

  @override
  Future<void> deleteFocusPresetPermanently(String id) async {
    await db.transaction(() async {
      await (db.delete(db.focusPresets)..where((t) => t.id.equals(id))).go();
    });
  }

  @override
  Future<void> recordFocusCorrection(FocusCorrectionRecord correction) async {
    await db.transaction(() async {
      await db
          .into(db.focusCorrections)
          .insert(
            db_schema.FocusCorrectionsCompanion.insert(
              id: correction.id,
              sessionId: correction.sessionId,
              previousVerifiedSeconds: correction.previousVerifiedSeconds,
              newVerifiedSeconds: correction.newVerifiedSeconds,
              reason: correction.reason,
              correctedAtUtcMs:
                  correction.correctedAtUtc.millisecondsSinceEpoch,
            ),
          );
      await DriftRepositoryHelpers.appendAuditEvent(
        db: db,
        ids: ids,
        eventType: 'focus_session.corrected',
        entityType: 'FocusSession',
        entityId: correction.sessionId,
        summary:
            'Corrected ${correction.previousVerifiedSeconds}s -> ${correction.newVerifiedSeconds}s (${correction.reason})',
        occurredAtUtc: correction.correctedAtUtc,
      );
    });
  }

  @override
  Future<List<FocusCorrectionRecord>> listFocusCorrections({
    String? sessionId,
  }) async {
    final q = db.select(db.focusCorrections);
    if (sessionId != null) {
      q.where((t) => t.sessionId.equals(sessionId));
    }
    q.orderBy([(t) => OrderingTerm.desc(t.correctedAtUtcMs)]);
    final rows = await q.get();
    return rows
        .map(
          (r) => FocusCorrectionRecord(
            id: r.id,
            sessionId: r.sessionId,
            previousVerifiedSeconds: r.previousVerifiedSeconds,
            newVerifiedSeconds: r.newVerifiedSeconds,
            reason: r.reason,
            correctedAtUtc: DateTime.fromMillisecondsSinceEpoch(
              r.correctedAtUtcMs,
              isUtc: true,
            ),
          ),
        )
        .toList();
  }

  FocusPreset _mapPreset(db_schema.FocusPreset r) {
    return FocusPreset(
      id: r.id,
      name: r.name,
      focusMinutes: r.focusMinutes,
      shortBreakMinutes: r.shortBreakMinutes,
      longBreakMinutes: r.longBreakMinutes,
      sessionsBeforeLongBreak: r.sessionsBeforeLongBreak,
      timerMode: FocusTimerMode.values.byName(r.timerMode),
      autoStartBreak: r.autoStartBreak,
      soundEnabled: r.soundEnabled,
      notificationsEnabled: r.notificationsEnabled,
      isDefault: r.isDefault,
      lifecycle: DriftRepositoryHelpers.lifecycleFromColumns(
        createdAtUtcMs: r.createdAtUtcMs,
        updatedAtUtcMs: r.updatedAtUtcMs,
        archivedAtUtcMs: r.archivedAtUtcMs,
        deletedAtUtcMs: r.deletedAtUtcMs,
        version: r.version,
      ),
    );
  }

  Future<FocusSession> _hydrateSession(db_schema.FocusSession row) async {
    final segRows =
        await (db.select(db.focusSegments)
              ..where((t) => t.sessionId.equals(row.id))
              ..orderBy([
                (t) => OrderingTerm(expression: t.startedAtUtcMs),
                (t) => OrderingTerm(
                  expression: const CustomExpression<int>(
                    'CASE WHEN ended_at_utc_ms IS NULL THEN 1 ELSE 0 END',
                  ),
                ),
              ]))
            .get();

    return FocusSession(
      id: row.id,
      title: row.title,
      notes: row.notes,
      timerMode: FocusTimerMode.values.byName(row.timerMode),
      plannedFocusMinutes: row.plannedFocusMinutes,
      plannedBreakMinutes: row.plannedBreakMinutes,
      status: FocusSessionStatus.values.byName(row.status),
      categoryId: row.categoryId,
      linkedTaskId: row.linkedTaskId,
      linkedLearningItemId: row.linkedLearningItemId,
      linkedActivityId: row.linkedActivityId,
      linkedGoalId: row.linkedGoalId,
      linkedProjectId: row.linkedProjectId,
      linkedRoutineRunId: row.linkedRoutineRunId,
      distractionFree: row.distractionFree,
      lastHeartbeatUtc: row.lastHeartbeatUtcMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              row.lastHeartbeatUtcMs!,
              isUtc: true,
            ),
      lifecycle: DriftRepositoryHelpers.lifecycleFromColumns(
        createdAtUtcMs: row.createdAtUtcMs,
        updatedAtUtcMs: row.updatedAtUtcMs,
        archivedAtUtcMs: row.archivedAtUtcMs,
        deletedAtUtcMs: row.deletedAtUtcMs,
        version: row.version,
      ),
      segments: segRows
          .map(
            (s) => FocusSegment(
              id: s.id,
              sessionId: s.sessionId,
              kind: FocusSegmentKind.values.byName(s.kind),
              startedAtUtc: DateTime.fromMillisecondsSinceEpoch(
                s.startedAtUtcMs,
                isUtc: true,
              ),
              endedAtUtc: s.endedAtUtcMs == null
                  ? null
                  : DateTime.fromMillisecondsSinceEpoch(
                      s.endedAtUtcMs!,
                      isUtc: true,
                    ),
              isUncertain: s.isUncertain,
              uncertaintyReason: s.uncertaintyReason,
            ),
          )
          .toList(),
    );
  }
}
