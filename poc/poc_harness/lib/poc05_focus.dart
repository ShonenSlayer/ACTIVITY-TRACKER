enum FocusSessionStatus { active, paused, needsRecovery, completed, cancelled }

enum FocusSegmentKind { activeWork, pausedBreak, uncertainGap }

final class FocusDomainException implements Exception {
  const FocusDomainException(this.message);
  final String message;

  @override
  String toString() => 'FocusDomainException: $message';
}

/// Immutable persisted focus segment record.
final class FocusSegmentRecord {
  const FocusSegmentRecord({
    required this.id,
    required this.kind,
    required this.startedAtUtc,
    this.endedAtUtc,
    this.isUncertain = false,
    this.uncertaintyReason,
  });

  final String id;
  final FocusSegmentKind kind;
  final DateTime startedAtUtc;
  final DateTime? endedAtUtc;
  final bool isUncertain;
  final String? uncertaintyReason;

  Duration duration({DateTime? fallbackEndUtc}) {
    final end = endedAtUtc ?? fallbackEndUtc;
    if (end == null || end.isBefore(startedAtUtc)) {
      return Duration.zero;
    }
    return end.difference(startedAtUtc);
  }

  FocusSegmentRecord copyWith({
    DateTime? endedAtUtc,
    bool? isUncertain,
    String? uncertaintyReason,
  }) {
    return FocusSegmentRecord(
      id: id,
      kind: kind,
      startedAtUtc: startedAtUtc,
      endedAtUtc: endedAtUtc ?? this.endedAtUtc,
      isUncertain: isUncertain ?? this.isUncertain,
      uncertaintyReason: uncertaintyReason ?? this.uncertaintyReason,
    );
  }
}

/// Pure-Dart focus session aggregate enforcing state & clock-integrity rules.
final class FocusSessionAggregate {
  const FocusSessionAggregate({
    required this.id,
    required this.status,
    required this.segments,
    this.lastHeartbeatUtc,
  });

  final String id;
  final FocusSessionStatus status;
  final List<FocusSegmentRecord> segments;
  final DateTime? lastHeartbeatUtc;

  /// Verified active duration excludes paused, cancelled, and uncertain segments.
  Duration get verifiedActiveDuration {
    var total = Duration.zero;
    for (final s in segments) {
      if (s.kind == FocusSegmentKind.activeWork &&
          !s.isUncertain &&
          s.endedAtUtc != null) {
        total += s.duration();
      }
    }
    return total;
  }

  /// Uncertain duration tracked separately so unverified gaps never inflate metrics.
  Duration get uncertainDuration {
    var total = Duration.zero;
    for (final s in segments) {
      if ((s.kind == FocusSegmentKind.uncertainGap || s.isUncertain) &&
          s.endedAtUtc != null) {
        total += s.duration();
      }
    }
    return total;
  }

  static FocusSessionAggregate start({
    required String sessionId,
    required String firstSegmentId,
    required DateTime nowUtc,
    required bool hasAnotherActiveSession,
    bool allowSimultaneous = false,
  }) {
    if (hasAnotherActiveSession && !allowSimultaneous) {
      throw const FocusDomainException(
        'Cannot start a second active focus session while one is active.',
      );
    }
    return FocusSessionAggregate(
      id: sessionId,
      status: FocusSessionStatus.active,
      lastHeartbeatUtc: nowUtc,
      segments: [
        FocusSegmentRecord(
          id: firstSegmentId,
          kind: FocusSegmentKind.activeWork,
          startedAtUtc: nowUtc,
        ),
      ],
    );
  }

  FocusSessionAggregate pause({
    required DateTime nowUtc,
    Duration? monotonicDelta,
    Duration maxClockSkew = const Duration(seconds: 15),
  }) {
    if (status != FocusSessionStatus.active) {
      throw FocusDomainException('Cannot pause session in state $status.');
    }
    final current = segments.last;
    final closed = _closeActiveSegment(
      current,
      nowUtc,
      monotonicDelta: monotonicDelta,
      maxClockSkew: maxClockSkew,
    );
    return FocusSessionAggregate(
      id: id,
      status: FocusSessionStatus.paused,
      lastHeartbeatUtc: nowUtc,
      segments: [...segments.sublist(0, segments.length - 1), closed],
    );
  }

  FocusSessionAggregate resume({
    required String newSegmentId,
    required DateTime nowUtc,
  }) {
    if (status != FocusSessionStatus.paused) {
      throw FocusDomainException('Cannot resume session in state $status.');
    }
    return FocusSessionAggregate(
      id: id,
      status: FocusSessionStatus.active,
      lastHeartbeatUtc: nowUtc,
      segments: [
        ...segments,
        FocusSegmentRecord(
          id: newSegmentId,
          kind: FocusSegmentKind.activeWork,
          startedAtUtc: nowUtc,
        ),
      ],
    );
  }

  FocusSessionAggregate finish({
    required DateTime nowUtc,
    Duration? monotonicDelta,
    Duration maxClockSkew = const Duration(seconds: 15),
  }) {
    if (status != FocusSessionStatus.active &&
        status != FocusSessionStatus.paused) {
      throw FocusDomainException('Cannot finish session in state $status.');
    }
    final updated = List<FocusSegmentRecord>.of(segments);
    if (status == FocusSessionStatus.active && updated.isNotEmpty) {
      updated[updated.length - 1] = _closeActiveSegment(
        updated.last,
        nowUtc,
        monotonicDelta: monotonicDelta,
        maxClockSkew: maxClockSkew,
      );
    }
    return FocusSessionAggregate(
      id: id,
      status: FocusSessionStatus.completed,
      lastHeartbeatUtc: nowUtc,
      segments: updated,
    );
  }

  FocusSessionAggregate cancel({required DateTime nowUtc}) {
    if (status == FocusSessionStatus.completed ||
        status == FocusSessionStatus.cancelled) {
      throw FocusDomainException('Cannot cancel session in state $status.');
    }
    final updated = List<FocusSegmentRecord>.of(segments);
    if (updated.isNotEmpty && updated.last.endedAtUtc == null) {
      final last = updated.last;
      final end = nowUtc.isBefore(last.startedAtUtc)
          ? last.startedAtUtc
          : nowUtc;
      updated[updated.length - 1] = last.copyWith(endedAtUtc: end);
    }
    return FocusSessionAggregate(
      id: id,
      status: FocusSessionStatus.cancelled,
      lastHeartbeatUtc: nowUtc,
      segments: updated,
    );
  }

  /// Recovers an active session found open after abrupt app/process termination.
  FocusSessionAggregate recoverAfterInterruption({
    required DateTime recoveryNowUtc,
    required String gapSegmentId,
  }) {
    if (status != FocusSessionStatus.active ||
        segments.isEmpty ||
        segments.last.endedAtUtc != null) {
      return this;
    }

    final openSegment = segments.last;
    final verifiedEnd = lastHeartbeatUtc ?? openSegment.startedAtUtc;
    final clampedVerifiedEnd = verifiedEnd.isBefore(openSegment.startedAtUtc)
        ? openSegment.startedAtUtc
        : verifiedEnd;

    final closedVerified = openSegment.copyWith(endedAtUtc: clampedVerifiedEnd);
    final updated = [
      ...segments.sublist(0, segments.length - 1),
      closedVerified,
    ];

    if (recoveryNowUtc.isAfter(clampedVerifiedEnd)) {
      updated.add(
        FocusSegmentRecord(
          id: gapSegmentId,
          kind: FocusSegmentKind.uncertainGap,
          startedAtUtc: clampedVerifiedEnd,
          endedAtUtc: recoveryNowUtc,
          isUncertain: true,
          uncertaintyReason: 'app_terminated_or_suspended',
        ),
      );
    }

    return FocusSessionAggregate(
      id: id,
      status: FocusSessionStatus.needsRecovery,
      lastHeartbeatUtc: recoveryNowUtc,
      segments: updated,
    );
  }

  /// Resolves a recovered session by either discarding the uncertain gap or confirming partial active time.
  FocusSessionAggregate resolveRecovery({
    required bool confirmUncertainAsActive,
    required DateTime nowUtc,
  }) {
    if (status != FocusSessionStatus.needsRecovery) {
      throw FocusDomainException('Session is not awaiting recovery.');
    }
    final updated = segments.map((s) {
      if (s.kind == FocusSegmentKind.uncertainGap && confirmUncertainAsActive) {
        return FocusSegmentRecord(
          id: s.id,
          kind: FocusSegmentKind.activeWork,
          startedAtUtc: s.startedAtUtc,
          endedAtUtc: s.endedAtUtc,
          isUncertain: false,
        );
      }
      return s;
    }).toList();

    return FocusSessionAggregate(
      id: id,
      status: FocusSessionStatus.paused,
      lastHeartbeatUtc: nowUtc,
      segments: updated,
    );
  }

  FocusSegmentRecord _closeActiveSegment(
    FocusSegmentRecord seg,
    DateTime nowUtc, {
    Duration? monotonicDelta,
    required Duration maxClockSkew,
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
