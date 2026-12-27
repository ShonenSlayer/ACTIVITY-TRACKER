import 'dart:async';

import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/states/universal_state_widgets.dart';
import 'package:activity_learning_tracker/application/services/calendar_reminder_service.dart';
import 'package:activity_learning_tracker/application/services/focus_routine_service.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/automation.dart';
import 'package:activity_learning_tracker/domain/entities/focus.dart';
import 'package:activity_learning_tracker/domain/entities/goal.dart';
import 'package:activity_learning_tracker/domain/entities/learning.dart';
import 'package:activity_learning_tracker/domain/entities/project_task.dart';
import 'package:activity_learning_tracker/domain/entities/routine.dart';
import 'package:activity_learning_tracker/domain/entities/taxonomy.dart';
import 'package:activity_learning_tracker/domain/services/focus_routine_analytics.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_activity_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_focus_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_goal_project_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_learning_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_routine_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum FocusWorkspaceTab {
  timer('Focus Timer'),
  routines('Routines'),
  insights('Insights & History'),
  presets('Presets');

  const FocusWorkspaceTab(this.label);
  final String label;
}

final class FocusRoutineState {
  const FocusRoutineState({
    required this.tickNowUtc,
    this.isLoading = false,
    this.activeTab = FocusWorkspaceTab.timer,
    this.distractionFreeMode = false,
    this.completionSoundEnabled = false,
    this.showArchived = false,
    this.sessions = const [],
    this.archivedSessions = const [],
    this.presets = const [],
    this.corrections = const [],
    this.routineTemplates = const [],
    this.archivedRoutines = const [],
    this.routineRuns = const [],
    this.insights,
    this.dashboardSummary,
    this.activities = const [],
    this.learningItems = const [],
    this.goals = const [],
    this.projects = const [],
    this.tasks = const [],
    this.categories = const [],
    this.infoBanner,
    this.errorMessage,
  });

  final DateTime tickNowUtc;
  final bool isLoading;
  final FocusWorkspaceTab activeTab;
  final bool distractionFreeMode;
  final bool completionSoundEnabled;
  final bool showArchived;
  final List<FocusSession> sessions;
  final List<FocusSession> archivedSessions;
  final List<FocusPreset> presets;
  final List<FocusCorrectionRecord> corrections;
  final List<RoutineTemplate> routineTemplates;
  final List<RoutineTemplate> archivedRoutines;
  final List<RoutineRun> routineRuns;
  final FocusRoutineInsightsSummary? insights;
  final FocusDashboardSummary? dashboardSummary;
  final List<ActivityDefinition> activities;
  final List<LearningItem> learningItems;
  final List<Goal> goals;
  final List<Project> projects;
  final List<TaskItem> tasks;
  final List<Category> categories;
  final String? infoBanner;
  final String? errorMessage;

  FocusSession? get currentSession => sessions
      .where(
        (s) =>
            s.status == FocusSessionStatus.active ||
            s.status == FocusSessionStatus.paused ||
            s.status == FocusSessionStatus.needsRecovery,
      )
      .firstOrNull;

  RoutineRun? get currentRoutineRun => routineRuns
      .where(
        (r) =>
            r.status == RoutineRunStatus.active ||
            r.status == RoutineRunStatus.paused ||
            r.status == RoutineRunStatus.needsRecovery,
      )
      .firstOrNull;

  FocusRoutineState copyWith({
    DateTime? tickNowUtc,
    bool? isLoading,
    FocusWorkspaceTab? activeTab,
    bool? distractionFreeMode,
    bool? completionSoundEnabled,
    bool? showArchived,
    List<FocusSession>? sessions,
    List<FocusSession>? archivedSessions,
    List<FocusPreset>? presets,
    List<FocusCorrectionRecord>? corrections,
    List<RoutineTemplate>? routineTemplates,
    List<RoutineTemplate>? archivedRoutines,
    List<RoutineRun>? routineRuns,
    FocusRoutineInsightsSummary? insights,
    FocusDashboardSummary? dashboardSummary,
    List<ActivityDefinition>? activities,
    List<LearningItem>? learningItems,
    List<Goal>? goals,
    List<Project>? projects,
    List<TaskItem>? tasks,
    List<Category>? categories,
    String? infoBanner,
    bool clearInfoBanner = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return FocusRoutineState(
      tickNowUtc: tickNowUtc ?? this.tickNowUtc,
      isLoading: isLoading ?? this.isLoading,
      activeTab: activeTab ?? this.activeTab,
      distractionFreeMode: distractionFreeMode ?? this.distractionFreeMode,
      completionSoundEnabled:
          completionSoundEnabled ?? this.completionSoundEnabled,
      showArchived: showArchived ?? this.showArchived,
      sessions: sessions ?? this.sessions,
      archivedSessions: archivedSessions ?? this.archivedSessions,
      presets: presets ?? this.presets,
      corrections: corrections ?? this.corrections,
      routineTemplates: routineTemplates ?? this.routineTemplates,
      archivedRoutines: archivedRoutines ?? this.archivedRoutines,
      routineRuns: routineRuns ?? this.routineRuns,
      insights: insights ?? this.insights,
      dashboardSummary: dashboardSummary ?? this.dashboardSummary,
      activities: activities ?? this.activities,
      learningItems: learningItems ?? this.learningItems,
      goals: goals ?? this.goals,
      projects: projects ?? this.projects,
      tasks: tasks ?? this.tasks,
      categories: categories ?? this.categories,
      infoBanner: clearInfoBanner ? null : (infoBanner ?? this.infoBanner),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final class FocusRoutineController extends Notifier<FocusRoutineState> {
  static const UuidV4Generator _ids = UuidV4Generator();
  Timer? _uiTimer;
  Stopwatch? _segmentStopwatch;
  int _ticksSinceHeartbeat = 0;
  bool _completionSoundOverridden = false;
  final Set<String> _chimePlayedSessionIds = <String>{};

  @override
  FocusRoutineState build() {
    ref.onDispose(_stopUiTicker);
    final storageKey = ref.watch(
      storageBootstrapProvider.select((s) => (s.phase, s.database)),
    );
    final initial = FocusRoutineState(
      tickNowUtc: DateTime.now().toUtc(),
      isLoading:
          storageKey.$1 == StorageInitPhase.ready && storageKey.$2 != null,
    );
    if (storageKey.$1 == StorageInitPhase.ready && storageKey.$2 != null) {
      Future.microtask(reload);
    }
    return initial;
  }

  ({
    DriftFocusRepository focusRepo,
    DriftRoutineRepository routineRepo,
    DriftActivityRepository actRepo,
    DriftLearningRepository learnRepo,
    DriftGoalProjectRepository planRepo,
    FocusRoutineService service,
    CalendarReminderService calService,
  })?
  _wired() {
    final db = ref.read(storageBootstrapProvider).database;
    if (db == null) return null;
    return (
      focusRepo: DriftFocusRepository(db, _ids),
      routineRepo: DriftRoutineRepository(db, _ids),
      actRepo: DriftActivityRepository(db, _ids),
      learnRepo: DriftLearningRepository(db, _ids),
      planRepo: DriftGoalProjectRepository(db, _ids),
      service: createFocusRoutineService(db),
      calService: createCalendarReminderService(
        db,
        platformAdapter: ref.read(notificationAdapterProvider),
      ),
    );
  }

  Future<void> reload() async {
    final wired = _wired();
    if (wired == null) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final nowUtc = DateTime.now().toUtc();
      final nowLocal = DateTime.now();
      final today = LocalDate(nowLocal.year, nowLocal.month, nowLocal.day);

      await wired.service.ensureDefaultPresetsIfEmpty(nowUtc);

      final allSessions = await wired.focusRepo.listAllFocusSessions(
        includeArchived: true,
      );
      final activeSessions = allSessions
          .where((s) => s.lifecycle.archivedAtUtc == null)
          .toList();
      final archivedSessions = allSessions
          .where((s) => s.lifecycle.archivedAtUtc != null)
          .toList();

      final allRoutines = await wired.routineRepo.listRoutineTemplates(
        includeArchived: true,
      );
      final activeRoutines = allRoutines
          .where((r) => r.lifecycle.archivedAtUtc == null)
          .toList();
      final archivedRoutines = allRoutines
          .where((r) => r.lifecycle.archivedAtUtc != null)
          .toList();

      final runs = await wired.routineRepo.listAllRoutineRuns();
      final presets = await wired.focusRepo.listFocusPresets();
      final corrections = await wired.focusRepo.listFocusCorrections();
      final insights = await wired.service.computeInsights();
      final dashSummary = await wired.service.computeDashboardSummary(
        today: today,
        nowUtc: nowUtc,
      );

      final acts = await wired.actRepo.listActivities();
      final learns = await wired.learnRepo.listLearningItems();
      final goals = (await wired.planRepo.listGoals())
          .where((g) => !g.isTemplate)
          .toList();
      final projects = await wired.planRepo.listProjects();
      final tasks = await wired.planRepo.listTasks();
      final cats = await wired.actRepo.listCategories();

      final defaultPreset =
          presets.where((p) => p.isDefault).firstOrNull ?? presets.firstOrNull;
      final resolvedSoundEnabled = _completionSoundOverridden
          ? state.completionSoundEnabled
          : (defaultPreset?.soundEnabled ?? state.completionSoundEnabled);

      state = state.copyWith(
        tickNowUtc: nowUtc,
        isLoading: false,
        completionSoundEnabled: resolvedSoundEnabled,
        sessions: activeSessions,
        archivedSessions: archivedSessions,
        presets: presets,
        corrections: corrections,
        routineTemplates: activeRoutines,
        archivedRoutines: archivedRoutines,
        routineRuns: runs,
        insights: insights,
        dashboardSummary: dashSummary,
        activities: acts,
        learningItems: learns,
        goals: goals,
        projects: projects,
        tasks: tasks,
        categories: cats,
        clearError: true,
      );
      _syncUiTicker();
      final activeFs = state.currentSession;
      if (activeFs != null &&
          activeFs.status == FocusSessionStatus.active &&
          !activeFs.isOnBreak &&
          activeFs.timerMode == FocusTimerMode.countdown &&
          activeFs.isCountdownTargetReachedAt(nowUtc)) {
        unawaited(_maybePlayCompletionChime(activeFs));
      }
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
    }
  }

  void setTab(FocusWorkspaceTab tab) => state = state.copyWith(activeTab: tab);

  void toggleDistractionFree(bool enabled) =>
      state = state.copyWith(distractionFreeMode: enabled);

  void toggleShowArchived(bool show) =>
      state = state.copyWith(showArchived: show);

  Future<void> setCompletionSoundEnabled(
    bool enabled, {
    bool persistOnDefault = true,
  }) async {
    _completionSoundOverridden = true;
    state = state.copyWith(completionSoundEnabled: enabled);
    if (!persistOnDefault) return;
    final wired = _wired();
    if (wired == null) return;
    final defaultPreset =
        state.presets.where((p) => p.isDefault).firstOrNull ??
        state.presets.firstOrNull;
    if (defaultPreset == null || defaultPreset.soundEnabled == enabled) {
      return;
    }
    final nowUtc = DateTime.now().toUtc();
    await _runPersistedWrite(
      () => wired.focusRepo.saveFocusPreset(
        defaultPreset.copyWith(
          soundEnabled: enabled,
          lifecycle: defaultPreset.lifecycle.touch(nowUtc),
        ),
      ),
    );
  }

  Future<bool> playTestChime() async {
    final played = await ref
        .read(focusAudioCueAdapterProvider)
        .playCompletionChime();
    state = state.copyWith(
      infoBanner: played ? 'Played Focus completion chime preview.' : 'Audio chime playback unavailable on this runtime; visual alerts remain active.',
    );
    return played;
  }

  Future<void> _maybePlayCompletionChime(FocusSession session) async {
    if (!state.completionSoundEnabled) return;
    if (session.status == FocusSessionStatus.cancelled || session.isOnBreak) {
      return;
    }
    if (!_chimePlayedSessionIds.add(session.id)) return;
    await ref.read(focusAudioCueAdapterProvider).playCompletionChime();
  }

  void _syncUiTicker() {
    final activeFocus =
        state.currentSession?.status == FocusSessionStatus.active ||
        (state.currentSession?.isOnBreak ?? false);
    final activeRun =
        state.currentRoutineRun?.status == RoutineRunStatus.active;
    if (activeFocus || activeRun) {
      _segmentStopwatch ??= Stopwatch()..start();
      _uiTimer ??= Timer.periodic(const Duration(seconds: 1), (_) {
        final nowUtc = DateTime.now().toUtc();
        state = state.copyWith(tickNowUtc: nowUtc);
        final fs = state.currentSession;
        if (fs != null &&
            fs.status == FocusSessionStatus.active &&
            !fs.isOnBreak &&
            fs.timerMode == FocusTimerMode.countdown &&
            fs.isCountdownTargetReachedAt(nowUtc)) {
          unawaited(_maybePlayCompletionChime(fs));
        }
        _ticksSinceHeartbeat++;
        if (_ticksSinceHeartbeat >= 30) {
          _ticksSinceHeartbeat = 0;
          unawaited(_persistHeartbeat(nowUtc));
        }
      });
    } else {
      _stopUiTicker();
    }
  }

  void _stopUiTicker() {
    _uiTimer?.cancel();
    _uiTimer = null;
    _segmentStopwatch?.stop();
    _segmentStopwatch = null;
    _ticksSinceHeartbeat = 0;
  }

  Future<void> _persistHeartbeat(DateTime nowUtc) async {
    final wired = _wired();
    if (wired == null) return;
    final fs = state.currentSession;
    if (fs != null &&
        (fs.status == FocusSessionStatus.active || fs.isOnBreak)) {
      await wired.service.heartbeatFocusSession(fs.id, nowUtc);
    }
  }

  Future<T?> _runPersistedWrite<T>(Future<T> Function() action) async {
    final storageNotifier = ref.read(storageBootstrapProvider.notifier);
    storageNotifier.setSavePhase(PersistenceSavePhase.saving);
    try {
      final result = await action();
      await reload();
      await storageNotifier.refreshMetrics();
      storageNotifier.setSavePhase(PersistenceSavePhase.saved);
      return result;
    } catch (e) {
      storageNotifier.setSavePhase(
        PersistenceSavePhase.failed,
        errorDetail: e.toString(),
      );
      state = state.copyWith(errorMessage: e.toString());
      return null;
    }
  }

  Future<void> startFocusSession({
    required String title,
    required FocusTimerMode timerMode,
    int? plannedFocusMinutes,
    int? plannedBreakMinutes,
    String notes = '',
    String? categoryId,
    String? linkedTaskId,
    String? linkedLearningItemId,
    String? linkedActivityId,
    String? linkedGoalId,
    String? linkedProjectId,
    bool distractionFree = false,
  }) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(() async {
      _segmentStopwatch = Stopwatch()..start();
      await wired.service.startFocusSession(
        nowUtc: DateTime.now().toUtc(),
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
      if (distractionFree) {
        state = state.copyWith(distractionFreeMode: true);
      }
    });
  }

  Future<void> pauseFocusSession(
    String sessionId, {
    bool startBreak = false,
  }) async {
    final wired = _wired();
    if (wired == null) return;
    final delta = _segmentStopwatch?.elapsed;
    _segmentStopwatch = null;
    await _runPersistedWrite(
      () => wired.service.pauseFocusSession(
        sessionId: sessionId,
        nowUtc: DateTime.now().toUtc(),
        monotonicDelta: delta,
        startBreak: startBreak,
      ),
    );
  }

  Future<void> startBreakForSession(String sessionId) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () =>
          wired.service.startBreakForSession(sessionId, DateTime.now().toUtc()),
    );
  }

  Future<void> endBreakForSession(String sessionId) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.endBreakForSession(sessionId, DateTime.now().toUtc()),
    );
  }

  Future<void> resumeFocusSession(String sessionId) async {
    final wired = _wired();
    if (wired == null) return;
    _segmentStopwatch = Stopwatch()..start();
    await _runPersistedWrite(
      () => wired.service.resumeFocusSession(sessionId, DateTime.now().toUtc()),
    );
  }

  Future<void> finishFocusSession(String sessionId) async {
    final wired = _wired();
    if (wired == null) return;
    final delta = _segmentStopwatch?.elapsed;
    _segmentStopwatch = null;
    await _runPersistedWrite(() async {
      final res = await wired.service.finishFocusSession(
        sessionId: sessionId,
        nowUtc: DateTime.now().toUtc(),
        monotonicDelta: delta,
      );
      await dispatchAutomationTrigger(
        ref,
        triggerType: AutomationTriggerType.focusSessionCompleted,
        triggerEventId: sessionId,
        eventContext: <String, dynamic>{
          'entityType': 'focus_session',
          'entityId': sessionId,
          'status': 'completed',
          'isCompleted': true,
          'minutes': res.verifiedActiveDuration.inMinutes,
        },
      );
      await _maybePlayCompletionChime(res);
      return res;
    });
  }

  Future<void> cancelFocusSession(String sessionId) async {
    final wired = _wired();
    if (wired == null) return;
    _segmentStopwatch = null;
    await _runPersistedWrite(
      () => wired.service.cancelFocusSession(sessionId, DateTime.now().toUtc()),
    );
  }

  Future<void> resolveRecovery(
    String sessionId, {
    required bool confirmUncertainAsActive,
  }) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.resolveRecoveredFocusSession(
        sessionId: sessionId,
        confirmUncertainAsActive: confirmUncertainAsActive,
        nowUtc: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> applyManualCorrection({
    required String sessionId,
    required int newVerifiedSeconds,
    required String reason,
  }) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.applyManualCorrection(
        sessionId: sessionId,
        newVerifiedSeconds: newVerifiedSeconds,
        reason: reason,
        nowUtc: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> archiveSession(String sessionId, bool archive) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.setFocusSessionArchiveState(
        sessionId: sessionId,
        archive: archive,
        nowUtc: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> deleteSession(String sessionId) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.softDeleteFocusSession(
        sessionId,
        DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> savePreset(FocusPreset preset) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(() => wired.service.savePreset(preset));
  }

  Future<void> deletePreset(String presetId) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.focusRepo.deleteFocusPresetPermanently(presetId),
    );
  }

  Future<void> saveRoutineTemplate({
    required RoutineTemplate template,
    RecurrenceRule? recurrenceRule,
  }) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.saveRoutineTemplateWithOptionalRecurrence(
        template: template,
        scheduleRule: recurrenceRule,
      ),
    );
  }

  Future<void> duplicateRoutine(String templateId) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.duplicateRoutineTemplate(
        templateId: templateId,
        nowUtc: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> archiveRoutine(String templateId, bool archive) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.setRoutineArchiveState(
        templateId: templateId,
        archive: archive,
        nowUtc: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> deleteRoutine(String templateId) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.softDeleteRoutineTemplate(
        templateId,
        DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> startRoutineRun(String templateId) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.startRoutineRun(
        templateId: templateId,
        nowUtc: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> pauseRoutineRun(String runId) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.pauseRoutineRun(runId, DateTime.now().toUtc()),
    );
  }

  Future<void> resumeRoutineRun(String runId) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.resumeRoutineRun(runId, DateTime.now().toUtc()),
    );
  }

  Future<void> startStepInRun(String runId, String stepRunId) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.startRoutineStep(
        runId: runId,
        stepRunId: stepRunId,
        nowUtc: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> pauseStepInRun(String runId, String stepRunId) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.pauseRoutineStep(
        runId: runId,
        stepRunId: stepRunId,
        nowUtc: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> completeStepInRun(String runId, String stepRunId) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.completeRoutineStep(
        runId: runId,
        stepRunId: stepRunId,
        nowUtc: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> skipStepInRun(String runId, String stepRunId) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.skipRoutineStep(
        runId: runId,
        stepRunId: stepRunId,
        nowUtc: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> reorderRunSteps(String runId, int oldIndex, int newIndex) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.reorderRoutineRunSteps(
        runId: runId,
        oldIndex: oldIndex,
        newIndex: newIndex,
        nowUtc: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> completeRoutineRun(String runId) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(() async {
      final run = await wired.service.completeRoutineRun(
        runId,
        DateTime.now().toUtc(),
      );
      await dispatchAutomationTrigger(
        ref,
        triggerType: AutomationTriggerType.routineRunCompleted,
        triggerEventId: runId,
        eventContext: <String, dynamic>{
          'entityType': 'routine_run',
          'entityId': runId,
          'status': 'completed',
          'isCompleted': true,
        },
      );
      return run;
    });
  }

  Future<void> cancelRoutineRun(String runId) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.cancelRoutineRun(runId, DateTime.now().toUtc()),
    );
  }

  Future<void> launchFocusForStep(String runId, String stepRunId) async {
    final wired = _wired();
    if (wired == null) return;
    _segmentStopwatch = Stopwatch()..start();
    await _runPersistedWrite(() async {
      await wired.service.launchFocusForRoutineStep(
        runId: runId,
        stepRunId: stepRunId,
        nowUtc: DateTime.now().toUtc(),
      );
    });
    state = state.copyWith(activeTab: FocusWorkspaceTab.timer);
  }
}

final focusRoutineControllerProvider =
    NotifierProvider<FocusRoutineController, FocusRoutineState>(
      FocusRoutineController.new,
    );
