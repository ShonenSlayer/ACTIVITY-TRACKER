import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/app/design_system/safe_link_launcher.dart';
import 'package:activity_learning_tracker/app/states/universal_state_widgets.dart';
import 'package:activity_learning_tracker/application/services/domain_services.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/goal.dart';
import 'package:activity_learning_tracker/domain/entities/project_task.dart';
import 'package:activity_learning_tracker/features/planning/planning_controller.dart';
import 'package:activity_learning_tracker/features/planning/planning_dialogs.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Complete Phase 06 Projects & Tasks workspace offering Task List, Kanban,
/// Projects overview, Timeline schedule, subtasks, dependencies, and corrections.
class ProjectsTasksScreen extends ConsumerStatefulWidget {
  const ProjectsTasksScreen({super.key});

  @override
  ConsumerState<ProjectsTasksScreen> createState() =>
      _ProjectsTasksScreenState();
}

class _ProjectsTasksScreenState extends ConsumerState<ProjectsTasksScreen> {
  final _quickTitleCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();
  TaskPriority _quickPriority = TaskPriority.medium;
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
        description: 'Projects & Tasks require local storage to persist tasks, subtasks, dependencies, and completion history.',
        icon: Icons.checklist_outlined,
        actionLabel: 'Retry Storage',
        onAction: () =>
            ref.read(storageBootstrapProvider.notifier).initialize(),
      );
    }

    if (state.isLoading && state.tasks.isEmpty && state.projects.isEmpty) {
      return const AppLoadingView(
        message: 'Loading projects & tasks workspace...',
      );
    }

    final nowUtc = DateTime.now().toUtc();
    final nowLocal = DateTime.now();
    final today = LocalDate(nowLocal.year, nowLocal.month, nowLocal.day);
    final visibleTasks = state.visibleTasks(nowUtc, today);

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppBreakpoints.maxContentWidth,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final sideBySide =
                constraints.maxWidth >= 1080 && state.selectedTask != null;

            if (state.selectedTask != null && !sideBySide) {
              return ListView(
                padding: EdgeInsets.all(pad),
                children: [
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: AppSecondaryButton(
                      label: 'Back to Tasks',
                      icon: Icons.arrow_back,
                      onPressed: () => notifier.selectTask(null),
                    ),
                  ),
                  SizedBox(height: pad),
                  _TaskDetailPanel(
                    task: state.selectedTask!,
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
                  title: 'Projects & Tasks',
                  subtitle: 'Standalone or goal-linked projects, subtasks, cycle-free blockers, Kanban, timeline, and effort tracking.',
                  trailing: Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      AppSecondaryButton(
                        label: 'New Project',
                        icon: Icons.create_new_folder_outlined,
                        onPressed: () => showProjectDialog(context: context),
                      ),
                      AppPrimaryButton(
                        label: 'New Task',
                        icon: Icons.add,
                        onPressed: () => showTaskDialog(
                          context: context,
                          defaultProjectId: state.selectedProjectId,
                        ),
                      ),
                    ],
                  ),
                ),
                if (state.errorMessage != null) ...[
                  SizedBox(height: pad),
                  AppAdvisoryBanner(
                    title: 'Action Blocked or Failed',
                    message: state.errorMessage!,
                    tone: AppSemanticTone.error,
                    icon: Icons.error_outline,
                    actionLabel: 'Reload',
                    onAction: notifier.reload,
                  ),
                ],
                if (state.reconciliation != null) ...[
                  SizedBox(height: pad),
                  _PlanningSummaryStrip(
                    summary: state.reconciliation!,
                    density: density,
                  ),
                ],
                SizedBox(height: pad),
                _buildViewSwitcher(state, notifier),
                SizedBox(height: pad),
                _buildQuickCreateTaskBar(density, state, notifier),
                SizedBox(height: pad),
                if (state.viewMode == ProjectsTasksViewMode.projects)
                  _ProjectsOverviewSection(state: state, density: density)
                else if (state.viewMode == ProjectsTasksViewMode.kanban)
                  _KanbanBoardSection(
                    state: state,
                    tasks: visibleTasks,
                    density: density,
                  )
                else if (state.viewMode == ProjectsTasksViewMode.timeline)
                  _TimelineSection(
                    state: state,
                    tasks: visibleTasks,
                    today: today,
                    nowUtc: nowUtc,
                    density: density,
                  )
                else ...[
                  _buildTaskFilters(state, notifier),
                  SizedBox(height: pad),
                  if (visibleTasks.isEmpty)
                    const AppEmptyStateView(
                      title: 'No tasks match this filter',
                      description: 'Quick-add a standalone task above or assign it to a project anytime.',
                      icon: Icons.checklist_outlined,
                    )
                  else
                    for (final task in visibleTasks) ...[
                      _TaskCard(
                        task: task,
                        state: state,
                        nowUtc: nowUtc,
                        density: density,
                        isSelected: state.selectedTaskId == task.id,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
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
                      _TaskDetailPanel(
                        task: state.selectedTask!,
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

  Widget _buildViewSwitcher(PlanningState state, PlanningController notifier) {
    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: [
        for (final mode in ProjectsTasksViewMode.values)
          ChoiceChip(
            label: Text(mode.label),
            selected: state.viewMode == mode,
            onSelected: (_) => notifier.setViewMode(mode),
          ),
      ],
    );
  }

  Widget _buildQuickCreateTaskBar(
    AppDensityMode density,
    PlanningState state,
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
              'Quick Create Task',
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
                  label: 'Quick Task Title *',
                  controller: _quickTitleCtrl,
                  hintText: 'e.g. Review chapter exercises',
                  errorText: _quickError,
                ),
              ),
              SizedBox(
                width: 150,
                child: DropdownButtonFormField<TaskPriority>(
                  isExpanded: true,
                  initialValue: _quickPriority,
                  decoration: const InputDecoration(labelText: 'Priority'),
                  items: [
                    for (final p in TaskPriority.values)
                      DropdownMenuItem(value: p, child: Text(p.name)),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _quickPriority = v);
                  },
                ),
              ),
              AppPrimaryButton(
                label: 'Quick Add Task',
                icon: Icons.add,
                onPressed: () async {
                  final t = _quickTitleCtrl.text.trim();
                  if (t.isEmpty) {
                    setState(() => _quickError = 'Title is required.');
                    return;
                  }
                  setState(() => _quickError = null);
                  final created = await notifier.saveTask(
                    title: t,
                    priority: _quickPriority,
                    projectId: state.selectedProjectId,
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

  Widget _buildTaskFilters(PlanningState state, PlanningController notifier) {
    final activeProjects = state.projects
        .where(
          (p) =>
              p.lifecycle.deletedAtUtc == null &&
              p.lifecycle.archivedAtUtc == null,
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final scope in TaskScopeFilter.values)
              ChoiceChip(
                label: Text(scope.label),
                selected: state.taskScope == scope,
                onSelected: (_) => notifier.setTaskScope(scope),
              ),
          ],
        ),
        if (activeProjects.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              ChoiceChip(
                label: const Text('All Projects'),
                selected:
                    !state.standaloneTasksOnly &&
                    state.selectedProjectId == null,
                onSelected: (_) => notifier.setProjectFilter(
                  projectId: null,
                  standaloneOnly: false,
                ),
              ),
              ChoiceChip(
                label: const Text('Standalone Tasks'),
                selected: state.standaloneTasksOnly,
                onSelected: (_) => notifier.setProjectFilter(
                  projectId: null,
                  standaloneOnly: true,
                ),
              ),
              for (final p in activeProjects)
                ChoiceChip(
                  label: Text(p.title),
                  selected:
                      !state.standaloneTasksOnly &&
                      state.selectedProjectId == p.id,
                  onSelected: (_) => notifier.setProjectFilter(
                    projectId: p.id,
                    standaloneOnly: false,
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 260,
              child: AppTextInput(
                label: 'Search tasks',
                controller: _searchCtrl,
                hintText: 'Title, description, or notes',
                onChanged: notifier.setTaskSearch,
              ),
            ),
            SizedBox(
              width: 170,
              child: DropdownButtonFormField<TaskSortOrder>(
                isExpanded: true,
                initialValue: state.taskSort,
                decoration: const InputDecoration(labelText: 'Sort By'),
                items: [
                  for (final s in TaskSortOrder.values)
                    DropdownMenuItem(value: s, child: Text(s.name)),
                ],
                onChanged: (v) {
                  if (v != null) notifier.setTaskSort(v);
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PlanningSummaryStrip extends StatelessWidget {
  const _PlanningSummaryStrip({required this.summary, required this.density});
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
              'Projects & Tasks Summary',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              AppStatusBadge(
                label: 'Open Tasks: ${summary.activeTasksCount}',
                tone: AppSemanticTone.info,
                icon: Icons.checklist,
              ),
              AppStatusBadge(
                label: 'Overdue: ${summary.overdueTasksCount}',
                tone: summary.overdueTasksCount > 0
                    ? AppSemanticTone.error
                    : AppSemanticTone.neutral,
                icon: Icons.warning_amber_rounded,
              ),
              AppStatusBadge(
                label: 'Blocked: ${summary.blockedTasksCount}',
                tone: summary.blockedTasksCount > 0
                    ? AppSemanticTone.warning
                    : AppSemanticTone.neutral,
                icon: Icons.block,
              ),
              AppStatusBadge(
                label: 'Completed: ${summary.completedTasksCount}',
                tone: AppSemanticTone.success,
                icon: Icons.check_circle_outline,
              ),
              AppStatusBadge(
                label:
                    'Effort: ${summary.totalActualEffortMinutes}m / ${summary.totalPlannedEffortMinutes}m est',
                tone: AppSemanticTone.neutral,
                icon: Icons.timer_outlined,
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

class _TaskCard extends ConsumerWidget {
  const _TaskCard({
    required this.task,
    required this.state,
    required this.nowUtc,
    required this.density,
    required this.isSelected,
  });

  final TaskItem task;
  final PlanningState state;
  final DateTime nowUtc;
  final AppDensityMode density;
  final bool isSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(planningControllerProvider.notifier);
    final isDeleted = task.lifecycle.deletedAtUtc != null;
    final isArchived = task.lifecycle.archivedAtUtc != null;
    final blockers = state.blockersForTask(task.id);
    final blocked = task.status == TaskStatus.blocked || blockers.isNotEmpty;
    final overdue = task.isOverdueAt(nowUtc);
    final projectTitle = task.projectId == null
        ? null
        : state.projects
              .where((p) => p.id == task.projectId)
              .firstOrNull
              ?.title;
    final subtaskCount = state.tasks
        .where(
          (t) => t.parentTaskId == task.id && t.lifecycle.deletedAtUtc == null,
        )
        .length;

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
                    task.title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
              AppStatusBadge(
                label: 'Priority: ${task.priority.name}',
                tone:
                    task.priority == TaskPriority.urgent ||
                        task.priority == TaskPriority.high
                    ? AppSemanticTone.warning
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
                label: blocked && task.status != TaskStatus.completed
                    ? 'Blocked${blockers.isEmpty ? '' : ' (${blockers.length})'}'
                    : 'Status: ${task.status.name}',
                tone: task.status == TaskStatus.completed
                    ? AppSemanticTone.success
                    : (blocked
                          ? AppSemanticTone.warning
                          : AppSemanticTone.info),
              ),
              if (overdue)
                const AppStatusBadge(
                  label: 'Overdue',
                  tone: AppSemanticTone.error,
                  icon: Icons.warning_amber_rounded,
                ),
              if (task.scheduledDate != null)
                AppStatusBadge(
                  label: 'Scheduled: ${task.scheduledDate!.toIsoDate()}',
                  tone: AppSemanticTone.info,
                  icon: Icons.calendar_today,
                ),
              if (task.recurrenceRuleId != null)
                const AppStatusBadge(
                  label: 'Recurring',
                  tone: AppSemanticTone.info,
                  icon: Icons.repeat,
                ),
              if (projectTitle != null)
                AppStatusBadge(
                  label: projectTitle,
                  tone: AppSemanticTone.neutral,
                  icon: Icons.folder_outlined,
                ),
              if (subtaskCount > 0)
                AppStatusBadge(
                  label: '$subtaskCount subtask(s)',
                  tone: AppSemanticTone.neutral,
                  icon: Icons.subdirectory_arrow_right,
                ),
              if (task.linkedGoalId != null)
                const AppStatusBadge(
                  label: 'Goal Linked',
                  tone: AppSemanticTone.info,
                  icon: Icons.flag_outlined,
                ),
              if (task.linkedActivityId != null)
                const AppStatusBadge(
                  label: 'Activity Linked',
                  tone: AppSemanticTone.info,
                  icon: Icons.check_circle_outline,
                ),
              if (task.linkedLearningItemId != null)
                const AppStatusBadge(
                  label: 'Learning Linked',
                  tone: AppSemanticTone.info,
                  icon: Icons.menu_book_outlined,
                ),
            ],
          ),
          if (task.plannedEffortMinutes != null ||
              task.actualEffortMinutes != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Effort — Planned: ${task.plannedEffortMinutes ?? 0}m • Actual: ${task.actualEffortMinutes ?? 0}m',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              if (!isDeleted && !isArchived) ...[
                if (task.status != TaskStatus.completed)
                  AppPrimaryButton(
                    label: 'Complete Task',
                    icon: Icons.check,
                    onPressed: () => notifier.transitionTaskStatus(
                      task,
                      TaskStatus.completed,
                    ),
                  )
                else
                  AppSecondaryButton(
                    label: 'Reopen',
                    icon: Icons.refresh,
                    onPressed: () =>
                        notifier.transitionTaskStatus(task, TaskStatus.todo),
                  ),
                if (task.status == TaskStatus.todo)
                  AppSecondaryButton(
                    label: 'Start',
                    icon: Icons.play_arrow,
                    onPressed: () => notifier.transitionTaskStatus(
                      task,
                      TaskStatus.inProgress,
                    ),
                  ),
                AppSecondaryButton(
                  label: 'Add Subtask',
                  icon: Icons.subdirectory_arrow_right,
                  onPressed: () => showTaskDialog(
                    context: context,
                    defaultProjectId: task.projectId,
                    defaultParentTaskId: task.id,
                  ),
                ),
              ],
              AppSecondaryButton(
                label: 'Details & Dependencies',
                icon: Icons.account_tree_outlined,
                onPressed: () => notifier.selectTask(task.id),
              ),
              AppSecondaryButton(
                label: 'Correct',
                icon: Icons.edit_note,
                onPressed: () =>
                    showTaskCorrectionDialog(context: context, task: task),
              ),
              if (!isDeleted && !isArchived)
                AppSecondaryButton(
                  label: 'Archive',
                  icon: Icons.archive_outlined,
                  onPressed: () => notifier.setTaskArchived(task.id, true),
                ),
              if (!isDeleted)
                AppSecondaryButton(
                  label: 'Move to Trash',
                  icon: Icons.delete_outline,
                  onPressed: () => notifier.setTaskTrashed(task.id, true),
                ),
              if (isArchived || isDeleted)
                AppPrimaryButton(
                  label: 'Restore',
                  icon: Icons.restore_from_trash,
                  onPressed: () => isDeleted
                      ? notifier.setTaskTrashed(task.id, false)
                      : notifier.setTaskArchived(task.id, false),
                ),
              if (isDeleted)
                AppSecondaryButton(
                  label: 'Purge Permanently',
                  icon: Icons.delete_forever,
                  onPressed: () async {
                    final ok = await showAppConfirmDialog(
                      context: context,
                      title: 'Permanently purge "${task.title}"?',
                      message: 'Removes this task, its subtasks, dependencies, completion events, and correction logs.',
                      confirmLabel: 'Purge Forever',
                    );
                    if (ok) await notifier.purgeTaskPermanently(task.id);
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _KanbanBoardSection extends ConsumerWidget {
  const _KanbanBoardSection({
    required this.state,
    required this.tasks,
    required this.density,
  });

  final PlanningState state;
  final List<TaskItem> tasks;
  final AppDensityMode density;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(planningControllerProvider.notifier);
    final columns = [
      (status: TaskStatus.todo, title: 'To Do'),
      (status: TaskStatus.inProgress, title: 'In Progress'),
      (status: TaskStatus.blocked, title: 'Blocked'),
      (status: TaskStatus.completed, title: 'Completed'),
    ];
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        for (final col in columns)
          SizedBox(
            width: 260,
            child: DragTarget<TaskItem>(
              onWillAcceptWithDetails: (details) {
                final displayedCol =
                    (details.data.status != TaskStatus.completed &&
                        state.isEffectivelyBlocked(details.data))
                    ? TaskStatus.blocked
                    : details.data.status;
                return displayedCol != col.status;
              },
              onAcceptWithDetails: (details) =>
                  notifier.transitionTaskStatus(details.data, col.status),
              builder: (context, candidateData, rejectedData) => AppCard(
                density: density,
                child: Container(
                  decoration: candidateData.isNotEmpty
                      ? BoxDecoration(
                          border: Border.all(
                            color: Theme.of(context).colorScheme.primary,
                            width: 2,
                          ),
                          borderRadius: AppRadii.cardRadius,
                        )
                      : null,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          col.title,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      for (final t in tasks.where((t) {
                        if (col.status == TaskStatus.blocked) {
                          return t.status != TaskStatus.completed &&
                              state.isEffectivelyBlocked(t);
                        }
                        if (col.status == TaskStatus.todo ||
                            col.status == TaskStatus.inProgress) {
                          return t.status == col.status &&
                              !state.isEffectivelyBlocked(t);
                        }
                        return t.status == col.status;
                      })) ...[
                        Draggable<TaskItem>(
                          data: t,
                          feedback: Material(
                            elevation: 6,
                            borderRadius: AppRadii.cardRadius,
                            child: SizedBox(
                              width: 236,
                              child: Padding(
                                padding: const EdgeInsets.all(AppSpacing.xs),
                                child: Text(
                                  t.title,
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                              ),
                            ),
                          ),
                          child: Card(
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpacing.xs),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    t.title,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall,
                                  ),
                                  Text('Priority: ${t.priority.name}'),
                                  const SizedBox(height: AppSpacing.xxs),
                                  Wrap(
                                    spacing: AppSpacing.xxs,
                                    runSpacing: AppSpacing.xxs,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      if (t.status != TaskStatus.inProgress)
                                        Semantics(
                                          button: true,
                                          label: 'Start ${t.title}',
                                          child: TextButton(
                                            onPressed: () =>
                                                notifier.transitionTaskStatus(
                                                  t,
                                                  TaskStatus.inProgress,
                                                ),
                                            child: const ExcludeSemantics(
                                              child: Text('Start'),
                                            ),
                                          ),
                                        ),
                                      if (t.status != TaskStatus.completed)
                                        Semantics(
                                          button: true,
                                          label: 'Mark ${t.title} done',
                                          child: TextButton(
                                            onPressed: () =>
                                                notifier.transitionTaskStatus(
                                                  t,
                                                  TaskStatus.completed,
                                                ),
                                            child: const ExcludeSemantics(
                                              child: Text('Done'),
                                            ),
                                          ),
                                        ),
                                      PopupMenuButton<TaskStatus>(
                                        tooltip:
                                            'Move ${t.title} to status column',
                                        onSelected: (target) => notifier
                                            .transitionTaskStatus(t, target),
                                        itemBuilder: (ctx) => [
                                          for (final s in [
                                            TaskStatus.todo,
                                            TaskStatus.inProgress,
                                            TaskStatus.blocked,
                                            TaskStatus.completed,
                                          ])
                                            if (s != t.status)
                                              PopupMenuItem(
                                                value: s,
                                                child: Text(
                                                  'Move to ${s.name}',
                                                ),
                                              ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ProjectsOverviewSection extends ConsumerWidget {
  const _ProjectsOverviewSection({required this.state, required this.density});
  final PlanningState state;
  final AppDensityMode density;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(planningControllerProvider.notifier);
    final activeProjects = state.projects
        .where((p) => p.lifecycle.deletedAtUtc == null)
        .toList();
    if (activeProjects.isEmpty) {
      return const AppEmptyStateView(
        title: 'No projects created yet',
        description: 'Create a standalone project or link one to a Goal — tasks work either way.',
        icon: Icons.folder_outlined,
      );
    }

    return Column(
      children: [
        for (final project in activeProjects) ...[
          _ProjectCard(
            project: project,
            summary: state.projectSummaries[project.id],
            milestones: state.milestonesByProjectId[project.id] ?? const [],
            linkedGoalTitle: project.goalId == null
                ? null
                : state.goals
                      .where((g) => g.id == project.goalId)
                      .firstOrNull
                      ?.title,
            density: density,
            notifier: notifier,
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ],
    );
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({
    required this.project,
    required this.summary,
    required this.milestones,
    required this.linkedGoalTitle,
    required this.density,
    required this.notifier,
  });

  final Project project;
  final ProjectProgressSummary? summary;
  final List<Milestone> milestones;
  final String? linkedGoalTitle;
  final AppDensityMode density;
  final PlanningController notifier;

  @override
  Widget build(BuildContext context) {
    final pct = summary?.percent ?? 0;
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
                    project.title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
              AppStatusBadge(
                label: project.status.name,
                tone: project.status == ProjectStatus.completed
                    ? AppSemanticTone.success
                    : AppSemanticTone.info,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              AppStatusBadge(
                label: linkedGoalTitle == null
                    ? 'Standalone Project'
                    : 'Goal: $linkedGoalTitle',
                tone: AppSemanticTone.info,
              ),
              if (project.deadlineDate != null)
                AppStatusBadge(
                  label: 'Deadline: ${project.deadlineDate!.toIsoDate()}',
                  tone: AppSemanticTone.neutral,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          LinearProgressIndicator(
            value: (pct / 100.0).clamp(0.0, 1.0),
            semanticsLabel: '${project.title} progress',
            semanticsValue: '${pct.round()}%',
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(summary?.explanation ?? ''),
          if (milestones.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            for (final m in milestones)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: m.isCompleted,
                title: Text('Milestone: ${m.title}'),
                onChanged: (v) => notifier.toggleMilestone(m.id, v ?? false),
              ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              AppPrimaryButton(
                label: 'Add Project Task',
                icon: Icons.add,
                onPressed: () => showTaskDialog(
                  context: context,
                  defaultProjectId: project.id,
                ),
              ),
              AppSecondaryButton(
                label: 'Add Milestone',
                icon: Icons.flag_outlined,
                onPressed: () => showMilestoneDialog(
                  context: context,
                  projectId: project.id,
                ),
              ),
              AppSecondaryButton(
                label: 'Edit Project',
                icon: Icons.edit_outlined,
                onPressed: () =>
                    showProjectDialog(context: context, existing: project),
              ),
              AppSecondaryButton(
                label: project.lifecycle.archivedAtUtc == null
                    ? 'Archive'
                    : 'Restore',
                onPressed: () => notifier.setProjectArchived(
                  project.id,
                  project.lifecycle.archivedAtUtc == null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TimelineSection extends StatelessWidget {
  const _TimelineSection({
    required this.state,
    required this.tasks,
    required this.today,
    required this.nowUtc,
    required this.density,
  });

  final PlanningState state;
  final List<TaskItem> tasks;
  final LocalDate today;
  final DateTime nowUtc;
  final AppDensityMode density;

  @override
  Widget build(BuildContext context) {
    final open = tasks.where((t) => t.status != TaskStatus.completed).toList();
    final overdue = open.where((t) => t.isOverdueAt(nowUtc)).toList();
    final dueToday = open.where((t) {
      if (t.isOverdueAt(nowUtc)) return false;
      final d =
          t.scheduledDate ??
          (t.deadlineUtc == null
              ? null
              : LocalDate(
                  t.deadlineUtc!.toLocal().year,
                  t.deadlineUtc!.toLocal().month,
                  t.deadlineUtc!.toLocal().day,
                ));
      return d == today;
    }).toList();
    final upcoming = open.where((t) {
      if (t.isOverdueAt(nowUtc)) return false;
      final d =
          t.scheduledDate ??
          (t.deadlineUtc == null
              ? null
              : LocalDate(
                  t.deadlineUtc!.toLocal().year,
                  t.deadlineUtc!.toLocal().month,
                  t.deadlineUtc!.toLocal().day,
                ));
      return d != null && d.compareTo(today) > 0;
    }).toList();
    final unscheduled = open
        .where((t) => t.scheduledDate == null && t.deadlineUtc == null)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _TimelineBucketCard(
          title: 'Overdue (${overdue.length})',
          tone: overdue.isNotEmpty
              ? AppSemanticTone.error
              : AppSemanticTone.neutral,
          tasks: overdue,
          density: density,
        ),
        const SizedBox(height: AppSpacing.sm),
        _TimelineBucketCard(
          title: 'Scheduled / Due Today (${dueToday.length})',
          tone: AppSemanticTone.warning,
          tasks: dueToday,
          density: density,
        ),
        const SizedBox(height: AppSpacing.sm),
        _TimelineBucketCard(
          title: 'Upcoming (${upcoming.length})',
          tone: AppSemanticTone.info,
          tasks: upcoming,
          density: density,
        ),
        const SizedBox(height: AppSpacing.sm),
        _TimelineBucketCard(
          title: 'Backlog / Unscheduled (${unscheduled.length})',
          tone: AppSemanticTone.neutral,
          tasks: unscheduled,
          density: density,
        ),
      ],
    );
  }
}

class _TimelineBucketCard extends StatelessWidget {
  const _TimelineBucketCard({
    required this.title,
    required this.tone,
    required this.tasks,
    required this.density,
  });

  final String title;
  final AppSemanticTone tone;
  final List<TaskItem> tasks;
  final AppDensityMode density;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      density: density,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppStatusBadge(label: title, tone: tone),
          const SizedBox(height: AppSpacing.xs),
          if (tasks.isEmpty)
            const Text('None in this horizon.')
          else
            for (final t in tasks)
              Text(
                '• ${t.title} [${t.priority.name}]'
                '${t.scheduledDate != null ? ' — ${t.scheduledDate!.toIsoDate()}' : ''}',
              ),
        ],
      ),
    );
  }
}

class _TaskDetailPanel extends ConsumerWidget {
  const _TaskDetailPanel({
    required this.task,
    required this.state,
    required this.density,
  });

  final TaskItem task;
  final PlanningState state;
  final AppDensityMode density;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(planningControllerProvider.notifier);
    final subtasks = state.tasks
        .where(
          (t) => t.parentTaskId == task.id && t.lifecycle.deletedAtUtc == null,
        )
        .toList();
    final deps = state.dependencies.where((d) => d.taskId == task.id).toList();
    final byId = {for (final t in state.tasks) t.id: t};
    final resources = state.resourcesFor(taskId: task.id);
    final completions = state.completionsByTaskId[task.id] ?? const [];
    final corrections = state.correctionsByTaskId[task.id] ?? const [];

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
                    task.title,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ),
              AppSecondaryButton(
                label: 'Edit Task',
                icon: Icons.edit_outlined,
                onPressed: () =>
                    showTaskDialog(context: context, existing: task),
              ),
            ],
          ),
          if (task.description.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(task.description),
          ],
          if (task.notes.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text('Notes: ${task.notes}'),
          ],
          const Divider(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Subtasks (${subtasks.length})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
              AppSecondaryButton(
                label: 'Add Subtask',
                icon: Icons.add,
                onPressed: () => showTaskDialog(
                  context: context,
                  defaultProjectId: task.projectId,
                  defaultParentTaskId: task.id,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          if (subtasks.isEmpty)
            const Text('No subtasks yet.')
          else
            for (final sub in subtasks)
              Row(
                children: [
                  Expanded(child: Text('• ${sub.title} (${sub.status.name})')),
                  if (sub.status != TaskStatus.completed)
                    TextButton(
                      onPressed: () => notifier.transitionTaskStatus(
                        sub,
                        TaskStatus.completed,
                      ),
                      child: const Text('Complete'),
                    ),
                ],
              ),
          const Divider(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Blocked By / Dependencies (${deps.length})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
              AppSecondaryButton(
                label: 'Add Blocker',
                icon: Icons.link,
                onPressed: () =>
                    showTaskDependencyDialog(context: context, task: task),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          if (deps.isEmpty)
            const Text('No dependencies configured.')
          else
            for (final d in deps)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '• Depends on: ${byId[d.dependsOnTaskId]?.title ?? d.dependsOnTaskId} '
                      '(${byId[d.dependsOnTaskId]?.status.name ?? 'unknown'})',
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove dependency',
                    onPressed: () => notifier.removeDependency(d.id),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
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
                icon: Icons.attach_file,
                onPressed: () => showPlanningResourceDialog(
                  context: context,
                  taskId: task.id,
                  targetTitle: task.title,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          if (resources.isEmpty)
            const Text('No resources attached.')
          else
            for (final r in resources)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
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
          const Divider(height: AppSpacing.lg),
          Semantics(
            header: true,
            child: Text(
              'Completion & Correction History (${completions.length} done / ${corrections.length} edits)',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          for (final c in completions)
            Text(
              '• Completed: ${c.titleSnapshot} (${c.actualEffortMinutes ?? 0}m actual)',
            ),
          for (final e in corrections)
            Text(
              '• Corrected ${e.previousStatus.name} -> ${e.correctedStatus.name}: ${e.reason}',
            ),
        ],
      ),
    );
  }
}
