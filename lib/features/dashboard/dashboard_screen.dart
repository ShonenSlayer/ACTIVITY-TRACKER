import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/app/routing/app_destinations.dart';
import 'package:activity_learning_tracker/app/states/universal_state_widgets.dart';
import 'package:activity_learning_tracker/features/achievements/achievements_section.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Configurable dashboard foundation with all 10 planned widget slots.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = ref.watch(dashboardLayoutProvider);
    final storage = ref.watch(storageBootstrapProvider);
    final themeSettings = ref.watch(themeSettingsProvider);
    final visibleWidgets = layout.widgets.where((w) => w.visible).toList();
    final pad = AppSpacing.scaled(AppSpacing.md, themeSettings.density);

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppBreakpoints.maxContentWidth,
        ),
        child: ListView(
          padding: EdgeInsets.all(pad),
          children: [
            AppSectionHeader(
              title: 'Dashboard',
              subtitle: layout.showSamplePreview
                  ? 'Showing clearly labeled sample preview data alongside local storage status.'
                  : 'Connected to local storage (${storage.backendName}). Real user metrics appear as modules are populated.',
              trailing: Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  FilterChip(
                    label: const Text('Sample Preview'),
                    selected: layout.showSamplePreview,
                    onSelected: (v) => ref
                        .read(dashboardLayoutProvider.notifier)
                        .setShowSamplePreview(v),
                  ),
                  AppSecondaryButton(
                    label: 'Configure Widgets',
                    icon: Icons.tune,
                    onPressed: () => _openConfigureDialog(context),
                  ),
                ],
              ),
            ),
            SizedBox(height: pad),
            if (visibleWidgets.isEmpty)
              AppEmptyStateView(
                title: 'All dashboard widgets are hidden',
                description: 'Restore the default dashboard layout or enable widgets in Configure Widgets.',
                actionLabel: 'Restore Defaults',
                onAction: () => ref
                    .read(dashboardLayoutProvider.notifier)
                    .restoreDefaults(),
              )
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final twoCols = constraints.maxWidth >= 760;
                  final threeCols = constraints.maxWidth >= 1080;
                  final gap = AppSpacing.scaled(
                    AppSpacing.sm,
                    themeSettings.density,
                  );
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (final placement in visibleWidgets)
                        SizedBox(
                          width: switch (placement.size) {
                            DashboardWidgetSize.wide => constraints.maxWidth,
                            DashboardWidgetSize.standard =>
                              !twoCols
                                  ? constraints.maxWidth
                                  : (constraints.maxWidth - gap) / 2,
                            DashboardWidgetSize.compact =>
                              threeCols
                                  ? (constraints.maxWidth - gap * 2) / 3
                                  : (twoCols
                                        ? (constraints.maxWidth - gap) / 2
                                        : constraints.maxWidth),
                          },
                          child: _DashboardWidgetCard(
                            id: placement.id,
                            showSamplePreview: layout.showSamplePreview,
                            storage: storage,
                            density:
                                placement.size == DashboardWidgetSize.compact
                                ? AppDensityMode.compact
                                : themeSettings.density,
                          ),
                        ),
                    ],
                  );
                },
              ),
            SizedBox(height: pad),
            const AchievementsOverviewCard(),
          ],
        ),
      ),
    );
  }

  Future<void> _openConfigureDialog(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const _DashboardConfigureDialog(),
    );
  }
}

class _DashboardWidgetCard extends StatelessWidget {
  const _DashboardWidgetCard({
    required this.id,
    required this.showSamplePreview,
    required this.storage,
    required this.density,
  });

  final DashboardWidgetId id;
  final bool showSamplePreview;
  final StorageBootstrapState storage;
  final AppDensityMode density;

  @override
  Widget build(BuildContext context) {
    final summary = storage.activitySummary;
    final learningSummary = storage.learningSummary;
    final planningSummary = storage.planningSummary;
    final calSummary = storage.calendarSummary;
    final focusSummary = storage.focusSummary;
    final notesSummary = storage.notesSummary;
    final hasLiveActivities =
        !showSamplePreview &&
        storage.phase == StorageInitPhase.ready &&
        summary != null &&
        (summary.activeCount > 0 ||
            summary.totalCompletionEvents > 0 ||
            summary.needsRecoverySessionCount > 0);
    final hasLiveLearning =
        !showSamplePreview &&
        storage.phase == StorageInitPhase.ready &&
        learningSummary != null &&
        (learningSummary.activeItemsCount > 0 ||
            learningSummary.spacesCount > 0 ||
            learningSummary.totalSessionCount > 0 ||
            learningSummary.totalAssessmentsCount > 0);
    final hasLiveGoals =
        !showSamplePreview &&
        storage.phase == StorageInitPhase.ready &&
        planningSummary != null &&
        (planningSummary.activeGoalsCount > 0 ||
            planningSummary.milestonesTotal > 0);
    final hasLiveTasksProjects =
        !showSamplePreview &&
        storage.phase == StorageInitPhase.ready &&
        planningSummary != null &&
        (planningSummary.activeProjectsCount > 0 ||
            planningSummary.activeTasksCount > 0 ||
            planningSummary.completedTasksCount > 0);
    final hasLiveCalendar =
        !showSamplePreview &&
        storage.phase == StorageInitPhase.ready &&
        calSummary != null &&
        (calSummary.eventsTodayCount > 0 ||
            calSummary.upcomingEventsCount > 0 ||
            calSummary.activeRemindersCount > 0 ||
            calSummary.missedRemindersCount > 0);
    final hasLiveFocus =
        !showSamplePreview &&
        storage.phase == StorageInitPhase.ready &&
        focusSummary != null &&
        (focusSummary.activeFocusCount > 0 ||
            focusSummary.needsRecoveryFocusCount > 0 ||
            focusSummary.completedFocusCount > 0 ||
            focusSummary.activeRoutinesCount > 0 ||
            focusSummary.needsRecoveryRoutinesCount > 0 ||
            focusSummary.completedRoutineRunsCount > 0 ||
            focusSummary.savedRoutineTemplatesCount > 0);
    final hasLiveNotes =
        !showSamplePreview &&
        storage.phase == StorageInitPhase.ready &&
        notesSummary != null &&
        (notesSummary.totalNotesCount > 0 ||
            notesSummary.journalEntriesCount > 0);
    final hasUpcomingSchedule =
        !showSamplePreview &&
        storage.phase == StorageInitPhase.ready &&
        ((calSummary != null &&
                (calSummary.todayScheduleLines.isNotEmpty ||
                    calSummary.upcomingReminderLines.isNotEmpty ||
                    calSummary.missedReminderLines.isNotEmpty)) ||
            storage.upcomingLearningTitles.isNotEmpty ||
            storage.dashboardTaskUpcomingLines.isNotEmpty);
    final hasRecentActivity =
        !showSamplePreview &&
        storage.phase == StorageInitPhase.ready &&
        (storage.recentCompletionTitles.isNotEmpty ||
            storage.recentLearningSessionSummaries.isNotEmpty ||
            storage.recentTaskCompletions.isNotEmpty ||
            storage.recentFocusSummaries.isNotEmpty ||
            storage.recentNoteSummaries.isNotEmpty);
    final isLiveWidget = switch (id) {
      DashboardWidgetId.dailyOverview =>
        hasLiveActivities ||
            hasLiveLearning ||
            hasLiveGoals ||
            hasLiveTasksProjects ||
            hasLiveCalendar ||
            hasLiveFocus ||
            hasLiveNotes,
      DashboardWidgetId.todayActivities ||
      DashboardWidgetId.habits => hasLiveActivities,
      DashboardWidgetId.learningProgress => hasLiveLearning,
      DashboardWidgetId.goals => hasLiveGoals,
      DashboardWidgetId.tasksAndDeadlines => hasLiveTasksProjects,
      DashboardWidgetId.upcomingSchedule => hasUpcomingSchedule,
      DashboardWidgetId.recentActivity => hasRecentActivity,
      DashboardWidgetId.focusSessions => hasLiveFocus,
      DashboardWidgetId.quickActions => false,
    };

    return AppCard(
      density: density,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                header: true,
                headingLevel: 2,
                child: Text(
                  id.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              AppStatusBadge(
                label: showSamplePreview
                    ? 'Sample Data'
                    : (isLiveWidget ? 'Live Data' : 'Empty / Shell'),
                tone: showSamplePreview
                    ? AppSemanticTone.info
                    : (isLiveWidget
                          ? AppSemanticTone.success
                          : AppSemanticTone.neutral),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          _buildWidgetContent(context),
        ],
      ),
    );
  }

  Widget _buildWidgetContent(BuildContext context) {
    if (id == DashboardWidgetId.quickActions) {
      return Wrap(
        spacing: AppSpacing.xs,
        runSpacing: AppSpacing.xs,
        children: [
          AppPrimaryButton(
            label: 'Activities',
            icon: Icons.check_circle_outline,
            onPressed: () => context.go(AppDestination.activities.path),
          ),
          AppSecondaryButton(
            label: 'Learning',
            icon: Icons.menu_book_outlined,
            onPressed: () => context.go(AppDestination.learning.path),
          ),
          AppSecondaryButton(
            label: 'Manage Goals',
            icon: Icons.flag_outlined,
            onPressed: () => context.go(AppDestination.goals.path),
          ),
          AppSecondaryButton(
            label: 'Projects',
            icon: Icons.checklist_outlined,
            onPressed: () => context.go(AppDestination.projects.path),
          ),
          AppSecondaryButton(
            label: 'Open Calendar',
            icon: Icons.calendar_month_outlined,
            onPressed: () => context.go(AppDestination.calendar.path),
          ),
          AppSecondaryButton(
            label: 'Open Reminders',
            icon: Icons.notifications_outlined,
            onPressed: () => context.go(AppDestination.notifications.path),
          ),
          AppSecondaryButton(
            label: 'Focus',
            icon: Icons.timer_outlined,
            onPressed: () => context.go(AppDestination.focus.path),
          ),
          AppSecondaryButton(
            label: 'Notes',
            icon: Icons.note_alt_outlined,
            onPressed: () => context.go(AppDestination.notes.path),
          ),
          AppSecondaryButton(
            label: 'Search',
            icon: Icons.search_outlined,
            onPressed: () => context.go(AppDestination.search.path),
          ),
          AppSecondaryButton(
            label: 'Analytics',
            icon: Icons.insights_outlined,
            onPressed: () => context.go(AppDestination.analytics.path),
          ),
          AppSecondaryButton(
            label: 'AI & Automation',
            icon: Icons.auto_awesome_outlined,
            onPressed: () => context.go('/settings/assistant'),
          ),
        ],
      );
    }

    final summary = storage.activitySummary;
    final learningSummary = storage.learningSummary;
    final planningSummary = storage.planningSummary;
    final calSummary = storage.calendarSummary;
    final focusSummary = storage.focusSummary;
    final notesSummary = storage.notesSummary;
    final hasLiveActivities =
        summary != null &&
        storage.phase == StorageInitPhase.ready &&
        (summary.activeCount > 0 ||
            summary.totalCompletionEvents > 0 ||
            summary.needsRecoverySessionCount > 0);
    final hasLiveLearning =
        learningSummary != null &&
        storage.phase == StorageInitPhase.ready &&
        (learningSummary.activeItemsCount > 0 ||
            learningSummary.spacesCount > 0 ||
            learningSummary.totalSessionCount > 0 ||
            learningSummary.totalAssessmentsCount > 0);
    final hasLivePlanning =
        planningSummary != null &&
        storage.phase == StorageInitPhase.ready &&
        (planningSummary.activeGoalsCount > 0 ||
            planningSummary.activeProjectsCount > 0 ||
            planningSummary.activeTasksCount > 0 ||
            planningSummary.completedTasksCount > 0);
    final hasLiveCalendar =
        calSummary != null &&
        storage.phase == StorageInitPhase.ready &&
        (calSummary.eventsTodayCount > 0 ||
            calSummary.upcomingEventsCount > 0 ||
            calSummary.activeRemindersCount > 0 ||
            calSummary.missedRemindersCount > 0);
    final hasLiveFocus =
        focusSummary != null &&
        storage.phase == StorageInitPhase.ready &&
        (focusSummary.activeFocusCount > 0 ||
            focusSummary.needsRecoveryFocusCount > 0 ||
            focusSummary.completedFocusCount > 0 ||
            focusSummary.activeRoutinesCount > 0 ||
            focusSummary.needsRecoveryRoutinesCount > 0 ||
            focusSummary.completedRoutineRunsCount > 0 ||
            focusSummary.savedRoutineTemplatesCount > 0);
    final hasLiveNotes =
        notesSummary != null &&
        storage.phase == StorageInitPhase.ready &&
        (notesSummary.totalNotesCount > 0 ||
            notesSummary.journalEntriesCount > 0);
    if (id == DashboardWidgetId.dailyOverview) {
      final dbSummary = storage.phase == StorageInitPhase.ready
          ? 'Persisted records — Activities: ${storage.persistedActivityCount ?? 0}, '
                'Learning: ${storage.persistedLearningCount ?? 0}, '
                'Goals: ${storage.persistedGoalCount ?? 0}, '
                'Notes: ${storage.persistedNoteCount ?? 0}'
          : 'Storage status: ${storage.backendName} (durable=${storage.isDurable})';
      if (showSamplePreview) {
        return Text(
          'Sample Preview: 3 planned activities, 1 study block, 45m focus target.\n$dbSummary',
        );
      }
      if (hasLiveActivities ||
          hasLiveLearning ||
          hasLivePlanning ||
          hasLiveCalendar ||
          hasLiveFocus ||
          hasLiveNotes) {
        final parts = <String>[
          if (hasLiveActivities)
            'Activities: ${summary.activeCount} active • ${summary.completedTodayCount} completed today'
                '${summary.needsRecoverySessionCount > 0 ? ' • ${summary.needsRecoverySessionCount} timer recovery needed' : ''}',
          if (hasLiveLearning)
            'Learning: ${learningSummary.activeItemsCount} items • '
                '${learningSummary.completedItemsCount} done • '
                '${learningSummary.totalStudyDuration.inMinutes}m study',
          if (hasLivePlanning)
            'Goals: ${planningSummary.activeGoalsCount} • '
                'Projects: ${planningSummary.activeProjectsCount} • '
                'Tasks: ${planningSummary.activeTasksCount} open (${planningSummary.overdueTasksCount} overdue)',
          if (hasLiveCalendar)
            'Calendar: ${calSummary.eventsTodayCount} today • '
                '${calSummary.upcomingEventsCount} upcoming • '
                'Reminders: ${calSummary.activeRemindersCount} active (${calSummary.missedRemindersCount} missed)',
          if (hasLiveFocus)
            'Focus: ${focusSummary.verifiedMinutesToday}m today (${focusSummary.completedFocusCount} completed) • '
                'Routines: ${focusSummary.savedRoutineTemplatesCount} saved (${focusSummary.completedRoutineRunsCount} runs)',
          if (hasLiveNotes)
            'Notes: ${notesSummary.totalNotesCount} notes (${notesSummary.pinnedNotesCount} pinned) • '
                'Journal: ${notesSummary.journalEntriesCount} entries',
          if (storage.todayAnalytics != null &&
              storage.todayAnalytics!.activities.completionRatePercent != null)
            'Today completion rate (shared engine): '
                '${storage.todayAnalytics!.activities.completionRatePercent!.toStringAsFixed(1)}%',
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${parts.join('\n')}\n$dbSummary'),
            if (storage.attentionInsights.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Needs attention:',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  for (final ins in storage.attentionInsights)
                    Semantics(
                      label: 'Open ${ins.title}: ${ins.detail}',
                      child: ActionChip(
                        avatar: const Icon(Icons.priority_high, size: 16),
                        label: Text(ins.title, overflow: TextOverflow.ellipsis),
                        tooltip: ins.detail,
                        onPressed: () => context.go(ins.route),
                      ),
                    ),
                ],
              ),
            ],
          ],
        );
      }
      return Text('No entries recorded yet.\n$dbSummary');
    }

    if (showSamplePreview) {
      final sampleText = switch (id) {
        DashboardWidgetId.upcomingSchedule =>
          'Sample Preview: 09:00 Algorithms Study • 14:00 Project Review',
        DashboardWidgetId.todayActivities =>
          'Sample Preview: 1 of 3 scheduled activities completed',
        DashboardWidgetId.learningProgress =>
          'Sample Preview: Linear Algebra — 2 verified assessments passed',
        DashboardWidgetId.tasksAndDeadlines =>
          'Sample Preview: 2 upcoming tasks with cycle-free dependencies',
        DashboardWidgetId.goals =>
          'Sample Preview: Term Goal — 2 of 4 milestones completed (50%)',
        DashboardWidgetId.focusSessions =>
          'Sample Preview: Last session 25m verified active work',
        DashboardWidgetId.habits =>
          'Sample Preview: Evening reading — calm non-punitive check-in',
        DashboardWidgetId.recentActivity =>
          'Sample Preview: Recent note updated and indexed locally',
        DashboardWidgetId.dailyOverview || DashboardWidgetId.quickActions => '',
      };
      return Text(sampleText);
    }

    if (hasLiveLearning) {
      if (id == DashboardWidgetId.learningProgress) {
        final studyMins = learningSummary.totalStudyDuration.inMinutes;
        final revMins = learningSummary.totalRevisionDuration.inMinutes;
        final masteryText = learningSummary.masteredItemsCount > 0
            ? 'Mastery verified: ${learningSummary.masteredItemsCount} item(s) '
                  '(${learningSummary.passedAssessmentsCount}/${learningSummary.totalAssessmentsCount} assessments passed)'
            : 'Mastery status: No verified assessment evidence yet';
        return Text(
          'Spaces: ${learningSummary.spacesCount} • Active items: ${learningSummary.activeItemsCount} '
          '(${learningSummary.completedItemsCount} completed)\n'
          'Study: ${studyMins}m • Revision: ${revMins}m • Sessions: ${learningSummary.totalSessionCount}\n'
          '$masteryText',
        );
      }
      if (id == DashboardWidgetId.upcomingSchedule &&
          storage.upcomingLearningTitles.isNotEmpty) {
        return Text(
          'Active / next learning steps:\n${storage.upcomingLearningTitles.join('\n')}',
        );
      }
    }

    if (hasLivePlanning) {
      if (id == DashboardWidgetId.goals &&
          (planningSummary.activeGoalsCount > 0 ||
              planningSummary.milestonesTotal > 0)) {
        final lines = storage.dashboardGoalLines.isEmpty
            ? 'Active goals: ${planningSummary.activeGoalsCount} • '
                  'Milestones: ${planningSummary.milestonesCompleted}/${planningSummary.milestonesTotal}'
            : storage.dashboardGoalLines.join('\n');
        return Text(
          'Goals: ${planningSummary.completedGoalsCount}/${planningSummary.activeGoalsCount} completed • '
          'Milestones: ${planningSummary.milestonesCompleted}/${planningSummary.milestonesTotal}\n$lines',
        );
      }
      if (id == DashboardWidgetId.tasksAndDeadlines) {
        final lines = storage.dashboardTaskUpcomingLines.isEmpty
            ? 'No open tasks.'
            : storage.dashboardTaskUpcomingLines.join('\n');
        return Text(
          'Projects: ${planningSummary.activeProjectsCount} • '
          'Today: ${planningSummary.todayTasksCount} • '
          'Overdue: ${planningSummary.overdueTasksCount} • '
          'Blocked: ${planningSummary.blockedTasksCount}\n$lines',
        );
      }
    }

    if (id == DashboardWidgetId.upcomingSchedule &&
        storage.phase == StorageInitPhase.ready) {
      final scheduleLines = <String>{
        if (calSummary != null) ...calSummary.missedReminderLines,
        if (calSummary != null) ...calSummary.todayScheduleLines,
        if (calSummary != null) ...calSummary.upcomingReminderLines,
        ...storage.dashboardTaskUpcomingLines,
        ...storage.upcomingLearningTitles,
      }.toList();
      if (scheduleLines.isNotEmpty) {
        return Text(scheduleLines.take(6).join('\n'));
      }
    }

    if (id == DashboardWidgetId.focusSessions && hasLiveFocus) {
      final recNote =
          (focusSummary.needsRecoveryFocusCount > 0 ||
              focusSummary.needsRecoveryRoutinesCount > 0)
          ? '\nNeeds recovery — Focus: ${focusSummary.needsRecoveryFocusCount}, Routines: ${focusSummary.needsRecoveryRoutinesCount}'
          : '';
      return Text(
        'Verified focus today: ${focusSummary.verifiedMinutesToday}m • '
        'Total verified: ${focusSummary.totalVerifiedMinutes}m (${focusSummary.completedFocusCount} completed)\n'
        'Routines: ${focusSummary.savedRoutineTemplatesCount} templates • '
        '${focusSummary.completedRoutineRunsCount} runs completed'
        '$recNote',
      );
    }

    if (id == DashboardWidgetId.recentActivity &&
        storage.phase == StorageInitPhase.ready) {
      final lines = <String>[
        ...storage.recentFocusSummaries,
        ...storage.recentNoteSummaries,
        ...storage.recentCompletionTitles,
        ...storage.recentTaskCompletions,
        ...storage.recentLearningSessionSummaries,
      ];
      if (lines.isNotEmpty) {
        return Text(lines.take(5).join('\n'));
      }
    }

    if (hasLiveActivities) {
      if (id == DashboardWidgetId.todayActivities) {
        final unitPart = summary.unitTotals.entries
            .map((e) => '${e.key}: ${e.value.toStringAsFixed(1)}')
            .join(' • ');
        final recoveryPart = summary.needsRecoverySessionCount > 0
            ? '\nNeeds recovery: ${summary.needsRecoverySessionCount} interrupted timer(s)'
            : '';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Completed today: ${summary.completedTodayCount} • '
              'Total completions: ${summary.totalCompletionEvents}'
              '${unitPart.isEmpty ? '' : '\n$unitPart'}'
              '$recoveryPart',
            ),
            if (summary.needsRecoverySessionCount > 0) ...[
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  AppStatusBadge(
                    label:
                        '${summary.needsRecoverySessionCount} timer recovery waiting',
                    tone: AppSemanticTone.warning,
                    icon: Icons.warning_amber_rounded,
                  ),
                  AppSecondaryButton(
                    label: 'Review Timers',
                    semanticLabel:
                        'Review ${summary.needsRecoverySessionCount} interrupted activity timers',
                    icon: Icons.open_in_new,
                    onPressed: () => context.go('/activities'),
                  ),
                ],
              ),
            ],
          ],
        );
      }
      if (id == DashboardWidgetId.habits) {
        return Text(
          'Active habits: ${summary.habitCount} • Calm, non-punitive check-in status.',
        );
      }
    }

    return Text(
      '${id.subtitle}. Empty until module workflows are enabled in Phases 04–10.',
      style: Theme.of(context).textTheme.bodyMedium
          ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
    );
  }
}

class _DashboardConfigureDialog extends ConsumerWidget {
  const _DashboardConfigureDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = ref.watch(dashboardLayoutProvider);
    final notifier = ref.read(dashboardLayoutProvider.notifier);

    return AlertDialog(
      title: const Text('Configure Dashboard Widgets'),
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 480,
          maxHeight: MediaQuery.sizeOf(context).height * 0.6,
        ),
        child: SizedBox(
          width: double.maxFinite,
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: layout.widgets.length,
            separatorBuilder: (context, index) => const Divider(height: 1),
            itemBuilder: (context, idx) {
              final item = layout.widgets[idx];
              return Padding(
                key: ValueKey(item.id),
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      container: true,
                      label: 'Show ${item.id.title} widget',
                      checked: item.visible,
                      onTap: () => notifier.toggleVisible(item.id),
                      child: ExcludeSemantics(
                        child: CheckboxListTile(
                          value: item.visible,
                          controlAffinity: ListTileControlAffinity.leading,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            item.id.title,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          subtitle: Text(
                            '${item.size.label} size',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          onChanged: (_) => notifier.toggleVisible(item.id),
                        ),
                      ),
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: SegmentedButton<DashboardWidgetSize>(
                            segments: const [
                              ButtonSegment(
                                value: DashboardWidgetSize.compact,
                                label: Text('Compact'),
                              ),
                              ButtonSegment(
                                value: DashboardWidgetSize.standard,
                                label: Text('Standard'),
                              ),
                              ButtonSegment(
                                value: DashboardWidgetSize.wide,
                                label: Text('Wide'),
                              ),
                            ],
                            selected: {item.size},
                            onSelectionChanged: (s) =>
                                notifier.setWidgetSize(item.id, s.first),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Move ${item.id.title} up',
                          onPressed: idx == 0
                              ? null
                              : () => notifier.moveUp(item.id),
                          icon: const Icon(Icons.arrow_upward),
                        ),
                        IconButton(
                          tooltip: 'Move ${item.id.title} down',
                          onPressed: idx == layout.widgets.length - 1
                              ? null
                              : () => notifier.moveDown(item.id),
                          icon: const Icon(Icons.arrow_downward),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: notifier.restoreDefaults,
          child: const Text('Restore Defaults'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ],
    );
  }
}
