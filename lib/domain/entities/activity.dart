import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/core/units/measurement.dart';
import 'package:activity_learning_tracker/core/validation/input_validators.dart';

enum ActivityKind { oneTime, recurring, habit, routineLinked }

/// Full lifecycle states for activities and occurrences.
enum ActivityExecutionStatus {
  notStarted,
  planned,
  inProgress,
  paused,
  completed,
  archived,
  cancelled,
  skipped,
  missed,
}

enum RecurrenceFrequency {
  daily,
  weekdays,
  weekly,
  monthly,
  yearly,
  customDays,
}

/// Monthly weekday selector, e.g., 2nd Monday (`nth: 2, weekday: 1`) or last Friday (`nth: -1, weekday: 5`).
final class NthWeekday {
  const NthWeekday({required this.nth, required this.weekday});

  final int nth;
  final int weekday;

  void validate() {
    if (weekday < 1 || weekday > 7) {
      throw const ValidationException('Weekday must be between 1 and 7.');
    }
    if (nth == 0 || nth < -1 || nth > 5) {
      throw const ValidationException('nth must be -1 or 1..5.');
    }
  }
}

/// RFC 5545-compatible recurrence rule anchored to an IANA timezone.
final class RecurrenceRule {
  RecurrenceRule({
    required this.id,
    required this.frequency,
    required this.interval,
    required this.startLocalDate,
    required this.wallTime,
    required this.ianaTimezone,
    this.untilLocalDate,
    this.maxOccurrences,
    this.byWeekdays = const {},
    this.byMonthDay,
    this.byNthWeekday,
    this.excludedDates = const {},
  }) {
    InputValidators.requireUuid(id, field: 'recurrenceRule.id');
    if (interval < 1) {
      throw const ValidationException('Recurrence interval must be >= 1.');
    }
    if (maxOccurrences != null && maxOccurrences! < 1) {
      throw const ValidationException('maxOccurrences must be >= 1.');
    }
    wallTime.validate();
    resolveIanaLocation(ianaTimezone);
    if (untilLocalDate != null &&
        untilLocalDate!.compareTo(startLocalDate) < 0) {
      throw const ValidationException(
        'untilLocalDate cannot precede startLocalDate.',
      );
    }
    if (byMonthDay != null && (byMonthDay! < 1 || byMonthDay! > 31)) {
      throw const ValidationException('byMonthDay must be 1..31.');
    }
    byNthWeekday?.validate();
  }

  final String id;
  final RecurrenceFrequency frequency;
  final int interval;
  final LocalDate startLocalDate;
  final LocalWallTime wallTime;
  final String ianaTimezone;
  final LocalDate? untilLocalDate;
  final int? maxOccurrences;
  final Set<int> byWeekdays;
  final int? byMonthDay;
  final NthWeekday? byNthWeekday;
  final Set<LocalDate> excludedDates;

  RecurrenceRule copyWith({
    RecurrenceFrequency? frequency,
    int? interval,
    LocalDate? startLocalDate,
    LocalWallTime? wallTime,
    String? ianaTimezone,
    LocalDate? untilLocalDate,
    bool clearUntil = false,
    int? maxOccurrences,
    bool clearMaxOccurrences = false,
    Set<int>? byWeekdays,
    int? byMonthDay,
    NthWeekday? byNthWeekday,
    Set<LocalDate>? excludedDates,
  }) {
    return RecurrenceRule(
      id: id,
      frequency: frequency ?? this.frequency,
      interval: interval ?? this.interval,
      startLocalDate: startLocalDate ?? this.startLocalDate,
      wallTime: wallTime ?? this.wallTime,
      ianaTimezone: ianaTimezone ?? this.ianaTimezone,
      untilLocalDate: clearUntil
          ? null
          : (untilLocalDate ?? this.untilLocalDate),
      maxOccurrences: clearMaxOccurrences
          ? null
          : (maxOccurrences ?? this.maxOccurrences),
      byWeekdays: byWeekdays ?? this.byWeekdays,
      byMonthDay: byMonthDay ?? this.byMonthDay,
      byNthWeekday: byNthWeekday ?? this.byNthWeekday,
      excludedDates: excludedDates ?? this.excludedDates,
    );
  }
}

/// Single-occurrence override without rewriting historical or future rules.
final class OccurrenceOverride {
  const OccurrenceOverride({
    required this.id,
    required this.ruleId,
    required this.originalDate,
    this.rescheduledDate,
    this.overrideWallTime,
    this.cancelled = false,
  });

  final String id;
  final String ruleId;
  final LocalDate originalDate;
  final LocalDate? rescheduledDate;
  final LocalWallTime? overrideWallTime;
  final bool cancelled;
}

/// Canonical Activity template / definition.
final class ActivityDefinition {
  ActivityDefinition({
    required this.id,
    required String title,
    required this.kind,
    required this.measurement,
    required this.lifecycle,
    this.description = '',
    this.categoryId,
    this.recurrenceRuleId,
    this.status = ActivityExecutionStatus.planned,
    this.isTemplate = false,
  }) : title = InputValidators.requireNonEmpty(title, field: 'activity.title') {
    InputValidators.requireUuid(id, field: 'activity.id');
    measurement.validate();
  }

  final String id;
  final String title;
  final String description;
  final ActivityKind kind;
  final MeasurementDefinition measurement;
  final String? categoryId;
  final String? recurrenceRuleId;
  final ActivityExecutionStatus status;
  final bool isTemplate;
  final LifecycleMetadata lifecycle;

  ActivityDefinition copyWith({
    String? title,
    String? description,
    ActivityKind? kind,
    MeasurementDefinition? measurement,
    String? categoryId,
    bool clearCategoryId = false,
    String? recurrenceRuleId,
    bool clearRecurrenceRuleId = false,
    ActivityExecutionStatus? status,
    bool? isTemplate,
    LifecycleMetadata? lifecycle,
  }) {
    return ActivityDefinition(
      id: id,
      title: title ?? this.title,
      description: description ?? this.description,
      kind: kind ?? this.kind,
      measurement: measurement ?? this.measurement,
      categoryId: clearCategoryId ? null : (categoryId ?? this.categoryId),
      recurrenceRuleId: clearRecurrenceRuleId
          ? null
          : (recurrenceRuleId ?? this.recurrenceRuleId),
      status: status ?? this.status,
      isTemplate: isTemplate ?? this.isTemplate,
      lifecycle: lifecycle ?? this.lifecycle,
    );
  }
}

/// Persisted occurrence instance (materialized when interacted with, never infinite).
final class ActivityOccurrence {
  ActivityOccurrence({
    required this.id,
    required this.activityId,
    required this.localDate,
    required this.scheduledUtc,
    required this.status,
    required this.lifecycle,
    this.recordedValue,
  }) {
    InputValidators.requireUuid(id, field: 'occurrence.id');
    InputValidators.requireUuid(activityId, field: 'occurrence.activityId');
  }

  final String id;
  final String activityId;
  final LocalDate localDate;
  final DateTime scheduledUtc;
  final ActivityExecutionStatus status;
  final double? recordedValue;
  final LifecycleMetadata lifecycle;

  /// Enforces invariant: missed occurrences must never become completed automatically.
  ActivityOccurrence markMissed(DateTime nowUtc) {
    if (status == ActivityExecutionStatus.completed) {
      throw const InvalidStateTransitionException(
        'Completed occurrence cannot be retroactively marked missed.',
      );
    }
    return ActivityOccurrence(
      id: id,
      activityId: activityId,
      localDate: localDate,
      scheduledUtc: scheduledUtc,
      status: ActivityExecutionStatus.missed,
      recordedValue: recordedValue,
      lifecycle: lifecycle.touch(nowUtc),
    );
  }

  /// Explicitly completes an occurrence (requires explicit user action, never auto-sweep).
  ActivityOccurrence complete({
    required DateTime nowUtc,
    double? value,
    MeasurementDefinition? measurement,
  }) {
    if (value != null && measurement != null) {
      measurement.validateValue(value);
    }
    return ActivityOccurrence(
      id: id,
      activityId: activityId,
      localDate: localDate,
      scheduledUtc: scheduledUtc,
      status: ActivityExecutionStatus.completed,
      recordedValue: value ?? recordedValue,
      lifecycle: lifecycle.touch(nowUtc),
    );
  }
}

/// Immutable historical completion event preserved even if template edits occur later.
final class ActivityCompletionEvent {
  ActivityCompletionEvent({
    required this.id,
    required this.activityId,
    required this.completedAtUtc,
    required this.titleSnapshot,
    required this.unitSnapshot,
    this.occurrenceId,
    this.numericValue,
  }) {
    InputValidators.requireUuid(id, field: 'completionEvent.id');
    InputValidators.requireUuid(
      activityId,
      field: 'completionEvent.activityId',
    );
  }

  final String id;
  final String activityId;
  final String? occurrenceId;
  final DateTime completedAtUtc;
  final String titleSnapshot;
  final String unitSnapshot;
  final double? numericValue;
}

/// Immutable correction audit entry updating current interpretation without erasing history.
final class ActivityCorrection {
  ActivityCorrection({
    required this.id,
    required this.occurrenceId,
    required this.previousStatus,
    required this.correctedStatus,
    required String reason,
    required this.correctedAtUtc,
    this.previousValue,
    this.correctedValue,
  }) : reason = InputValidators.requireNonEmpty(
         reason,
         field: 'correction.reason',
       ) {
    InputValidators.requireUuid(id, field: 'correction.id');
    InputValidators.requireUuid(occurrenceId, field: 'correction.occurrenceId');
  }

  final String id;
  final String occurrenceId;
  final ActivityExecutionStatus previousStatus;
  final ActivityExecutionStatus correctedStatus;
  final double? previousValue;
  final double? correctedValue;
  final String reason;
  final DateTime correctedAtUtc;
}

/// Persisted timestamped session linked to an activity.
final class ActivitySession {
  ActivitySession({
    required this.id,
    required this.activityId,
    required this.startedAtUtc,
    this.endedAtUtc,
    this.notesSnapshot = '',
  }) {
    InputValidators.requireUuid(id, field: 'activitySession.id');
    InputValidators.requireUuid(
      activityId,
      field: 'activitySession.activityId',
    );
    if (endedAtUtc != null && endedAtUtc!.isBefore(startedAtUtc)) {
      throw const ValidationException(
        'ActivitySession endedAtUtc cannot precede startedAtUtc.',
      );
    }
  }

  final String id;
  final String activityId;
  final DateTime startedAtUtc;
  final DateTime? endedAtUtc;
  final String notesSnapshot;
}
