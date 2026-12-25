import 'dart:math' as math;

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

enum ActivitySessionStatus {
  active,
  paused,
  needsRecovery,
  completed,
  cancelled,
}

enum ActivitySessionTransitionKind {
  started,
  paused,
  resumed,
  heartbeat,
  interruptedDetected,
  recoveredContinue,
  recoveredFinish,
  confirmedGap,
  cancelled,
  corrected,
}

enum ActivitySessionRecoveryResolution {
  discardedGap,
  confirmedActive,
  continuedActive,
  manualCorrected,
  cancelled,
}

/// Immutable append-only state/interval audit event for an [ActivitySession].
final class ActivitySessionTransition {
  ActivitySessionTransition({
    required this.id,
    required this.sessionId,
    required this.kind,
    required this.occurredAtUtc,
    int deltaActiveSeconds = 0,
    int deltaPausedSeconds = 0,
    int uncertainSeconds = 0,
    this.note = '',
    this.idempotencyKey,
  }) : deltaActiveSeconds = math.max(0, deltaActiveSeconds),
       deltaPausedSeconds = math.max(0, deltaPausedSeconds),
       uncertainSeconds = math.max(0, uncertainSeconds) {
    InputValidators.requireUuid(id, field: 'activitySessionTransition.id');
    InputValidators.requireUuid(
      sessionId,
      field: 'activitySessionTransition.sessionId',
    );
  }

  final String id;
  final String sessionId;
  final ActivitySessionTransitionKind kind;
  final DateTime occurredAtUtc;
  final int deltaActiveSeconds;
  final int deltaPausedSeconds;
  final int uncertainSeconds;
  final String note;
  final String? idempotencyKey;
}

/// Immutable manual duration correction audit record for an [ActivitySession].
final class ActivitySessionCorrection {
  ActivitySessionCorrection({
    required this.id,
    required this.sessionId,
    required int previousActiveSeconds,
    required int newActiveSeconds,
    required String reason,
    required this.correctedAtUtc,
  }) : previousActiveSeconds = math.max(0, previousActiveSeconds),
       newActiveSeconds = math.max(0, newActiveSeconds),
       reason = InputValidators.requireNonEmpty(
         reason,
         field: 'activitySessionCorrection.reason',
       ) {
    InputValidators.requireUuid(id, field: 'activitySessionCorrection.id');
    InputValidators.requireUuid(
      sessionId,
      field: 'activitySessionCorrection.sessionId',
    );
  }

  final String id;
  final String sessionId;
  final int previousActiveSeconds;
  final int newActiveSeconds;
  final String reason;
  final DateTime correctedAtUtc;
}

/// Durable, crash-recoverable session linked to an activity or habit.
///
/// Clearly separates planned duration, wall-clock elapsed span, verified
/// active duration, paused duration, unverified crash/offline gaps, and
/// manually corrected duration while preserving parent activity snapshots.
final class ActivitySession {
  ActivitySession({
    required this.id,
    required this.activityId,
    required DateTime startedAtUtc,
    DateTime? endedAtUtc,
    this.notesSnapshot = '',
    this.titleSnapshot = '',
    this.unitSnapshot = 'min',
    int? plannedDurationMinutes,
    ActivitySessionStatus? status,
    int? accumulatedActiveSeconds,
    int accumulatedPausedSeconds = 0,
    this.lastResumedAtUtc,
    this.pausedAtUtc,
    this.lastHeartbeatUtc,
    this.interruptedAtUtc,
    int uncertainGapSeconds = 0,
    this.interruptionReason,
    int? correctedActiveSeconds,
    this.correctionReason,
    this.recoveryResolution,
    this.timezoneName = 'UTC',
    int version = 1,
    DateTime? updatedAtUtc,
  }) : startedAtUtc = startedAtUtc.toUtc(),
       endedAtUtc = endedAtUtc?.toUtc(),
       plannedDurationMinutes =
           plannedDurationMinutes != null && plannedDurationMinutes > 0
           ? plannedDurationMinutes
           : null,
       status =
           status ??
           (endedAtUtc != null
               ? ActivitySessionStatus.completed
               : ActivitySessionStatus.active),
       accumulatedActiveSeconds = math.max(
         0,
         accumulatedActiveSeconds ??
             (endedAtUtc != null
                 ? math.max(0, endedAtUtc.difference(startedAtUtc).inSeconds)
                 : 0),
       ),
       accumulatedPausedSeconds = math.max(0, accumulatedPausedSeconds),
       uncertainGapSeconds = math.max(0, uncertainGapSeconds),
       correctedActiveSeconds = correctedActiveSeconds == null
           ? null
           : math.max(0, correctedActiveSeconds),
       version = version < 1 ? 1 : version,
       updatedAtUtc = (updatedAtUtc ?? endedAtUtc ?? startedAtUtc).toUtc() {
    InputValidators.requireUuid(id, field: 'activitySession.id');
    InputValidators.requireUuid(
      activityId,
      field: 'activitySession.activityId',
    );
    if (endedAtUtc != null && endedAtUtc.isBefore(startedAtUtc)) {
      throw const ValidationException(
        'ActivitySession endedAtUtc cannot precede startedAtUtc.',
      );
    }
  }

  final String id;
  final String activityId;
  final String titleSnapshot;
  final String unitSnapshot;
  final int? plannedDurationMinutes;
  final ActivitySessionStatus status;
  final DateTime startedAtUtc;
  final DateTime? endedAtUtc;
  final int accumulatedActiveSeconds;
  final int accumulatedPausedSeconds;
  final DateTime? lastResumedAtUtc;
  final DateTime? pausedAtUtc;
  final DateTime? lastHeartbeatUtc;
  final DateTime? interruptedAtUtc;
  final int uncertainGapSeconds;
  final String? interruptionReason;
  final int? correctedActiveSeconds;
  final String? correctionReason;
  final ActivitySessionRecoveryResolution? recoveryResolution;
  final String timezoneName;
  final String notesSnapshot;
  final int version;
  final DateTime updatedAtUtc;

  bool get isOpen =>
      status == ActivitySessionStatus.active ||
      status == ActivitySessionStatus.paused ||
      status == ActivitySessionStatus.needsRecovery;

  Duration? get plannedDuration => plannedDurationMinutes == null
      ? null
      : Duration(minutes: plannedDurationMinutes!);

  /// Verified active duration, excluding paused time and unconfirmed offline gaps.
  Duration verifiedActiveDurationAt(DateTime nowUtc) {
    if (correctedActiveSeconds != null) {
      return Duration(seconds: correctedActiveSeconds!);
    }
    var total = accumulatedActiveSeconds;
    if (status == ActivitySessionStatus.active) {
      final resumeAnchor = lastResumedAtUtc ?? startedAtUtc;
      final utc = nowUtc.toUtc();
      if (!utc.isBefore(resumeAnchor)) {
        total += utc.difference(resumeAnchor).inSeconds;
      }
    }
    return Duration(seconds: math.max(0, total));
  }

  /// Paused duration separate from verified active time.
  Duration pausedDurationAt(DateTime nowUtc) {
    var total = accumulatedPausedSeconds;
    if (status == ActivitySessionStatus.paused && pausedAtUtc != null) {
      final utc = nowUtc.toUtc();
      if (!utc.isBefore(pausedAtUtc!)) {
        total += utc.difference(pausedAtUtc!).inSeconds;
      }
    }
    return Duration(seconds: math.max(0, total));
  }

  /// Wall-clock span between [startedAtUtc] and end (or [nowUtc]), safe on clock skew.
  Duration elapsedWallDurationAt(DateTime nowUtc) {
    final end = (endedAtUtc ?? nowUtc).toUtc();
    if (end.isBefore(startedAtUtc)) return Duration.zero;
    return end.difference(startedAtUtc);
  }

  Duration get uncertainGapDuration => Duration(seconds: uncertainGapSeconds);

  /// Updates durable heartbeat without allowing backward device clock jumps to
  /// fabricate time. Returns updated session + any clock anomaly transition note.
  ({ActivitySession session, bool clockAnomaly}) recordHeartbeat(
    DateTime nowUtc,
  ) {
    if (status != ActivitySessionStatus.active) {
      return (session: this, clockAnomaly: false);
    }
    final utc = nowUtc.toUtc();
    final anchor = lastHeartbeatUtc ?? lastResumedAtUtc ?? startedAtUtc;
    if (utc.isBefore(anchor)) {
      return (
        session: detectCrashOrInterruption(
          utc,
          reason:
              'Device clock moved backward before active timer checkpoint (${anchor.toIso8601String()}).',
        ),
        clockAnomaly: true,
      );
    }
    return (
      session: copyWith(
        lastHeartbeatUtc: utc,
        updatedAtUtc: utc,
        bumpVersion: true,
      ),
      clockAnomaly: false,
    );
  }

  /// Pauses a running session and commits verified elapsed seconds.
  ({ActivitySession session, int deltaActiveSeconds}) pause(DateTime nowUtc) {
    if (status != ActivitySessionStatus.active) {
      throw const InvalidStateTransitionException(
        'Only an active activity session can be paused.',
      );
    }
    final utc = nowUtc.toUtc();
    final resumeAnchor = lastResumedAtUtc ?? startedAtUtc;
    final delta = utc.isBefore(resumeAnchor)
        ? 0
        : utc.difference(resumeAnchor).inSeconds;
    final next = copyWith(
      status: ActivitySessionStatus.paused,
      accumulatedActiveSeconds: accumulatedActiveSeconds + delta,
      clearLastResumedAtUtc: true,
      pausedAtUtc: utc,
      lastHeartbeatUtc: utc,
      updatedAtUtc: utc,
      bumpVersion: true,
    );
    return (session: next, deltaActiveSeconds: delta);
  }

  /// Resumes a paused session cleanly across pause/restart boundaries.
  ({ActivitySession session, int deltaPausedSeconds}) resume(DateTime nowUtc) {
    if (status != ActivitySessionStatus.paused) {
      throw const InvalidStateTransitionException(
        'Only a paused activity session can be resumed.',
      );
    }
    final utc = nowUtc.toUtc();
    final pauseStart = pausedAtUtc ?? utc;
    final deltaPaused = utc.isBefore(pauseStart)
        ? 0
        : utc.difference(pauseStart).inSeconds;
    final next = copyWith(
      status: ActivitySessionStatus.active,
      accumulatedPausedSeconds: accumulatedPausedSeconds + deltaPaused,
      clearPausedAtUtc: true,
      lastResumedAtUtc: utc,
      lastHeartbeatUtc: utc,
      updatedAtUtc: utc,
      bumpVersion: true,
    );
    return (session: next, deltaPausedSeconds: deltaPaused);
  }

  /// Detects an abrupt termination / process crash while running active.
  ///
  /// Commits ONLY time verified up to `checkpoint` (`lastHeartbeatUtc` or
  /// `lastResumedAtUtc`) into [accumulatedActiveSeconds] and isolates any
  /// offline elapsed gap into [uncertainGapSeconds] for explicit user review.
  ActivitySession detectCrashOrInterruption(
    DateTime recoveryNowUtc, {
    String? reason,
  }) {
    if (status != ActivitySessionStatus.active) {
      return this;
    }
    final utc = recoveryNowUtc.toUtc();
    final resumeAnchor = lastResumedAtUtc ?? startedAtUtc;
    final rawCheckpoint = lastHeartbeatUtc ?? resumeAnchor;
    final checkpoint = rawCheckpoint.isBefore(resumeAnchor)
        ? resumeAnchor
        : rawCheckpoint;

    var preCrashDelta = 0;
    var gapSeconds = 0;
    String resolvedReason;
    if (utc.isBefore(checkpoint)) {
      preCrashDelta = math.max(
        0,
        checkpoint.difference(resumeAnchor).inSeconds,
      );
      gapSeconds = 0;
      resolvedReason = reason ?? 'Clock skew detected on startup: recovery timestamp preceded last checkpoint.';
    } else {
      preCrashDelta = math.max(
        0,
        checkpoint.difference(resumeAnchor).inSeconds,
      );
      gapSeconds = math.max(0, utc.difference(checkpoint).inSeconds);
      resolvedReason = reason ?? 'Session was still running when app terminated; post-checkpoint interval awaiting confirmation.';
    }

    return copyWith(
      status: ActivitySessionStatus.needsRecovery,
      accumulatedActiveSeconds: accumulatedActiveSeconds + preCrashDelta,
      clearLastResumedAtUtc: true,
      clearPausedAtUtc: true,
      interruptedAtUtc: utc,
      uncertainGapSeconds: uncertainGapSeconds + gapSeconds,
      interruptionReason: resolvedReason,
      updatedAtUtc: utc,
      bumpVersion: true,
    );
  }

  /// Resolves a [needsRecovery] session strictly according to user intent.
  ActivitySession resolveRecovery({
    required ActivitySessionRecoveryResolution resolution,
    required DateTime nowUtc,
    int? manualActiveSeconds,
    String? correctionReasonOverride,
  }) {
    if (status != ActivitySessionStatus.needsRecovery) {
      throw const InvalidStateTransitionException(
        'Only a session awaiting recovery can be resolved.',
      );
    }
    final utc = nowUtc.toUtc();
    final safeEnd = utc.isBefore(startedAtUtc) ? startedAtUtc : utc;
    switch (resolution) {
      case ActivitySessionRecoveryResolution.discardedGap:
        return copyWith(
          status: ActivitySessionStatus.completed,
          endedAtUtc: safeEnd,
          clearCorrectedActiveSeconds: true,
          recoveryResolution: resolution,
          updatedAtUtc: utc,
          bumpVersion: true,
        );
      case ActivitySessionRecoveryResolution.continuedActive:
        return copyWith(
          status: ActivitySessionStatus.active,
          lastResumedAtUtc: utc,
          lastHeartbeatUtc: utc,
          uncertainGapSeconds: 0,
          clearInterruptionReason: true,
          clearInterruptedAtUtc: true,
          clearCorrectedActiveSeconds: true,
          recoveryResolution: resolution,
          updatedAtUtc: utc,
          bumpVersion: true,
        );
      case ActivitySessionRecoveryResolution.confirmedActive:
        return copyWith(
          status: ActivitySessionStatus.completed,
          accumulatedActiveSeconds:
              accumulatedActiveSeconds + uncertainGapSeconds,
          uncertainGapSeconds: 0,
          endedAtUtc: safeEnd,
          clearCorrectedActiveSeconds: true,
          recoveryResolution: resolution,
          updatedAtUtc: utc,
          bumpVersion: true,
        );
      case ActivitySessionRecoveryResolution.manualCorrected:
        if (manualActiveSeconds == null || manualActiveSeconds < 0) {
          throw const ValidationException(
            'Corrected active duration must be non-negative.',
          );
        }
        final cleanReason = InputValidators.requireNonEmpty(
          correctionReasonOverride ?? 'Recovered session adjustment',
          field: 'correctionReason',
        );
        return copyWith(
          status: ActivitySessionStatus.completed,
          endedAtUtc: safeEnd,
          correctedActiveSeconds: manualActiveSeconds,
          correctionReason: cleanReason,
          recoveryResolution: resolution,
          updatedAtUtc: utc,
          bumpVersion: true,
        );
      case ActivitySessionRecoveryResolution.cancelled:
        return copyWith(
          status: ActivitySessionStatus.cancelled,
          endedAtUtc: safeEnd,
          recoveryResolution: resolution,
          updatedAtUtc: utc,
          bumpVersion: true,
        );
    }
  }

  /// Finishes an active or paused session using verified recorded active seconds.
  ({ActivitySession session, int deltaActiveSeconds, int deltaPausedSeconds})
  finish(DateTime nowUtc) {
    if (!isOpen) {
      throw const InvalidStateTransitionException(
        'Session is already stopped.',
      );
    }
    if (status == ActivitySessionStatus.needsRecovery) {
      throw const InvalidStateTransitionException(
        'Resolve interrupted session recovery decision before finishing.',
      );
    }
    final utc = nowUtc.toUtc();
    final safeEnd = utc.isBefore(startedAtUtc) ? startedAtUtc : utc;
    var deltaActive = 0;
    var deltaPaused = 0;
    if (status == ActivitySessionStatus.active) {
      final resumeAnchor = lastResumedAtUtc ?? startedAtUtc;
      deltaActive = utc.isBefore(resumeAnchor)
          ? 0
          : utc.difference(resumeAnchor).inSeconds;
    } else if (status == ActivitySessionStatus.paused && pausedAtUtc != null) {
      deltaPaused = utc.isBefore(pausedAtUtc!)
          ? 0
          : utc.difference(pausedAtUtc!).inSeconds;
    }
    final next = copyWith(
      status: ActivitySessionStatus.completed,
      endedAtUtc: safeEnd,
      accumulatedActiveSeconds: accumulatedActiveSeconds + deltaActive,
      accumulatedPausedSeconds: accumulatedPausedSeconds + deltaPaused,
      clearLastResumedAtUtc: true,
      clearPausedAtUtc: true,
      lastHeartbeatUtc: utc,
      updatedAtUtc: utc,
      bumpVersion: true,
    );
    return (
      session: next,
      deltaActiveSeconds: deltaActive,
      deltaPausedSeconds: deltaPaused,
    );
  }

  /// Explicitly cancels an open session without claiming activity completion.
  ActivitySession cancel(DateTime nowUtc) {
    if (!isOpen) {
      throw const InvalidStateTransitionException(
        'Only open sessions can be cancelled.',
      );
    }
    final utc = nowUtc.toUtc();
    final safeEnd = utc.isBefore(startedAtUtc) ? startedAtUtc : utc;
    return copyWith(
      status: ActivitySessionStatus.cancelled,
      endedAtUtc: safeEnd,
      clearLastResumedAtUtc: true,
      clearPausedAtUtc: true,
      updatedAtUtc: utc,
      bumpVersion: true,
    );
  }

  /// Manually overrides verified active duration with mandatory reason audit.
  ActivitySession applyManualCorrection({
    required int newActiveSeconds,
    required String reason,
    required DateTime nowUtc,
  }) {
    if (status == ActivitySessionStatus.cancelled) {
      throw const InvalidStateTransitionException(
        'Cancelled sessions cannot be manually corrected.',
      );
    }
    if (newActiveSeconds < 0) {
      throw const ValidationException(
        'Corrected duration cannot be negative.',
        field: 'activitySession.correctedActiveSeconds',
      );
    }
    final cleanReason = InputValidators.requireNonEmpty(
      reason,
      field: 'activitySession.correctionReason',
    );
    final utc = nowUtc.toUtc();
    final safeEnd =
        endedAtUtc ?? (utc.isBefore(startedAtUtc) ? startedAtUtc : utc);
    return copyWith(
      status:
          status == ActivitySessionStatus.needsRecovery ||
              status == ActivitySessionStatus.active ||
              status == ActivitySessionStatus.paused
          ? ActivitySessionStatus.completed
          : status,
      endedAtUtc: safeEnd,
      correctedActiveSeconds: newActiveSeconds,
      correctionReason: cleanReason,
      clearLastResumedAtUtc: true,
      clearPausedAtUtc: true,
      updatedAtUtc: utc,
      bumpVersion: true,
    );
  }

  ActivitySession copyWith({
    String? titleSnapshot,
    String? unitSnapshot,
    int? plannedDurationMinutes,
    ActivitySessionStatus? status,
    DateTime? endedAtUtc,
    int? accumulatedActiveSeconds,
    int? accumulatedPausedSeconds,
    DateTime? lastResumedAtUtc,
    bool clearLastResumedAtUtc = false,
    DateTime? pausedAtUtc,
    bool clearPausedAtUtc = false,
    DateTime? lastHeartbeatUtc,
    DateTime? interruptedAtUtc,
    bool clearInterruptedAtUtc = false,
    int? uncertainGapSeconds,
    String? interruptionReason,
    bool clearInterruptionReason = false,
    int? correctedActiveSeconds,
    bool clearCorrectedActiveSeconds = false,
    String? correctionReason,
    ActivitySessionRecoveryResolution? recoveryResolution,
    String? timezoneName,
    String? notesSnapshot,
    DateTime? updatedAtUtc,
    bool bumpVersion = false,
  }) {
    return ActivitySession(
      id: id,
      activityId: activityId,
      titleSnapshot: titleSnapshot ?? this.titleSnapshot,
      unitSnapshot: unitSnapshot ?? this.unitSnapshot,
      plannedDurationMinutes:
          plannedDurationMinutes ?? this.plannedDurationMinutes,
      status: status ?? this.status,
      startedAtUtc: startedAtUtc,
      endedAtUtc: endedAtUtc ?? this.endedAtUtc,
      accumulatedActiveSeconds:
          accumulatedActiveSeconds ?? this.accumulatedActiveSeconds,
      accumulatedPausedSeconds:
          accumulatedPausedSeconds ?? this.accumulatedPausedSeconds,
      lastResumedAtUtc: clearLastResumedAtUtc
          ? null
          : (lastResumedAtUtc ?? this.lastResumedAtUtc),
      pausedAtUtc: clearPausedAtUtc ? null : (pausedAtUtc ?? this.pausedAtUtc),
      lastHeartbeatUtc: lastHeartbeatUtc ?? this.lastHeartbeatUtc,
      interruptedAtUtc: clearInterruptedAtUtc
          ? null
          : (interruptedAtUtc ?? this.interruptedAtUtc),
      uncertainGapSeconds: uncertainGapSeconds ?? this.uncertainGapSeconds,
      interruptionReason: clearInterruptionReason
          ? null
          : (interruptionReason ?? this.interruptionReason),
      correctedActiveSeconds: clearCorrectedActiveSeconds
          ? null
          : (correctedActiveSeconds ?? this.correctedActiveSeconds),
      correctionReason: clearCorrectedActiveSeconds
          ? null
          : (correctionReason ?? this.correctionReason),
      recoveryResolution: recoveryResolution ?? this.recoveryResolution,
      timezoneName: timezoneName ?? this.timezoneName,
      notesSnapshot: notesSnapshot ?? this.notesSnapshot,
      version: bumpVersion ? version + 1 : version,
      updatedAtUtc: updatedAtUtc ?? this.updatedAtUtc,
    );
  }
}
