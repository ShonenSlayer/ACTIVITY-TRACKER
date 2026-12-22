import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/focus.dart';
import 'package:activity_learning_tracker/domain/entities/routine.dart';
import 'package:activity_learning_tracker/domain/repositories/repositories.dart';
import 'package:activity_learning_tracker/domain/services/focus_routine_analytics.dart';

/// Live reconciled summary for Dashboard & Focus workspace headers.
final class FocusDashboardSummary {
  const FocusDashboardSummary({
    required this.activeFocusCount,
    required this.needsRecoveryFocusCount,
    required this.completedFocusCount,
    required this.verifiedMinutesToday,
    required this.totalVerifiedMinutes,
    required this.activeRoutinesCount,
    required this.needsRecoveryRoutinesCount,
    required this.completedRoutineRunsCount,
    required this.savedRoutineTemplatesCount,
  });

  final int activeFocusCount;
  final int needsRecoveryFocusCount;
  final int completedFocusCount;
  final int verifiedMinutesToday;
  final int totalVerifiedMinutes;
  final int activeRoutinesCount;
  final int needsRecoveryRoutinesCount;
  final int completedRoutineRunsCount;
  final int savedRoutineTemplatesCount;
}

/// Transactional application service coordinating Focus Sessions, Focus Presets,
/// Focus Corrections, Routine Templates, Recoverable Routine Runs, and Analytics.
final class FocusRoutineService {
  const FocusRoutineService({
    required this.tx,
    required this.ids,
    required this.focusRepo,
    required this.routineRepo,
    required this.activities,
    required this.learning,
    required this.planning,
  });

  final TransactionRunner tx;
  final IdGenerator ids;
  final FocusRepository focusRepo;
  final RoutineRepository routineRepo;
  final ActivityRepository activities;
  final LearningRepository learning;
  final GoalProjectRepository planning;

  Future<List<FocusPreset>> ensureDefaultPresetsIfEmpty(DateTime nowUtc) {
    return tx.runInTransaction(() async {
      final existingAll = await focusRepo.listFocusPresets(
        includeArchived: true,
        includeDeleted: true,
      );
      if (existingAll.isNotEmpty) {
        return focusRepo.listFocusPresets();
      }
      final utc = nowUtc.toUtc();
      final defaults = [
        FocusPreset(
          id: ids.nextId(),
          name: 'Classic 25 / 5',
          focusMinutes: 25,
          shortBreakMinutes: 5,
          longBreakMinutes: 15,
          sessionsBeforeLongBreak: 4,
          timerMode: FocusTimerMode.countdown,
          isDefault: true,
          lifecycle: LifecycleMetadata.created(utc),
        ),
        FocusPreset(
          id: ids.nextId(),
          name: 'Deep Work 50 / 10',
          focusMinutes: 50,
          shortBreakMinutes: 10,
          longBreakMinutes: 20,
          sessionsBeforeLongBreak: 2,
          timerMode: FocusTimerMode.countdown,
          lifecycle: LifecycleMetadata.created(utc),
        ),
        FocusPreset(
          id: ids.nextId(),
          name: 'Open Count-Up',
          focusMinutes: 30,
          shortBreakMinutes: 5,
          longBreakMinutes: 15,
          sessionsBeforeLongBreak: 4,
          timerMode: FocusTimerMode.countUp,
          lifecycle: LifecycleMetadata.created(utc),
        ),
      ];
      for (final p in defaults) {
        await focusRepo.saveFocusPreset(p);
      }
      return defaults;
    });
  }

  Future<FocusPreset> savePreset(FocusPreset preset) async {
    return tx.runInTransaction(() async {
      if (preset.isDefault) {
        final current = await focusRepo.listFocusPresets();
        for (final other in current) {
          if (other.id != preset.id && other.isDefault) {
            await focusRepo.saveFocusPreset(
              other.copyWith(
                isDefault: false,
                lifecycle: other.lifecycle.touch(preset.lifecycle.updatedAtUtc),
              ),
            );
          }
        }
      }
      await focusRepo.saveFocusPreset(preset);
      return preset;
    });
  }

  Future<FocusSession> startFocusSession({
    required DateTime nowUtc,
    String title = 'Focus Session',
    String notes = '',
    FocusTimerMode timerMode = FocusTimerMode.countdown,
    int? plannedFocusMinutes = 25,
    int? plannedBreakMinutes = 5,
    String? categoryId,
    String? linkedTaskId,
    String? linkedLearningItemId,
    String? linkedActivityId,
    String? linkedGoalId,
    String? linkedProjectId,
    bool distractionFree = false,
    bool allowSimultaneous = false,
  }) {
    return tx.runInTransaction(() async {
      final active = await focusRepo.listActiveFocusSessions();
      final hasRunning = active.any(
        (s) =>
            s.status == FocusSessionStatus.active ||
            s.status == FocusSessionStatus.paused ||
            s.status == FocusSessionStatus.needsRecovery,
      );
      final session = FocusSession.start(
        sessionId: ids.nextId(),
        firstSegmentId: ids.nextId(),
        nowUtc: nowUtc,
        hasAnotherActiveSession: hasRunning,
        allowSimultaneous: allowSimultaneous,
        title: title,
        notes: notes,
        timerMode: timerMode,
        plannedFocusMinutes: plannedFocusMinutes,
        plannedBreakMinutes: plannedBreakMinutes,
        categoryId: categoryId,
        linkedTaskId: linkedTaskId,
        linkedLearningItemId: linkedLearningItemId,
        linkedActivityId: linkedActivityId,
        linkedGoalId: linkedGoalId,
        linkedProjectId: linkedProjectId,
        distractionFree: distractionFree,
      );
      await focusRepo.saveFocusSession(session);
      return session;
    });
  }

  Future<FocusSession> heartbeatFocusSession(
    String sessionId,
    DateTime nowUtc,
  ) {
    return tx.runInTransaction(() async {
      final current = await _requireSession(sessionId);
      if (current.status != FocusSessionStatus.active && !current.isOnBreak) {
        return current;
      }
      final updated = current.recordHeartbeat(nowUtc);
      await focusRepo.saveFocusSession(updated);
      return updated;
    });
  }

  Future<FocusSession> pauseFocusSession({
    required String sessionId,
    required DateTime nowUtc,
    Duration? monotonicDelta,
    bool startBreak = false,
  }) {
    return tx.runInTransaction(() async {
      final current = await _requireSession(sessionId);
      final updated = current.pause(
        nowUtc: nowUtc,
        monotonicDelta: monotonicDelta,
        startBreak: startBreak,
        breakSegmentId: startBreak ? ids.nextId() : null,
      );
      await focusRepo.saveFocusSession(updated);
      return updated;
    });
  }

  Future<FocusSession> startBreakForSession(String sessionId, DateTime nowUtc) {
    return tx.runInTransaction(() async {
      final current = await _requireSession(sessionId);
      final updated = current.startBreak(
        breakSegmentId: ids.nextId(),
        nowUtc: nowUtc,
      );
      await focusRepo.saveFocusSession(updated);
      return updated;
    });
  }

  Future<FocusSession> endBreakForSession(String sessionId, DateTime nowUtc) {
    return tx.runInTransaction(() async {
      final current = await _requireSession(sessionId);
      final updated = current.endBreak(nowUtc: nowUtc);
      await focusRepo.saveFocusSession(updated);
      return updated;
    });
  }

  Future<FocusSession> resumeFocusSession(String sessionId, DateTime nowUtc) {
    return tx.runInTransaction(() async {
      final current = await _requireSession(sessionId);
      final updated = current.resume(
        newSegmentId: ids.nextId(),
        nowUtc: nowUtc,
      );
      await focusRepo.saveFocusSession(updated);
      return updated;
    });
  }

  Future<FocusSession> finishFocusSession({
    required String sessionId,
    required DateTime nowUtc,
    Duration? monotonicDelta,
  }) {
    return tx.runInTransaction(() async {
      final current = await _requireSession(sessionId);
      final updated = current.finish(
        nowUtc: nowUtc,
        monotonicDelta: monotonicDelta,
      );
      await focusRepo.saveFocusSession(updated);
      return updated;
    });
  }

  Future<FocusSession> cancelFocusSession(String sessionId, DateTime nowUtc) {
    return tx.runInTransaction(() async {
      final current = await _requireSession(sessionId);
      final updated = current.cancel(nowUtc: nowUtc);
      await focusRepo.saveFocusSession(updated);
      return updated;
    });
  }

  /// Recovers any open focus sessions left active or on break across app crash/restart.
  Future<int> recoverInterruptedFocusOnStartup(DateTime recoveryNowUtc) {
    return tx.runInTransaction(() async {
      final active = await focusRepo.listActiveFocusSessions();
      var recoveredCount = 0;
      for (final s in active) {
        if (s.status == FocusSessionStatus.active || s.isOnBreak) {
          final recovered = s.recoverAfterInterruption(
            recoveryNowUtc: recoveryNowUtc,
            gapSegmentId: ids.nextId(),
          );
          if (recovered != s) {
            await focusRepo.saveFocusSession(recovered);
            recoveredCount++;
          }
        }
      }
      return recoveredCount;
    });
  }

  Future<FocusSession> resolveRecoveredFocusSession({
    required String sessionId,
    required bool confirmUncertainAsActive,
    required DateTime nowUtc,
  }) {
    return tx.runInTransaction(() async {
      final current = await _requireSession(sessionId);
      final updated = current.resolveRecovery(
        confirmUncertainAsActive: confirmUncertainAsActive,
        nowUtc: nowUtc,
      );
      await focusRepo.saveFocusSession(updated);
      return updated;
    });
  }

  Future<({FocusSession session, FocusCorrectionRecord correction})>
  applyManualCorrection({
    required String sessionId,
    required int newVerifiedSeconds,
    required String reason,
    required DateTime nowUtc,
  }) {
    return tx.runInTransaction(() async {
      final current = await _requireSession(sessionId);
      final result = current.applyManualCorrection(
        correctionId: ids.nextId(),
        fallbackSegmentId: ids.nextId(),
        newVerifiedSeconds: newVerifiedSeconds,
        reason: reason,
        nowUtc: nowUtc,
      );
      await focusRepo.saveFocusSession(result.session);
      await focusRepo.recordFocusCorrection(result.correction);
      return result;
    });
  }

  Future<void> setFocusSessionArchiveState({
    required String sessionId,
    required bool archive,
    required DateTime nowUtc,
  }) {
    return tx.runInTransaction(() async {
      final current = await _requireSession(sessionId);
      final nextLc = archive
          ? current.lifecycle.archive(nowUtc)
          : current.lifecycle.restore(nowUtc);
      await focusRepo.saveFocusSession(current.copyWith(lifecycle: nextLc));
    });
  }

  Future<void> softDeleteFocusSession(String sessionId, DateTime nowUtc) {
    return tx.runInTransaction(() async {
      final current = await _requireSession(sessionId);
      await focusRepo.saveFocusSession(
        current.copyWith(lifecycle: current.lifecycle.softDelete(nowUtc)),
      );
    });
  }

  Future<RoutineTemplate> saveRoutineTemplateWithOptionalRecurrence({
    required RoutineTemplate template,
    RecurrenceRule? scheduleRule,
  }) {
    return tx.runInTransaction(() async {
      var saved = template;
      if (scheduleRule != null) {
        await activities.saveRecurrenceRule(scheduleRule);
        saved = template.copyWith(
          recurrenceRuleId: scheduleRule.id,
          ianaTimezone: scheduleRule.ianaTimezone,
        );
      }
      await routineRepo.saveRoutineTemplate(saved);
      return saved;
    });
  }

  Future<RoutineTemplate> duplicateRoutineTemplate({
    required String templateId,
    required DateTime nowUtc,
    String? overrideTitle,
    bool asTemplate = false,
  }) {
    return tx.runInTransaction(() async {
      final existing = await routineRepo.findRoutineTemplateById(templateId);
      if (existing == null) {
        throw NotFoundException('Routine "$templateId" not found.');
      }
      final copy = existing.duplicate(
        ids: ids,
        nowUtc: nowUtc,
        overrideTitle: overrideTitle,
        asTemplate: asTemplate,
      );
      await routineRepo.saveRoutineTemplate(copy);
      return copy;
    });
  }

  Future<RoutineTemplate> reorderTemplateSteps({
    required String templateId,
    required int oldIndex,
    required int newIndex,
    required DateTime nowUtc,
  }) {
    return tx.runInTransaction(() async {
      final existing = await routineRepo.findRoutineTemplateById(templateId);
      if (existing == null) {
        throw NotFoundException('Routine "$templateId" not found.');
      }
      final updated = existing.reorderSteps(oldIndex, newIndex, nowUtc: nowUtc);
      await routineRepo.saveRoutineTemplate(updated);
      return updated;
    });
  }

  Future<void> setRoutineArchiveState({
    required String templateId,
    required bool archive,
    required DateTime nowUtc,
  }) {
    return tx.runInTransaction(() async {
      final existing = await routineRepo.findRoutineTemplateById(templateId);
      if (existing == null) {
        throw NotFoundException('Routine "$templateId" not found.');
      }
      final lc = archive
          ? existing.lifecycle.archive(nowUtc)
          : existing.lifecycle.restore(nowUtc);
      await routineRepo.saveRoutineTemplate(existing.copyWith(lifecycle: lc));
    });
  }

  Future<void> softDeleteRoutineTemplate(String templateId, DateTime nowUtc) {
    return tx.runInTransaction(() async {
      final existing = await routineRepo.findRoutineTemplateById(templateId);
      if (existing == null) return;
      await routineRepo.saveRoutineTemplate(
        existing.copyWith(lifecycle: existing.lifecycle.softDelete(nowUtc)),
      );
    });
  }

  Future<RoutineRun> startRoutineRun({
    required String templateId,
    required DateTime nowUtc,
    bool allowSimultaneous = false,
  }) {
    return tx.runInTransaction(() async {
      final template = await routineRepo.findRoutineTemplateById(templateId);
      if (template == null || template.lifecycle.deletedAtUtc != null) {
        throw NotFoundException('Routine "$templateId" not found.');
      }
      final active = await routineRepo.listActiveRoutineRuns();
      final run = RoutineRun.startFromTemplate(
        template: template,
        ids: ids,
        nowUtc: nowUtc,
        hasAnotherActiveRun: active.isNotEmpty,
        allowSimultaneous: allowSimultaneous,
      );
      await routineRepo.saveRoutineRun(run);
      return run;
    });
  }

  Future<int> recoverInterruptedRoutinesOnStartup(DateTime recoveryNowUtc) {
    return tx.runInTransaction(() async {
      final active = await routineRepo.listActiveRoutineRuns();
      var count = 0;
      for (final run in active) {
        if (run.status == RoutineRunStatus.active) {
          final recovered = run.recoverAfterInterruption(recoveryNowUtc);
          await routineRepo.saveRoutineRun(recovered);
          count++;
        }
      }
      return count;
    });
  }

  Future<RoutineRun> pauseRoutineRun(String runId, DateTime nowUtc) {
    return tx.runInTransaction(() async {
      final run = await _requireRoutineRun(runId);
      final updated = run.pauseRun(nowUtc);
      await routineRepo.saveRoutineRun(updated);
      return updated;
    });
  }

  Future<RoutineRun> resumeRoutineRun(String runId, DateTime nowUtc) {
    return tx.runInTransaction(() async {
      final run = await _requireRoutineRun(runId);
      final updated = run.resumeRun(nowUtc);
      await routineRepo.saveRoutineRun(updated);
      return updated;
    });
  }

  Future<RoutineRun> startRoutineStep({
    required String runId,
    required String stepRunId,
    required DateTime nowUtc,
  }) {
    return tx.runInTransaction(() async {
      final run = await _requireRoutineRun(runId);
      final updated = run.startStep(stepRunId, nowUtc);
      await routineRepo.saveRoutineRun(updated);
      return updated;
    });
  }

  Future<RoutineRun> pauseRoutineStep({
    required String runId,
    required String stepRunId,
    required DateTime nowUtc,
  }) {
    return tx.runInTransaction(() async {
      final run = await _requireRoutineRun(runId);
      final updated = run.pauseStep(stepRunId, nowUtc);
      await routineRepo.saveRoutineRun(updated);
      return updated;
    });
  }

  Future<RoutineRun> completeRoutineStep({
    required String runId,
    required String stepRunId,
    required DateTime nowUtc,
    bool autoStartNext = true,
  }) {
    return tx.runInTransaction(() async {
      final run = await _requireRoutineRun(runId);
      final updated = run.completeStep(
        stepRunId,
        nowUtc,
        autoStartNext: autoStartNext,
      );
      await routineRepo.saveRoutineRun(updated);
      return updated;
    });
  }

  Future<RoutineRun> skipRoutineStep({
    required String runId,
    required String stepRunId,
    required DateTime nowUtc,
    bool autoStartNext = true,
  }) {
    return tx.runInTransaction(() async {
      final run = await _requireRoutineRun(runId);
      final updated = run.skipStep(
        stepRunId,
        nowUtc,
        autoStartNext: autoStartNext,
      );
      await routineRepo.saveRoutineRun(updated);
      return updated;
    });
  }

  Future<RoutineRun> reorderRoutineRunSteps({
    required String runId,
    required int oldIndex,
    required int newIndex,
    required DateTime nowUtc,
  }) {
    return tx.runInTransaction(() async {
      final run = await _requireRoutineRun(runId);
      final updated = run.reorderRunSteps(oldIndex, newIndex, nowUtc);
      await routineRepo.saveRoutineRun(updated);
      return updated;
    });
  }

  Future<RoutineRun> completeRoutineRun(String runId, DateTime nowUtc) {
    return tx.runInTransaction(() async {
      final run = await _requireRoutineRun(runId);
      final updated = run.completeRun(nowUtc);
      await routineRepo.saveRoutineRun(updated);
      return updated;
    });
  }

  Future<RoutineRun> cancelRoutineRun(String runId, DateTime nowUtc) {
    return tx.runInTransaction(() async {
      final run = await _requireRoutineRun(runId);
      final updated = run.cancelRun(nowUtc);
      await routineRepo.saveRoutineRun(updated);
      return updated;
    });
  }

  /// Launches a linked FocusSession from a routine step inside one transaction,
  /// respecting duplicate active-session protection without cloning source items.
  Future<({RoutineRun run, FocusSession session})> launchFocusForRoutineStep({
    required String runId,
    required String stepRunId,
    required DateTime nowUtc,
  }) {
    return tx.runInTransaction(() async {
      final run = await _requireRoutineRun(runId);
      final idx = run.steps.indexWhere((s) => s.id == stepRunId);
      if (idx < 0) {
        throw const NotFoundException('Routine step run not found.');
      }
      final step = run.steps[idx];
      final activeSessions = await focusRepo.listActiveFocusSessions();
      final session = FocusSession.start(
        sessionId: ids.nextId(),
        firstSegmentId: ids.nextId(),
        nowUtc: nowUtc,
        hasAnotherActiveSession: activeSessions.isNotEmpty,
        title: step.titleSnapshot,
        plannedFocusMinutes: step.estimatedMinutes > 0
            ? step.estimatedMinutes
            : 25,
        linkedTaskId: step.taskId,
        linkedLearningItemId: step.learningItemId,
        linkedActivityId: step.activityId,
        linkedRoutineRunId: run.id,
      );
      await focusRepo.saveFocusSession(session);
      final updatedSteps = List<RoutineStepRun>.of(run.steps);
      updatedSteps[idx] = updatedSteps[idx].copyWith(
        linkedFocusSessionId: session.id,
      );
      final updatedRun = run.copyWith(
        steps: updatedSteps,
        lifecycle: run.lifecycle.touch(nowUtc.toUtc()),
      );
      await routineRepo.saveRoutineRun(updatedRun);
      return (run: updatedRun, session: session);
    });
  }

  Future<FocusRoutineInsightsSummary> computeInsights({
    DateTime? rangeStartUtc,
    DateTime? rangeEndUtc,
  }) async {
    final sessions = await focusRepo.listAllFocusSessions(
      includeArchived: true,
    );
    final runs = await routineRepo.listAllRoutineRuns(includeArchived: true);
    final acts = await activities.listActivities(includeArchived: true);
    final learns = await learning.listLearningItems(includeArchived: true);
    final goals = await planning.listGoals(includeArchived: true);
    final projects = await planning.listProjects(includeArchived: true);
    final tasks = await planning.listTasks(includeArchived: true);

    return FocusRoutineAnalytics.compute(
      sessions: sessions,
      routineRuns: runs,
      activityTitles: {for (final a in acts) a.id: a.title},
      learningTitles: {for (final l in learns) l.id: l.title},
      goalTitles: {for (final g in goals) g.id: g.title},
      projectTitles: {for (final p in projects) p.id: p.title},
      taskTitles: {for (final t in tasks) t.id: t.title},
      rangeStartUtc: rangeStartUtc,
      rangeEndUtc: rangeEndUtc,
    );
  }

  Future<FocusDashboardSummary> computeDashboardSummary({
    required LocalDate today,
    required DateTime nowUtc,
  }) async {
    final sessions = await focusRepo.listAllFocusSessions();
    final templates = await routineRepo.listRoutineTemplates();
    final runs = await routineRepo.listAllRoutineRuns();

    var activeFocus = 0;
    var needsRecFocus = 0;
    var completedFocus = 0;
    var todayMin = 0;
    var totalMin = 0;

    for (final s in sessions) {
      if (s.status == FocusSessionStatus.active ||
          s.status == FocusSessionStatus.paused) {
        activeFocus++;
      } else if (s.status == FocusSessionStatus.needsRecovery) {
        needsRecFocus++;
      } else if (s.status == FocusSessionStatus.completed) {
        completedFocus++;
      }
      final mins = s.verifiedActiveDuration.inMinutes;
      totalMin += mins;
      final anchor = s.segments.isEmpty
          ? s.lifecycle.createdAtUtc
          : s.segments.first.startedAtUtc;
      final local = anchor.toLocal();
      if (LocalDate(local.year, local.month, local.day) == today) {
        todayMin += mins;
      }
    }

    var activeRuns = 0;
    var needsRecRuns = 0;
    var completedRuns = 0;
    for (final r in runs) {
      if (r.status == RoutineRunStatus.active ||
          r.status == RoutineRunStatus.paused) {
        activeRuns++;
      } else if (r.status == RoutineRunStatus.needsRecovery) {
        needsRecRuns++;
      } else if (r.status == RoutineRunStatus.completed) {
        completedRuns++;
      }
    }

    return FocusDashboardSummary(
      activeFocusCount: activeFocus,
      needsRecoveryFocusCount: needsRecFocus,
      completedFocusCount: completedFocus,
      verifiedMinutesToday: todayMin,
      totalVerifiedMinutes: totalMin,
      activeRoutinesCount: activeRuns,
      needsRecoveryRoutinesCount: needsRecRuns,
      completedRoutineRunsCount: completedRuns,
      savedRoutineTemplatesCount: templates
          .where((t) => t.lifecycle.archivedAtUtc == null)
          .length,
    );
  }

  Future<FocusSession> _requireSession(String id) async {
    final s = await focusRepo.findFocusSessionById(id);
    if (s == null || s.lifecycle.deletedAtUtc != null) {
      throw NotFoundException('Focus session "$id" not found.');
    }
    return s;
  }

  Future<RoutineRun> _requireRoutineRun(String id) async {
    final r = await routineRepo.findRoutineRunById(id);
    if (r == null || r.lifecycle.deletedAtUtc != null) {
      throw NotFoundException('Routine run "$id" not found.');
    }
    return r;
  }
}
