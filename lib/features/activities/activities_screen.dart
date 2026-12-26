import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/app/states/universal_state_widgets.dart';
import 'package:activity_learning_tracker/application/services/domain_services.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/core/units/measurement.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/taxonomy.dart';
import 'package:activity_learning_tracker/features/activities/activities_controller.dart';
import 'package:activity_learning_tracker/features/activities/activity_dialogs.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Full Activity & Habit workspace supporting creation, tracking, corrections,
/// timestamped timer sessions, templates, taxonomy, archive, trash, and history.
class ActivitiesScreen extends ConsumerStatefulWidget {
  const ActivitiesScreen({super.key});

  @override
  ConsumerState<ActivitiesScreen> createState() => _ActivitiesScreenState();
}

class _ActivitiesScreenState extends ConsumerState<ActivitiesScreen> {
  final _quickTitleCtrl = TextEditingController();
  final _quickUnitCtrl = TextEditingController(text: 'done');
  final _quickTargetCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();

  ActivityKind _quickKind = ActivityKind.habit;
  MeasurementKind _quickMeasurementKind = MeasurementKind.boolean;
  String? _quickTitleError;
  String? _quickUnitError;
  String? _quickTargetError;

  @override
  void dispose() {
    _quickTitleCtrl.dispose();
    _quickUnitCtrl.dispose();
    _quickTargetCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final storage = ref.watch(storageBootstrapProvider);
    final density = ref.watch(themeSettingsProvider).density;
    final state = ref.watch(activitiesControllerProvider);
    final notifier = ref.read(activitiesControllerProvider.notifier);
    final pad = AppSpacing.scaled(AppSpacing.md, density);

    if (storage.phase != StorageInitPhase.ready || storage.database == null) {
      return AppEmptyStateView(
        title: 'Local database not connected',
        description: 'Activities require an active local database connection. Open the app with platform storage enabled to create and track activities.',
        icon: Icons.storage_outlined,
        actionLabel: 'Retry Storage',
        onAction: () =>
            ref.read(storageBootstrapProvider.notifier).initialize(),
      );
    }

    if (state.isLoading && state.activities.isEmpty) {
      return const AppLoadingView(message: 'Loading activities and habits...');
    }

    final today = notifier.todayLocal();
    final visible = state.visibleActivities(today);

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppBreakpoints.maxContentWidth,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final sideBySideDetail =
                constraints.maxWidth >= 1080 && state.selectedDetail != null;

            if (state.selectedDetail != null && !sideBySideDetail) {
              return ListView(
                padding: EdgeInsets.all(pad),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: AppSecondaryButton(
                      label: 'Back to Activities',
                      icon: Icons.arrow_back,
                      onPressed: () => notifier.selectActivity(null),
                    ),
                  ),
                  SizedBox(height: pad),
                  _ActivityDetailPanel(
                    detail: state.selectedDetail!,
                    categories: state.categories,
                    customFields: state.customFields,
                    density: density,
                  ),
                ],
              );
            }

            final mainList = ListView(
              padding: EdgeInsets.all(pad),
              children: [
                AppSectionHeader(
                  title: 'Activities & Habits',
                  subtitle: 'Calm, verifiable activity tracking with unit-safe measurements, immutable completion history, and auditable corrections.',
                  trailing: Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      AppSecondaryButton(
                        label: 'Taxonomy & Fields',
                        icon: Icons.category_outlined,
                        onPressed: () =>
                            showTaxonomyManagerDialog(context: context),
                      ),
                      AppPrimaryButton(
                        label: 'Advanced Create',
                        icon: Icons.tune,
                        onPressed: () => showAdvancedActivityDialog(
                          context: context,
                          ref: ref,
                        ),
                      ),
                    ],
                  ),
                ),
                if (state.errorMessage != null) ...[
                  SizedBox(height: pad),
                  AppAdvisoryBanner(
                    title: 'Action Failed',
                    message: state.errorMessage!,
                    tone: AppSemanticTone.error,
                    icon: Icons.error_outline,
                    actionLabel: 'Reload',
                    onAction: notifier.reload,
                  ),
                ],
                if (state.recoverableSessions.isNotEmpty) ...[
                  SizedBox(height: pad),
                  _ActivityRecoveryBannerCard(
                    sessions: state.recoverableSessions,
                    notifier: notifier,
                    nowUtc: state.tickNowUtc ?? DateTime.now().toUtc(),
                    density: density,
                  ),
                ],
                if (state.reconciliation != null) ...[
                  SizedBox(height: pad),
                  _ReconciliationSummaryCard(
                    summary: state.reconciliation!,
                    density: density,
                  ),
                ],
                SizedBox(height: pad),
                _buildQuickCreateCard(density, notifier),
                SizedBox(height: pad),
                _buildFiltersBar(state, notifier),
                SizedBox(height: pad),
                if (visible.isEmpty)
                  const AppEmptyStateView(
                    title: 'No matching records',
                    description: 'Use Quick Create above or Advanced Create to add an activity, habit, or template, or clear your current filters.',
                    icon: Icons.check_circle_outline,
                  )
                else
                  for (final activity in visible) ...[
                    _ActivityCard(
                      activity: activity,
                      categories: state.categories,
                      tags: state.tagsByActivityId[activity.id] ?? const [],
                      occurrences:
                          state.occurrencesByActivityId[activity.id] ??
                          const [],
                      activeSession:
                          state.activeSessionByActivityId[activity.id],
                      nowUtc: state.tickNowUtc ?? DateTime.now().toUtc(),
                      today: today,
                      density: density,
                      isSelected: state.selectedActivityId == activity.id,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
              ],
            );

            if (!sideBySideDetail) {
              return mainList;
            }

            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 6, child: mainList),
                const VerticalDivider(width: 1),
                Expanded(
                  flex: 5,
                  child: ListView(
                    padding: EdgeInsets.all(pad),
                    children: [
                      _ActivityDetailPanel(
                        detail: state.selectedDetail!,
                        categories: state.categories,
                        customFields: state.customFields,
                        density: density,
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildQuickCreateCard(
    AppDensityMode density,
    ActivitiesController notifier,
  ) {
    return AppCard(
      density: density,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            headingLevel: 2,
            child: Text(
              'Quick Create',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Semantics(
            container: true,
            liveRegion: true,
            label:
                '${_quickTitleError ?? ''} ${_quickUnitError ?? ''} ${_quickTargetError ?? ''}'
                    .trim(),
            child: const SizedBox.shrink(),
          ),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 240,
                child: AppTextInput(
                  label: 'Activity Title *',
                  controller: _quickTitleCtrl,
                  hintText: 'e.g. Morning Reading',
                  errorText: _quickTitleError,
                ),
              ),
              SizedBox(
                width: 195,
                child: DropdownButtonFormField<ActivityKind>(
                  isExpanded: true,
                  initialValue: _quickKind,
                  decoration: const InputDecoration(labelText: 'Type'),
                  items: [
                    for (final k in ActivityKind.values)
                      DropdownMenuItem(value: k, child: Text(k.name)),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _quickKind = v);
                  },
                ),
              ),
              SizedBox(
                width: 195,
                child: DropdownButtonFormField<MeasurementKind>(
                  isExpanded: true,
                  initialValue: _quickMeasurementKind,
                  decoration: const InputDecoration(labelText: 'Tracking'),
                  items: [
                    for (final m in MeasurementKind.values)
                      DropdownMenuItem(value: m, child: Text(m.name)),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      setState(() {
                        _quickMeasurementKind = v;
                        _quickUnitError = null;
                        if (v == MeasurementKind.boolean) {
                          _quickTargetCtrl.clear();
                          _quickTargetError = null;
                        }
                        _quickUnitCtrl.text = switch (v) {
                          MeasurementKind.boolean => 'done',
                          MeasurementKind.duration => 'min',
                          MeasurementKind.count => 'times',
                          MeasurementKind.distance => 'km',
                          MeasurementKind.quantity => 'units',
                          MeasurementKind.percentage => '%',
                          MeasurementKind.milestone => 'steps',
                          MeasurementKind.customNumeric => 'pts',
                        };
                      });
                    }
                  },
                ),
              ),
              SizedBox(
                width: 110,
                child: AppTextInput(
                  label: 'Unit *',
                  controller: _quickUnitCtrl,
                  errorText: _quickUnitError,
                ),
              ),
              if (_quickMeasurementKind != MeasurementKind.boolean)
                SizedBox(
                  width: 110,
                  child: AppTextInput(
                    label: 'Target',
                    controller: _quickTargetCtrl,
                    errorText: _quickTargetError,
                  ),
                ),
              AppPrimaryButton(
                label: 'Quick Add',
                icon: Icons.add,
                onPressed: () => _submitQuickCreate(notifier),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _submitQuickCreate(ActivitiesController notifier) async {
    final title = _quickTitleCtrl.text.trim();
    final unit = _quickUnitCtrl.text.trim();
    String? titleErr;
    String? unitErr;
    String? targetErr;
    if (title.isEmpty) {
      titleErr = 'Title is required.';
    }
    if (unit.isEmpty) {
      unitErr = 'Unit is required.';
    }
    double? target;
    if (_quickMeasurementKind != MeasurementKind.boolean) {
      final rawTarget = _quickTargetCtrl.text.trim();
      if (rawTarget.isNotEmpty) {
        target = double.tryParse(rawTarget);
        if (target == null || target < 0) {
          targetErr = 'Target must be a non-negative number.';
        }
      }
    }
    if (titleErr != null || unitErr != null || targetErr != null) {
      setState(() {
        _quickTitleError = titleErr;
        _quickUnitError = unitErr;
        _quickTargetError = targetErr;
      });
      return;
    }
    setState(() {
      _quickTitleError = null;
      _quickUnitError = null;
      _quickTargetError = null;
    });

    final created = await notifier.quickCreate(
      title: title,
      kind: _quickKind,
      measurementKind: _quickMeasurementKind,
      unit: unit,
      targetValue: target,
    );
    if (created != null && mounted) {
      _quickTitleCtrl.clear();
      _quickTargetCtrl.clear();
    }
  }

  Widget _buildFiltersBar(
    ActivitiesState state,
    ActivitiesController notifier,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final tab in ActivityTrackerFilter.values)
              ChoiceChip(
                label: Text(tab.label),
                selected: state.filter == tab,
                onSelected: (_) => notifier.setFilter(tab),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 240,
              child: AppTextInput(
                label: 'Filter activities',
                controller: _searchCtrl,
                hintText: 'Title, notes, or unit',
                onChanged: notifier.setSearchQuery,
              ),
            ),
            if (state.categories.isNotEmpty)
              SizedBox(
                width: 200,
                child: DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: state.selectedCategoryId,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('All categories'),
                    ),
                    for (final c in state.categories)
                      DropdownMenuItem<String?>(
                        value: c.id,
                        child: Text(c.name),
                      ),
                  ],
                  onChanged: notifier.setCategoryFilter,
                ),
              ),
            if (state.tags.isNotEmpty)
              SizedBox(
                width: 180,
                child: DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: state.selectedTagId,
                  decoration: const InputDecoration(labelText: 'Tag'),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('All tags'),
                    ),
                    for (final t in state.tags)
                      DropdownMenuItem<String?>(
                        value: t.id,
                        child: Text(t.name),
                      ),
                  ],
                  onChanged: notifier.setTagFilter,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _ReconciliationSummaryCard extends StatelessWidget {
  const _ReconciliationSummaryCard({
    required this.summary,
    required this.density,
  });

  final ActivityReconciliationSummary summary;
  final AppDensityMode density;

  @override
  Widget build(BuildContext context) {
    final unitTotals = summary.unitTotals;
    final duration = summary.totalTrackedSessionDuration;
    return AppCard(
      density: density,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Activity Reconciliation (Verified Local Records)',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              AppStatusBadge(
                label: 'Active: ${summary.activeCount}',
                tone: AppSemanticTone.info,
                icon: Icons.check_circle_outline,
              ),
              AppStatusBadge(
                label: 'Habits: ${summary.habitCount}',
                tone: AppSemanticTone.neutral,
                icon: Icons.repeat,
              ),
              AppStatusBadge(
                label: 'Completed Today: ${summary.completedTodayCount}',
                tone: AppSemanticTone.success,
                icon: Icons.today,
              ),
              AppStatusBadge(
                label: 'Events: ${summary.totalCompletionEvents}',
                tone: AppSemanticTone.neutral,
                icon: Icons.history,
              ),
              AppStatusBadge(
                label:
                    'Session Time: ${duration.inMinutes}m (${summary.activeTimerCount} running'
                    '${summary.pausedTimerCount > 0 ? ', ${summary.pausedTimerCount} paused' : ''}'
                    '${summary.needsRecoverySessionCount > 0 ? ', ${summary.needsRecoverySessionCount} recovery' : ''})',
                tone: summary.needsRecoverySessionCount > 0
                    ? AppSemanticTone.warning
                    : AppSemanticTone.info,
                icon: Icons.timer_outlined,
              ),
              for (final entry in unitTotals.entries)
                AppStatusBadge(
                  label: '${entry.key}: ${entry.value.toStringAsFixed(1)}',
                  tone: AppSemanticTone.success,
                  icon: Icons.straighten,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActivityCard extends ConsumerWidget {
  const _ActivityCard({
    required this.activity,
    required this.categories,
    required this.tags,
    required this.occurrences,
    required this.activeSession,
    required this.nowUtc,
    required this.today,
    required this.density,
    required this.isSelected,
  });

  final ActivityDefinition activity;
  final List<Category> categories;
  final List<Tag> tags;
  final List<ActivityOccurrence> occurrences;
  final ActivitySession? activeSession;
  final DateTime nowUtc;
  final LocalDate today;
  final AppDensityMode density;
  final bool isSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(activitiesControllerProvider.notifier);
    final isDeleted = activity.lifecycle.deletedAtUtc != null;
    final isArchived = activity.lifecycle.archivedAtUtc != null;
    final todayOcc = occurrences
        .where((o) => o.localDate == today && o.lifecycle.deletedAtUtc == null)
        .firstOrNull;
    final catName = categories
        .where((c) => c.id == activity.categoryId)
        .map((c) => c.name)
        .firstOrNull;

    final statusTone = switch (todayOcc?.status) {
      ActivityExecutionStatus.completed => AppSemanticTone.success,
      ActivityExecutionStatus.skipped => AppSemanticTone.warning,
      ActivityExecutionStatus.missed => AppSemanticTone.error,
      _ => AppSemanticTone.neutral,
    };

    return AppCard(
      density: density,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    activity.title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
              AppStatusBadge(
                label: activity.isTemplate ? 'Template' : activity.kind.name,
                tone: isSelected
                    ? AppSemanticTone.info
                    : AppSemanticTone.neutral,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xxs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xxs,
            children: [
              Text(
                '${activity.measurement.kind.name} (${activity.measurement.unit})'
                '${activity.measurement.targetValue == null ? '' : ' • Target: ${activity.measurement.targetValue} ${activity.measurement.unit}'}',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              if (catName != null) Text('• Category: $catName'),
              if (tags.isNotEmpty)
                Text('• Tags: ${tags.map((t) => t.name).join(', ')}'),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              if (todayOcc != null)
                AppStatusBadge(
                  label:
                      'Today: ${todayOcc.status.name}'
                      '${todayOcc.recordedValue == null ? '' : ' (${todayOcc.recordedValue} ${activity.measurement.unit})'}',
                  tone: statusTone,
                ),
              if (activeSession != null)
                AppStatusBadge(
                  label: switch (activeSession!.status) {
                    ActivitySessionStatus.active =>
                      'Timer Running (${_formatActivityClock(activeSession!.verifiedActiveDurationAt(nowUtc))})',
                    ActivitySessionStatus.paused =>
                      'Timer Paused (${_formatActivityClock(activeSession!.verifiedActiveDurationAt(nowUtc))})',
                    ActivitySessionStatus.needsRecovery =>
                      'Timer Needs Recovery (Gap ${(activeSession!.uncertainGapSeconds / 60).toStringAsFixed(1)}m)',
                    ActivitySessionStatus.completed => 'Timer Completed',
                    ActivitySessionStatus.cancelled => 'Timer Cancelled',
                  },
                  tone:
                      activeSession!.status == ActivitySessionStatus.paused ||
                          activeSession!.status ==
                              ActivitySessionStatus.needsRecovery
                      ? AppSemanticTone.warning
                      : AppSemanticTone.info,
                  icon: Icons.timer,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              if (!isDeleted && !isArchived && activity.isTemplate)
                AppPrimaryButton(
                  label: 'Create From Template',
                  semanticLabel: 'Create From Template: ${activity.title}',
                  icon: Icons.content_copy,
                  onPressed: () => notifier.createFromTemplate(activity.id),
                ),
              if (!isDeleted && !isArchived && !activity.isTemplate) ...[
                AppPrimaryButton(
                  label: activity.measurement.kind == MeasurementKind.boolean
                      ? 'Complete Today'
                      : 'Log & Complete',
                  semanticLabel:
                      '${activity.measurement.kind == MeasurementKind.boolean ? 'Complete Today' : 'Log & Complete'}: ${activity.title}',
                  icon: Icons.check,
                  onPressed: () async {
                    if (activity.measurement.kind == MeasurementKind.boolean) {
                      await notifier.completeToday(activity.id, value: 1);
                    } else {
                      final val = await showLogMeasurementValueDialog(
                        context: context,
                        activity: activity,
                      );
                      if (val != null) {
                        await notifier.completeToday(activity.id, value: val);
                      }
                    }
                  },
                ),
                if (activeSession == null)
                  AppSecondaryButton(
                    label: 'Start Timer',
                    semanticLabel: 'Start Timer: ${activity.title}',
                    icon: Icons.play_arrow,
                    onPressed: () => notifier.startTimer(activity.id),
                  )
                else ...[
                  if (activeSession!.status == ActivitySessionStatus.active)
                    AppSecondaryButton(
                      label: 'Pause Timer',
                      semanticLabel: 'Pause Timer: ${activity.title}',
                      icon: Icons.pause,
                      onPressed: () => notifier.pauseTimer(activeSession!.id),
                    ),
                  if (activeSession!.status == ActivitySessionStatus.paused)
                    AppSecondaryButton(
                      label: 'Resume Timer',
                      semanticLabel: 'Resume Timer: ${activity.title}',
                      icon: Icons.play_arrow,
                      onPressed: () => notifier.resumeTimer(activeSession!.id),
                    ),
                  if (activeSession!.status ==
                      ActivitySessionStatus.needsRecovery)
                    AppSecondaryButton(
                      label: 'Resume (Discard Gap)',
                      semanticLabel: 'Resume discarding gap: ${activity.title}',
                      icon: Icons.play_arrow,
                      onPressed: () => notifier.resolveRecoveredSession(
                        sessionId: activeSession!.id,
                        resolution:
                            ActivitySessionRecoveryResolution.continuedActive,
                      ),
                    ),
                  AppSecondaryButton(
                    label:
                        activeSession!.status ==
                            ActivitySessionStatus.needsRecovery
                        ? 'Finish Verified'
                        : 'Stop Timer & Complete',
                    semanticLabel:
                        '${activeSession!.status == ActivitySessionStatus.needsRecovery ? 'Finish Verified' : 'Stop Timer & Complete'}: ${activity.title}',
                    icon: Icons.stop,
                    onPressed: () =>
                        activeSession!.status ==
                            ActivitySessionStatus.needsRecovery
                        ? notifier.resolveRecoveredSession(
                            sessionId: activeSession!.id,
                            resolution:
                                ActivitySessionRecoveryResolution.discardedGap,
                          )
                        : notifier.stopTimer(
                            activeSession!.id,
                            completeOccurrence: true,
                          ),
                  ),
                  AppSecondaryButton(
                    label: 'Cancel Timer',
                    semanticLabel: 'Cancel Timer: ${activity.title}',
                    icon: Icons.close,
                    onPressed: () => notifier.cancelTimer(activeSession!.id),
                  ),
                ],
                AppSecondaryButton(
                  label: 'Skip Today',
                  semanticLabel: 'Skip Today: ${activity.title}',
                  onPressed: () => notifier.skipToday(activity.id),
                ),
              ],
              AppSecondaryButton(
                label: 'Details & History',
                semanticLabel: 'Details & History: ${activity.title}',
                icon: Icons.history,
                onPressed: () => notifier.selectActivity(activity.id),
              ),
              if (!isDeleted && !isArchived)
                AppSecondaryButton(
                  label: 'Archive',
                  semanticLabel: 'Archive ${activity.title}',
                  icon: Icons.archive_outlined,
                  onPressed: () => notifier.setArchived(activity.id, true),
                ),
              if (!isDeleted)
                AppSecondaryButton(
                  label: 'Move to Trash',
                  semanticLabel: 'Move ${activity.title} to Trash',
                  icon: Icons.delete_outline,
                  onPressed: () => notifier.setTrashed(activity.id, true),
                ),
              if (isArchived || isDeleted)
                AppPrimaryButton(
                  label: 'Restore',
                  semanticLabel: 'Restore ${activity.title}',
                  icon: Icons.restore_from_trash,
                  onPressed: () => isDeleted
                      ? notifier.setTrashed(activity.id, false)
                      : notifier.setArchived(activity.id, false),
                ),
              if (isDeleted)
                AppSecondaryButton(
                  label: 'Purge Permanently',
                  semanticLabel: 'Purge ${activity.title} permanently',
                  icon: Icons.delete_forever,
                  onPressed: () async {
                    final confirmed = await showAppConfirmDialog(
                      context: context,
                      title: 'Permanently purge "${activity.title}"?',
                      message: 'All occurrences, completion events, and sessions for this activity will be removed permanently.',
                      confirmLabel: 'Purge Forever',
                    );
                    if (confirmed) {
                      await notifier.purgePermanently(activity.id);
                    }
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActivityDetailPanel extends ConsumerWidget {
  const _ActivityDetailPanel({
    required this.detail,
    required this.categories,
    required this.customFields,
    required this.density,
  });

  final ActivityDetailBundle detail;
  final List<Category> categories;
  final List<CustomFieldDefinition> customFields;
  final AppDensityMode density;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(activitiesControllerProvider.notifier);
    final activity = detail.activity;
    final fieldNames = {for (final f in customFields) f.id: f.name};

    return AppCard(
      density: density,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    activity.title,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ),
              AppSecondaryButton(
                label: 'Edit',
                semanticLabel: 'Edit ${activity.title}',
                icon: Icons.edit_outlined,
                onPressed: () => showAdvancedActivityDialog(
                  context: context,
                  ref: ref,
                  editingBundle: detail,
                ),
              ),
            ],
          ),
          if (activity.description.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(activity.description),
          ],
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Measurement: ${activity.measurement.kind.name} • Unit: ${activity.measurement.unit} • Direction: ${activity.measurement.targetDirection.name}',
          ),
          if (detail.recurrenceRule != null)
            Text(
              'Schedule: ${detail.recurrenceRule!.frequency.name} (every ${detail.recurrenceRule!.interval}) in ${detail.recurrenceRule!.ianaTimezone}',
            ),
          if (detail.customFieldValues.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            for (final cf in detail.customFieldValues)
              Text('${fieldNames[cf.fieldId] ?? 'Field'}: ${cf.valueText}'),
          ],
          const Divider(height: AppSpacing.lg),
          Semantics(
            header: true,
            child: Text(
              'Upcoming 7-Day Schedule',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          if (detail.upcomingSchedule.isEmpty)
            const Text('No recurring schedule attached.')
          else
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                for (final r in detail.upcomingSchedule)
                  AppStatusBadge(
                    label:
                        '${r.localDate.toIsoDate()} ${r.localWallTime.toIsoTime()}',
                    tone: AppSemanticTone.info,
                  ),
              ],
            ),
          const Divider(height: AppSpacing.lg),
          Semantics(
            header: true,
            child: Text(
              'Occurrences (${detail.occurrences.length})',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          if (detail.occurrences.isEmpty)
            const Text('No occurrences recorded yet.')
          else
            for (final occ in detail.occurrences)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${occ.localDate.toIsoDate()} — ${occ.status.name}'
                        '${occ.recordedValue == null ? '' : ' (${occ.recordedValue} ${activity.measurement.unit})'}',
                      ),
                    ),
                    AppSecondaryButton(
                      label: 'Correct',
                      semanticLabel:
                          'Correct ${activity.title} for ${occ.localDate.toIsoDate()}',
                      icon: Icons.rule,
                      onPressed: () async {
                        final res = await showOccurrenceCorrectionDialog(
                          context: context,
                          activity: activity,
                          occurrence: occ,
                        );
                        if (res != null) {
                          await notifier.correctOccurrence(
                            occurrenceId: occ.id,
                            correctedStatus: res.status,
                            correctedValue: res.value,
                            reason: res.reason,
                          );
                        }
                      },
                    ),
                  ],
                ),
              ),
          const Divider(height: AppSpacing.lg),
          Semantics(
            header: true,
            child: Text(
              'Completion History (${detail.completionEvents.length})',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          if (detail.completionEvents.isEmpty)
            const Text('No completion snapshots yet.')
          else
            for (final ev in detail.completionEvents)
              Text(
                '• ${ev.completedAtUtc.toIso8601String()}: ${ev.titleSnapshot}'
                '${ev.numericValue == null ? '' : ' = ${ev.numericValue} ${ev.unitSnapshot}'}',
              ),
          const Divider(height: AppSpacing.lg),
          Semantics(
            header: true,
            child: Text(
              'Correction Audit (${detail.corrections.length})',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          if (detail.corrections.isEmpty)
            const Text('No corrections recorded.')
          else
            for (final c in detail.corrections)
              Text(
                '• ${c.previousStatus.name} -> ${c.correctedStatus.name}'
                ' (${c.previousValue ?? '-'} -> ${c.correctedValue ?? '-'}) — Reason: ${c.reason}',
              ),
          const Divider(height: AppSpacing.lg),
          Semantics(
            header: true,
            child: Text(
              'Sessions (${detail.sessions.length})',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          if (detail.sessions.isEmpty)
            const Text('No sessions logged.')
          else
            for (final s in detail.sessions) ...[
              Builder(
                builder: (context) {
                  final now = DateTime.now().toUtc();
                  final txs =
                      detail.sessionTransitionsBySessionId[s.id] ?? const [];
                  final corrs =
                      detail.sessionCorrectionsBySessionId[s.id] ?? const [];
                  final verified = s.verifiedActiveDurationAt(now);
                  final paused = s.pausedDurationAt(now);
                  final elapsed = s.elapsedWallDurationAt(now);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: AppSpacing.xs,
                          runSpacing: AppSpacing.xs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            AppStatusBadge(
                              label: s.status.name,
                              tone:
                                  s.status ==
                                      ActivitySessionStatus.needsRecovery
                                  ? AppSemanticTone.warning
                                  : (s.status == ActivitySessionStatus.completed
                                        ? AppSemanticTone.success
                                        : AppSemanticTone.neutral),
                            ),
                            Text(
                              '${s.startedAtUtc.toIso8601String()} (${s.timezoneName})',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            if (s.status != ActivitySessionStatus.cancelled)
                              AppSecondaryButton(
                                label: 'Correct Session',
                                semanticLabel:
                                    'Correct Session ${s.startedAtUtc.toIso8601String()}',
                                icon: Icons.edit_outlined,
                                onPressed: () async {
                                  final result =
                                      await showActivitySessionCorrectionDialog(
                                        context: context,
                                        session: s,
                                        nowUtc: now,
                                      );
                                  if (result != null) {
                                    await ref
                                        .read(
                                          activitiesControllerProvider.notifier,
                                        )
                                        .correctSessionDuration(
                                          sessionId: s.id,
                                          correctedActiveSeconds:
                                              result.activeSeconds,
                                          reason: result.reason,
                                        );
                                  }
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Planned: ${s.plannedDurationMinutes == null ? '-' : '${s.plannedDurationMinutes}m'} • '
                          'Verified active: ${_formatActivityClock(verified)} • '
                          'Paused: ${_formatActivityClock(paused)} • '
                          'Elapsed wall: ${_formatActivityClock(elapsed)} • '
                          'Uncertain gap: ${_formatActivityClock(Duration(seconds: s.uncertainGapSeconds))}',
                        ),
                        if (s.correctedActiveSeconds != null)
                          Text(
                            'Manual correction: ${_formatActivityClock(Duration(seconds: s.correctedActiveSeconds!))}'
                            '${(s.correctionReason ?? '').isEmpty ? '' : ' (${s.correctionReason})'}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        for (final t in txs)
                          Text(
                            '  ↳ ${t.kind.name} at ${t.occurredAtUtc.toIso8601String()}'
                            '${t.note.isEmpty ? '' : ' — ${t.note}'}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        for (final c in corrs)
                          Text(
                            '  ↳ Correction: ${(c.previousActiveSeconds / 60).toStringAsFixed(1)}m -> '
                            '${(c.newActiveSeconds / 60).toStringAsFixed(1)}m — Reason: ${c.reason}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                      ],
                    ),
                  );
                },
              ),
            ],
        ],
      ),
    );
  }
}

class _ActivityRecoveryBannerCard extends StatelessWidget {
  const _ActivityRecoveryBannerCard({
    required this.sessions,
    required this.notifier,
    required this.nowUtc,
    required this.density,
  });

  final List<ActivitySession> sessions;
  final ActivitiesController notifier;
  final DateTime nowUtc;
  final AppDensityMode density;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      density: density,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            headingLevel: 2,
            child: AppStatusBadge(
              label: 'Interrupted Activity Timer Recovery (${sessions.length})',
              tone: AppSemanticTone.warning,
              icon: Icons.warning_amber_rounded,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          const Text(
            'Uncertain time while the app was closed or suspended is never silently counted as verified active time. Choose how to resolve each interrupted timer:',
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final rec in sessions) ...[
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: AppSpacing.sm),
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
                borderRadius: BorderRadius.circular(AppSpacing.xs),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    headingLevel: 3,
                    child: Text(
                      rec.titleSnapshot.trim().isEmpty
                          ? 'Activity Session'
                          : rec.titleSnapshot,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Started: ${rec.startedAtUtc.toIso8601String()} (${rec.timezoneName})\n'
                    'Verified active: ${_formatActivityClock(rec.verifiedActiveDurationAt(nowUtc))} • '
                    'Paused: ${_formatActivityClock(rec.pausedDurationAt(nowUtc))} • '
                    'Uncertain gap: ${_formatActivityClock(Duration(seconds: rec.uncertainGapSeconds))}'
                    '${rec.interruptionReason == null ? '' : '\nReason: ${rec.interruptionReason}'}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      AppPrimaryButton(
                        label: 'Finish (Verified Time)',
                        semanticLabel:
                            'Finish (Verified Time): ${rec.titleSnapshot.trim().isEmpty ? 'Activity Session' : rec.titleSnapshot}',
                        icon: Icons.shield_outlined,
                        onPressed: () => notifier.resolveRecoveredSession(
                          sessionId: rec.id,
                          resolution:
                              ActivitySessionRecoveryResolution.discardedGap,
                        ),
                      ),
                      AppSecondaryButton(
                        label: 'Resume (Discard Gap)',
                        semanticLabel:
                            'Resume (Discard Gap): ${rec.titleSnapshot.trim().isEmpty ? 'Activity Session' : rec.titleSnapshot}',
                        icon: Icons.play_arrow,
                        onPressed: () => notifier.resolveRecoveredSession(
                          sessionId: rec.id,
                          resolution:
                              ActivitySessionRecoveryResolution.continuedActive,
                        ),
                      ),
                      AppSecondaryButton(
                        label: 'Confirm Gap & Finish',
                        semanticLabel:
                            'Confirm Gap & Finish: ${rec.titleSnapshot.trim().isEmpty ? 'Activity Session' : rec.titleSnapshot}',
                        icon: Icons.check_outlined,
                        onPressed: () async {
                          final ok = await showAppConfirmDialog(
                            context: context,
                            title: 'Confirm Uncertain Offline Gap?',
                            message:
                                'Count ${(rec.uncertainGapSeconds / 60).toStringAsFixed(1)}m of uncertain gap as active time and finish this session?',
                            confirmLabel: 'Confirm Gap & Finish',
                          );
                          if (ok) {
                            await notifier.resolveRecoveredSession(
                              sessionId: rec.id,
                              resolution: ActivitySessionRecoveryResolution
                                  .confirmedActive,
                            );
                          }
                        },
                      ),
                      AppSecondaryButton(
                        label: 'Correct Duration',
                        semanticLabel:
                            'Correct Duration: ${rec.titleSnapshot.trim().isEmpty ? 'Activity Session' : rec.titleSnapshot}',
                        icon: Icons.edit_outlined,
                        onPressed: () async {
                          final res = await showActivitySessionCorrectionDialog(
                            context: context,
                            session: rec,
                            nowUtc: nowUtc,
                          );
                          if (res != null) {
                            await notifier.resolveRecoveredSession(
                              sessionId: rec.id,
                              resolution: ActivitySessionRecoveryResolution
                                  .manualCorrected,
                              manualActiveSeconds: res.activeSeconds,
                              correctionReason: res.reason,
                            );
                          }
                        },
                      ),
                      AppSecondaryButton(
                        label: 'Cancel Session',
                        semanticLabel:
                            'Cancel Session: ${rec.titleSnapshot.trim().isEmpty ? 'Activity Session' : rec.titleSnapshot}',
                        icon: Icons.cancel_outlined,
                        onPressed: () => notifier.cancelTimer(rec.id),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

String _formatActivityClock(Duration d) {
  final total = d.isNegative ? 0 : d.inSeconds;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  if (h > 0) {
    return '${h}h ${m.toString().padLeft(2, '0')}m';
  }
  if (m > 0) {
    return '${m}m ${s.toString().padLeft(2, '0')}s';
  }
  return '${s}s';
}
