import 'package:flutter_test/flutter_test.dart';
import 'package:poc_harness/poc05_focus.dart';

void main() {
  group('POC-05 Focus Session Interruption & Clock Recovery', () {
    test('rejects duplicate active sessions and invalid state transitions', () {
      final t0 = DateTime.utc(2026, 12, 13, 9, 0);
      final active = FocusSessionAggregate.start(
        sessionId: 's1',
        firstSegmentId: 'seg1',
        nowUtc: t0,
        hasAnotherActiveSession: false,
      );

      expect(
        () => FocusSessionAggregate.start(
          sessionId: 's2',
          firstSegmentId: 'seg2',
          nowUtc: t0.add(const Duration(minutes: 1)),
          hasAnotherActiveSession: true,
        ),
        throwsA(isA<FocusDomainException>()),
      );

      // Cannot resume an already active session.
      expect(
        () => active.resume(newSegmentId: 'segX', nowUtc: t0),
        throwsA(isA<FocusDomainException>()),
      );

      final finished = active.finish(
        nowUtc: t0.add(const Duration(minutes: 25)),
      );
      expect(finished.status, FocusSessionStatus.completed);
      expect(finished.verifiedActiveDuration, const Duration(minutes: 25));

      // Cannot pause or cancel a completed session.
      expect(
        () => finished.pause(nowUtc: t0.add(const Duration(minutes: 26))),
        throwsA(isA<FocusDomainException>()),
      );
      expect(
        () => finished.cancel(nowUtc: t0.add(const Duration(minutes: 26))),
        throwsA(isA<FocusDomainException>()),
      );
    });

    test('never silently counts interruption gap as verified active time after crash', () {
      final t0 = DateTime.utc(2026, 12, 13, 10, 0);
      final heartbeat = t0.add(const Duration(minutes: 12));
      final reopen = t0.add(const Duration(hours: 3));

      final crashed = FocusSessionAggregate(
        id: 's-crash',
        status: FocusSessionStatus.active,
        lastHeartbeatUtc: heartbeat,
        segments: [
          FocusSegmentRecord(
            id: 'seg-1',
            kind: FocusSegmentKind.activeWork,
            startedAtUtc: t0,
          ),
        ],
      );

      final recovered = crashed.recoverAfterInterruption(
        recoveryNowUtc: reopen,
        gapSegmentId: 'seg-gap',
      );

      expect(recovered.status, FocusSessionStatus.needsRecovery);
      expect(recovered.verifiedActiveDuration, const Duration(minutes: 12));
      expect(
        recovered.uncertainDuration,
        const Duration(hours: 2, minutes: 48),
      );

      // If user discards the uncertain gap, verified active duration stays 12m.
      final resolvedDiscard = recovered.resolveRecovery(
        confirmUncertainAsActive: false,
        nowUtc: reopen.add(const Duration(seconds: 10)),
      );
      expect(
        resolvedDiscard.verifiedActiveDuration,
        const Duration(minutes: 12),
      );
    });

    test('flags wall-clock jumps and backward clock changes as uncertain', () {
      final t0 = DateTime.utc(2026, 12, 13, 11, 0);
      final active = FocusSessionAggregate.start(
        sessionId: 's-clock',
        firstSegmentId: 'seg-1',
        nowUtc: t0,
        hasAnotherActiveSession: false,
      );

      // Simulate user changing device clock forward by 2 hours while monotonic time was 5 minutes.
      final pausedAfterJump = active.pause(
        nowUtc: t0.add(const Duration(hours: 2)),
        monotonicDelta: const Duration(minutes: 5),
      );

      expect(pausedAfterJump.segments.first.isUncertain, isTrue);
      expect(pausedAfterJump.verifiedActiveDuration, Duration.zero);
      expect(pausedAfterJump.uncertainDuration, const Duration(hours: 2));

      // Simulate backward clock jump on resume->finish.
      final resumed = pausedAfterJump.resume(
        newSegmentId: 'seg-2',
        nowUtc: t0.add(const Duration(hours: 2, minutes: 1)),
      );
      final finishedBackward = resumed.finish(
        nowUtc: t0.add(const Duration(minutes: 30)),
      );
      expect(finishedBackward.segments.last.isUncertain, isTrue);
      expect(
        finishedBackward.segments.last.uncertaintyReason,
        'clock_jumped_backward',
      );
    });
  });
}
