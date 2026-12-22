import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/validation/input_validators.dart';

enum FocusSessionStatus { active, paused, needsRecovery, completed, cancelled }

enum FocusSegmentKind { activeWork, pausedBreak, uncertainGap }

enum FocusTimerMode { countdown, countUp }

/// Persisted timestamped interval inside a [FocusSession].
final class FocusSegment {
  FocusSegment({
    required this.id,
    required this.sessionId,
    required this.kind,
    required this.startedAtUtc,
    this.endedAtUtc,
    this.isUncertain = false,
    this.uncertaintyReason,
  }) {
    InputValidators.requireUuid(id, field: 'focusSegment.id');
    InputValidators.requireUuid(sessionId, field: 'focusSegment.sessionId');
  }

  final String id;
  final String sessionId;
  final FocusSegmentKind kind;
  final DateTime startedAtUtc;
  final DateTime? endedAtUtc;
  final bool isUncertain;
  final String? uncertaintyReason;

  Duration get duration {
    final end = endedAtUtc;
    if (end == null || end.isBefore(startedAtUtc)) return Duration.zero;
    return end.difference(startedAtUtc);
  }

  Duration durationAt(DateTime nowUtc) {
    final end = endedAtUtc ?? nowUtc.toUtc();
    if (end.isBefore(startedAtUtc)) return Duration.zero;
    return end.difference(startedAtUtc);
  }

  FocusSegment copyWith({
    FocusSegmentKind? kind,
    DateTime? endedAtUtc,
    bool? isUncertain,
    String? uncertaintyReason,
    bool clearUncertaintyReason = false,
  }) {
    return FocusSegment(
      id: id,
      sessionId: sessionId,
      kind: kind ?? this.kind,
      startedAtUtc: startedAtUtc,
      endedAtUtc: endedAtUtc ?? this.endedAtUtc,
      isUncertain: isUncertain ?? this.isUncertain,
      uncertaintyReason: clearUncertaintyReason
          ? null
          : (uncertaintyReason ?? this.uncertaintyReason),
    );
  }
}

/// Reusable, user-configurable focus preset (countdown or count-up, breaks, opt-in preferences).
final class FocusPreset {
  FocusPreset({
    required this.id,
    required String name,
    required this.focusMinutes,
    required this.shortBreakMinutes,
    required this.longBreakMinutes,
    required this.sessionsBeforeLongBreak,
    required this.lifecycle,
    this.timerMode = FocusTimerMode.countdown,
    this.autoStartBreak = false,
    this.soundEnabled = false,
    this.notificationsEnabled = false,
    this.isDefault = false,
  }) : name = InputValidators.requireNonEmpty(name, field: 'focusPreset.name') {
    InputValidators.requireUuid(id, field: 'focusPreset.id');
    if (focusMinutes < 1 || focusMinutes > 480) {
      throw const ValidationException(
        'Focus minutes must be between 1 and 480.',
        field: 'focusPreset.focusMinutes',
      );
    }
    if (shortBreakMinutes < 0 ||
        longBreakMinutes < 0 ||
        sessionsBeforeLongBreak < 1) {
      throw const ValidationException(
        'Break preferences must be non-negative with cycle >= 1.',
        field: 'focusPreset.breaks',
      );
    }
  }

  final String id;
  final String name;
  final int focusMinutes;
  final int shortBreakMinutes;
  final int longBreakMinutes;
  final int sessionsBeforeLongBreak;
  final FocusTimerMode timerMode;
  final bool autoStartBreak;
  final bool soundEnabled;
  final bool notificationsEnabled;
  final bool isDefault;
  final LifecycleMetadata lifecycle;

  FocusPreset copyWith({
    String? name,
    int? focusMinutes,
    int? shortBreakMinutes,
    int? longBreakMinutes,
    int? sessionsBeforeLongBreak,
    FocusTimerMode? timerMode,
    bool? autoStartBreak,
    bool? soundEnabled,
    bool? notificationsEnabled,
    bool? isDefault,
    LifecycleMetadata? lifecycle,
  }) {
    return FocusPreset(
      id: id,
      name: name ?? this.name,
      focusMinutes: focusMinutes ?? this.focusMinutes,
      shortBreakMinutes: shortBreakMinutes ?? this.shortBreakMinutes,
      longBreakMinutes: longBreakMinutes ?? this.longBreakMinutes,
      sessionsBeforeLongBreak:
          sessionsBeforeLongBreak ?? this.sessionsBeforeLongBreak,
      timerMode: timerMode ?? this.timerMode,
      autoStartBreak: autoStartBreak ?? this.autoStartBreak,
      soundEnabled: soundEnabled ?? this.soundEnabled,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      isDefault: isDefault ?? this.isDefault,
      lifecycle: lifecycle ?? this.lifecycle,
    );
  }
}

/// Immutable audit record whenever a user manually corrects a focus session duration.
final class FocusCorrectionRecord {
  FocusCorrectionRecord({
    required this.id,
    required this.sessionId,
    required this.previousVerifiedSeconds,
    required this.newVerifiedSeconds,
    required String reason,
    required this.correctedAtUtc,
  }) : reason = InputValidators.requireNonEmpty(
         reason,
         field: 'focusCorrection.reason',
       ) {
    InputValidators.requireUuid(id, field: 'focusCorrection.id');
    InputValidators.requireUuid(sessionId, field: 'focusCorrection.sessionId');
    if (previousVerifiedSeconds < 0 || newVerifiedSeconds < 0) {
      throw const ValidationException(
        'Duration seconds cannot be negative.',
        field: 'focusCorrection.seconds',
      );
    }
  }

  final String id;
  final String sessionId;
  final int previousVerifiedSeconds;
  final int newVerifiedSeconds;
  final String reason;
  final DateTime correctedAtUtc;
}

/// Focus session aggregate enforcing state transitions, break separation,
/// duplicate active-session rejection, and clock/crash recovery integrity.
final class FocusSession {
  FocusSession({
    required this.id,
    required this.status,
    required this.segments,
    required this.lifecycle,
    String title = 'Focus Session',
    this.notes = '',
    this.timerMode = FocusTimerMode.countdown,
    this.plannedFocusMinutes,
    this.plannedBreakMinutes,
    this.categoryId,
    this.linkedTaskId,
    this.linkedLearningItemId,
    this.linkedActivityId,
    this.linkedGoalId,
    this.linkedProjectId,
    this.linkedRoutineRunId,
    this.distractionFree = false,
    this.lastHeartbeatUtc,
  }) : title = InputValidators.requireNonEmpty(
         title,
         field: 'focusSession.title',
       ) {
    InputValidators.requireUuid(id, field: 'focusSession.id');
    if (plannedFocusMinutes != null && plannedFocusMinutes! < 1) {
      throw const ValidationException(
        'Planned focus minutes must be >= 1.',
        field: 'focusSession.plannedFocusMinutes',
      );
    }
    if (plannedBreakMinutes != null && plannedBreakMinutes! < 0) {
      throw const ValidationException(
        'Planned break minutes cannot be negative.',
        field: 'focusSession.plannedBreakMinutes',
      );
    }
  }

  final String id;
  final String title;
  final String notes;
  final FocusTimerMode timerMode;
  final int? plannedFocusMinutes;
  final int? plannedBreakMinutes;
  final FocusSessionStatus status;
  final List<FocusSegment> segments;
  final String? categoryId;
  final String? linkedTaskId;
  final String? linkedLearningItemId;
  final String? linkedActivityId;
  final String? linkedGoalId;
  final String? linkedProjectId;
  final String? linkedRoutineRunId;
  final bool distractionFree;
  final DateTime? lastHeartbeatUtc;
  final LifecycleMetadata lifecycle;

  /// Verified active work strictly excludes paused, break, cancelled, and uncertain segments.
  Duration get verifiedActiveDuration {
    var total = Duration.zero;
    for (final s in segments) {
      if (s.kind == FocusSegmentKind.activeWork &&
          !s.isUncertain &&
          s.endedAtUtc != null) {
        total += s.duration;
      }
    }
    return total;
  }

  /// Active duration at [nowUtc], adding only an unclosed non-uncertain work segment
  /// when running (never turning uncertain intervals into active work).
  Duration liveActiveDurationAt(DateTime nowUtc) {
    var total = verifiedActiveDuration;
    if (status == FocusSessionStatus.active) {
      for (final s in segments) {
        if (s.kind == FocusSegmentKind.activeWork &&
            !s.isUncertain &&
            s.endedAtUtc == null) {
          total += s.durationAt(nowUtc);
        }
      }
    }
    return total;
  }

  /// Tracked break duration separated from verified focus time.
  Duration get breakDuration {
    var total = Duration.zero;
    for (final s in segments) {
      if (s.kind == FocusSegmentKind.pausedBreak && s.endedAtUtc != null) {
        total += s.duration;
      }
    }
    return total;
  }

  bool get isOnBreak =>
      status == FocusSessionStatus.paused &&
      segments.any(
        (s) => s.kind == FocusSegmentKind.pausedBreak && s.endedAtUtc == null,
      );

  Duration liveBreakDurationAt(DateTime nowUtc) {
    var total = breakDuration;
    if (status == FocusSessionStatus.paused) {
      for (final s in segments) {
        if (s.kind == FocusSegmentKind.pausedBreak && s.endedAtUtc == null) {
          total += s.durationAt(nowUtc);
        }
      }
    }
    return total;
  }

  /// Unverified duration tracked separately for recovery review.
  Duration get uncertainDuration {
    var total = Duration.zero;
    for (final s in segments) {
      if ((s.kind == FocusSegmentKind.uncertainGap || s.isUncertain) &&
          s.endedAtUtc != null) {
        total += s.duration;
      }
    }
    return total;
  }

  /// Wall-clock span across recorded segments (clearly distinct from verified active time).
  Duration elapsedSpanAt(DateTime nowUtc) {
    if (segments.isEmpty) return Duration.zero;
    final firstStart = segments.first.startedAtUtc;
    final lastSeg = segments.last;
    final lastEnd = lastSeg.endedAtUtc ?? nowUtc.toUtc();
    if (lastEnd.isBefore(firstStart)) return Duration.zero;
    return lastEnd.difference(firstStart);
  }

  Duration? get plannedDuration => plannedFocusMinutes == null
      ? null
      : Duration(minutes: plannedFocusMinutes!);

  Duration? remainingCountdownAt(DateTime nowUtc) {
    final planned = plannedDuration;
    if (timerMode != FocusTimerMode.countdown || planned == null) return null;
    final rem = planned - liveActiveDurationAt(nowUtc);
    return rem.isNegative ? Duration.zero : rem;
  }

  bool isCountdownTargetReachedAt(DateTime nowUtc) {
    final planned = plannedDuration;
    if (timerMode != FocusTimerMode.countdown || planned == null) {
      return false;
    }
    return liveActiveDurationAt(nowUtc) >= planned;
  }

  static FocusSession start({
    required String sessionId,
    required String firstSegmentId,
    required DateTime nowUtc,
    required bool hasAnotherActiveSession,
    String title = 'Focus Session',
    String notes = '',
    FocusTimerMode timerMode = FocusTimerMode.countdown,
    int? plannedFocusMinutes,
    int? plannedBreakMinutes,
    String? categoryId,
    bool allowSimultaneous = false,
    String? linkedTaskId,
    String? linkedLearningItemId,
    String? linkedActivityId,
    String? linkedGoalId,
    String? linkedProjectId,
    String? linkedRoutineRunId,
    bool distractionFree = false,
  }) {
    if (hasAnotherActiveSession && !allowSimultaneous) {
      throw const DuplicateActiveSessionException(
        'Another active focus session is already running.',
      );
    }
    final utc = nowUtc.toUtc();
    return FocusSession(
      id: sessionId,
      title: title,
      notes: notes,
      timerMode: timerMode,
      plannedFocusMinutes: plannedFocusMinutes,
      plannedBreakMinutes: plannedBreakMinutes,
      status: FocusSessionStatus.active,
      categoryId: categoryId,
      linkedTaskId: linkedTaskId,
      linkedLearningItemId: linkedLearningItemId,
      linkedActivityId: linkedActivityId,
      linkedGoalId: linkedGoalId,
      linkedProjectId: linkedProjectId,
      linkedRoutineRunId: linkedRoutineRunId,
      distractionFree: distractionFree,
      lastHeartbeatUtc: utc,
      lifecycle: LifecycleMetadata.created(utc),
      segments: [
        FocusSegment(
          id: firstSegmentId,
          sessionId: sessionId,
          kind: FocusSegmentKind.activeWork,
          startedAtUtc: utc,
        ),
      ],
    );
  }

  FocusSession recordHeartbeat(DateTime nowUtc) {
    if (status != FocusSessionStatus.active && !isOnBreak) return this;
    final utc = nowUtc.toUtc();
    return copyWith(lastHeartbeatUtc: utc, lifecycle: lifecycle.touch(utc));
  }

  FocusSession pause({
    required DateTime nowUtc,
    Duration? monotonicDelta,
    Duration maxClockSkew = const Duration(seconds: 15),
    bool startBreak = false,
    String? breakSegmentId,
  }) {
    if (status != FocusSessionStatus.active) {
      throw InvalidStateTransitionException(
        'Cannot pause focus session from $status.',
      );
    }
    final utc = nowUtc.toUtc();
    final updated = List<FocusSegment>.of(segments);
    final openIdx = updated.lastIndexWhere((s) => s.endedAtUtc == null);
    if (openIdx >= 0) {
      updated[openIdx] = _closeActiveSegment(
        updated[openIdx],
        utc,
        monotonicDelta: monotonicDelta,
        maxClockSkew: maxClockSkew,
      );
    }
    if (startBreak && breakSegmentId != null) {
      updated.add(
        FocusSegment(
          id: breakSegmentId,
          sessionId: id,
          kind: FocusSegmentKind.pausedBreak,
          startedAtUtc: utc,
        ),
      );
    }
    return copyWith(
      status: FocusSessionStatus.paused,
      lastHeartbeatUtc: utc,
      lifecycle: lifecycle.touch(utc),
      segments: updated,
    );
  }

  FocusSession startBreak({
    required String breakSegmentId,
    required DateTime nowUtc,
  }) {
    if (status != FocusSessionStatus.paused || isOnBreak) {
      throw const InvalidStateTransitionException(
        'Break can only start from a paused session with no active break.',
      );
    }
    final utc = nowUtc.toUtc();
    return copyWith(
      lastHeartbeatUtc: utc,
      lifecycle: lifecycle.touch(utc),
      segments: [
        ...segments,
        FocusSegment(
          id: breakSegmentId,
          sessionId: id,
          kind: FocusSegmentKind.pausedBreak,
          startedAtUtc: utc,
        ),
      ],
    );
  }

  FocusSession endBreak({required DateTime nowUtc}) {
    if (!isOnBreak) return this;
    final utc = nowUtc.toUtc();
    final updated = List<FocusSegment>.of(segments);
    final openIdx = updated.lastIndexWhere(
      (s) => s.kind == FocusSegmentKind.pausedBreak && s.endedAtUtc == null,
    );
    if (openIdx >= 0) {
      final openBreak = updated[openIdx];
      updated[openIdx] = openBreak.copyWith(
        endedAtUtc: utc.isBefore(openBreak.startedAtUtc)
            ? openBreak.startedAtUtc
            : utc,
      );
    }
    return copyWith(
      lastHeartbeatUtc: utc,
      lifecycle: lifecycle.touch(utc),
      segments: updated,
    );
  }

  FocusSession resume({
    required String newSegmentId,
    required DateTime nowUtc,
  }) {
    if (status != FocusSessionStatus.paused) {
      throw InvalidStateTransitionException(
        'Cannot resume focus session from $status.',
      );
    }
    final utc = nowUtc.toUtc();
    final updated = List<FocusSegment>.of(segments);
    final openBreakIdx = updated.lastIndexWhere(
      (s) => s.kind == FocusSegmentKind.pausedBreak && s.endedAtUtc == null,
    );
    if (openBreakIdx >= 0) {
      final openBreak = updated[openBreakIdx];
      updated[openBreakIdx] = openBreak.copyWith(
        endedAtUtc: utc.isBefore(openBreak.startedAtUtc)
            ? openBreak.startedAtUtc
            : utc,
      );
    }
    updated.add(
      FocusSegment(
        id: newSegmentId,
        sessionId: id,
        kind: FocusSegmentKind.activeWork,
        startedAtUtc: utc,
      ),
    );
    return copyWith(
      status: FocusSessionStatus.active,
      lastHeartbeatUtc: utc,
      lifecycle: lifecycle.touch(utc),
      segments: updated,
    );
  }

  FocusSession finish({
    required DateTime nowUtc,
    Duration? monotonicDelta,
    Duration maxClockSkew = const Duration(seconds: 15),
  }) {
    if (status != FocusSessionStatus.active &&
        status != FocusSessionStatus.paused) {
      throw InvalidStateTransitionException(
        'Cannot finish focus session from $status.',
      );
    }
    final utc = nowUtc.toUtc();
    final updated = List<FocusSegment>.of(segments);
    final openIdx = updated.lastIndexWhere((s) => s.endedAtUtc == null);
    if (openIdx >= 0) {
      if (status == FocusSessionStatus.active) {
        updated[openIdx] = _closeActiveSegment(
          updated[openIdx],
          utc,
          monotonicDelta: monotonicDelta,
          maxClockSkew: maxClockSkew,
        );
      } else {
        final open = updated[openIdx];
        updated[openIdx] = open.copyWith(
          endedAtUtc: utc.isBefore(open.startedAtUtc) ? open.startedAtUtc : utc,
        );
      }
    }
    return copyWith(
      status: FocusSessionStatus.completed,
      lastHeartbeatUtc: utc,
      lifecycle: lifecycle.touch(utc),
      segments: updated,
    );
  }

  FocusSession cancel({required DateTime nowUtc}) {
    if (status == FocusSessionStatus.completed ||
        status == FocusSessionStatus.cancelled) {
      throw InvalidStateTransitionException(
        'Cannot cancel focus session from $status.',
      );
    }
    final utc = nowUtc.toUtc();
    final updated = List<FocusSegment>.of(segments);
    if (updated.isNotEmpty && updated.last.endedAtUtc == null) {
      final last = updated.last;
      final end = utc.isBefore(last.startedAtUtc) ? last.startedAtUtc : utc;
      updated[updated.length - 1] = last.copyWith(endedAtUtc: end);
    }
    return copyWith(
      status: FocusSessionStatus.cancelled,
      lastHeartbeatUtc: utc,
      lifecycle: lifecycle.touch(utc),
      segments: updated,
    );
  }

  FocusSession recoverAfterInterruption({
    required DateTime recoveryNowUtc,
    required String gapSegmentId,
  }) {
    final utc = recoveryNowUtc.toUtc();
    if (isOnBreak) {
      final updated = List<FocusSegment>.of(segments);
      final openIdx = updated.lastIndexWhere(
        (s) => s.kind == FocusSegmentKind.pausedBreak && s.endedAtUtc == null,
      );
      if (openIdx >= 0) {
        final openBreak = updated[openIdx];
        final verifiedBreakEnd = (lastHeartbeatUtc ?? openBreak.startedAtUtc)
            .toUtc();
        final clamped = verifiedBreakEnd.isBefore(openBreak.startedAtUtc)
            ? openBreak.startedAtUtc
            : verifiedBreakEnd;
        updated[openIdx] = openBreak.copyWith(endedAtUtc: clamped);
      }
      return copyWith(
        lastHeartbeatUtc: utc,
        lifecycle: lifecycle.touch(utc),
        segments: updated,
      );
    }

    final openIdx = segments.lastIndexWhere((s) => s.endedAtUtc == null);
    if (status != FocusSessionStatus.active || openIdx < 0) {
      return this;
    }

    final openSegment = segments[openIdx];
    final verifiedEnd = (lastHeartbeatUtc ?? openSegment.startedAtUtc).toUtc();
    final clampedVerifiedEnd = verifiedEnd.isBefore(openSegment.startedAtUtc)
        ? openSegment.startedAtUtc
        : verifiedEnd;

    final updated = List<FocusSegment>.of(segments);
    updated[openIdx] = openSegment.copyWith(endedAtUtc: clampedVerifiedEnd);

    if (utc.isAfter(clampedVerifiedEnd)) {
      updated.add(
        FocusSegment(
          id: gapSegmentId,
          sessionId: id,
          kind: FocusSegmentKind.uncertainGap,
          startedAtUtc: clampedVerifiedEnd,
          endedAtUtc: utc,
          isUncertain: true,
          uncertaintyReason: 'app_terminated_or_suspended',
        ),
      );
    }

    return copyWith(
      status: FocusSessionStatus.needsRecovery,
      lastHeartbeatUtc: utc,
      lifecycle: lifecycle.touch(utc),
      segments: updated,
    );
  }

  /// Resolves an interrupted session by either discarding uncertain time or
  /// explicitly confirming it as verified active work before resuming/finishing.
  FocusSession resolveRecovery({
    required bool confirmUncertainAsActive,
    required DateTime nowUtc,
  }) {
    if (status != FocusSessionStatus.needsRecovery) {
      throw InvalidStateTransitionException(
        'Cannot resolve recovery for session in state $status.',
      );
    }
    final utc = nowUtc.toUtc();
    final updated = segments.map((s) {
      if ((s.kind == FocusSegmentKind.uncertainGap || s.isUncertain) &&
          confirmUncertainAsActive) {
        return FocusSegment(
          id: s.id,
          sessionId: s.sessionId,
          kind: FocusSegmentKind.activeWork,
          startedAtUtc: s.startedAtUtc,
          endedAtUtc: s.endedAtUtc,
          isUncertain: false,
        );
      }
      return s;
    }).toList();

    return copyWith(
      status: FocusSessionStatus.paused,
      lastHeartbeatUtc: utc,
      lifecycle: lifecycle.touch(utc),
      segments: updated,
    );
  }

  /// Applies a manual verified-duration correction while preserving break/uncertain segments
  /// and returning both the updated session and an immutable [FocusCorrectionRecord].
  ({FocusSession session, FocusCorrectionRecord correction})
  applyManualCorrection({
    required String correctionId,
    required String fallbackSegmentId,
    required int newVerifiedSeconds,
    required String reason,
    required DateTime nowUtc,
  }) {
    if (newVerifiedSeconds < 0) {
      throw const ValidationException(
        'Corrected duration cannot be negative.',
        field: 'focusSession.correctedSeconds',
      );
    }
    final utc = nowUtc.toUtc();
    final previousSeconds = verifiedActiveDuration.inSeconds;
    final preservedNonActive = segments
        .where((s) => s.kind != FocusSegmentKind.activeWork || s.isUncertain)
        .toList();
    final anchorStart = segments.isNotEmpty
        ? segments.first.startedAtUtc
        : utc.subtract(Duration(seconds: newVerifiedSeconds));

    final correctedSegments = <FocusSegment>[
      if (newVerifiedSeconds > 0 || preservedNonActive.isEmpty)
        FocusSegment(
          id: fallbackSegmentId,
          sessionId: id,
          kind: FocusSegmentKind.activeWork,
          startedAtUtc: anchorStart,
          endedAtUtc: anchorStart.add(Duration(seconds: newVerifiedSeconds)),
        ),
      ...preservedNonActive,
    ];

    final correction = FocusCorrectionRecord(
      id: correctionId,
      sessionId: id,
      previousVerifiedSeconds: previousSeconds,
      newVerifiedSeconds: newVerifiedSeconds,
      reason: reason,
      correctedAtUtc: utc,
    );

    return (
      session: copyWith(
        segments: correctedSegments,
        lastHeartbeatUtc: utc,
        lifecycle: lifecycle.touch(utc),
      ),
      correction: correction,
    );
  }

  FocusSession copyWith({
    String? title,
    String? notes,
    FocusTimerMode? timerMode,
    int? plannedFocusMinutes,
    bool clearPlannedFocusMinutes = false,
    int? plannedBreakMinutes,
    bool clearPlannedBreakMinutes = false,
    FocusSessionStatus? status,
    List<FocusSegment>? segments,
    String? categoryId,
    bool clearCategory = false,
    String? linkedTaskId,
    String? linkedLearningItemId,
    String? linkedActivityId,
    String? linkedGoalId,
    String? linkedProjectId,
    String? linkedRoutineRunId,
    bool? distractionFree,
    DateTime? lastHeartbeatUtc,
    LifecycleMetadata? lifecycle,
  }) {
    return FocusSession(
      id: id,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      timerMode: timerMode ?? this.timerMode,
      plannedFocusMinutes: clearPlannedFocusMinutes
          ? null
          : (plannedFocusMinutes ?? this.plannedFocusMinutes),
      plannedBreakMinutes: clearPlannedBreakMinutes
          ? null
          : (plannedBreakMinutes ?? this.plannedBreakMinutes),
      status: status ?? this.status,
      segments: segments ?? this.segments,
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      linkedTaskId: linkedTaskId ?? this.linkedTaskId,
      linkedLearningItemId: linkedLearningItemId ?? this.linkedLearningItemId,
      linkedActivityId: linkedActivityId ?? this.linkedActivityId,
      linkedGoalId: linkedGoalId ?? this.linkedGoalId,
      linkedProjectId: linkedProjectId ?? this.linkedProjectId,
      linkedRoutineRunId: linkedRoutineRunId ?? this.linkedRoutineRunId,
      distractionFree: distractionFree ?? this.distractionFree,
      lastHeartbeatUtc: lastHeartbeatUtc ?? this.lastHeartbeatUtc,
      lifecycle: lifecycle ?? this.lifecycle,
    );
  }

  FocusSegment _closeActiveSegment(
    FocusSegment seg,
    DateTime nowUtc, {
    required Duration maxClockSkew,
    Duration? monotonicDelta,
  }) {
    if (nowUtc.isBefore(seg.startedAtUtc)) {
      return seg.copyWith(
        endedAtUtc: seg.startedAtUtc,
        isUncertain: true,
        uncertaintyReason: 'clock_jumped_backward',
      );
    }
    final wallDelta = nowUtc.difference(seg.startedAtUtc);
    if (monotonicDelta != null &&
        (wallDelta - monotonicDelta).abs() > maxClockSkew) {
      return seg.copyWith(
        endedAtUtc: nowUtc,
        isUncertain: true,
        uncertaintyReason: 'wall_vs_monotonic_clock_mismatch',
      );
    }
    return seg.copyWith(endedAtUtc: nowUtc);
  }
}
