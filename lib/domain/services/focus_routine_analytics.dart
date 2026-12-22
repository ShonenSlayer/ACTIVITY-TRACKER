import 'package:activity_learning_tracker/domain/entities/focus.dart';
import 'package:activity_learning_tracker/domain/entities/routine.dart';

/// Deterministic Focus & Routine analytics derived solely from verified records.
/// Distinguishes recorded verified active time from planned targets, breaks, and uncertain gaps.
final class FocusRoutineInsightsSummary {
  const FocusRoutineInsightsSummary({
    required this.totalVerifiedActiveDuration,
    required this.totalBreakDuration,
    required this.totalUncertainDuration,
    required this.totalPlannedDuration,
    required this.completedSessionsCount,
    required this.cancelledSessionsCount,
    required this.interruptedRecoverySessionsCount,
    required this.averageCompletedDuration,
    required this.medianCompletedDuration,
    required this.focusMinutesByDay,
    required this.focusMinutesByEntity,
    required this.totalRoutineRuns,
    required this.completedRoutineRuns,
    required this.cancelledRoutineRuns,
    required this.routineCompletionRatePercent,
    required this.totalRoutineStepsCompleted,
    required this.totalRoutineStepsSkipped,
    required this.totalRoutineTrackedSeconds,
  });

  final Duration totalVerifiedActiveDuration;
  final Duration totalBreakDuration;
  final Duration totalUncertainDuration;
  final Duration totalPlannedDuration;
  final int completedSessionsCount;
  final int cancelledSessionsCount;
  final int interruptedRecoverySessionsCount;
  final Duration averageCompletedDuration;
  final Duration medianCompletedDuration;
  final Map<String, int> focusMinutesByDay;
  final Map<String, int> focusMinutesByEntity;
  final int totalRoutineRuns;
  final int completedRoutineRuns;
  final int cancelledRoutineRuns;
  final double? routineCompletionRatePercent;
  final int totalRoutineStepsCompleted;
  final int totalRoutineStepsSkipped;
  final int totalRoutineTrackedSeconds;

  /// Clarifies that time spent never implies mastery or productivity score.
  bool get impliesMasteryOrProductivity => false;
}

abstract final class FocusRoutineAnalytics {
  static FocusRoutineInsightsSummary compute({
    required List<FocusSession> sessions,
    required List<RoutineRun> routineRuns,
    Map<String, String> taskTitles = const {},
    Map<String, String> learningTitles = const {},
    Map<String, String> activityTitles = const {},
    Map<String, String> goalTitles = const {},
    Map<String, String> projectTitles = const {},
    DateTime? rangeStartUtc,
    DateTime? rangeEndUtc,
  }) {
    final activeSessions = sessions.where((s) {
      if (s.lifecycle.deletedAtUtc != null) return false;
      final anchor = s.segments.isEmpty
          ? s.lifecycle.createdAtUtc
          : s.segments.first.startedAtUtc;
      if (rangeStartUtc != null && anchor.isBefore(rangeStartUtc)) return false;
      if (rangeEndUtc != null && anchor.isAfter(rangeEndUtc)) return false;
      return true;
    }).toList();

    var verifiedActive = Duration.zero;
    var breakDur = Duration.zero;
    var uncertainDur = Duration.zero;
    var plannedDur = Duration.zero;
    var completedCount = 0;
    var cancelledCount = 0;
    var interruptedCount = 0;
    final completedDurations = <Duration>[];
    final byDay = <String, int>{};
    final byEntity = <String, int>{};

    for (final s in activeSessions) {
      final v = s.verifiedActiveDuration;
      verifiedActive += v;
      breakDur += s.breakDuration;
      uncertainDur += s.uncertainDuration;
      if (s.plannedDuration != null) {
        plannedDur += s.plannedDuration!;
      }
      if (s.status == FocusSessionStatus.completed) {
        completedCount++;
        completedDurations.add(v);
      } else if (s.status == FocusSessionStatus.cancelled) {
        cancelledCount++;
      }
      if (s.status == FocusSessionStatus.needsRecovery ||
          s.uncertainDuration > Duration.zero) {
        interruptedCount++;
      }

      final dayKey =
          (s.segments.isEmpty
                  ? s.lifecycle.createdAtUtc
                  : s.segments.first.startedAtUtc)
              .toUtc()
              .toIso8601String()
              .substring(0, 10);
      byDay[dayKey] = (byDay[dayKey] ?? 0) + v.inMinutes;

      final entityLabel = _resolveEntityLabel(
        s,
        taskTitles: taskTitles,
        learningTitles: learningTitles,
        activityTitles: activityTitles,
        goalTitles: goalTitles,
        projectTitles: projectTitles,
      );
      byEntity[entityLabel] = (byEntity[entityLabel] ?? 0) + v.inMinutes;
    }

    var avgDur = Duration.zero;
    var medDur = Duration.zero;
    if (completedDurations.isNotEmpty) {
      final totalCompletedSec = completedDurations.fold<int>(
        0,
        (a, b) => a + b.inSeconds,
      );
      avgDur = Duration(
        seconds: (totalCompletedSec / completedDurations.length).round(),
      );
      completedDurations.sort((a, b) => a.compareTo(b));
      final mid = completedDurations.length ~/ 2;
      if (completedDurations.length.isOdd) {
        medDur = completedDurations[mid];
      } else {
        medDur = Duration(
          seconds:
              ((completedDurations[mid - 1].inSeconds +
                          completedDurations[mid].inSeconds) /
                      2)
                  .round(),
        );
      }
    }

    final filteredRuns = routineRuns.where((r) {
      if (r.lifecycle.deletedAtUtc != null) return false;
      if (rangeStartUtc != null && r.startedAtUtc.isBefore(rangeStartUtc)) {
        return false;
      }
      if (rangeEndUtc != null && r.startedAtUtc.isAfter(rangeEndUtc)) {
        return false;
      }
      return true;
    }).toList();

    var completedRuns = 0;
    var cancelledRuns = 0;
    var stepsDone = 0;
    var stepsSkipped = 0;
    var routineSecs = 0;
    for (final r in filteredRuns) {
      if (r.status == RoutineRunStatus.completed) completedRuns++;
      if (r.status == RoutineRunStatus.cancelled) cancelledRuns++;
      stepsDone += r.completedStepsCount;
      stepsSkipped += r.skippedStepsCount;
      routineSecs += r.totalTrackedSeconds;
    }

    final finishedRuns = completedRuns + cancelledRuns;
    final completionRate = finishedRuns == 0
        ? null
        : (completedRuns / finishedRuns) * 100.0;

    return FocusRoutineInsightsSummary(
      totalVerifiedActiveDuration: verifiedActive,
      totalBreakDuration: breakDur,
      totalUncertainDuration: uncertainDur,
      totalPlannedDuration: plannedDur,
      completedSessionsCount: completedCount,
      cancelledSessionsCount: cancelledCount,
      interruptedRecoverySessionsCount: interruptedCount,
      averageCompletedDuration: avgDur,
      medianCompletedDuration: medDur,
      focusMinutesByDay: Map<String, int>.fromEntries(
        byDay.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
      ),
      focusMinutesByEntity: Map<String, int>.fromEntries(
        byEntity.entries.toList()..sort((a, b) => b.value.compareTo(a.value)),
      ),
      totalRoutineRuns: filteredRuns.length,
      completedRoutineRuns: completedRuns,
      cancelledRoutineRuns: cancelledRuns,
      routineCompletionRatePercent: completionRate,
      totalRoutineStepsCompleted: stepsDone,
      totalRoutineStepsSkipped: stepsSkipped,
      totalRoutineTrackedSeconds: routineSecs,
    );
  }

  static String _resolveEntityLabel(
    FocusSession s, {
    required Map<String, String> taskTitles,
    required Map<String, String> learningTitles,
    required Map<String, String> activityTitles,
    required Map<String, String> goalTitles,
    required Map<String, String> projectTitles,
  }) {
    if (s.linkedTaskId != null) {
      return 'Task: ${taskTitles[s.linkedTaskId!] ?? s.linkedTaskId}';
    }
    if (s.linkedLearningItemId != null) {
      return 'Learning: ${learningTitles[s.linkedLearningItemId!] ?? s.linkedLearningItemId}';
    }
    if (s.linkedActivityId != null) {
      return 'Activity: ${activityTitles[s.linkedActivityId!] ?? s.linkedActivityId}';
    }
    if (s.linkedProjectId != null) {
      return 'Project: ${projectTitles[s.linkedProjectId!] ?? s.linkedProjectId}';
    }
    if (s.linkedGoalId != null) {
      return 'Goal: ${goalTitles[s.linkedGoalId!] ?? s.linkedGoalId}';
    }
    return 'Unlinked / Standalone Focus';
  }
}
