import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/app/routing/app_destinations.dart';
import 'package:activity_learning_tracker/app/states/universal_state_widgets.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/calendar_reminder.dart';
import 'package:activity_learning_tracker/domain/entities/focus.dart';
import 'package:activity_learning_tracker/domain/entities/routine.dart';
import 'package:activity_learning_tracker/features/activities/activities_controller.dart';
import 'package:activity_learning_tracker/features/activities/activity_dialogs.dart';
import 'package:activity_learning_tracker/features/calendar/calendar_dialogs.dart';
import 'package:activity_learning_tracker/features/focus/focus_routine_controller.dart';
import 'package:activity_learning_tracker/features/focus/focus_routine_dialogs.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Complete Phase 08 Focus Center & Reusable Routines workspace.
class FocusScreen extends ConsumerStatefulWidget {
  const FocusScreen({super.key});

  @override
  ConsumerState<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends ConsumerState<FocusScreen> {
  final _titleCtrl = TextEditingController(text: 'Deep Focus Block');
  final _notesCtrl = TextEditingController();
  final _focusMinCtrl = TextEditingController(text: '25');
  final _breakMinCtrl = TextEditingController(text: '5');
  final _distractionToggleFocus = FocusNode();
  final _sessionActionFocus = FocusNode();
  FocusTimerMode _timerMode = FocusTimerMode.countdown;
  String? _selectedPresetId;
  String? _categoryId;
  String? _linkedEntityKey; // e.g., task:id, learn:id, act:id, goal:id, proj:id
  bool _startDistractionFree = false;
  String? _formError;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    _focusMinCtrl.dispose();
    _breakMinCtrl.dispose();
    _distractionToggleFocus.dispose();
    _sessionActionFocus.dispose();
    super.dispose();
  }

  void _requestFocusPostFrame(FocusNode node) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) node.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final storage = ref.watch(storageBootstrapProvider);
    final density = ref.watch(themeSettingsProvider).density;
    final state = ref.watch(focusRoutineControllerProvider);
    final notifier = ref.read(focusRoutineControllerProvider.notifier);
    final pad = AppSpacing.scaled(AppSpacing.md, density);

    if (storage.phase != StorageInitPhase.ready || storage.database == null) {
      return AppEmptyStateView(
        title: 'Local database not connected',
        description: 'Focus & Routines require local storage to persist timestamped segments, recovery checkpoints, and routine runs.',
        icon: Icons.timer_outlined,
        actionLabel: 'Retry Storage',
        onAction: () =>
            ref.read(storageBootstrapProvider.notifier).initialize(),
      );
    }

    final currentSession = state.currentSession;
    if (state.distractionFreeMode && currentSession != null) {
      return ListView(
        padding: EdgeInsets.all(pad),
        children: [
          _buildDistractionFreeFocusView(
            context,
            state,
            notifier,
            currentSession,
          ),
        ],
      );
    }

    return ListView(
      padding: EdgeInsets.all(pad),
      scrollCacheExtent: const ScrollCacheExtent.pixels(1200),
      children: [
        AppSectionHeader(
          title: 'Focus & Routines',
          subtitle:
              'Verified today: ${state.dashboardSummary?.verifiedMinutesToday ?? 0}m • '
              'Completed sessions: ${state.dashboardSummary?.completedFocusCount ?? 0} • '
              'Saved routines: ${state.routineTemplates.length}',
          trailing: Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              AppPrimaryButton(
                label: 'New Routine',
                icon: Icons.playlist_add_outlined,
                onPressed: () => showRoutineTemplateDialog(context: context),
              ),
              AppSecondaryButton(
                label: 'New Preset',
                icon: Icons.tune_outlined,
                onPressed: () => showFocusPresetDialog(context: context),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (state.errorMessage != null) ...[
          AppAdvisoryBanner(
            title: 'Focus & Routine Error',
            message: state.errorMessage!,
            tone: AppSemanticTone.error,
            icon: Icons.error_outline,
            liveRegion: true,
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (state.infoBanner != null) ...[
          AppAdvisoryBanner(
            title: 'Focus Update',
            message: state.infoBanner!,
            tone: AppSemanticTone.info,
            icon: Icons.music_note_outlined,
            liveRegion: true,
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final tab in FocusWorkspaceTab.values)
              ChoiceChip(
                label: Text(tab.label),
                selected: state.activeTab == tab,
                onSelected: (_) => notifier.setTab(tab),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        if (state.isLoading && state.presets.isEmpty)
          const AppLoadingView(message: 'Loading focus & routines workspace...')
        else
          switch (state.activeTab) {
            FocusWorkspaceTab.timer => _buildTimerTab(context, state, notifier),
            FocusWorkspaceTab.routines => _buildRoutinesTab(
              context,
              state,
              notifier,
            ),
            FocusWorkspaceTab.insights => _buildInsightsTab(
              context,
              state,
              notifier,
            ),
            FocusWorkspaceTab.presets => _buildPresetsTab(
              context,
              state,
              notifier,
            ),
          },
      ],
    );
  }

  Widget _buildDistractionFreeFocusView(
    BuildContext context,
    FocusRoutineState state,
    FocusRoutineController notifier,
    FocusSession session,
  ) {
    final nowUtc = state.tickNowUtc;
    final activeDur = session.liveActiveDurationAt(nowUtc);
    final rem = session.remainingCountdownAt(nowUtc);
    final displayDur = rem ?? activeDur;
    final planned = session.plannedDuration;
    final targetReached = session.isCountdownTargetReachedAt(nowUtc);
    final progressValue =
        (session.timerMode == FocusTimerMode.countdown &&
            planned != null &&
            planned.inSeconds > 0)
        ? (activeDur.inSeconds / planned.inSeconds).clamp(0.0, 1.0)
        : null;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const AppStatusBadge(
                label: 'Distraction-Minimized Focus',
                tone: AppSemanticTone.info,
                icon: Icons.center_focus_strong_outlined,
              ),
              if (targetReached)
                Semantics(
                  container: true,
                  liveRegion: true,
                  child: const AppStatusBadge(
                    label: 'Planned Target Reached',
                    tone: AppSemanticTone.success,
                    icon: Icons.flag_outlined,
                  ),
                ),
              AppSecondaryButton(
                focusNode: _distractionToggleFocus,
                label: 'Exit Focus View',
                icon: Icons.fullscreen_exit_outlined,
                onPressed: () {
                  notifier.toggleDistractionFree(false);
                  _requestFocusPostFrame(_distractionToggleFocus);
                },
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            session.title,
            style: Theme.of(context).textTheme.headlineSmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.sm),
          Semantics(
            excludeSemantics: true,
            label:
                'Focus timer ${_formatDuration(displayDur)}, verified active ${_formatDuration(activeDur)}',
            child: Text(
              _formatDuration(displayDur),
              style: Theme.of(context).textTheme.displayMedium,
            ),
          ),
          if (progressValue != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Semantics(
              label:
                  'Focus progress ${(progressValue * 100).round()}% of ${session.plannedFocusMinutes} minutes',
              child: LinearProgressIndicator(value: progressValue),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Verified active: ${_formatDuration(activeDur)} • '
            'Breaks: ${_formatDuration(session.liveBreakDurationAt(nowUtc))}',
          ),
          const SizedBox(height: AppSpacing.md),
          _buildSessionControls(context, notifier, session),
        ],
      ),
    );
  }

  Widget _buildTimerTab(
    BuildContext context,
    FocusRoutineState state,
    FocusRoutineController notifier,
  ) {
    final recoverable = state.sessions
        .where((s) => s.status == FocusSessionStatus.needsRecovery)
        .toList();
    final cur = state.currentSession;
    final actRecoverable = ref.watch(
      activitiesControllerProvider.select((s) => s.recoverableSessions),
    );
    final actTickNow =
        ref.watch(activitiesControllerProvider.select((s) => s.tickNowUtc)) ??
        DateTime.now().toUtc();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final rec in recoverable) ...[
          _buildRecoveryCard(context, notifier, rec),
          const SizedBox(height: AppSpacing.sm),
        ],
        for (final actRec in actRecoverable) ...[
          _buildActivityRecoveryCard(context, actRec, actTickNow),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (cur != null && cur.status != FocusSessionStatus.needsRecovery) ...[
          _buildActiveSessionCard(context, state, notifier, cur),
          const SizedBox(height: AppSpacing.md),
        ] else if (cur == null) ...[
          _buildStartSessionCard(context, state, notifier),
          const SizedBox(height: AppSpacing.md),
        ],
        AppCard(
          child: Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Recent Focus Sessions (${state.sessions.length})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    state.sessions.isEmpty
                        ? 'No focus sessions recorded yet.'
                        : 'Latest: ${state.sessions.first.title} — '
                              '${state.sessions.first.verifiedActiveDuration.inMinutes}m verified (${state.sessions.first.status.name})',
                  ),
                ],
              ),
              AppSecondaryButton(
                label: 'Open Insights',
                onPressed: () => notifier.setTab(FocusWorkspaceTab.insights),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRecoveryCard(
    BuildContext context,
    FocusRoutineController notifier,
    FocusSession session,
  ) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AppStatusBadge(
            label: 'Interrupted Session Recovery Required',
            tone: AppSemanticTone.warning,
            icon: Icons.warning_amber_rounded,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${session.title} — Verified active before interruption: '
            '${_formatDuration(session.verifiedActiveDuration)} • '
            'Uncertain interruption gap: ${_formatDuration(session.uncertainDuration)}',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 6),
          const Text(
            'Uncertain intervals while suspended or closed are never silently reported as verified active time. Choose how to resolve:',
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              AppPrimaryButton(
                label: 'Discard Uncertain Gap',
                icon: Icons.shield_outlined,
                onPressed: () => notifier.resolveRecovery(
                  session.id,
                  confirmUncertainAsActive: false,
                ),
              ),
              AppSecondaryButton(
                label: 'Confirm Interval as Active',
                icon: Icons.check_outlined,
                onPressed: () => notifier.resolveRecovery(
                  session.id,
                  confirmUncertainAsActive: true,
                ),
              ),
              AppSecondaryButton(
                label: 'Cancel Session',
                icon: Icons.cancel_outlined,
                onPressed: () => notifier.cancelFocusSession(session.id),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActivityRecoveryCard(
    BuildContext context,
    ActivitySession session,
    DateTime nowUtc,
  ) {
    final actNotifier = ref.read(activitiesControllerProvider.notifier);
    final activeDur = session.verifiedActiveDurationAt(nowUtc);
    final pausedDur = session.pausedDurationAt(nowUtc);
    final uncertainDur = Duration(seconds: session.uncertainGapSeconds);
    final title = session.titleSnapshot.trim().isEmpty
        ? 'Activity Session'
        : session.titleSnapshot;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            headingLevel: 2,
            child: const AppStatusBadge(
              label: 'Interrupted Activity Timer Recovery Required',
              tone: AppSemanticTone.warning,
              icon: Icons.warning_amber_rounded,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Semantics(
            header: true,
            headingLevel: 3,
            child: Text(
              '$title — Verified active: ${_formatDuration(activeDur)} • '
              'Paused: ${_formatDuration(pausedDur)} • '
              'Uncertain gap: ${_formatDuration(uncertainDur)}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Uncertain intervals while closed or suspended are never counted automatically as verified active time.',
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              AppPrimaryButton(
                label: 'Finish (Verified Time)',
                semanticLabel: 'Finish (Verified Time): $title',
                icon: Icons.shield_outlined,
                onPressed: () => actNotifier.resolveRecoveredSession(
                  sessionId: session.id,
                  resolution: ActivitySessionRecoveryResolution.discardedGap,
                ),
              ),
              AppSecondaryButton(
                label: 'Resume (Discard Gap)',
                semanticLabel: 'Resume (Discard Gap): $title',
                icon: Icons.play_arrow,
                onPressed: () => actNotifier.resolveRecoveredSession(
                  sessionId: session.id,
                  resolution: ActivitySessionRecoveryResolution.continuedActive,
                ),
              ),
              AppSecondaryButton(
                label: 'Correct Duration',
                semanticLabel: 'Correct Duration: $title',
                icon: Icons.edit_outlined,
                onPressed: () async {
                  final res = await showActivitySessionCorrectionDialog(
                    context: context,
                    session: session,
                    nowUtc: nowUtc,
                  );
                  if (res != null) {
                    await actNotifier.resolveRecoveredSession(
                      sessionId: session.id,
                      resolution:
                          ActivitySessionRecoveryResolution.manualCorrected,
                      manualActiveSeconds: res.activeSeconds,
                      correctionReason: res.reason,
                    );
                  }
                },
              ),
              AppSecondaryButton(
                label: 'Cancel Session',
                semanticLabel: 'Cancel Activity Session: $title',
                icon: Icons.cancel_outlined,
                onPressed: () => actNotifier.cancelTimer(session.id),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActiveSessionCard(
    BuildContext context,
    FocusRoutineState state,
    FocusRoutineController notifier,
    FocusSession session,
  ) {
    final nowUtc = state.tickNowUtc;
    final activeDur = session.liveActiveDurationAt(nowUtc);
    final breakDur = session.liveBreakDurationAt(nowUtc);
    final rem = session.remainingCountdownAt(nowUtc);
    final planned = session.plannedDuration;
    final targetReached = session.isCountdownTargetReachedAt(nowUtc);
    final progressValue =
        (session.timerMode == FocusTimerMode.countdown &&
            planned != null &&
            planned.inSeconds > 0)
        ? (activeDur.inSeconds / planned.inSeconds).clamp(0.0, 1.0)
        : null;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                session.title,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              Semantics(
                container: true,
                liveRegion: true,
                child: AppStatusBadge(
                  label: session.isOnBreak
                      ? 'On Break'
                      : _sessionStatusLabel(session.status),
                  tone: session.isOnBreak
                      ? AppSemanticTone.info
                      : (session.status == FocusSessionStatus.active
                            ? AppSemanticTone.success
                            : AppSemanticTone.warning),
                ),
              ),
              AppStatusBadge(
                label: session.timerMode == FocusTimerMode.countdown
                    ? 'Countdown'
                    : 'Count-Up',
                tone: AppSemanticTone.neutral,
              ),
              if (targetReached)
                Semantics(
                  container: true,
                  liveRegion: true,
                  child: const AppStatusBadge(
                    label: 'Planned Target Reached',
                    tone: AppSemanticTone.success,
                    icon: Icons.flag_outlined,
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Center(
            child: Semantics(
              excludeSemantics: true,
              label:
                  '${rem != null ? 'Remaining' : 'Elapsed'} ${_formatDuration(rem ?? activeDur)}',
              child: Text(
                _formatDuration(rem ?? activeDur),
                style: Theme.of(context).textTheme.displayMedium,
              ),
            ),
          ),
          if (progressValue != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Semantics(
              label:
                  'Focus progress ${(progressValue * 100).round()}% of ${session.plannedFocusMinutes} minutes',
              child: LinearProgressIndicator(value: progressValue),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              AppStatusBadge(
                label: 'Verified Active: ${_formatDuration(activeDur)}',
                tone: AppSemanticTone.success,
                icon: Icons.timer_outlined,
              ),
              AppStatusBadge(
                label: 'Break Tracked: ${_formatDuration(breakDur)}',
                tone: AppSemanticTone.info,
                icon: Icons.coffee_outlined,
              ),
              if (session.uncertainDuration > Duration.zero)
                AppStatusBadge(
                  label:
                      'Uncertain Flagged: ${_formatDuration(session.uncertainDuration)}',
                  tone: AppSemanticTone.warning,
                  icon: Icons.help_outline,
                ),
              if (session.plannedFocusMinutes != null)
                AppStatusBadge(
                  label: 'Planned Focus: ${session.plannedFocusMinutes}m',
                  tone: AppSemanticTone.neutral,
                ),
            ],
          ),
          if (session.linkedTaskId != null ||
              session.linkedLearningItemId != null ||
              session.linkedActivityId != null ||
              session.linkedGoalId != null ||
              session.linkedProjectId != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Linked Context: ${_describeSessionLink(state, session)}',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              _buildSessionControls(context, notifier, session),
              AppSecondaryButton(
                focusNode: _distractionToggleFocus,
                label: 'Distraction-Free View',
                icon: Icons.center_focus_strong_outlined,
                onPressed: () {
                  notifier.toggleDistractionFree(true);
                  _requestFocusPostFrame(_distractionToggleFocus);
                },
              ),
              FilterChip(
                label: const Text('Completion Chime'),
                selected: state.completionSoundEnabled,
                avatar: Icon(
                  state.completionSoundEnabled
                      ? Icons.volume_up_outlined
                      : Icons.volume_off_outlined,
                  size: 18,
                ),
                onSelected: (v) => notifier.setCompletionSoundEnabled(v),
              ),
              AppSecondaryButton(
                label: 'Test Chime',
                icon: Icons.music_note_outlined,
                onPressed: () => notifier.playTestChime(),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSessionControls(
    BuildContext context,
    FocusRoutineController notifier,
    FocusSession session,
  ) {
    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: [
        if (session.status == FocusSessionStatus.active) ...[
          AppSecondaryButton(
            focusNode: _sessionActionFocus,
            label: 'Pause Focus',
            icon: Icons.pause_outlined,
            onPressed: () async {
              await notifier.pauseFocusSession(session.id);
              if (mounted) _requestFocusPostFrame(_sessionActionFocus);
            },
          ),
          AppSecondaryButton(
            label: 'Take Break',
            icon: Icons.coffee_outlined,
            onPressed: () async {
              await notifier.pauseFocusSession(session.id, startBreak: true);
              if (mounted) _requestFocusPostFrame(_sessionActionFocus);
            },
          ),
          AppPrimaryButton(
            label: 'Finish Session',
            icon: Icons.check_circle_outline,
            onPressed: () => notifier.finishFocusSession(session.id),
          ),
          AppSecondaryButton(
            label: 'Cancel Session',
            icon: Icons.cancel_outlined,
            onPressed: () => notifier.cancelFocusSession(session.id),
          ),
        ] else if (session.isOnBreak) ...[
          AppPrimaryButton(
            focusNode: _sessionActionFocus,
            label: 'Resume Focus',
            icon: Icons.play_arrow_outlined,
            onPressed: () async {
              await notifier.resumeFocusSession(session.id);
              if (mounted) _requestFocusPostFrame(_sessionActionFocus);
            },
          ),
          AppSecondaryButton(
            label: 'End Break',
            icon: Icons.stop_outlined,
            onPressed: () async {
              await notifier.endBreakForSession(session.id);
              if (mounted) _requestFocusPostFrame(_sessionActionFocus);
            },
          ),
          AppSecondaryButton(
            label: 'Finish Session',
            icon: Icons.check_circle_outline,
            onPressed: () => notifier.finishFocusSession(session.id),
          ),
          AppSecondaryButton(
            label: 'Cancel Session',
            icon: Icons.cancel_outlined,
            onPressed: () => notifier.cancelFocusSession(session.id),
          ),
        ] else ...[
          AppPrimaryButton(
            focusNode: _sessionActionFocus,
            label: 'Resume Focus',
            icon: Icons.play_arrow_outlined,
            onPressed: () async {
              await notifier.resumeFocusSession(session.id);
              if (mounted) _requestFocusPostFrame(_sessionActionFocus);
            },
          ),
          AppSecondaryButton(
            label: 'Start Break',
            icon: Icons.coffee_outlined,
            onPressed: () async {
              await notifier.startBreakForSession(session.id);
              if (mounted) _requestFocusPostFrame(_sessionActionFocus);
            },
          ),
          AppSecondaryButton(
            label: 'Finish Session',
            icon: Icons.check_circle_outline,
            onPressed: () => notifier.finishFocusSession(session.id),
          ),
          AppSecondaryButton(
            label: 'Cancel Session',
            icon: Icons.cancel_outlined,
            onPressed: () => notifier.cancelFocusSession(session.id),
          ),
        ],
      ],
    );
  }

  Widget _buildStartSessionCard(
    BuildContext context,
    FocusRoutineState state,
    FocusRoutineController notifier,
  ) {
    final linkChoices = _buildLinkedEntityChoices(state);
    final effectiveLink = linkChoices.any((c) => c.key == _linkedEntityKey)
        ? _linkedEntityKey
        : null;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Start Focus Session',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.xs),
          if (state.presets.isNotEmpty) ...[
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                for (final p in state.presets)
                  ChoiceChip(
                    label: Text(
                      '${p.name} (${p.timerMode == FocusTimerMode.countdown ? '${p.focusMinutes}m' : 'Count-Up'})',
                    ),
                    selected: _selectedPresetId == p.id,
                    onSelected: (_) {
                      setState(() {
                        _selectedPresetId = p.id;
                        _timerMode = p.timerMode;
                        _focusMinCtrl.text = p.focusMinutes.toString();
                        _breakMinCtrl.text = p.shortBreakMinutes.toString();
                        _titleCtrl.text = p.name;
                      });
                      notifier.setCompletionSoundEnabled(
                        p.soundEnabled,
                        persistOnDefault: false,
                      );
                    },
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (_formError != null) ...[
            Semantics(
              container: true,
              liveRegion: true,
              child: Text(
                _formError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              SizedBox(
                width: 260,
                child: AppTextInput(
                  label: 'Session Label *',
                  controller: _titleCtrl,
                ),
              ),
              SizedBox(
                width: 170,
                child: DropdownButtonFormField<FocusTimerMode>(
                  isExpanded: true,
                  initialValue: _timerMode,
                  decoration: const InputDecoration(labelText: 'Timer Mode'),
                  items: const [
                    DropdownMenuItem(
                      value: FocusTimerMode.countdown,
                      child: Text('Countdown'),
                    ),
                    DropdownMenuItem(
                      value: FocusTimerMode.countUp,
                      child: Text('Count-Up'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      setState(() => _timerMode = v);
                    }
                  },
                ),
              ),
              if (_timerMode == FocusTimerMode.countdown)
                SizedBox(
                  width: 150,
                  child: AppTextInput(
                    label: 'Focus Minutes',
                    controller: _focusMinCtrl,
                  ),
                ),
              SizedBox(
                width: 150,
                child: AppTextInput(
                  label: 'Break Minutes',
                  controller: _breakMinCtrl,
                ),
              ),
              SizedBox(
                width: 260,
                child: DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: effectiveLink,
                  decoration: const InputDecoration(
                    labelText: 'Linked Work Item (Optional)',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('None (Standalone Focus)'),
                    ),
                    for (final c in linkChoices)
                      DropdownMenuItem<String?>(
                        value: c.key,
                        child: Text(c.label),
                      ),
                  ],
                  onChanged: (v) => setState(() => _linkedEntityKey = v),
                ),
              ),
              SizedBox(
                width: 190,
                child: DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: _categoryId,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('None'),
                    ),
                    for (final c in state.categories)
                      DropdownMenuItem<String?>(
                        value: c.id,
                        child: Text(c.name),
                      ),
                  ],
                  onChanged: (v) => setState(() => _categoryId = v),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          AppTextInput(label: 'Session Notes', controller: _notesCtrl),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Start in distraction-minimizing mode'),
            value: _startDistractionFree,
            onChanged: (v) => setState(() => _startDistractionFree = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Play audio chime when focus completes'),
            subtitle: const Text(
              'Optional calm local WAV chime (muted when off; never triggered on cancelled sessions).',
            ),
            value: state.completionSoundEnabled,
            onChanged: (v) => notifier.setCompletionSoundEnabled(v),
          ),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppPrimaryButton(
                label: 'Start Focus',
                icon: Icons.play_circle_outline,
                onPressed: () async {
                  final label = _titleCtrl.text.trim();
                  final fm = _timerMode == FocusTimerMode.countdown
                      ? int.tryParse(_focusMinCtrl.text.trim())
                      : null;
                  final bm = int.tryParse(_breakMinCtrl.text.trim()) ?? 0;
                  if (label.isEmpty ||
                      (_timerMode == FocusTimerMode.countdown &&
                          (fm == null || fm < 1))) {
                    setState(
                      () => _formError =
                          'Enter a session label and positive focus minutes.',
                    );
                    return;
                  }
                  setState(() => _formError = null);
                  String? taskId;
                  String? learnId;
                  String? actId;
                  String? goalId;
                  String? projId;
                  if (effectiveLink != null) {
                    final parts = effectiveLink.split(':');
                    if (parts[0] == 'task') taskId = parts[1];
                    if (parts[0] == 'learn') learnId = parts[1];
                    if (parts[0] == 'act') actId = parts[1];
                    if (parts[0] == 'goal') goalId = parts[1];
                    if (parts[0] == 'proj') projId = parts[1];
                  }
                  await notifier.startFocusSession(
                    title: label,
                    notes: _notesCtrl.text.trim(),
                    timerMode: _timerMode,
                    plannedFocusMinutes: fm,
                    plannedBreakMinutes: bm,
                    categoryId: _categoryId,
                    linkedTaskId: taskId,
                    linkedLearningItemId: learnId,
                    linkedActivityId: actId,
                    linkedGoalId: goalId,
                    linkedProjectId: projId,
                    distractionFree: _startDistractionFree,
                  );
                },
              ),
              AppSecondaryButton(
                label: 'Test Chime',
                icon: Icons.music_note_outlined,
                onPressed: () => notifier.playTestChime(),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRoutinesTab(
    BuildContext context,
    FocusRoutineState state,
    FocusRoutineController notifier,
  ) {
    final activeRun = state.currentRoutineRun;
    final list = state.showArchived
        ? [...state.routineTemplates, ...state.archivedRoutines]
        : state.routineTemplates;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (activeRun != null) ...[
          _buildActiveRoutineRunCard(context, state, notifier, activeRun),
          const SizedBox(height: AppSpacing.md),
        ],
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Routine Definitions (${list.length})',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            FilterChip(
              label: const Text('Show Archived'),
              selected: state.showArchived,
              onSelected: notifier.toggleShowArchived,
            ),
            AppPrimaryButton(
              label: 'Create Routine',
              icon: Icons.add,
              onPressed: () => showRoutineTemplateDialog(context: context),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        if (list.isEmpty)
          AppEmptyStateView(
            title: 'No routines created yet',
            description: 'Build ordered sequences referencing existing activities, learning items, tasks, breaks, or preparation steps without duplicating records.',
            icon: Icons.playlist_play_outlined,
            actionLabel: 'Create Routine',
            onAction: () => showRoutineTemplateDialog(context: context),
          )
        else
          for (final r in list) ...[
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        r.title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      AppStatusBadge(
                        label:
                            '${r.steps.length} steps • ~${r.totalEstimatedMinutes}m',
                        tone: AppSemanticTone.info,
                      ),
                      if (r.isTemplate)
                        const AppStatusBadge(
                          label: 'Template',
                          tone: AppSemanticTone.neutral,
                        ),
                      if (r.recurrenceRuleId != null)
                        const AppStatusBadge(
                          label: 'Calendar Scheduled',
                          tone: AppSemanticTone.success,
                          icon: Icons.calendar_today_outlined,
                        ),
                      if (r.lifecycle.archivedAtUtc != null)
                        const AppStatusBadge(
                          label: 'Archived',
                          tone: AppSemanticTone.warning,
                        ),
                    ],
                  ),
                  if (r.description.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(r.description),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    r.steps
                        .map(
                          (s) =>
                              '${s.sortOrder + 1}. ${s.title} (${s.estimatedMinutes}m${s.isOptional ? ', optional' : ''})',
                        )
                        .join('  •  '),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      if (r.lifecycle.archivedAtUtc == null)
                        AppPrimaryButton(
                          label: 'Run Routine',
                          semanticLabel: 'Run routine ${r.title}',
                          icon: Icons.play_arrow_outlined,
                          onPressed: () => notifier.startRoutineRun(r.id),
                        ),
                      AppSecondaryButton(
                        label: 'Edit',
                        semanticLabel: 'Edit routine ${r.title}',
                        icon: Icons.edit_outlined,
                        onPressed: () => showRoutineTemplateDialog(
                          context: context,
                          existing: r,
                        ),
                      ),
                      AppSecondaryButton(
                        label: 'Duplicate',
                        semanticLabel: 'Duplicate routine ${r.title}',
                        icon: Icons.copy_outlined,
                        onPressed: () => notifier.duplicateRoutine(r.id),
                      ),
                      AppSecondaryButton(
                        label: 'Remind',
                        semanticLabel: 'Add reminder for routine ${r.title}',
                        icon: Icons.alarm_add_outlined,
                        onPressed: () => showQuickReminderDialog(
                          context: context,
                          presetTitle: r.title,
                          presetCategory: ReminderCategory.activity,
                          routineTemplateId: r.id,
                        ),
                      ),
                      AppSecondaryButton(
                        label: r.lifecycle.archivedAtUtc == null
                            ? 'Archive'
                            : 'Restore',
                        onPressed: () => notifier.archiveRoutine(
                          r.id,
                          r.lifecycle.archivedAtUtc == null,
                        ),
                      ),
                      AppSecondaryButton(
                        label: 'Delete',
                        icon: Icons.delete_outline,
                        onPressed: () async {
                          final ok = await showAppConfirmDialog(
                            context: context,
                            title: 'Delete Routine?',
                            message:
                                'Deleting "${r.title}" preserves all past routine run snapshots.',
                            confirmLabel: 'Delete',
                          );
                          if (ok) {
                            await notifier.deleteRoutine(r.id);
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
      ],
    );
  }

  Widget _buildActiveRoutineRunCard(
    BuildContext context,
    FocusRoutineState state,
    FocusRoutineController notifier,
    RoutineRun run,
  ) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Active Routine Run: ${run.titleSnapshot}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              AppStatusBadge(
                label: run.status.name,
                tone: run.status == RoutineRunStatus.needsRecovery
                    ? AppSemanticTone.warning
                    : (run.status == RoutineRunStatus.active
                          ? AppSemanticTone.success
                          : AppSemanticTone.info),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          if (run.status == RoutineRunStatus.needsRecovery) ...[
            const AppAdvisoryBanner(
              title: 'Interrupted Routine Run Recovered',
              message: 'Active step timing stopped cleanly at the last persisted checkpoint without inventing unverified duration.',
              tone: AppSemanticTone.warning,
              icon: Icons.restore_outlined,
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          const AppAdvisoryBanner(
            title: 'Independent Completion Policy',
            message: 'Completing a routine step records routine execution only and never auto-completes linked Tasks, Activities, or Learning Items.',
            tone: AppSemanticTone.info,
            icon: Icons.info_outline,
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              if (run.status == RoutineRunStatus.active)
                AppSecondaryButton(
                  label: 'Pause Run',
                  icon: Icons.pause_outlined,
                  onPressed: () => notifier.pauseRoutineRun(run.id),
                )
              else
                AppPrimaryButton(
                  label: 'Resume Run',
                  icon: Icons.play_arrow_outlined,
                  onPressed: () => notifier.resumeRoutineRun(run.id),
                ),
              AppPrimaryButton(
                label: 'Complete Run',
                icon: Icons.done_all_outlined,
                onPressed: () => notifier.completeRoutineRun(run.id),
              ),
              AppSecondaryButton(
                label: 'Cancel Run',
                icon: Icons.cancel_outlined,
                onPressed: () => notifier.cancelRoutineRun(run.id),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          for (var i = 0; i < run.steps.length; i++) ...[
            _buildStepRunTile(context, state, notifier, run, i),
            const SizedBox(height: AppSpacing.xs),
          ],
        ],
      ),
    );
  }

  Widget _buildStepRunTile(
    BuildContext context,
    FocusRoutineState state,
    FocusRoutineController notifier,
    RoutineRun run,
    int index,
  ) {
    final s = run.steps[index];
    final tracked = s.trackedDurationAt(state.tickNowUtc);
    final linkedRoute = s.taskId != null
        ? AppDestination.projects.path
        : (s.learningItemId != null
              ? AppDestination.learning.path
              : (s.activityId != null ? AppDestination.activities.path : null));

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${index + 1}. ${s.titleSnapshot}',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              AppStatusBadge(
                label: s.status.name,
                tone: switch (s.status) {
                  RoutineStepRunStatus.completed => AppSemanticTone.success,
                  RoutineStepRunStatus.inProgress => AppSemanticTone.info,
                  RoutineStepRunStatus.skipped => AppSemanticTone.neutral,
                  RoutineStepRunStatus.paused => AppSemanticTone.warning,
                  RoutineStepRunStatus.pending => AppSemanticTone.neutral,
                },
              ),
              AppStatusBadge(
                label:
                    'Tracked ${_formatDuration(tracked)} / ~${s.estimatedMinutes}m',
                tone: AppSemanticTone.neutral,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              if (s.status == RoutineStepRunStatus.pending ||
                  s.status == RoutineStepRunStatus.paused)
                AppSecondaryButton(
                  label: 'Start Step',
                  onPressed: () => notifier.startStepInRun(run.id, s.id),
                ),
              if (s.status == RoutineStepRunStatus.inProgress)
                AppSecondaryButton(
                  label: 'Pause Step',
                  onPressed: () => notifier.pauseStepInRun(run.id, s.id),
                ),
              if (s.status != RoutineStepRunStatus.completed &&
                  s.status != RoutineStepRunStatus.skipped) ...[
                AppPrimaryButton(
                  label: 'Complete Step',
                  semanticLabel: 'Complete step ${s.titleSnapshot}',
                  onPressed: () => notifier.completeStepInRun(run.id, s.id),
                ),
                AppSecondaryButton(
                  label: 'Skip Step',
                  semanticLabel: 'Skip step ${s.titleSnapshot}',
                  onPressed: () => notifier.skipStepInRun(run.id, s.id),
                ),
                AppSecondaryButton(
                  label: 'Focus Step',
                  semanticLabel: 'Focus on step ${s.titleSnapshot}',
                  icon: Icons.timer_outlined,
                  onPressed: () => notifier.launchFocusForStep(run.id, s.id),
                ),
              ],
              if (index > 0)
                AppSecondaryButton(
                  label: 'Move Up',
                  semanticLabel: 'Move step ${s.titleSnapshot} up',
                  onPressed: () =>
                      notifier.reorderRunSteps(run.id, index, index - 1),
                ),
              if (index < run.steps.length - 1)
                AppSecondaryButton(
                  label: 'Move Down',
                  semanticLabel: 'Move step ${s.titleSnapshot} down',
                  onPressed: () =>
                      notifier.reorderRunSteps(run.id, index, index + 1),
                ),
              if (linkedRoute != null)
                AppSecondaryButton(
                  label: 'Open Linked Item',
                  icon: Icons.open_in_new_outlined,
                  onPressed: () => context.go(linkedRoute),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInsightsTab(
    BuildContext context,
    FocusRoutineState state,
    FocusRoutineController notifier,
  ) {
    final ins = state.insights;
    final list = state.showArchived
        ? [...state.sessions, ...state.archivedSessions]
        : state.sessions;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (ins != null) ...[
          const AppAdvisoryBanner(
            title: 'Recorded Fact Basis',
            message: 'Metrics reflect verified focus segments separately from planned targets, breaks, and uncertain intervals. Time spent never proves mastery or productivity.',
            tone: AppSemanticTone.info,
            icon: Icons.insights_outlined,
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              _KpiTile(
                label: 'Verified Active Focus',
                value: '${ins.totalVerifiedActiveDuration.inMinutes}m',
                tone: AppSemanticTone.success,
              ),
              _KpiTile(
                label: 'Completed Sessions',
                value: '${ins.completedSessionsCount}',
                tone: AppSemanticTone.info,
              ),
              _KpiTile(
                label: 'Avg / Median Session',
                value:
                    '${ins.averageCompletedDuration.inMinutes}m / ${ins.medianCompletedDuration.inMinutes}m',
                tone: AppSemanticTone.neutral,
              ),
              _KpiTile(
                label: 'Tracked Break / Uncertain',
                value:
                    '${ins.totalBreakDuration.inMinutes}m / ${ins.totalUncertainDuration.inMinutes}m',
                tone: AppSemanticTone.warning,
              ),
              _KpiTile(
                label: 'Routine Runs / Rate',
                value: ins.routineCompletionRatePercent == null
                    ? '${ins.totalRoutineRuns} runs'
                    : '${ins.completedRoutineRuns}/${ins.totalRoutineRuns} (${ins.routineCompletionRatePercent!.toStringAsFixed(0)}%)',
                tone: AppSemanticTone.info,
              ),
              _KpiTile(
                label: 'Routine Steps Done / Skipped',
                value:
                    '${ins.totalRoutineStepsCompleted} / ${ins.totalRoutineStepsSkipped}',
                tone: AppSemanticTone.neutral,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (ins.focusMinutesByEntity.isNotEmpty) ...[
            AppAccessibleChartPlaceholder(
              title: 'Verified Focus Minutes by Linked Work',
              isSampleData: false,
              rows: [
                for (final e in ins.focusMinutesByEntity.entries)
                  (label: e.key, value: e.value.toDouble(), unit: 'min'),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
          ],
        ],
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Focus Session History (${list.length})',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            FilterChip(
              label: const Text('Show Archived'),
              selected: state.showArchived,
              onSelected: notifier.toggleShowArchived,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        if (list.isEmpty)
          const AppCard(child: Text('No focus sessions in history yet.'))
        else
          for (final s in list) ...[
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        s.title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      AppStatusBadge(
                        label: s.status.name,
                        tone: s.status == FocusSessionStatus.completed
                            ? AppSemanticTone.success
                            : AppSemanticTone.neutral,
                      ),
                      AppStatusBadge(
                        label:
                            '${s.verifiedActiveDuration.inMinutes}m verified',
                        tone: AppSemanticTone.info,
                      ),
                      if (s.breakDuration > Duration.zero)
                        AppStatusBadge(
                          label: '${s.breakDuration.inMinutes}m break',
                          tone: AppSemanticTone.neutral,
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Started UTC: ${s.segments.isEmpty ? s.lifecycle.createdAtUtc.toIso8601String() : s.segments.first.startedAtUtc.toIso8601String()} • '
                    'Context: ${_describeSessionLink(state, s)}',
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      AppSecondaryButton(
                        label: 'Correct Duration',
                        semanticLabel: 'Correct Duration: ${s.title}',
                        icon: Icons.edit_note_outlined,
                        onPressed: () => showFocusManualCorrectionDialog(
                          context: context,
                          session: s,
                        ),
                      ),
                      AppSecondaryButton(
                        label: s.lifecycle.archivedAtUtc == null
                            ? 'Archive'
                            : 'Restore',
                        semanticLabel:
                            '${s.lifecycle.archivedAtUtc == null ? 'Archive' : 'Restore'}: ${s.title}',
                        onPressed: () => notifier.archiveSession(
                          s.id,
                          s.lifecycle.archivedAtUtc == null,
                        ),
                      ),
                      AppSecondaryButton(
                        label: 'Delete',
                        semanticLabel: 'Delete focus session: ${s.title}',
                        icon: Icons.delete_outline,
                        onPressed: () async {
                          final ok = await showAppConfirmDialog(
                            context: context,
                            title: 'Delete Focus Session?',
                            message:
                                'Soft-deletes "${s.title}" from focus history.',
                            confirmLabel: 'Delete',
                          );
                          if (ok) {
                            await notifier.deleteSession(s.id);
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
        const SizedBox(height: AppSpacing.md),
        Text(
          'Routine Run History (${state.routineRuns.length})',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.xs),
        if (state.routineRuns.isEmpty)
          const AppCard(child: Text('No routine runs recorded yet.'))
        else
          for (final rr in state.routineRuns) ...[
            AppCard(
              child: Text(
                '${rr.titleSnapshot} — ${rr.status.name} • '
                '${rr.completedStepsCount}/${rr.steps.length} steps done, '
                '${rr.skippedStepsCount} skipped • '
                '${Duration(seconds: rr.totalTrackedSeconds).inMinutes}m tracked',
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
        if (state.corrections.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          Text(
            'Manual Correction Audit Trail (${state.corrections.length})',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.xs),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final c in state.corrections.take(15))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '${c.correctedAtUtc.toIso8601String()}: '
                      '${(c.previousVerifiedSeconds / 60).round()}m -> '
                      '${(c.newVerifiedSeconds / 60).round()}m (${c.reason})',
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildPresetsTab(
    BuildContext context,
    FocusRoutineState state,
    FocusRoutineController notifier,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppPrimaryButton(
          label: 'Create Focus Preset',
          icon: Icons.add,
          onPressed: () => showFocusPresetDialog(context: context),
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final p in state.presets) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      p.name,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (p.isDefault)
                      const AppStatusBadge(
                        label: 'Default',
                        tone: AppSemanticTone.success,
                      ),
                    AppStatusBadge(
                      label: p.timerMode == FocusTimerMode.countdown
                          ? '${p.focusMinutes}m focus / ${p.shortBreakMinutes}m break / ${p.longBreakMinutes}m long (every ${p.sessionsBeforeLongBreak})'
                          : 'Count-Up',
                      tone: AppSemanticTone.info,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Cue sound: ${p.soundEnabled ? 'Enabled' : 'Off'} • '
                  'Reminder alert: ${p.notificationsEnabled ? 'Opt-in' : 'Off'}',
                ),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    AppSecondaryButton(
                      label: 'Edit',
                      semanticLabel: 'Edit preset: ${p.name}',
                      onPressed: () =>
                          showFocusPresetDialog(context: context, existing: p),
                    ),
                    AppSecondaryButton(
                      label: 'Delete',
                      semanticLabel: 'Delete preset: ${p.name}',
                      onPressed: () => notifier.deletePreset(p.id),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
      ],
    );
  }

  List<({String key, String label})> _buildLinkedEntityChoices(
    FocusRoutineState state,
  ) {
    return [
      for (final t in state.tasks)
        (key: 'task:${t.id}', label: 'Task: ${t.title}'),
      for (final l in state.learningItems)
        (key: 'learn:${l.id}', label: 'Learning: ${l.title}'),
      for (final a in state.activities)
        (key: 'act:${a.id}', label: 'Activity: ${a.title}'),
      for (final g in state.goals)
        (key: 'goal:${g.id}', label: 'Goal: ${g.title}'),
      for (final p in state.projects)
        (key: 'proj:${p.id}', label: 'Project: ${p.title}'),
    ];
  }

  String _describeSessionLink(FocusRoutineState state, FocusSession s) {
    if (s.linkedTaskId != null) {
      return 'Task: ${state.tasks.where((t) => t.id == s.linkedTaskId).firstOrNull?.title ?? s.linkedTaskId}';
    }
    if (s.linkedLearningItemId != null) {
      return 'Learning: ${state.learningItems.where((l) => l.id == s.linkedLearningItemId).firstOrNull?.title ?? s.linkedLearningItemId}';
    }
    if (s.linkedActivityId != null) {
      return 'Activity: ${state.activities.where((a) => a.id == s.linkedActivityId).firstOrNull?.title ?? s.linkedActivityId}';
    }
    if (s.linkedGoalId != null) {
      return 'Goal: ${state.goals.where((g) => g.id == s.linkedGoalId).firstOrNull?.title ?? s.linkedGoalId}';
    }
    if (s.linkedProjectId != null) {
      return 'Project: ${state.projects.where((p) => p.id == s.linkedProjectId).firstOrNull?.title ?? s.linkedProjectId}';
    }
    return 'Standalone Focus';
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.label,
    required this.value,
    required this.tone,
  });

  final String label;
  final String value;
  final AppSemanticTone tone;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 250,
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppStatusBadge(label: label, tone: tone),
            const SizedBox(height: AppSpacing.xs),
            Text(value, style: Theme.of(context).textTheme.titleLarge),
          ],
        ),
      ),
    );
  }
}

String _sessionStatusLabel(FocusSessionStatus s) => switch (s) {
  FocusSessionStatus.active => 'Focusing',
  FocusSessionStatus.paused => 'Paused',
  FocusSessionStatus.needsRecovery => 'Needs Recovery',
  FocusSessionStatus.completed => 'Completed',
  FocusSessionStatus.cancelled => 'Cancelled',
};

String _formatDuration(Duration d) {
  final total = d.isNegative ? 0 : d.inSeconds;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  if (h > 0) {
    return '${h.toString().padLeft(2, '0')}:'
        '${m.toString().padLeft(2, '0')}:'
        '${s.toString().padLeft(2, '0')}';
  }
  return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}
