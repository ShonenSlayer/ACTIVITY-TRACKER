import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/core/units/measurement.dart';
import 'package:activity_learning_tracker/core/validation/input_validators.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/focus.dart';
import 'package:activity_learning_tracker/domain/entities/goal.dart';
import 'package:activity_learning_tracker/domain/entities/learning.dart';
import 'package:activity_learning_tracker/domain/entities/note.dart';
import 'package:activity_learning_tracker/domain/policies/graph_cycle_policy.dart';
import 'package:activity_learning_tracker/domain/services/recurrence_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;

void main() {
  setUpAll(() {
    tzdata.initializeTimeZones();
  });

  test(
    'measurements validate ranges and reject incompatible unit aggregation',
    () {
      const minutes = MeasurementDefinition(
        kind: MeasurementKind.duration,
        unit: 'min',
        maxValue: 600,
      );
      minutes.validate();
      minutes.validateValue(45);
      expect(
        () => minutes.validateValue(-1),
        throwsA(isA<ValidationException>()),
      );
      expect(
        () => minutes.validateValue(700),
        throwsA(isA<ValidationException>()),
      );

      final sumMin = MeasurementValue.sumSameUnit([
        const MeasurementValue(
          kind: MeasurementKind.duration,
          unit: 'min',
          numericValue: 20,
        ),
        const MeasurementValue(
          kind: MeasurementKind.duration,
          unit: 'min',
          numericValue: 40,
        ),
      ]);
      expect(sumMin.numericValue, 60);

      expect(
        () => MeasurementValue.sumSameUnit([
          const MeasurementValue(
            kind: MeasurementKind.duration,
            unit: 'min',
            numericValue: 20,
          ),
          const MeasurementValue(
            kind: MeasurementKind.distance,
            unit: 'km',
            numericValue: 5,
          ),
        ]),
        throwsA(isA<IncompatibleUnitException>()),
      );
    },
  );

  test(
    'lifecycle transitions enforce archive, softDelete, and restore rules',
    () {
      final t0 = DateTime.utc(2026, 12, 13, 8, 0);
      final created = LifecycleMetadata.created(t0);
      expect(created.state, RecordLifecycleState.active);
      expect(created.version, 1);

      final archived = created.archive(t0.add(const Duration(minutes: 5)));
      expect(archived.state, RecordLifecycleState.archived);
      expect(archived.version, 2);

      final deleted = archived.softDelete(t0.add(const Duration(minutes: 10)));
      expect(deleted.state, RecordLifecycleState.deleted);
      expect(
        () => deleted.archive(t0),
        throwsA(isA<InvalidStateTransitionException>()),
      );

      final restored = deleted.restore(t0.add(const Duration(minutes: 15)));
      expect(restored.state, RecordLifecycleState.active);
      expect(restored.version, 4);
    },
  );

  test('recurrence handles DST gaps, folds, exceptions, and history-preserving series splits', () {
    final ny = resolveIanaLocation('America/New_York');
    final gap = resolveLocalDateTimeInZone(
      date: const LocalDate(2026, 3, 8),
      wallTime: const LocalWallTime(2, 30),
      location: ny,
    );
    expect(gap.adjustment, DstAdjustment.skippedGapShiftedForward);
    expect(gap.effectiveTime, const LocalWallTime(3, 30));

    final fold = resolveLocalDateTimeInZone(
      date: const LocalDate(2026, 11, 1),
      wallTime: const LocalWallTime(1, 30),
      location: ny,
    );
    expect(fold.adjustment, DstAdjustment.ambiguousFoldFirstOffset);

    final rule = RecurrenceRule(
      id: 'rule-1',
      frequency: RecurrenceFrequency.monthly,
      interval: 1,
      startLocalDate: const LocalDate(2026, 1, 1),
      wallTime: const LocalWallTime(18, 0),
      ianaTimezone: 'UTC',
      byNthWeekday: const NthWeekday(nth: -1, weekday: DateTime.friday),
      excludedDates: {const LocalDate(2026, 2, 27)},
    );
    final occs = RecurrenceEngine.generateOccurrences(
      rule: rule,
      rangeStart: const LocalDate(2026, 1, 1),
      rangeEnd: const LocalDate(2026, 3, 31),
    );
    expect(occs.map((o) => o.localDate.toIsoDate()), [
      '2026-01-30',
      '2026-03-27',
    ]);

    final split = RecurrenceEngine.splitSeries(
      original: rule,
      splitFromDate: const LocalDate(2026, 3, 1),
      newRuleId: 'rule-2',
    );
    expect(split.pastRule.untilLocalDate, const LocalDate(2026, 2, 28));
    expect(split.futureRule.startLocalDate, const LocalDate(2026, 3, 1));
  });

  test(
    'missed occurrences never auto-complete and DAG policy rejects cycles',
    () {
      final occ = ActivityOccurrence(
        id: 'occ-1',
        activityId: 'act-1',
        localDate: const LocalDate(2026, 12, 13),
        scheduledUtc: DateTime.utc(2026, 12, 13, 9),
        status: ActivityExecutionStatus.planned,
        lifecycle: LifecycleMetadata.created(DateTime.utc(2026, 12, 13)),
      );
      final missed = occ.markMissed(DateTime.utc(2026, 12, 14));
      expect(missed.status, ActivityExecutionStatus.missed);

      final done = occ.complete(nowUtc: DateTime.utc(2026, 12, 13, 9, 30));
      expect(
        () => done.markMissed(DateTime.utc(2026, 12, 14)),
        throwsA(isA<InvalidStateTransitionException>()),
      );

      final graph = <String, List<String>>{
        'A': ['B'],
        'B': ['C'],
      };
      // Diamond edge A -> C is valid DAG.
      GraphCyclePolicy.assertAcyclicEdge(
        fromId: 'A',
        toId: 'C',
        adjacency: graph,
      );
      // Closing C -> A creates a cycle.
      expect(
        () => GraphCyclePolicy.assertAcyclicEdge(
          fromId: 'C',
          toId: 'A',
          adjacency: graph,
        ),
        throwsA(isA<CycleDetectedException>()),
      );
    },
  );

  test('learning standalone items, goal basis explanations, focus integrity, and attachment security', () {
    final standalone = LearningItem(
      id: 'lesson-1',
      title: 'Binary Trees',
      kind: LearningItemKind.lesson,
      lifecycle: LifecycleMetadata.created(DateTime.utc(2026, 12, 13)),
    );
    expect(standalone.spaceId, isNull);
    expect(standalone.hasMasteryEvidence, isFalse);

    final goal = Goal(
      id: 'goal-1',
      title: 'Complete Linear Algebra',
      horizon: GoalHorizon.longTerm,
      progressBasis: GoalProgressBasis.milestones,
      lifecycle: LifecycleMetadata.created(DateTime.utc(2026, 12, 13)),
    );
    final progress = goal.evaluateProgress([
      Milestone(
        id: 'm1',
        goalId: 'goal-1',
        title: 'Eigenvalues',
        sortOrder: 1,
        completedAtUtc: DateTime.utc(2026, 12, 13),
        lifecycle: LifecycleMetadata.created(DateTime.utc(2026, 12, 13)),
      ),
      Milestone(
        id: 'm2',
        goalId: 'goal-1',
        title: 'SVD',
        sortOrder: 2,
        lifecycle: LifecycleMetadata.created(DateTime.utc(2026, 12, 13)),
      ),
    ]);
    expect(progress.percent, 50.0);
    expect(progress.explanation, contains('1 of 2 milestones completed'));

    final t0 = DateTime.utc(2026, 12, 13, 10);
    final session = FocusSession.start(
      sessionId: 'f1',
      firstSegmentId: 'seg1',
      nowUtc: t0,
      hasAnotherActiveSession: false,
    );
    expect(
      () => FocusSession.start(
        sessionId: 'f2',
        firstSegmentId: 'seg2',
        nowUtc: t0,
        hasAnotherActiveSession: true,
      ),
      throwsA(isA<DuplicateActiveSessionException>()),
    );
    final recovered =
        FocusSession(
          id: session.id,
          status: FocusSessionStatus.active,
          lastHeartbeatUtc: t0.add(const Duration(minutes: 10)),
          lifecycle: session.lifecycle,
          segments: [session.segments.first],
        ).recoverAfterInterruption(
          recoveryNowUtc: t0.add(const Duration(hours: 2)),
          gapSegmentId: 'gap1',
        );
    expect(recovered.verifiedActiveDuration, const Duration(minutes: 10));
    expect(recovered.uncertainDuration, const Duration(hours: 1, minutes: 50));

    expect(
      () => AttachmentMetadata(
        id: 'att-1',
        fileName: 'notes.pdf',
        mimeType: 'application/pdf',
        sizeBytes: 1024,
        sha256Hex: List.filled(64, 'a').join(),
        relativeStoragePath: '../../etc/passwd',
        createdAtUtc: t0,
      ),
      throwsA(isA<SecurityValidationException>()),
    );
    InputValidators.validateAttachmentMetadata(
      fileName: 'notes.pdf',
      mimeType: 'application/pdf',
      sizeBytes: 1024,
      sha256Hex: List.filled(64, 'a').join(),
      relativeStoragePath: 'attachments/2026/notes.pdf',
    );
  });
}
