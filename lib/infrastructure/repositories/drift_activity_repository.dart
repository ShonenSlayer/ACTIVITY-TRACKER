import 'dart:convert';

import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/core/units/measurement.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/system_records.dart';
import 'package:activity_learning_tracker/domain/entities/taxonomy.dart';
import 'package:activity_learning_tracker/domain/repositories/repositories.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/repositories/drift_helpers.dart';
import 'package:drift/drift.dart';

final class DriftActivityRepository implements ActivityRepository {
  const DriftActivityRepository(this.db, this.ids);

  final db_schema.AppDatabase db;
  final IdGenerator ids;

  @override
  Future<void> saveActivity(ActivityDefinition activity) async {
    await db.transaction(() async {
      final existing = await (db.select(
        db.activityDefinitions,
      )..where((t) => t.id.equals(activity.id))).getSingleOrNull();
      DriftRepositoryHelpers.verifyOptimisticVersion(
        existingVersion: existing?.version,
        incomingVersion: activity.lifecycle.version,
        entityLabel: 'ActivityDefinition(${activity.id})',
      );

      await db
          .into(db.activityDefinitions)
          .insertOnConflictUpdate(
            db_schema.ActivityDefinitionsCompanion.insert(
              id: activity.id,
              title: activity.title,
              description: Value(activity.description),
              kind: activity.kind.name,
              measurementKind: activity.measurement.kind.name,
              measurementUnit: activity.measurement.unit,
              measurementPrecision: Value(activity.measurement.precision),
              measurementMin: Value(activity.measurement.minValue),
              measurementMax: Value(activity.measurement.maxValue),
              measurementTarget: Value(activity.measurement.targetValue),
              targetDirection: activity.measurement.targetDirection.name,
              displayFormat: Value(activity.measurement.displayFormat),
              categoryId: Value(activity.categoryId),
              recurrenceRuleId: Value(activity.recurrenceRuleId),
              status: activity.status.name,
              isTemplate: Value(activity.isTemplate),
              version: Value(activity.lifecycle.version),
              createdAtUtcMs:
                  activity.lifecycle.createdAtUtc.millisecondsSinceEpoch,
              updatedAtUtcMs:
                  activity.lifecycle.updatedAtUtc.millisecondsSinceEpoch,
              archivedAtUtcMs: Value(
                activity.lifecycle.archivedAtUtc?.millisecondsSinceEpoch,
              ),
              deletedAtUtcMs: Value(
                activity.lifecycle.deletedAtUtc?.millisecondsSinceEpoch,
              ),
            ),
          );

      final op = existing == null
          ? ChangeOperation.insert
          : (activity.lifecycle.deletedAtUtc != null
                ? ChangeOperation.softDelete
                : (activity.lifecycle.archivedAtUtc != null
                      ? ChangeOperation.archive
                      : (existing.archivedAtUtcMs != null ||
                                existing.deletedAtUtcMs != null
                            ? ChangeOperation.restore
                            : ChangeOperation.update)));
      await DriftRepositoryHelpers.appendChangeJournal(
        db: db,
        ids: ids,
        entityType: 'activity_definition',
        entityId: activity.id,
        operation: op,
        entityVersion: activity.lifecycle.version,
        changedAtUtc: activity.lifecycle.updatedAtUtc,
      );
    });
  }

  @override
  Future<ActivityDefinition?> findActivityById(String id) async {
    final row = await (db.select(
      db.activityDefinitions,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _mapActivity(row);
  }

  @override
  Future<List<ActivityDefinition>> listActivities({
    bool includeArchived = false,
    bool includeDeleted = false,
    bool templatesOnly = false,
  }) async {
    final query = db.select(db.activityDefinitions);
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
    return rows.map(_mapActivity).toList();
  }

  @override
  Future<void> saveCategory(Category category) async {
    await db.transaction(() async {
      final existing = await (db.select(
        db.categories,
      )..where((t) => t.id.equals(category.id))).getSingleOrNull();
      DriftRepositoryHelpers.verifyOptimisticVersion(
        existingVersion: existing?.version,
        incomingVersion: category.lifecycle.version,
        entityLabel: 'Category(${category.id})',
      );
      await db
          .into(db.categories)
          .insertOnConflictUpdate(
            db_schema.CategoriesCompanion.insert(
              id: category.id,
              name: category.name,
              parentId: Value(category.parentId),
              colorHex: Value(category.colorHex),
              version: Value(category.lifecycle.version),
              createdAtUtcMs:
                  category.lifecycle.createdAtUtc.millisecondsSinceEpoch,
              updatedAtUtcMs:
                  category.lifecycle.updatedAtUtc.millisecondsSinceEpoch,
              archivedAtUtcMs: Value(
                category.lifecycle.archivedAtUtc?.millisecondsSinceEpoch,
              ),
              deletedAtUtcMs: Value(
                category.lifecycle.deletedAtUtc?.millisecondsSinceEpoch,
              ),
            ),
          );
    });
  }

  @override
  Future<List<Category>> listCategories({bool includeArchived = false}) async {
    final query = db.select(db.categories)
      ..where((t) => t.deletedAtUtcMs.isNull());
    if (!includeArchived) {
      query.where((t) => t.archivedAtUtcMs.isNull());
    }
    final rows = await query.get();
    return rows
        .map(
          (r) => Category(
            id: r.id,
            name: r.name,
            parentId: r.parentId,
            colorHex: r.colorHex,
            lifecycle: DriftRepositoryHelpers.lifecycleFromColumns(
              createdAtUtcMs: r.createdAtUtcMs,
              updatedAtUtcMs: r.updatedAtUtcMs,
              archivedAtUtcMs: r.archivedAtUtcMs,
              deletedAtUtcMs: r.deletedAtUtcMs,
              version: r.version,
            ),
          ),
        )
        .toList();
  }

  @override
  Future<void> saveTag(Tag tag) async {
    await db
        .into(db.tags)
        .insertOnConflictUpdate(
          db_schema.TagsCompanion.insert(
            id: tag.id,
            name: tag.name,
            createdAtUtcMs: tag.createdAtUtc.millisecondsSinceEpoch,
          ),
        );
  }

  @override
  Future<List<Tag>> listTags() async {
    final rows = await (db.select(
      db.tags,
    )..orderBy([(t) => OrderingTerm.asc(t.name)])).get();
    return rows
        .map(
          (r) => Tag(
            id: r.id,
            name: r.name,
            createdAtUtc: DateTime.fromMillisecondsSinceEpoch(
              r.createdAtUtcMs,
              isUtc: true,
            ),
          ),
        )
        .toList();
  }

  @override
  Future<void> setActivityTags({
    required String activityId,
    required List<String> tagIds,
    required DateTime nowUtc,
  }) async {
    await db.transaction(() async {
      await (db.delete(
        db.activityTags,
      )..where((t) => t.activityId.equals(activityId))).go();
      for (final tagId in tagIds.toSet()) {
        await db
            .into(db.activityTags)
            .insert(
              db_schema.ActivityTagsCompanion.insert(
                id: ids.nextId(),
                activityId: activityId,
                tagId: tagId,
                createdAtUtcMs: nowUtc.toUtc().millisecondsSinceEpoch,
              ),
            );
      }
    });
  }

  @override
  Future<List<Tag>> listTagsForActivity(String activityId) async {
    final query = db.select(db.tags).join([
      innerJoin(db.activityTags, db.activityTags.tagId.equalsExp(db.tags.id)),
    ])..where(db.activityTags.activityId.equals(activityId));
    final rows = await query.get();
    return rows.map((row) {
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
  Future<void> saveCustomFieldDefinition(CustomFieldDefinition field) async {
    await db.transaction(() async {
      final existing = await (db.select(
        db.customFieldDefinitions,
      )..where((t) => t.id.equals(field.id))).getSingleOrNull();
      DriftRepositoryHelpers.verifyOptimisticVersion(
        existingVersion: existing?.version,
        incomingVersion: field.lifecycle.version,
        entityLabel: 'CustomFieldDefinition(${field.id})',
      );
      await db
          .into(db.customFieldDefinitions)
          .insertOnConflictUpdate(
            db_schema.CustomFieldDefinitionsCompanion.insert(
              id: field.id,
              name: field.name,
              fieldType: field.fieldType.name,
              version: Value(field.lifecycle.version),
              createdAtUtcMs:
                  field.lifecycle.createdAtUtc.millisecondsSinceEpoch,
              updatedAtUtcMs:
                  field.lifecycle.updatedAtUtc.millisecondsSinceEpoch,
              archivedAtUtcMs: Value(
                field.lifecycle.archivedAtUtc?.millisecondsSinceEpoch,
              ),
              deletedAtUtcMs: Value(
                field.lifecycle.deletedAtUtc?.millisecondsSinceEpoch,
              ),
            ),
          );
    });
  }

  @override
  Future<List<CustomFieldDefinition>> listCustomFieldDefinitions() async {
    final rows =
        await (db.select(db.customFieldDefinitions)
              ..where((t) => t.deletedAtUtcMs.isNull())
              ..where((t) => t.archivedAtUtcMs.isNull()))
            .get();
    return rows
        .map(
          (r) => CustomFieldDefinition(
            id: r.id,
            name: r.name,
            fieldType: CustomFieldType.values.byName(r.fieldType),
            lifecycle: DriftRepositoryHelpers.lifecycleFromColumns(
              createdAtUtcMs: r.createdAtUtcMs,
              updatedAtUtcMs: r.updatedAtUtcMs,
              archivedAtUtcMs: r.archivedAtUtcMs,
              deletedAtUtcMs: r.deletedAtUtcMs,
              version: r.version,
            ),
          ),
        )
        .toList();
  }

  @override
  Future<void> setActivityCustomFieldValues({
    required String activityId,
    required List<ActivityCustomFieldValue> values,
  }) async {
    await db.transaction(() async {
      await (db.delete(
        db.activityCustomFieldValues,
      )..where((t) => t.activityId.equals(activityId))).go();
      for (final val in values) {
        await db
            .into(db.activityCustomFieldValues)
            .insert(
              db_schema.ActivityCustomFieldValuesCompanion.insert(
                id: val.id,
                activityId: activityId,
                fieldId: val.fieldId,
                valueText: val.valueText,
                updatedAtUtcMs: val.updatedAtUtc.millisecondsSinceEpoch,
              ),
            );
      }
    });
  }

  @override
  Future<List<ActivityCustomFieldValue>> listCustomFieldValuesForActivity(
    String activityId,
  ) async {
    final rows = await (db.select(
      db.activityCustomFieldValues,
    )..where((t) => t.activityId.equals(activityId))).get();
    return rows
        .map(
          (r) => ActivityCustomFieldValue(
            id: r.id,
            activityId: r.activityId,
            fieldId: r.fieldId,
            valueText: r.valueText,
            updatedAtUtc: DateTime.fromMillisecondsSinceEpoch(
              r.updatedAtUtcMs,
              isUtc: true,
            ),
          ),
        )
        .toList();
  }

  @override
  Future<void> saveRecurrenceRule(RecurrenceRule rule) async {
    await db
        .into(db.recurrenceRules)
        .insertOnConflictUpdate(
          db_schema.RecurrenceRulesCompanion.insert(
            id: rule.id,
            frequency: rule.frequency.name,
            interval: rule.interval,
            startLocalDate: rule.startLocalDate.toIsoDate(),
            wallTime: rule.wallTime.toIsoTime(),
            ianaTimezone: rule.ianaTimezone,
            untilLocalDate: Value(rule.untilLocalDate?.toIsoDate()),
            maxOccurrences: Value(rule.maxOccurrences),
            byWeekdaysJson: Value(jsonEncode(rule.byWeekdays.toList()..sort())),
            byMonthDay: Value(rule.byMonthDay),
            byNthWeekdayNth: Value(rule.byNthWeekday?.nth),
            byNthWeekdayDay: Value(rule.byNthWeekday?.weekday),
            excludedDatesJson: Value(
              jsonEncode(rule.excludedDates.map((d) => d.toIsoDate()).toList()),
            ),
          ),
        );
  }

  @override
  Future<RecurrenceRule?> findRecurrenceRuleById(String id) async {
    final row = await (db.select(
      db.recurrenceRules,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _mapRecurrenceRule(row);
  }

  @override
  Future<List<RecurrenceRule>> listRecurrenceRules() async {
    final rows = await db.select(db.recurrenceRules).get();
    return rows.map(_mapRecurrenceRule).toList();
  }

  @override
  Future<void> saveOccurrenceOverride(OccurrenceOverride override) async {
    await db
        .into(db.occurrenceOverrides)
        .insertOnConflictUpdate(
          db_schema.OccurrenceOverridesCompanion.insert(
            id: override.id,
            ruleId: override.ruleId,
            originalDate: override.originalDate.toIsoDate(),
            rescheduledDate: Value(override.rescheduledDate?.toIsoDate()),
            overrideWallTime: Value(override.overrideWallTime?.toIsoTime()),
            cancelled: Value(override.cancelled),
          ),
        );
  }

  @override
  Future<List<OccurrenceOverride>> listOverridesForRule(String ruleId) async {
    final rows = await (db.select(
      db.occurrenceOverrides,
    )..where((t) => t.ruleId.equals(ruleId))).get();
    return rows.map((r) {
      LocalWallTime? wallTime;
      if (r.overrideWallTime != null) {
        final parts = r.overrideWallTime!.split(':');
        wallTime = LocalWallTime(int.parse(parts[0]), int.parse(parts[1]));
      }
      return OccurrenceOverride(
        id: r.id,
        ruleId: r.ruleId,
        originalDate: LocalDate.parse(r.originalDate),
        rescheduledDate: r.rescheduledDate == null
            ? null
            : LocalDate.parse(r.rescheduledDate!),
        overrideWallTime: wallTime,
        cancelled: r.cancelled,
      );
    }).toList();
  }

  RecurrenceRule _mapRecurrenceRule(db_schema.RecurrenceRule row) {
    final timeParts = row.wallTime.split(':');
    final weekdays = (jsonDecode(row.byWeekdaysJson) as List<dynamic>)
        .map((e) => e as int)
        .toSet();
    final excluded = (jsonDecode(row.excludedDatesJson) as List<dynamic>)
        .map((e) => LocalDate.parse(e as String))
        .toSet();

    return RecurrenceRule(
      id: row.id,
      frequency: RecurrenceFrequency.values.byName(row.frequency),
      interval: row.interval,
      startLocalDate: LocalDate.parse(row.startLocalDate),
      wallTime: LocalWallTime(int.parse(timeParts[0]), int.parse(timeParts[1])),
      ianaTimezone: row.ianaTimezone,
      untilLocalDate: row.untilLocalDate == null
          ? null
          : LocalDate.parse(row.untilLocalDate!),
      maxOccurrences: row.maxOccurrences,
      byWeekdays: weekdays,
      byMonthDay: row.byMonthDay,
      byNthWeekday: row.byNthWeekdayNth != null && row.byNthWeekdayDay != null
          ? NthWeekday(nth: row.byNthWeekdayNth!, weekday: row.byNthWeekdayDay!)
          : null,
      excludedDates: excluded,
    );
  }

  @override
  Future<void> saveOccurrence(ActivityOccurrence occurrence) async {
    await db
        .into(db.activityOccurrences)
        .insertOnConflictUpdate(
          db_schema.ActivityOccurrencesCompanion.insert(
            id: occurrence.id,
            activityId: occurrence.activityId,
            localDate: occurrence.localDate.toIsoDate(),
            scheduledUtcMs: occurrence.scheduledUtc.millisecondsSinceEpoch,
            status: occurrence.status.name,
            recordedValue: Value(occurrence.recordedValue),
            version: Value(occurrence.lifecycle.version),
            createdAtUtcMs:
                occurrence.lifecycle.createdAtUtc.millisecondsSinceEpoch,
            updatedAtUtcMs:
                occurrence.lifecycle.updatedAtUtc.millisecondsSinceEpoch,
            archivedAtUtcMs: Value(
              occurrence.lifecycle.archivedAtUtc?.millisecondsSinceEpoch,
            ),
            deletedAtUtcMs: Value(
              occurrence.lifecycle.deletedAtUtc?.millisecondsSinceEpoch,
            ),
          ),
        );
  }

  @override
  Future<ActivityOccurrence?> findOccurrenceById(String id) async {
    final row = await (db.select(
      db.activityOccurrences,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _mapOccurrence(row);
  }

  @override
  Future<List<ActivityOccurrence>> listOccurrencesForActivity(
    String activityId,
  ) async {
    final rows = await (db.select(
      db.activityOccurrences,
    )..where((t) => t.activityId.equals(activityId))).get();
    return rows.map(_mapOccurrence).toList();
  }

  @override
  Future<List<ActivityOccurrence>> listAllOccurrences() async {
    final rows = await (db.select(
      db.activityOccurrences,
    )..where((t) => t.deletedAtUtcMs.isNull())).get();
    return rows.map(_mapOccurrence).toList();
  }

  @override
  Future<void> recordCompletionEvent(ActivityCompletionEvent event) {
    return db
        .into(db.activityCompletionEvents)
        .insert(
          db_schema.ActivityCompletionEventsCompanion.insert(
            id: event.id,
            activityId: event.activityId,
            occurrenceId: Value(event.occurrenceId),
            completedAtUtcMs: event.completedAtUtc.millisecondsSinceEpoch,
            titleSnapshot: event.titleSnapshot,
            unitSnapshot: event.unitSnapshot,
            numericValue: Value(event.numericValue),
          ),
        );
  }

  @override
  Future<List<ActivityCompletionEvent>> listCompletionEvents(
    String activityId,
  ) async {
    final rows = await (db.select(
      db.activityCompletionEvents,
    )..where((t) => t.activityId.equals(activityId))).get();
    return rows.map(_mapCompletionEvent).toList();
  }

  @override
  Future<List<ActivityCompletionEvent>> listAllCompletionEvents() async {
    final rows = await (db.select(
      db.activityCompletionEvents,
    )..orderBy([(t) => OrderingTerm.desc(t.completedAtUtcMs)])).get();
    return rows.map(_mapCompletionEvent).toList();
  }

  ActivityCompletionEvent _mapCompletionEvent(
    db_schema.ActivityCompletionEvent r,
  ) {
    return ActivityCompletionEvent(
      id: r.id,
      activityId: r.activityId,
      occurrenceId: r.occurrenceId,
      completedAtUtc: DateTime.fromMillisecondsSinceEpoch(
        r.completedAtUtcMs,
        isUtc: true,
      ),
      titleSnapshot: r.titleSnapshot,
      unitSnapshot: r.unitSnapshot,
      numericValue: r.numericValue,
    );
  }

  @override
  Future<void> recordCorrection(ActivityCorrection correction) async {
    await db.transaction(() async {
      await db
          .into(db.activityCorrections)
          .insert(
            db_schema.ActivityCorrectionsCompanion.insert(
              id: correction.id,
              occurrenceId: correction.occurrenceId,
              previousStatus: correction.previousStatus.name,
              correctedStatus: correction.correctedStatus.name,
              previousValue: Value(correction.previousValue),
              correctedValue: Value(correction.correctedValue),
              reason: correction.reason,
              correctedAtUtcMs:
                  correction.correctedAtUtc.millisecondsSinceEpoch,
            ),
          );
      await DriftRepositoryHelpers.appendAuditEvent(
        db: db,
        ids: ids,
        eventType: 'activity_correction',
        entityType: 'activity_occurrence',
        entityId: correction.occurrenceId,
        summary:
            'Corrected ${correction.previousStatus.name} -> ${correction.correctedStatus.name}',
        occurredAtUtc: correction.correctedAtUtc,
      );
    });
  }

  @override
  Future<List<ActivityCorrection>> listCorrectionsForOccurrence(
    String occurrenceId,
  ) async {
    final rows = await (db.select(
      db.activityCorrections,
    )..where((t) => t.occurrenceId.equals(occurrenceId))).get();
    return rows
        .map(
          (r) => ActivityCorrection(
            id: r.id,
            occurrenceId: r.occurrenceId,
            previousStatus: ActivityExecutionStatus.values.byName(
              r.previousStatus,
            ),
            correctedStatus: ActivityExecutionStatus.values.byName(
              r.correctedStatus,
            ),
            previousValue: r.previousValue,
            correctedValue: r.correctedValue,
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
  Future<void> saveActivitySession(ActivitySession session) async {
    await db.transaction(() async {
      final existing = await (db.select(
        db.activitySessions,
      )..where((t) => t.id.equals(session.id))).getSingleOrNull();
      DriftRepositoryHelpers.verifyOptimisticVersion(
        existingVersion: existing?.version,
        incomingVersion: session.version,
        entityLabel: 'ActivitySession(${session.id})',
        requireVersionBump: true,
      );
      await db
          .into(db.activitySessions)
          .insertOnConflictUpdate(
            db_schema.ActivitySessionsCompanion.insert(
              id: session.id,
              activityId: session.activityId,
              titleSnapshot: Value(session.titleSnapshot),
              unitSnapshot: Value(session.unitSnapshot),
              plannedDurationMinutes: Value(session.plannedDurationMinutes),
              status: Value(session.status.name),
              startedAtUtcMs: session.startedAtUtc.millisecondsSinceEpoch,
              endedAtUtcMs: Value(session.endedAtUtc?.millisecondsSinceEpoch),
              accumulatedActiveSeconds: Value(session.accumulatedActiveSeconds),
              accumulatedPausedSeconds: Value(session.accumulatedPausedSeconds),
              lastResumedAtUtcMs: Value(
                session.lastResumedAtUtc?.millisecondsSinceEpoch,
              ),
              pausedAtUtcMs: Value(session.pausedAtUtc?.millisecondsSinceEpoch),
              lastHeartbeatUtcMs: Value(
                session.lastHeartbeatUtc?.millisecondsSinceEpoch,
              ),
              interruptedAtUtcMs: Value(
                session.interruptedAtUtc?.millisecondsSinceEpoch,
              ),
              uncertainGapSeconds: Value(session.uncertainGapSeconds),
              interruptionReason: Value(session.interruptionReason),
              correctedActiveSeconds: Value(session.correctedActiveSeconds),
              correctionReason: Value(session.correctionReason),
              recoveryResolution: Value(session.recoveryResolution?.name),
              timezoneName: Value(session.timezoneName),
              notesSnapshot: Value(session.notesSnapshot),
              version: Value(session.version),
              updatedAtUtcMs: Value(
                session.updatedAtUtc.millisecondsSinceEpoch,
              ),
            ),
          );
      await DriftRepositoryHelpers.appendChangeJournal(
        db: db,
        ids: ids,
        entityType: 'activity_session',
        entityId: session.id,
        operation: existing == null
            ? ChangeOperation.insert
            : ChangeOperation.update,
        entityVersion: session.version,
        changedAtUtc: session.updatedAtUtc,
      );
    });
  }

  @override
  Future<ActivitySession?> findActivitySessionById(String id) async {
    final row = await (db.select(
      db.activitySessions,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _mapSession(row);
  }

  @override
  Future<List<ActivitySession>> listSessionsForActivity(
    String activityId,
  ) async {
    final rows =
        await (db.select(db.activitySessions)
              ..where((t) => t.activityId.equals(activityId))
              ..orderBy([(t) => OrderingTerm.desc(t.startedAtUtcMs)]))
            .get();
    return rows.map(_mapSession).toList();
  }

  @override
  Future<List<ActivitySession>> listAllSessions() async {
    final rows = await (db.select(
      db.activitySessions,
    )..orderBy([(t) => OrderingTerm.desc(t.startedAtUtcMs)])).get();
    return rows.map(_mapSession).toList();
  }

  @override
  Future<List<ActivitySession>> listOpenActivitySessions() async {
    final rows =
        await (db.select(db.activitySessions)
              ..where(
                (t) => t.status.isIn(const <String>[
                  'active',
                  'paused',
                  'needsRecovery',
                ]),
              )
              ..orderBy([(t) => OrderingTerm.desc(t.startedAtUtcMs)]))
            .get();
    return rows.map(_mapSession).toList();
  }

  @override
  Future<void> appendSessionTransition(
    ActivitySessionTransition transition,
  ) async {
    await db
        .into(db.activitySessionTransitions)
        .insert(
          db_schema.ActivitySessionTransitionsCompanion.insert(
            id: transition.id,
            sessionId: transition.sessionId,
            transitionKind: transition.kind.name,
            occurredAtUtcMs: transition.occurredAtUtc.millisecondsSinceEpoch,
            deltaActiveSeconds: Value(transition.deltaActiveSeconds),
            deltaPausedSeconds: Value(transition.deltaPausedSeconds),
            uncertainSeconds: Value(transition.uncertainSeconds),
            note: Value(transition.note),
            idempotencyKey: Value(transition.idempotencyKey),
          ),
        );
  }

  @override
  Future<ActivitySessionTransition?> findSessionTransitionByIdempotencyKey(
    String idempotencyKey,
  ) async {
    final row = await (db.select(
      db.activitySessionTransitions,
    )..where((t) => t.idempotencyKey.equals(idempotencyKey))).getSingleOrNull();
    return row == null ? null : _mapSessionTransition(row);
  }

  @override
  Future<List<ActivitySessionTransition>> listSessionTransitions(
    String sessionId,
  ) async {
    final rows =
        await (db.select(db.activitySessionTransitions)
              ..where((t) => t.sessionId.equals(sessionId))
              ..orderBy([(t) => OrderingTerm.asc(t.occurredAtUtcMs)]))
            .get();
    return rows.map(_mapSessionTransition).toList();
  }

  @override
  Future<void> recordSessionCorrection(
    ActivitySessionCorrection correction,
  ) async {
    await db.transaction(() async {
      await db
          .into(db.activitySessionCorrections)
          .insert(
            db_schema.ActivitySessionCorrectionsCompanion.insert(
              id: correction.id,
              sessionId: correction.sessionId,
              previousActiveSeconds: correction.previousActiveSeconds,
              newActiveSeconds: correction.newActiveSeconds,
              reason: correction.reason,
              correctedAtUtcMs:
                  correction.correctedAtUtc.millisecondsSinceEpoch,
            ),
          );
      await DriftRepositoryHelpers.appendAuditEvent(
        db: db,
        ids: ids,
        eventType: 'activity_session_correction',
        entityType: 'activity_session',
        entityId: correction.sessionId,
        summary:
            'Corrected activity session active duration ${correction.previousActiveSeconds}s -> ${correction.newActiveSeconds}s',
        occurredAtUtc: correction.correctedAtUtc,
      );
    });
  }

  @override
  Future<List<ActivitySessionCorrection>> listSessionCorrections(
    String sessionId,
  ) async {
    final rows =
        await (db.select(db.activitySessionCorrections)
              ..where((t) => t.sessionId.equals(sessionId))
              ..orderBy([(t) => OrderingTerm.desc(t.correctedAtUtcMs)]))
            .get();
    return rows.map((r) {
      final rawReason = r.reason.trim();
      final safeReason = rawReason.isEmpty
          ? 'Recorded adjustment'
          : (rawReason.length > 500 ? rawReason.substring(0, 500) : rawReason);
      return ActivitySessionCorrection(
        id: r.id,
        sessionId: r.sessionId,
        previousActiveSeconds: r.previousActiveSeconds,
        newActiveSeconds: r.newActiveSeconds,
        reason: safeReason,
        correctedAtUtc: DateTime.fromMillisecondsSinceEpoch(
          r.correctedAtUtcMs,
          isUtc: true,
        ),
      );
    }).toList();
  }

  ActivitySessionTransition _mapSessionTransition(
    db_schema.ActivitySessionTransition r,
  ) {
    final kind = ActivitySessionTransitionKind.values.firstWhere(
      (k) => k.name == r.transitionKind,
      orElse: () => ActivitySessionTransitionKind.heartbeat,
    );
    return ActivitySessionTransition(
      id: r.id,
      sessionId: r.sessionId,
      kind: kind,
      occurredAtUtc: DateTime.fromMillisecondsSinceEpoch(
        r.occurredAtUtcMs,
        isUtc: true,
      ),
      deltaActiveSeconds: r.deltaActiveSeconds,
      deltaPausedSeconds: r.deltaPausedSeconds,
      uncertainSeconds: r.uncertainSeconds,
      note: r.note,
      idempotencyKey: r.idempotencyKey,
    );
  }

  ActivitySession _mapSession(db_schema.ActivitySession r) {
    final startUtc = DateTime.fromMillisecondsSinceEpoch(
      r.startedAtUtcMs,
      isUtc: true,
    );
    var endUtc = r.endedAtUtcMs == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(r.endedAtUtcMs!, isUtc: true);
    if (endUtc != null && endUtc.isBefore(startUtc)) {
      endUtc = startUtc;
    }
    final status = ActivitySessionStatus.values.firstWhere(
      (s) => s.name == r.status,
      orElse: () => endUtc != null
          ? ActivitySessionStatus.completed
          : ActivitySessionStatus.needsRecovery,
    );
    final resEnum = r.recoveryResolution == null
        ? null
        : ActivitySessionRecoveryResolution.values
              .where((v) => v.name == r.recoveryResolution)
              .firstOrNull;
    return ActivitySession(
      id: r.id,
      activityId: r.activityId,
      titleSnapshot: r.titleSnapshot,
      unitSnapshot: r.unitSnapshot,
      plannedDurationMinutes: r.plannedDurationMinutes,
      status: status,
      startedAtUtc: startUtc,
      endedAtUtc: endUtc,
      accumulatedActiveSeconds: r.accumulatedActiveSeconds,
      accumulatedPausedSeconds: r.accumulatedPausedSeconds,
      lastResumedAtUtc: r.lastResumedAtUtcMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              r.lastResumedAtUtcMs!,
              isUtc: true,
            ),
      pausedAtUtc: r.pausedAtUtcMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(r.pausedAtUtcMs!, isUtc: true),
      lastHeartbeatUtc: r.lastHeartbeatUtcMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              r.lastHeartbeatUtcMs!,
              isUtc: true,
            ),
      interruptedAtUtc: r.interruptedAtUtcMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              r.interruptedAtUtcMs!,
              isUtc: true,
            ),
      uncertainGapSeconds: r.uncertainGapSeconds,
      interruptionReason: r.interruptionReason,
      correctedActiveSeconds: r.correctedActiveSeconds,
      correctionReason: r.correctionReason,
      recoveryResolution: resEnum,
      timezoneName: r.timezoneName,
      notesSnapshot: r.notesSnapshot,
      version: r.version,
      updatedAtUtc: r.updatedAtUtcMs <= 0
          ? (endUtc ?? startUtc)
          : DateTime.fromMillisecondsSinceEpoch(r.updatedAtUtcMs, isUtc: true),
    );
  }

  @override
  Future<void> purgeActivityPermanently(String id) async {
    await db.transaction(() async {
      await (db.delete(
        db.activityDefinitions,
      )..where((t) => t.id.equals(id))).go();
      await DriftRepositoryHelpers.appendAuditEvent(
        db: db,
        ids: ids,
        eventType: 'permanent_purge',
        entityType: 'activity_definition',
        entityId: id,
        summary: 'Permanently purged activity definition',
        occurredAtUtc: DateTime.now().toUtc(),
      );
    });
  }

  ActivityDefinition _mapActivity(db_schema.ActivityDefinition r) {
    return ActivityDefinition(
      id: r.id,
      title: r.title,
      description: r.description,
      kind: ActivityKind.values.byName(r.kind),
      measurement: MeasurementDefinition(
        kind: MeasurementKind.values.byName(r.measurementKind),
        unit: r.measurementUnit,
        precision: r.measurementPrecision,
        minValue: r.measurementMin,
        maxValue: r.measurementMax,
        targetValue: r.measurementTarget,
        targetDirection: TargetDirection.values.byName(r.targetDirection),
        displayFormat: r.displayFormat,
      ),
      categoryId: r.categoryId,
      recurrenceRuleId: r.recurrenceRuleId,
      status: ActivityExecutionStatus.values.byName(r.status),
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

  ActivityOccurrence _mapOccurrence(db_schema.ActivityOccurrence r) {
    return ActivityOccurrence(
      id: r.id,
      activityId: r.activityId,
      localDate: LocalDate.parse(r.localDate),
      scheduledUtc: DateTime.fromMillisecondsSinceEpoch(
        r.scheduledUtcMs,
        isUtc: true,
      ),
      status: ActivityExecutionStatus.values.byName(r.status),
      recordedValue: r.recordedValue,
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
  Future<Map<String, List<String>>> listAllActivityTagIds() async {
    final rows = await db.select(db.activityTags).get();
    final map = <String, List<String>>{};
    for (final r in rows) {
      map.putIfAbsent(r.activityId, () => <String>[]).add(r.tagId);
    }
    return map;
  }
}
