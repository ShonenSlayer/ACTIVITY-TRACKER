import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/core/validation/input_validators.dart';

enum CalendarSourceModule {
  standalone,
  activity,
  learning,
  goal,
  milestone,
  project,
  task,
  focus,
  routine,
  note,
}

/// Strictly distinguishes scheduled slots, due dates, deadlines, completions, and reminders.
enum CalendarTimeSemantics {
  scheduled,
  dueDate,
  deadline,
  actualCompletion,
  reminder,
}

enum CalendarEventStatus { planned, inProgress, completed, cancelled, archived }

enum ReminderPermissionStatus { unknown, granted, denied, unsupported }

enum ReminderDeliveryStatus {
  scheduled,
  deliveredBestEffort,
  missed,
  snoozed,
  dismissed,
  cancelled,
}

enum ReminderCategory {
  general,
  activity,
  learning,
  deadline,
  milestone,
  studySession,
}

enum ReminderTriggerType { relativeBefore, exactDateTime }

/// Standalone local-first calendar event supporting all-day, timed, multi-day, and recurring schedules.
final class CalendarEventEntry {
  CalendarEventEntry({
    required this.id,
    required String title,
    required this.startDate,
    required this.endDate,
    required this.isAllDay,
    required this.ianaTimezone,
    required this.lifecycle,
    this.description = '',
    this.notes = '',
    this.categoryId,
    this.startWallTime,
    this.endWallTime,
    this.recurrenceRuleId,
    this.timeSemantics = CalendarTimeSemantics.scheduled,
    this.status = CalendarEventStatus.planned,
    this.completedAtUtc,
  }) : title = InputValidators.requireNonEmpty(
         title,
         field: 'calendarEvent.title',
       ) {
    InputValidators.requireUuid(id, field: 'calendarEvent.id');
    if (categoryId != null) {
      InputValidators.requireUuid(
        categoryId!,
        field: 'calendarEvent.categoryId',
      );
    }
    if (recurrenceRuleId != null) {
      InputValidators.requireUuid(
        recurrenceRuleId!,
        field: 'calendarEvent.recurrenceRuleId',
      );
    }
    resolveIanaLocation(ianaTimezone);
    if (endDate.compareTo(startDate) < 0) {
      throw const ValidationException(
        'Event end date cannot precede start date.',
        field: 'calendarEvent.endDate',
      );
    }
    if (!isAllDay) {
      if (startWallTime == null) {
        throw const ValidationException(
          'Timed events require a startWallTime.',
          field: 'calendarEvent.startWallTime',
        );
      }
      startWallTime!.validate();
      endWallTime?.validate();
      if (endDate == startDate && endWallTime != null) {
        final startMin = startWallTime!.hour * 60 + startWallTime!.minute;
        final endMin = endWallTime!.hour * 60 + endWallTime!.minute;
        if (endMin < startMin) {
          throw const ValidationException(
            'Event end time cannot precede start time on the same date.',
            field: 'calendarEvent.endWallTime',
          );
        }
      }
    }
  }

  final String id;
  final String title;
  final String description;
  final String notes;
  final String? categoryId;
  final LocalDate startDate;
  final LocalDate endDate;
  final bool isAllDay;
  final LocalWallTime? startWallTime;
  final LocalWallTime? endWallTime;
  final String ianaTimezone;
  final String? recurrenceRuleId;
  final CalendarTimeSemantics timeSemantics;
  final CalendarEventStatus status;
  final DateTime? completedAtUtc;
  final LifecycleMetadata lifecycle;

  CalendarEventEntry copyWith({
    String? title,
    String? description,
    String? notes,
    String? categoryId,
    bool clearCategory = false,
    LocalDate? startDate,
    LocalDate? endDate,
    bool? isAllDay,
    LocalWallTime? startWallTime,
    bool clearStartWallTime = false,
    LocalWallTime? endWallTime,
    bool clearEndWallTime = false,
    String? ianaTimezone,
    String? recurrenceRuleId,
    bool clearRecurrenceRule = false,
    CalendarTimeSemantics? timeSemantics,
    CalendarEventStatus? status,
    DateTime? completedAtUtc,
    bool clearCompletedAt = false,
    LifecycleMetadata? lifecycle,
  }) {
    return CalendarEventEntry(
      id: id,
      title: title ?? this.title,
      description: description ?? this.description,
      notes: notes ?? this.notes,
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      isAllDay: isAllDay ?? this.isAllDay,
      startWallTime: clearStartWallTime
          ? null
          : (startWallTime ?? this.startWallTime),
      endWallTime: clearEndWallTime ? null : (endWallTime ?? this.endWallTime),
      ianaTimezone: ianaTimezone ?? this.ianaTimezone,
      recurrenceRuleId: clearRecurrenceRule
          ? null
          : (recurrenceRuleId ?? this.recurrenceRuleId),
      timeSemantics: timeSemantics ?? this.timeSemantics,
      status: status ?? this.status,
      completedAtUtc: clearCompletedAt
          ? null
          : (completedAtUtc ?? this.completedAtUtc),
      lifecycle: lifecycle ?? this.lifecycle,
    );
  }
}

/// Non-duplicating calendar projection pointing back to its canonical source entity.
final class CalendarProjectedItem {
  const CalendarProjectedItem({
    required this.projectionId,
    required this.sourceId,
    required this.sourceModule,
    required this.title,
    required this.subtitle,
    required this.timeSemantics,
    required this.localDate,
    required this.endLocalDate,
    required this.isAllDay,
    required this.startUtc,
    required this.endUtc,
    required this.ianaTimezone,
    required this.routePath,
    required this.statusLabel,
    this.startWallTime,
    this.endWallTime,
    this.categoryId,
    this.recurrenceRuleId,
    this.originalRecurrenceDate,
    this.dstAdjustment = DstAdjustment.none,
    this.isCompleted = false,
    this.isOverdue = false,
    this.isOverlapping = false,
  });

  final String projectionId;
  final String sourceId;
  final CalendarSourceModule sourceModule;
  final String title;
  final String subtitle;
  final CalendarTimeSemantics timeSemantics;
  final LocalDate localDate;
  final LocalDate endLocalDate;
  final bool isAllDay;
  final LocalWallTime? startWallTime;
  final LocalWallTime? endWallTime;
  final DateTime startUtc;
  final DateTime endUtc;
  final String ianaTimezone;
  final String routePath;
  final String statusLabel;
  final String? categoryId;
  final String? recurrenceRuleId;
  final LocalDate? originalRecurrenceDate;
  final DstAdjustment dstAdjustment;
  final bool isCompleted;
  final bool isOverdue;
  final bool isOverlapping;

  CalendarProjectedItem copyWith({bool? isOverlapping}) {
    return CalendarProjectedItem(
      projectionId: projectionId,
      sourceId: sourceId,
      sourceModule: sourceModule,
      title: title,
      subtitle: subtitle,
      timeSemantics: timeSemantics,
      localDate: localDate,
      endLocalDate: endLocalDate,
      isAllDay: isAllDay,
      startWallTime: startWallTime,
      endWallTime: endWallTime,
      startUtc: startUtc,
      endUtc: endUtc,
      ianaTimezone: ianaTimezone,
      routePath: routePath,
      statusLabel: statusLabel,
      categoryId: categoryId,
      recurrenceRuleId: recurrenceRuleId,
      originalRecurrenceDate: originalRecurrenceDate,
      dstAdjustment: dstAdjustment,
      isCompleted: isCompleted,
      isOverdue: isOverdue,
      isOverlapping: isOverlapping ?? this.isOverlapping,
    );
  }
}

/// Daily quiet hours window supporting daytime and overnight ranges (e.g., 22:00 -> 07:00).
final class QuietHoursWindow {
  const QuietHoursWindow({
    required this.startMinutesFromMidnight,
    required this.endMinutesFromMidnight,
  });

  final int startMinutesFromMidnight;
  final int endMinutesFromMidnight;

  bool containsMinuteOfDay(int minuteOfDay) {
    if (startMinutesFromMidnight == endMinutesFromMidnight) {
      return false;
    }
    if (startMinutesFromMidnight < endMinutesFromMidnight) {
      return minuteOfDay >= startMinutesFromMidnight &&
          minuteOfDay < endMinutesFromMidnight;
    }
    return minuteOfDay >= startMinutesFromMidnight ||
        minuteOfDay < endMinutesFromMidnight;
  }
}

/// Persisted calendar & reminder preferences (week start, timezone, quiet hours, permission fallback).
final class ReminderPreferenceConfig {
  ReminderPreferenceConfig({
    required this.updatedAtUtc,
    this.weekStartWeekday = DateTime.monday,
    this.preferredTimezone = 'UTC',
    this.use24HourFormat = true,
    this.quietHoursEnabled = true,
    this.quietHoursStartMinutes = 22 * 60,
    this.quietHoursEndMinutes = 7 * 60,
    this.defaultLeadMinutes = 15,
    this.permissionStatus = ReminderPermissionStatus.unsupported,
    this.enabledCategories = const {
      ReminderCategory.general,
      ReminderCategory.activity,
      ReminderCategory.learning,
      ReminderCategory.deadline,
      ReminderCategory.milestone,
      ReminderCategory.studySession,
    },
  }) {
    if (weekStartWeekday < 1 || weekStartWeekday > 7) {
      throw const ValidationException('weekStartWeekday must be 1..7.');
    }
    resolveIanaLocation(preferredTimezone);
    if (defaultLeadMinutes < 0) {
      throw const ValidationException('defaultLeadMinutes cannot be negative.');
    }
  }

  final int weekStartWeekday;
  final String preferredTimezone;
  final bool use24HourFormat;
  final bool quietHoursEnabled;
  final int quietHoursStartMinutes;
  final int quietHoursEndMinutes;
  final int defaultLeadMinutes;
  final ReminderPermissionStatus permissionStatus;
  final Set<ReminderCategory> enabledCategories;
  final DateTime updatedAtUtc;

  QuietHoursWindow? get quietHoursWindow => quietHoursEnabled
      ? QuietHoursWindow(
          startMinutesFromMidnight: quietHoursStartMinutes,
          endMinutesFromMidnight: quietHoursEndMinutes,
        )
      : null;

  ReminderPreferenceConfig copyWith({
    int? weekStartWeekday,
    String? preferredTimezone,
    bool? use24HourFormat,
    bool? quietHoursEnabled,
    int? quietHoursStartMinutes,
    int? quietHoursEndMinutes,
    int? defaultLeadMinutes,
    ReminderPermissionStatus? permissionStatus,
    Set<ReminderCategory>? enabledCategories,
    DateTime? updatedAtUtc,
  }) {
    return ReminderPreferenceConfig(
      weekStartWeekday: weekStartWeekday ?? this.weekStartWeekday,
      preferredTimezone: preferredTimezone ?? this.preferredTimezone,
      use24HourFormat: use24HourFormat ?? this.use24HourFormat,
      quietHoursEnabled: quietHoursEnabled ?? this.quietHoursEnabled,
      quietHoursStartMinutes:
          quietHoursStartMinutes ?? this.quietHoursStartMinutes,
      quietHoursEndMinutes: quietHoursEndMinutes ?? this.quietHoursEndMinutes,
      defaultLeadMinutes: defaultLeadMinutes ?? this.defaultLeadMinutes,
      permissionStatus: permissionStatus ?? this.permissionStatus,
      enabledCategories: enabledCategories ?? this.enabledCategories,
      updatedAtUtc: updatedAtUtc ?? this.updatedAtUtc,
    );
  }
}

/// Persistent reminder targeting a canonical record with explicit dedup and delivery tracking.
final class ReminderRecord {
  ReminderRecord({
    required this.id,
    required String title,
    required this.category,
    required this.triggerType,
    required this.scheduledForUtc,
    required this.effectiveDeliveryUtc,
    required String deduplicationKey,
    required this.lifecycle,
    this.offsetMinutesBefore,
    this.exactScheduledUtc,
    this.deferredByQuietHours = false,
    this.deliveryStatus = ReminderDeliveryStatus.scheduled,
    this.snoozedUntilUtc,
    this.deliveredAtUtc,
    this.dismissedAtUtc,
    this.lastEvaluatedUtc,
    this.calendarEventId,
    this.activityId,
    this.learningItemId,
    this.goalId,
    this.milestoneId,
    this.projectId,
    this.taskId,
    this.routineTemplateId,
  }) : title = InputValidators.requireNonEmpty(title, field: 'reminder.title'),
       deduplicationKey = InputValidators.requireNonEmpty(
         deduplicationKey,
         field: 'reminder.deduplicationKey',
       ) {
    InputValidators.requireUuid(id, field: 'reminder.id');
    if (triggerType == ReminderTriggerType.relativeBefore &&
        (offsetMinutesBefore == null || offsetMinutesBefore! < 0)) {
      throw const ValidationException(
        'Relative reminders require non-negative offsetMinutesBefore.',
        field: 'reminder.offsetMinutesBefore',
      );
    }
    if (triggerType == ReminderTriggerType.exactDateTime &&
        exactScheduledUtc == null) {
      throw const ValidationException(
        'Exact reminders require exactScheduledUtc.',
        field: 'reminder.exactScheduledUtc',
      );
    }
    final fkCount = [
      calendarEventId,
      activityId,
      learningItemId,
      goalId,
      milestoneId,
      projectId,
      taskId,
      routineTemplateId,
    ].whereType<String>().length;
    if (fkCount == 0) {
      throw const ValidationException(
        'Reminder must reference a target calendar event, activity, learning item, goal, milestone, project, task, or routine.',
        field: 'reminder.target',
      );
    }
  }

  final String id;
  final String title;
  final ReminderCategory category;
  final ReminderTriggerType triggerType;
  final int? offsetMinutesBefore;
  final DateTime? exactScheduledUtc;
  final DateTime scheduledForUtc;
  final DateTime effectiveDeliveryUtc;
  final bool deferredByQuietHours;
  final ReminderDeliveryStatus deliveryStatus;
  final String deduplicationKey;
  final DateTime? snoozedUntilUtc;
  final DateTime? deliveredAtUtc;
  final DateTime? dismissedAtUtc;
  final DateTime? lastEvaluatedUtc;
  final String? calendarEventId;
  final String? activityId;
  final String? learningItemId;
  final String? goalId;
  final String? milestoneId;
  final String? projectId;
  final String? taskId;
  final String? routineTemplateId;
  final LifecycleMetadata lifecycle;

  /// Best-effort reminder delivery NEVER marks the underlying entity completed.
  bool get impliesEntityCompletion => false;

  String get targetSummaryId =>
      calendarEventId ??
      activityId ??
      learningItemId ??
      goalId ??
      milestoneId ??
      projectId ??
      taskId ??
      routineTemplateId!;

  ReminderRecord copyWith({
    String? title,
    ReminderCategory? category,
    ReminderTriggerType? triggerType,
    int? offsetMinutesBefore,
    DateTime? exactScheduledUtc,
    DateTime? scheduledForUtc,
    DateTime? effectiveDeliveryUtc,
    bool? deferredByQuietHours,
    ReminderDeliveryStatus? deliveryStatus,
    String? deduplicationKey,
    DateTime? snoozedUntilUtc,
    bool clearSnoozedUntil = false,
    DateTime? deliveredAtUtc,
    DateTime? dismissedAtUtc,
    DateTime? lastEvaluatedUtc,
    LifecycleMetadata? lifecycle,
  }) {
    return ReminderRecord(
      id: id,
      title: title ?? this.title,
      category: category ?? this.category,
      triggerType: triggerType ?? this.triggerType,
      offsetMinutesBefore: offsetMinutesBefore ?? this.offsetMinutesBefore,
      exactScheduledUtc: exactScheduledUtc ?? this.exactScheduledUtc,
      scheduledForUtc: scheduledForUtc ?? this.scheduledForUtc,
      effectiveDeliveryUtc: effectiveDeliveryUtc ?? this.effectiveDeliveryUtc,
      deferredByQuietHours: deferredByQuietHours ?? this.deferredByQuietHours,
      deliveryStatus: deliveryStatus ?? this.deliveryStatus,
      deduplicationKey: deduplicationKey ?? this.deduplicationKey,
      snoozedUntilUtc: clearSnoozedUntil
          ? null
          : (snoozedUntilUtc ?? this.snoozedUntilUtc),
      deliveredAtUtc: deliveredAtUtc ?? this.deliveredAtUtc,
      dismissedAtUtc: dismissedAtUtc ?? this.dismissedAtUtc,
      lastEvaluatedUtc: lastEvaluatedUtc ?? this.lastEvaluatedUtc,
      calendarEventId: calendarEventId,
      activityId: activityId,
      learningItemId: learningItemId,
      goalId: goalId,
      milestoneId: milestoneId,
      projectId: projectId,
      taskId: taskId,
      routineTemplateId: routineTemplateId,
      lifecycle: lifecycle ?? this.lifecycle,
    );
  }
}

/// Immutable audit event in reminder delivery / snooze / cancel / missed lifecycle.
final class ReminderHistoryRecord {
  ReminderHistoryRecord({
    required this.id,
    required this.reminderId,
    required this.status,
    required String summary,
    required this.occurredAtUtc,
  }) : summary = InputValidators.requireNonEmpty(
         summary,
         field: 'reminderHistory.summary',
       ) {
    InputValidators.requireUuid(id, field: 'reminderHistory.id');
    InputValidators.requireUuid(
      reminderId,
      field: 'reminderHistory.reminderId',
    );
  }

  final String id;
  final String reminderId;
  final ReminderDeliveryStatus status;
  final String summary;
  final DateTime occurredAtUtc;
}
