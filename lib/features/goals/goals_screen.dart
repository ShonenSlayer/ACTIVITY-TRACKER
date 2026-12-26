import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/app/design_system/safe_link_launcher.dart';
import 'package:activity_learning_tracker/app/states/universal_state_widgets.dart';
import 'package:activity_learning_tracker/application/services/domain_services.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/goal.dart';
import 'package:activity_learning_tracker/features/planning/planning_controller.dart';
import 'package:activity_learning_tracker/features/planning/planning_dialogs.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Complete Phase 06 Goals & Milestones screen with explainable progress,
/// milestones, numeric/manual progress logs, cross-module links, resources, and templates.
class GoalsScreen extends ConsumerStatefulWidget {
  const GoalsScreen({super.key});

  @override
  ConsumerState<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends ConsumerState<GoalsScreen> {
  final _quickTitleCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();
  GoalProgressBasis _quickBasis = GoalProgressBasis.milestones;
  String? _quickError;

  @override
  void dispose() {
    _quickTitleCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final storage = ref.watch(storageBootstrapProvider);
    final density = ref.watch(themeSettingsProvider).density;
    final state = ref.watch(planningControllerProvider);
    final notifier = ref.read(planningControllerProvider.notifier);
    final pad = AppSpacing.scaled(AppSpacing.md, density);

    if (storage.phase != StorageInitPhase.ready || storage.database == null) {
      return AppEmptyStateView(
        title: 'Local database not connected',
        description: 'Goals & Milestones require local storage to persist milestones, progress history, and linked tasks.',
        icon: Icons.flag_outlined,
        actionLabel: 'Retry Storage',
        onAction: () =>
            ref.read(storageBootstrapProvider.notifier).initialize(),
      );
    }

    if (state.isLoading && state.goals.isEmpty) {
      return const AppLoadingView(message: 'Loading goals workspace...');
    }

    final visible = state.visibleGoals;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppBreakpoints.maxContentWidth,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final sideBySide =
                constraints.maxWidth >= 1080 && state.selectedGoal != null;

            if (state.selectedGoal != null && !sideBySide) {
              return ListView(
                padding: EdgeInsets.all(pad),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: AppSecondaryButton(
                      label: 'Back to Goals',
                      icon: Icons.arrow_back,
                      onPressed: () => notifier.selectGoal(null),
                    ),
                  ),
                  SizedBox(height: pad),
                  _GoalDetailPanel(
                    goal: state.selectedGoal!,
                    state: state,
                    density: density,
                  ),
                ],
              );
            }

            final mainList = ListView(
              padding: EdgeInsets.all(pad),
              children: [
                AppSectionHeader(
                  title: 'Goals & Milestones',
                  subtitle: 'Measurable & qualitative intentions with explainable calculated vs manual progress — zero double-counting.',
                  trailing: AppPrimaryButton(
                    label: 'New Goal',
                    icon: Icons.add,
                    onPressed: () => showGoalDialog(context: context),
                  ),
                ),
                if (state.errorMessage != null) ...[
                  SizedBox(height: pad),
                  AppAdvisoryBanner(
                    title: 'Goal Action Failed',
                    message: state.errorMessage!,
                    tone: AppSemanticTone.error,
                    icon: Icons.error_outline,
                    actionLabel: 'Reload',
                    onAction: notifier.reload,
                  ),
                ],
                if (state.reconciliation != null) ...[
                  SizedBox(height: pad),
                  _GoalOverviewStrip(
                    summary: state.reconciliation!,
                    density: density,
                  ),
                ],
                SizedBox(height: pad),
                _buildQuickCreateBar(density, notifier),
                SizedBox(height: pad),
                _buildFilters(state, notifier),
                SizedBox(height: pad),
                if (visible.isEmpty)
                  const AppEmptyStateView(
                    title: 'No goals match this view',
                    description: 'Create a goal above or switch filters to inspect Templates, Archive, or Trash.',
                    icon: Icons.flag_outlined,
                  )
                else
                  for (final goal in visible) ...[
                    _GoalCard(
                      goal: goal,
                      summary: state.goalSummaries[goal.id],
                      density: density,
                      isSelected: state.selectedGoalId == goal.id,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
              ],
            );

            if (!sideBySide) return mainList;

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
                      _GoalDetailPanel(
                        goal: state.selectedGoal!,
                        state: state,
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

  Widget _buildQuickCreateBar(
    AppDensityMode density,
    PlanningController notifier,
  ) {
    return AppCard(
      density: density,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Quick Create Goal',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 260,
                child: AppTextInput(
                  label: 'Quick Goal Title *',
                  controller: _quickTitleCtrl,
                  hintText: 'e.g. Ship Local Sync Engine',
                  errorText: _quickError,
                ),
              ),
              SizedBox(
                width: 185,
                child: DropdownButtonFormField<GoalProgressBasis>(
                  isExpanded: true,
                  initialValue: _quickBasis,
                  decoration: const InputDecoration(labelText: 'Basis'),
                  items: [
                    for (final b in [
                      GoalProgressBasis.milestones,
                      GoalProgressBasis.linkedTasks,
                      GoalProgressBasis.manualValue,
                      GoalProgressBasis.qualitative,
                    ])
                      DropdownMenuItem(value: b, child: Text(b.name)),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _quickBasis = v);
                  },
                ),
              ),
              AppPrimaryButton(
                label: 'Quick Add Goal',
                icon: Icons.add,
                onPressed: () async {
                  final t = _quickTitleCtrl.text.trim();
                  if (t.isEmpty) {
                    setState(() => _quickError = 'Title is required.');
                    return;
                  }
                  setState(() => _quickError = null);
                  final created = await notifier.saveGoal(
                    title: t,
                    progressBasis: _quickBasis,
                  );
                  if (created != null && mounted) {
                    _quickTitleCtrl.clear();
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFilters(PlanningState state, PlanningController notifier) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final tab in GoalFilter.values)
              ChoiceChip(
                label: Text(tab.label),
                selected: state.goalFilter == tab,
                onSelected: (_) => notifier.setGoalFilter(tab),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        SizedBox(
          width: 280,
          child: AppTextInput(
            label: 'Search goals',
            controller: _searchCtrl,
            hintText: 'Title, description, or notes',
            onChanged: notifier.setGoalSearch,
          ),
        ),
      ],
    );
  }
}

class _GoalOverviewStrip extends StatelessWidget {
  const _GoalOverviewStrip({required this.summary, required this.density});
  final PlanningReconciliationSummary summary;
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
            child: Text(
              'Goals Reconciliation',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              AppStatusBadge(
                label: 'Active Goals: ${summary.activeGoalsCount}',
                tone: AppSemanticTone.info,
                icon: Icons.flag_outlined,
              ),
              AppStatusBadge(
                label: 'Completed: ${summary.completedGoalsCount}',
                tone: AppSemanticTone.success,
                icon: Icons.check_circle_outline,
              ),
              AppStatusBadge(
                label:
                    'Milestones: ${summary.milestonesCompleted}/${summary.milestonesTotal}',
                tone: AppSemanticTone.info,
                icon: Icons.timeline,
              ),
              AppStatusBadge(
                label: 'Templates: ${summary.goalTemplatesCount}',
                tone: AppSemanticTone.neutral,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            summary.calculationBasis,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _GoalCard extends ConsumerWidget {
  const _GoalCard({
    required this.goal,
    required this.summary,
    required this.density,
    required this.isSelected,
  });

  final Goal goal;
  final GoalProgressSummary? summary;
  final AppDensityMode density;
  final bool isSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(planningControllerProvider.notifier);
    final isDeleted = goal.lifecycle.deletedAtUtc != null;
    final isArchived = goal.lifecycle.archivedAtUtc != null;
    final nowLocal = DateTime.now();
    final today = LocalDate(nowLocal.year, nowLocal.month, nowLocal.day);
    final isOverdue = goal.isOverdueOn(today);
    final pct = summary?.percent ?? 0;
    final explanation = summary?.explanation ?? 'Evaluating progress...';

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
                    goal.title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
              AppStatusBadge(
                label: goal.isTemplate
                    ? 'Template'
                    : (goal.progressBasis == GoalProgressBasis.manualValue
                          ? 'Manual Basis'
                          : goal.progressBasis == GoalProgressBasis.qualitative
                          ? 'Qualitative'
                          : 'Calculated Basis'),
                tone: isSelected
                    ? AppSemanticTone.info
                    : AppSemanticTone.neutral,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xxs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              AppStatusBadge(
                label: 'Status: ${goal.status.name}',
                tone: goal.status == GoalStatus.completed
                    ? AppSemanticTone.success
                    : (goal.status == GoalStatus.paused
                          ? AppSemanticTone.warning
                          : AppSemanticTone.neutral),
              ),
              AppStatusBadge(
                label: '${goal.horizon.name} • ${goal.priority.name}',
                tone: AppSemanticTone.info,
              ),
              if (goal.targetDate != null)
                AppStatusBadge(
                  label: isOverdue
                      ? 'Overdue (${goal.targetDate!.toIsoDate()})'
                      : 'Target ${goal.targetDate!.toIsoDate()}',
                  tone: isOverdue
                      ? AppSemanticTone.error
                      : AppSemanticTone.neutral,
                  icon: Icons.event,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          if (goal.progressBasis != GoalProgressBasis.qualitative) ...[
            LinearProgressIndicator(
              value: (pct / 100.0).clamp(0.0, 1.0),
              semanticsLabel: '${goal.title} progress',
              semanticsValue: '${pct.round()}%',
            ),
            const SizedBox(height: AppSpacing.xxs),
          ],
          Text(
            explanation,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              if (!isDeleted && !isArchived && goal.isTemplate)
                AppPrimaryButton(
                  label: 'Use Template',
                  icon: Icons.content_copy,
                  onPressed: () => notifier.createGoalFromTemplate(goal.id),
                ),
              if (!isDeleted && !isArchived && !goal.isTemplate) ...[
                if (goal.status != GoalStatus.completed)
                  AppPrimaryButton(
                    label: 'Complete Goal',
                    icon: Icons.check_circle_outline,
                    onPressed: () =>
                        notifier.setGoalStatus(goal.id, GoalStatus.completed),
                  )
                else
                  AppSecondaryButton(
                    label: 'Reopen Goal',
                    icon: Icons.refresh,
                    onPressed: () =>
                        notifier.setGoalStatus(goal.id, GoalStatus.active),
                  ),
                if (goal.status == GoalStatus.active)
                  AppSecondaryButton(
                    label: 'Pause',
                    icon: Icons.pause,
                    onPressed: () =>
                        notifier.setGoalStatus(goal.id, GoalStatus.paused),
                  )
                else if (goal.status == GoalStatus.paused)
                  AppSecondaryButton(
                    label: 'Resume',
                    icon: Icons.play_arrow,
                    onPressed: () =>
                        notifier.setGoalStatus(goal.id, GoalStatus.active),
                  ),
                if (goal.progressBasis == GoalProgressBasis.numericTarget ||
                    goal.progressBasis == GoalProgressBasis.manualValue)
                  AppSecondaryButton(
                    label: 'Update Progress',
                    icon: Icons.trending_up,
                    onPressed: () =>
                        showGoalProgressDialog(context: context, goal: goal),
                  ),
              ],
              AppSecondaryButton(
                label: 'Details & Milestones',
                icon: Icons.account_tree_outlined,
                onPressed: () => notifier.selectGoal(goal.id),
              ),
              if (!isDeleted && !isArchived)
                AppSecondaryButton(
                  label: 'Archive',
                  icon: Icons.archive_outlined,
                  onPressed: () => notifier.setGoalArchived(goal.id, true),
                ),
              if (!isDeleted)
                AppSecondaryButton(
                  label: 'Move to Trash',
                  icon: Icons.delete_outline,
                  onPressed: () => notifier.setGoalTrashed(goal.id, true),
                ),
              if (isArchived || isDeleted)
                AppPrimaryButton(
                  label: 'Restore',
                  icon: Icons.restore_from_trash,
                  onPressed: () => isDeleted
                      ? notifier.setGoalTrashed(goal.id, false)
                      : notifier.setGoalArchived(goal.id, false),
                ),
              if (isDeleted)
                AppSecondaryButton(
                  label: 'Purge Permanently',
                  icon: Icons.delete_forever,
                  onPressed: () async {
                    final confirmed = await showAppConfirmDialog(
                      context: context,
                      title: 'Permanently purge "${goal.title}"?',
                      message: 'Deletes this goal, its milestones, and progress history permanently. Linked projects keep running standalone.',
                      confirmLabel: 'Purge Forever',
                    );
                    if (confirmed) {
                      await notifier.purgeGoalPermanently(goal.id);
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

class _GoalDetailPanel extends ConsumerStatefulWidget {
  const _GoalDetailPanel({
    required this.goal,
    required this.state,
    required this.density,
  });

  final Goal goal;
  final PlanningState state;
  final AppDensityMode density;

  @override
  ConsumerState<_GoalDetailPanel> createState() => _GoalDetailPanelState();
}

class _GoalDetailPanelState extends ConsumerState<_GoalDetailPanel> {
  String? _selectedActivityId;
  String? _selectedLearningId;

  @override
  Widget build(BuildContext context) {
    final notifier = ref.read(planningControllerProvider.notifier);
    final goal = widget.goal;
    final state = widget.state;
    final milestones = state.milestonesByGoalId[goal.id] ?? const [];
    final summary = state.goalSummaries[goal.id];
    final evidence = state.evidenceByGoalId[goal.id] ?? const [];
    final resources = state.resourcesFor(goalId: goal.id);
    final linkedProjects = state.projects
        .where((p) => p.goalId == goal.id && p.lifecycle.deletedAtUtc == null)
        .toList();

    return AppCard(
      density: widget.density,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    goal.title,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ),
              AppSecondaryButton(
                label: 'Edit Goal',
                icon: Icons.edit_outlined,
                onPressed: () =>
                    showGoalDialog(context: context, existing: goal),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(summary?.explanation ?? 'Loading calculation...'),
          if (summary != null)
            Text(
              'Unique linked projects: ${summary.uniqueLinkedProjectCount} • '
              'Unique tasks done: ${summary.uniqueLinkedTaskCompletedCount}/${summary.uniqueLinkedTaskCount}',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          if (goal.description.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(goal.description),
          ],
          const Divider(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Milestones (${milestones.length})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
              AppSecondaryButton(
                label: 'Add Milestone',
                icon: Icons.add,
                onPressed: () =>
                    showMilestoneDialog(context: context, goalId: goal.id),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          if (milestones.isEmpty)
            const Text('No milestones defined yet.')
          else
            for (final m in milestones)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: m.isCompleted,
                title: Text(m.title),
                subtitle: m.targetDate == null
                    ? null
                    : Text('Target: ${m.targetDate!.toIsoDate()}'),
                onChanged: (val) =>
                    notifier.toggleMilestone(m.id, val ?? false),
              ),
          const Divider(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Linked Projects & Cross-Module Links',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
              AppSecondaryButton(
                label: 'Add Linked Project',
                icon: Icons.work_outline,
                onPressed: () =>
                    showProjectDialog(context: context, defaultGoalId: goal.id),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          if (linkedProjects.isEmpty)
            const Text('No linked projects.')
          else
            for (final p in linkedProjects)
              Text('• Project: ${p.title} (${p.status.name})'),
          if (state.activities.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: _selectedActivityId,
                    decoration: const InputDecoration(
                      labelText: 'Link Activity Evidence',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Select activity'),
                      ),
                      for (final a in state.activities)
                        DropdownMenuItem<String?>(
                          value: a.id,
                          child: Text(a.title),
                        ),
                    ],
                    onChanged: (v) => setState(() => _selectedActivityId = v),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                AppSecondaryButton(
                  label: 'Link Activity',
                  onPressed: _selectedActivityId == null
                      ? null
                      : () async {
                          final act = state.activities
                              .where((a) => a.id == _selectedActivityId)
                              .firstOrNull;
                          if (act == null) return;
                          await notifier.linkGoalToCrossModule(
                            goalId: goal.id,
                            kind: GoalEvidenceKind.activityLink,
                            title: 'Linked activity: ${act.title}',
                            activityId: act.id,
                          );
                        },
                ),
              ],
            ),
          ],
          if (state.learningItems.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: _selectedLearningId,
                    decoration: const InputDecoration(
                      labelText: 'Link Learning Item',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Select learning item'),
                      ),
                      for (final l in state.learningItems)
                        DropdownMenuItem<String?>(
                          value: l.id,
                          child: Text(l.title),
                        ),
                    ],
                    onChanged: (v) => setState(() => _selectedLearningId = v),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                AppSecondaryButton(
                  label: 'Link Learning',
                  onPressed: _selectedLearningId == null
                      ? null
                      : () async {
                          final item = state.learningItems
                              .where((l) => l.id == _selectedLearningId)
                              .firstOrNull;
                          if (item == null) return;
                          await notifier.linkGoalToCrossModule(
                            goalId: goal.id,
                            kind: GoalEvidenceKind.learningLink,
                            title: 'Linked learning: ${item.title}',
                            learningItemId: item.id,
                          );
                        },
                ),
              ],
            ),
          ],
          const Divider(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Resources (${resources.length})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
              AppSecondaryButton(
                label: 'Add Resource',
                icon: Icons.link,
                onPressed: () => showPlanningResourceDialog(
                  context: context,
                  goalId: goal.id,
                  targetTitle: goal.title,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          if (resources.isEmpty)
            const Text('No resources attached.')
          else
            for (final r in resources)
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xxs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '• [${r.resourceType.name}] ${r.title}: ${r.urlOrPath}',
                        ),
                        if (r.resourceType == PlanningResourceType.link ||
                            r.urlOrPath.contains(':'))
                          AppSecondaryButton(
                            label: 'Open Link',
                            semanticLabel: 'Open Link: ${r.title}',
                            icon: Icons.open_in_new_outlined,
                            onPressed: () => confirmAndLaunchExternalUrl(
                              context: context,
                              ref: ref,
                              title: r.title,
                              rawUrl: r.urlOrPath,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove resource ${r.title}',
                    onPressed: () => notifier.deleteResource(r.id),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ),
          const Divider(height: AppSpacing.lg),
          Semantics(
            header: true,
            child: Text(
              'Progress & Evidence History (${evidence.length})',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          if (evidence.isEmpty)
            const Text('No progress events logged yet.')
          else
            for (final e in evidence)
              Text(
                '• ${e.title}'
                '${e.progressPercentSnapshot == null ? '' : ' (${e.progressPercentSnapshot!.toStringAsFixed(1)}%)'}'
                '${e.notes.isEmpty ? '' : ' — ${e.notes}'}',
              ),
        ],
      ),
    );
  }
}
