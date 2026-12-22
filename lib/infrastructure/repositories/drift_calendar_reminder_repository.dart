import 'dart:convert';

import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/calendar_reminder.dart';
import 'package:activity_learning_tracker/domain/entities/system_records.dart';
import 'package:activity_learning_tracker/domain/repositories/repositories.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/repositories/drift_helpers.dart';
import 'package:drift/drift.dart';

final class DriftCalendarReminderRepository
    implements CalendarReminderRepository {
  const DriftCalendarReminderRepository(
    this.db, [
    this.ids = const UuidV4Generator(),
  ]);

  static const String _prefSingletonId = 'default';

  final db_schema.AppDatabase db;
  final IdGenerator ids;

  @override
  Future<void> saveCalendarEvent(CalendarEventEntry event) async {
    await db.transaction(() async {
      final existing = await (db.select(
        db.calendarEvents,
      )..where((t) => t.id.equals(event.id))).getSingleOrNull();
      DriftRepositoryHelpers.verifyOptimisticVersion(
        existingVersion: existing?.version,
        incomingVersion: event.lifecycle.version,
        entityLabel: 'CalendarEvent(${event.id})',
      );
      await db
          .into(db.calendarEvents)
          .insertOnConflictUpdate(
            db_schema.CalendarEventsCompanion.insert(
              id: event.id,
              title: event.title,
              description: Value(event.description),
              notes: Value(event.notes),
              categoryId: Value(event.categoryId),
              startDate: event.startDate.toIsoDate(),
              endDate: event.endDate.toIsoDate(),
              isAllDay: Value(event.isAllDay),
              startWallTime: Value(event.startWallTime?.toIsoTime()),
              endWallTime: Value(event.endWallTime?.toIsoTime()),
              ianaTimezone: Value(event.ianaTimezone),
              recurrenceRuleId: Value(event.recurrenceRuleId),
              timeSemantics: Value(event.timeSemantics.name),
              status: Value(event.status.name),
              completedAtUtcMs: Value(
                event.completedAtUtc?.millisecondsSinceEpoch,
              ),
              version: Value(event.lifecycle.version),
              createdAtUtcMs:
                  event.lifecycle.createdAtUtc.millisecondsSinceEpoch,
              updatedAtUtcMs:
                  event.lifecycle.updatedAtUtc.millisecondsSinceEpoch,
              archivedAtUtcMs: Value(
                event.lifecycle.archivedAtUtc?.millisecondsSinceEpoch,
              ),
              deletedAtUtcMs: Value(
                event.lifecycle.deletedAtUtc?.millisecondsSinceEpoch,
              ),
            ),
          );
      await DriftRepositoryHelpers.appendChangeJournal(
        db: db,
        ids: ids,
        entityType: 'CalendarEvent',
        entityId: event.id,
        operation: existing == null
            ? ChangeOperation.insert
            : ChangeOperation.update,
        entityVersion: event.lifecycle.version,
        changedAtUtc: event.lifecycle.updatedAtUtc,
      );
    });
  }

  @override
  Future<CalendarEventEntry?> findCalendarEventById(String id) async {
    final row = await (db.select(
      db.calendarEvents,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _mapEvent(row);
  }

  @override
  Future<List<CalendarEventEntry>> listCalendarEvents({
    bool includeArchived = false,
    bool includeDeleted = false,
  }) async {
    final query = db.select(db.calendarEvents)
      ..orderBy([(t) => OrderingTerm(expression: t.startDate)]);
    if (!includeDeleted) {
      query.where((t) => t.deletedAtUtcMs.isNull());
    }
    if (!includeArchived) {
      query.where((t) => t.archivedAtUtcMs.isNull());
    }
    final rows = await query.get();
    return rows.map(_mapEvent).toList();
  }

  @override
  Future<void> deleteCalendarEventPermanently(String id) async {
    await db.transaction(() async {
      await (db.delete(db.calendarEvents)..where((t) => t.id.equals(id))).go();
      await DriftRepositoryHelpers.appendAuditEvent(
        db: db,
        ids: ids,
        eventType: 'calendar_event.purged',
        entityType: 'CalendarEvent',
        entityId: id,
        summary: 'Permanently purged CalendarEvent $id',
        occurredAtUtc: DateTime.now().toUtc(),
      );
    });
  }

  @override
  Future<void> saveReminder(ReminderRecord reminder) async {
    await db.transaction(() async {
      final existing = await (db.select(
        db.reminders,
      )..where((t) => t.id.equals(reminder.id))).getSingleOrNull();
      DriftRepositoryHelpers.verifyOptimisticVersion(
        existingVersion: existing?.version,
        incomingVersion: reminder.lifecycle.version,
        entityLabel: 'Reminder(${reminder.id})',
      );
      await db
          .into(db.reminders)
          .insertOnConflictUpdate(
            db_schema.RemindersCompanion.insert(
              id: reminder.id,
              title: reminder.title,
              category: Value(reminder.category.name),
              triggerType: reminder.triggerType.name,
              offsetMinutesBefore: Value(reminder.offsetMinutesBefore),
              exactScheduledUtcMs: Value(
                reminder.exactScheduledUtc?.millisecondsSinceEpoch,
              ),
              scheduledForUtcMs:
                  reminder.scheduledForUtc.millisecondsSinceEpoch,
              effectiveDeliveryUtcMs:
                  reminder.effectiveDeliveryUtc.millisecondsSinceEpoch,
              deferredByQuietHours: Value(reminder.deferredByQuietHours),
              deliveryStatus: Value(reminder.deliveryStatus.name),
              deduplicationKey: reminder.deduplicationKey,
              snoozedUntilUtcMs: Value(
                reminder.snoozedUntilUtc?.millisecondsSinceEpoch,
              ),
              deliveredAtUtcMs: Value(
                reminder.deliveredAtUtc?.millisecondsSinceEpoch,
              ),
              dismissedAtUtcMs: Value(
                reminder.dismissedAtUtc?.millisecondsSinceEpoch,
              ),
              lastEvaluatedUtcMs: Value(
                reminder.lastEvaluatedUtc?.millisecondsSinceEpoch,
              ),
              calendarEventId: Value(reminder.calendarEventId),
              activityId: Value(reminder.activityId),
              learningItemId: Value(reminder.learningItemId),
              goalId: Value(reminder.goalId),
              milestoneId: Value(reminder.milestoneId),
              projectId: Value(reminder.projectId),
              taskId: Value(reminder.taskId),
              routineTemplateId: Value(reminder.routineTemplateId),
              version: Value(reminder.lifecycle.version),
              createdAtUtcMs:
                  reminder.lifecycle.createdAtUtc.millisecondsSinceEpoch,
              updatedAtUtcMs:
                  reminder.lifecycle.updatedAtUtc.millisecondsSinceEpoch,
              archivedAtUtcMs: Value(
                reminder.lifecycle.archivedAtUtc?.millisecondsSinceEpoch,
              ),
              deletedAtUtcMs: Value(
                reminder.lifecycle.deletedAtUtc?.millisecondsSinceEpoch,
              ),
            ),
          );
    });
  }

  @override
  Future<ReminderRecord?> findReminderById(String id) async {
    final row = await (db.select(
      db.reminders,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _mapReminder(row);
  }

  @override
  Future<List<ReminderRecord>> listReminders({
    bool includeArchived = false,
    bool includeDeleted = false,
  }) async {
    final query = db.select(db.reminders)
      ..orderBy([(t) => OrderingTerm(expression: t.effectiveDeliveryUtcMs)]);
    if (!includeDeleted) {
      query.where((t) => t.deletedAtUtcMs.isNull());
    }
    if (!includeArchived) {
      query.where((t) => t.archivedAtUtcMs.isNull());
    }
    final rows = await query.get();
    return rows.map(_mapReminder).toList();
  }

  @override
  Future<void> deleteReminderPermanently(String id) async {
    await (db.delete(db.reminders)..where((t) => t.id.equals(id))).go();
  }

  @override
  Future<void> appendReminderHistory(ReminderHistoryRecord record) async {
    await db
        .into(db.reminderHistoryEvents)
        .insert(
          db_schema.ReminderHistoryEventsCompanion.insert(
            id: record.id,
            reminderId: record.reminderId,
            status: record.status.name,
            summary: record.summary,
            occurredAtUtcMs: record.occurredAtUtc.millisecondsSinceEpoch,
          ),
        );
  }

  @override
  Future<List<ReminderHistoryRecord>> listReminderHistory({
    String? reminderId,
  }) async {
    final query = db.select(db.reminderHistoryEvents)
      ..orderBy([
        (t) => OrderingTerm(
          expression: t.occurredAtUtcMs,
          mode: OrderingMode.desc,
        ),
      ]);
    if (reminderId != null) {
      query.where((t) => t.reminderId.equals(reminderId));
    }
    final rows = await query.get();
    return rows
        .map(
          (r) => ReminderHistoryRecord(
            id: r.id,
            reminderId: r.reminderId,
            status: ReminderDeliveryStatus.values.byName(r.status),
            summary: r.summary,
            occurredAtUtc: DateTime.fromMillisecondsSinceEpoch(
              r.occurredAtUtcMs,
              isUtc: true,
            ),
          ),
        )
        .toList();
  }

  @override
  Future<ReminderPreferenceConfig> loadPreferences() async {
    final row = await (db.select(
      db.calendarPreferences,
    )..where((t) => t.id.equals(_prefSingletonId))).getSingleOrNull();
    if (row == null) {
      return ReminderPreferenceConfig(updatedAtUtc: DateTime.now().toUtc());
    }
    final catNames = (jsonDecode(row.enabledCategoriesJson) as List<dynamic>)
        .cast<String>();
    final categories = catNames.isEmpty
        ? ReminderCategory.values.toSet()
        : catNames.map(ReminderCategory.values.byName).toSet();
    return ReminderPreferenceConfig(
      weekStartWeekday: row.weekStartWeekday,
      preferredTimezone: row.preferredTimezone,
      use24HourFormat: row.use24HourFormat,
      quietHoursEnabled: row.quietHoursEnabled,
      quietHoursStartMinutes: row.quietHoursStartMinutes,
      quietHoursEndMinutes: row.quietHoursEndMinutes,
      defaultLeadMinutes: row.defaultLeadMinutes,
      permissionStatus: ReminderPermissionStatus.values.byName(
        row.permissionStatus,
      ),
      enabledCategories: categories,
      updatedAtUtc: DateTime.fromMillisecondsSinceEpoch(
        row.updatedAtUtcMs,
        isUtc: true,
      ),
    );
  }

  @override
  Future<void> savePreferences(ReminderPreferenceConfig preferences) async {
    await db
        .into(db.calendarPreferences)
        .insertOnConflictUpdate(
          db_schema.CalendarPreferencesCompanion.insert(
            id: _prefSingletonId,
            weekStartWeekday: Value(preferences.weekStartWeekday),
            preferredTimezone: Value(preferences.preferredTimezone),
            use24HourFormat: Value(preferences.use24HourFormat),
            quietHoursEnabled: Value(preferences.quietHoursEnabled),
            quietHoursStartMinutes: Value(preferences.quietHoursStartMinutes),
            quietHoursEndMinutes: Value(preferences.quietHoursEndMinutes),
            defaultLeadMinutes: Value(preferences.defaultLeadMinutes),
            permissionStatus: Value(preferences.permissionStatus.name),
            enabledCategoriesJson: Value(
              jsonEncode(
                preferences.enabledCategories.map((c) => c.name).toList(),
              ),
            ),
            updatedAtUtcMs: preferences.updatedAtUtc
                .toUtc()
                .millisecondsSinceEpoch,
          ),
        );
  }

  CalendarEventEntry _mapEvent(db_schema.CalendarEvent r) {
    LocalWallTime? parseTime(String? raw) {
      if (raw == null || raw.isEmpty) return null;
      final parts = raw.split(':');
      return LocalWallTime(int.parse(parts[0]), int.parse(parts[1]));
    }

    return CalendarEventEntry(
      id: r.id,
      title: r.title,
      description: r.description,
      notes: r.notes,
      categoryId: r.categoryId,
      startDate: LocalDate.parse(r.startDate),
      endDate: LocalDate.parse(r.endDate),
      isAllDay: r.isAllDay,
      startWallTime: parseTime(r.startWallTime),
      endWallTime: parseTime(r.endWallTime),
      ianaTimezone: r.ianaTimezone,
      recurrenceRuleId: r.recurrenceRuleId,
      timeSemantics: CalendarTimeSemantics.values.byName(r.timeSemantics),
      status: CalendarEventStatus.values.byName(r.status),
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

  ReminderRecord _mapReminder(db_schema.Reminder r) {
    DateTime? utcMs(int? v) =>
        v == null ? null : DateTime.fromMillisecondsSinceEpoch(v, isUtc: true);
    return ReminderRecord(
      id: r.id,
      title: r.title,
      category: ReminderCategory.values.byName(r.category),
      triggerType: ReminderTriggerType.values.byName(r.triggerType),
      offsetMinutesBefore: r.offsetMinutesBefore,
      exactScheduledUtc: utcMs(r.exactScheduledUtcMs),
      scheduledForUtc: DateTime.fromMillisecondsSinceEpoch(
        r.scheduledForUtcMs,
        isUtc: true,
      ),
      effectiveDeliveryUtc: DateTime.fromMillisecondsSinceEpoch(
        r.effectiveDeliveryUtcMs,
        isUtc: true,
      ),
      deferredByQuietHours: r.deferredByQuietHours,
      deliveryStatus: ReminderDeliveryStatus.values.byName(r.deliveryStatus),
      deduplicationKey: r.deduplicationKey,
      snoozedUntilUtc: utcMs(r.snoozedUntilUtcMs),
      deliveredAtUtc: utcMs(r.deliveredAtUtcMs),
      dismissedAtUtc: utcMs(r.dismissedAtUtcMs),
      lastEvaluatedUtc: utcMs(r.lastEvaluatedUtcMs),
      calendarEventId: r.calendarEventId,
      activityId: r.activityId,
      learningItemId: r.learningItemId,
      goalId: r.goalId,
      milestoneId: r.milestoneId,
      projectId: r.projectId,
      taskId: r.taskId,
      routineTemplateId: r.routineTemplateId,
      lifecycle: DriftRepositoryHelpers.lifecycleFromColumns(
        createdAtUtcMs: r.createdAtUtcMs,
        updatedAtUtcMs: r.updatedAtUtcMs,
        archivedAtUtcMs: r.archivedAtUtcMs,
        deletedAtUtcMs: r.deletedAtUtcMs,
        version: r.version,
      ),
    );
  }
}
