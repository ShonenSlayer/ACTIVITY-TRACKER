import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/states/universal_state_widgets.dart';
import 'package:activity_learning_tracker/application/services/domain_services.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/automation.dart';
import 'package:activity_learning_tracker/domain/entities/goal.dart';
import 'package:activity_learning_tracker/domain/entities/learning.dart';
import 'package:activity_learning_tracker/domain/entities/project_task.dart';
import 'package:activity_learning_tracker/domain/entities/taxonomy.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_activity_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_goal_project_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_learning_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum GoalFilter {
  all('All'),
  measurable('Measurable'),
  qualitative('Qualitative'),
  templates('Templates'),
  archive('Archive'),
  trash('Trash');

  const GoalFilter(this.label);
  final String label;
}

enum ProjectsTasksViewMode {
  list('Task List'),
  kanban('Kanban'),
  projects('Projects'),
  timeline('Timeline');

  const ProjectsTasksViewMode(this.label);
  final String label;
}

enum TaskScopeFilter {
  all('All'),
  today('Today'),
  upcoming('Upcoming'),
  overdue('Overdue'),
  blocked('Blocked'),
  completed('Completed'),
  archive('Archive'),
  trash('Trash');

  const TaskScopeFilter(this.label);
  final String label;
}

enum TaskSortOrder { priority, deadline, title }

final class PlanningState {
  const PlanningState({
    this.isLoading = false,
    this.goals = const [],
    this.goalSummaries = const {},
    this.milestonesByGoalId = const {},
    this.milestonesByProjectId = const {},
    this.evidenceByGoalId = const {},
    this.projects = const [],
    this.projectSummaries = const {},
    this.tasks = const [],
    this.dependencies = const [],
    this.completionsByTaskId = const {},
    this.correctionsByTaskId = const {},
    this.resources = const [],
    this.categories = const [],
    this.tags = const [],
    this.taskTagsByTaskId = const {},
    this.activities = const [],
    this.learningItems = const [],
    this.reconciliation,
    this.goalFilter = GoalFilter.all,
    this.goalSearch = '',
    this.selectedGoalId,
    this.viewMode = ProjectsTasksViewMode.list,
    this.taskScope = TaskScopeFilter.all,
    this.taskSort = TaskSortOrder.priority,
    this.selectedProjectId,
    this.standaloneTasksOnly = false,
    this.taskSearch = '',
    this.selectedTaskId,
    this.inspectedProjectId,
    this.errorMessage,
  });

  final bool isLoading;
  final List<Goal> goals;
  final Map<String, GoalProgressSummary> goalSummaries;
  final Map<String, List<Milestone>> milestonesByGoalId;
  final Map<String, List<Milestone>> milestonesByProjectId;
  final Map<String, List<GoalEvidenceRecord>> evidenceByGoalId;
  final List<Project> projects;
  final Map<String, ProjectProgressSummary> projectSummaries;
  final List<TaskItem> tasks;
  final List<TaskDependency> dependencies;
  final Map<String, List<TaskCompletionEvent>> completionsByTaskId;
  final Map<String, List<TaskCorrection>> correctionsByTaskId;
  final List<PlanningResource> resources;
  final List<Category> categories;
  final List<Tag> tags;
  final Map<String, List<Tag>> taskTagsByTaskId;
  final List<ActivityDefinition> activities;
  final List<LearningItem> learningItems;
  final PlanningReconciliationSummary? reconciliation;

  final GoalFilter goalFilter;
  final String goalSearch;
  final String? selectedGoalId;

  final ProjectsTasksViewMode viewMode;
  final TaskScopeFilter taskScope;
  final TaskSortOrder taskSort;
  final String? selectedProjectId;
  final bool standaloneTasksOnly;
  final String taskSearch;
  final String? selectedTaskId;
  final String? inspectedProjectId;
  final String? errorMessage;

  Goal? get selectedGoal => selectedGoalId == null
      ? null
      : goals.where((g) => g.id == selectedGoalId).firstOrNull;

  TaskItem? get selectedTask => selectedTaskId == null
      ? null
      : tasks.where((t) => t.id == selectedTaskId).firstOrNull;

  Project? get inspectedProject => inspectedProjectId == null
      ? null
      : projects.where((p) => p.id == inspectedProjectId).firstOrNull;

  List<Goal> get visibleGoals {
    final q = goalSearch.trim().toLowerCase();
    return goals.where((g) {
      final matchesTab = switch (goalFilter) {
        GoalFilter.all =>
          g.lifecycle.deletedAtUtc == null &&
              g.lifecycle.archivedAtUtc == null &&
              !g.isTemplate,
        GoalFilter.measurable =>
          g.lifecycle.deletedAtUtc == null &&
              g.lifecycle.archivedAtUtc == null &&
              !g.isTemplate &&
              g.progressBasis != GoalProgressBasis.qualitative,
        GoalFilter.qualitative =>
          g.lifecycle.deletedAtUtc == null &&
              g.lifecycle.archivedAtUtc == null &&
              !g.isTemplate &&
              g.progressBasis == GoalProgressBasis.qualitative,
        GoalFilter.templates =>
          g.lifecycle.deletedAtUtc == null &&
              g.lifecycle.archivedAtUtc == null &&
              g.isTemplate,
        GoalFilter.archive =>
          g.lifecycle.deletedAtUtc == null && g.lifecycle.archivedAtUtc != null,
        GoalFilter.trash => g.lifecycle.deletedAtUtc != null,
      };
      if (!matchesTab) return false;
      if (q.isNotEmpty) {
        return g.title.toLowerCase().contains(q) ||
            g.description.toLowerCase().contains(q) ||
            g.notes.toLowerCase().contains(q);
      }
      return true;
    }).toList();
  }

  List<TaskItem> blockersForTask(String taskId) {
    final byId = {for (final t in tasks) t.id: t};
    final result = <TaskItem>[];
    for (final d in dependencies) {
      if (d.taskId != taskId) continue;
      final upstream = byId[d.dependsOnTaskId];
      if (upstream != null &&
          upstream.lifecycle.deletedAtUtc == null &&
          upstream.status != TaskStatus.completed) {
        result.add(upstream);
      }
    }
    return result;
  }

  bool isEffectivelyBlocked(TaskItem task) =>
      task.status == TaskStatus.blocked || blockersForTask(task.id).isNotEmpty;

  List<TaskItem> visibleTasks(DateTime nowUtc, LocalDate today) {
    final q = taskSearch.trim().toLowerCase();
    final filtered = tasks.where((t) {
      final matchesScope = switch (taskScope) {
        TaskScopeFilter.all =>
          t.lifecycle.deletedAtUtc == null && t.lifecycle.archivedAtUtc == null,
        TaskScopeFilter.today =>
          t.lifecycle.deletedAtUtc == null &&
              t.lifecycle.archivedAtUtc == null &&
              t.status != TaskStatus.completed &&
              t.status != TaskStatus.cancelled &&
              (_dueLocalDate(t) == today),
        TaskScopeFilter.upcoming =>
          t.lifecycle.deletedAtUtc == null &&
              t.lifecycle.archivedAtUtc == null &&
              t.status != TaskStatus.completed &&
              t.status != TaskStatus.cancelled &&
              !t.isOverdueAt(nowUtc) &&
              (_dueLocalDate(t)?.compareTo(today) ?? -1) > 0,
        TaskScopeFilter.overdue => t.isOverdueAt(nowUtc),
        TaskScopeFilter.blocked =>
          t.lifecycle.deletedAtUtc == null &&
              t.lifecycle.archivedAtUtc == null &&
              t.status != TaskStatus.completed &&
              isEffectivelyBlocked(t),
        TaskScopeFilter.completed =>
          t.lifecycle.deletedAtUtc == null &&
              t.lifecycle.archivedAtUtc == null &&
              t.status == TaskStatus.completed,
        TaskScopeFilter.archive =>
          t.lifecycle.deletedAtUtc == null && t.lifecycle.archivedAtUtc != null,
        TaskScopeFilter.trash => t.lifecycle.deletedAtUtc != null,
      };
      if (!matchesScope) return false;
      if (standaloneTasksOnly && t.projectId != null) return false;
      if (!standaloneTasksOnly &&
          selectedProjectId != null &&
          t.projectId != selectedProjectId) {
        return false;
      }
      if (q.isNotEmpty) {
        return t.title.toLowerCase().contains(q) ||
            t.description.toLowerCase().contains(q) ||
            t.notes.toLowerCase().contains(q);
      }
      return true;
    }).toList();

    filtered.sort((a, b) {
      switch (taskSort) {
        case TaskSortOrder.priority:
          final cmp = b.priority.index.compareTo(a.priority.index);
          return cmp != 0 ? cmp : a.title.compareTo(b.title);
        case TaskSortOrder.deadline:
          final ad =
              a.deadlineUtc?.millisecondsSinceEpoch ??
              (a.scheduledDate == null
                  ? 1 << 60
                  : DateTime.utc(
                      a.scheduledDate!.year,
                      a.scheduledDate!.month,
                      a.scheduledDate!.day,
                    ).millisecondsSinceEpoch);
          final bd =
              b.deadlineUtc?.millisecondsSinceEpoch ??
              (b.scheduledDate == null
                  ? 1 << 60
                  : DateTime.utc(
                      b.scheduledDate!.year,
                      b.scheduledDate!.month,
                      b.scheduledDate!.day,
                    ).millisecondsSinceEpoch);
          return ad.compareTo(bd);
        case TaskSortOrder.title:
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
      }
    });
    return filtered;
  }

  static LocalDate? _dueLocalDate(TaskItem t) {
    if (t.deadlineUtc != null) {
      final d = t.deadlineUtc!.toLocal();
      return LocalDate(d.year, d.month, d.day);
    }
    return t.scheduledDate;
  }

  List<PlanningResource> resourcesFor({
    String? goalId,
    String? projectId,
    String? taskId,
  }) {
    return resources.where((r) {
      if (goalId != null && r.goalId == goalId) return true;
      if (projectId != null && r.projectId == projectId) return true;
      if (taskId != null && r.taskId == taskId) return true;
      return false;
    }).toList();
  }

  PlanningState copyWith({
    bool? isLoading,
    List<Goal>? goals,
    Map<String, GoalProgressSummary>? goalSummaries,
    Map<String, List<Milestone>>? milestonesByGoalId,
    Map<String, List<Milestone>>? milestonesByProjectId,
    Map<String, List<GoalEvidenceRecord>>? evidenceByGoalId,
    List<Project>? projects,
    Map<String, ProjectProgressSummary>? projectSummaries,
    List<TaskItem>? tasks,
    List<TaskDependency>? dependencies,
    Map<String, List<TaskCompletionEvent>>? completionsByTaskId,
    Map<String, List<TaskCorrection>>? correctionsByTaskId,
    List<PlanningResource>? resources,
    List<Category>? categories,
    List<Tag>? tags,
    Map<String, List<Tag>>? taskTagsByTaskId,
    List<ActivityDefinition>? activities,
    List<LearningItem>? learningItems,
    PlanningReconciliationSummary? reconciliation,
    GoalFilter? goalFilter,
    String? goalSearch,
    String? selectedGoalId,
    bool clearSelectedGoal = false,
    ProjectsTasksViewMode? viewMode,
    TaskScopeFilter? taskScope,
    TaskSortOrder? taskSort,
    String? selectedProjectId,
    bool clearSelectedProject = false,
    bool? standaloneTasksOnly,
    String? taskSearch,
    String? selectedTaskId,
    bool clearSelectedTask = false,
    String? inspectedProjectId,
    bool clearInspectedProject = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return PlanningState(
      isLoading: isLoading ?? this.isLoading,
      goals: goals ?? this.goals,
      goalSummaries: goalSummaries ?? this.goalSummaries,
      milestonesByGoalId: milestonesByGoalId ?? this.milestonesByGoalId,
      milestonesByProjectId:
          milestonesByProjectId ?? this.milestonesByProjectId,
      evidenceByGoalId: evidenceByGoalId ?? this.evidenceByGoalId,
      projects: projects ?? this.projects,
      projectSummaries: projectSummaries ?? this.projectSummaries,
      tasks: tasks ?? this.tasks,
      dependencies: dependencies ?? this.dependencies,
      completionsByTaskId: completionsByTaskId ?? this.completionsByTaskId,
      correctionsByTaskId: correctionsByTaskId ?? this.correctionsByTaskId,
      resources: resources ?? this.resources,
      categories: categories ?? this.categories,
      tags: tags ?? this.tags,
      taskTagsByTaskId: taskTagsByTaskId ?? this.taskTagsByTaskId,
      activities: activities ?? this.activities,
      learningItems: learningItems ?? this.learningItems,
      reconciliation: reconciliation ?? this.reconciliation,
      goalFilter: goalFilter ?? this.goalFilter,
      goalSearch: goalSearch ?? this.goalSearch,
      selectedGoalId: clearSelectedGoal
          ? null
          : (selectedGoalId ?? this.selectedGoalId),
      viewMode: viewMode ?? this.viewMode,
      taskScope: taskScope ?? this.taskScope,
      taskSort: taskSort ?? this.taskSort,
      selectedProjectId: clearSelectedProject
          ? null
          : (selectedProjectId ?? this.selectedProjectId),
      standaloneTasksOnly: standaloneTasksOnly ?? this.standaloneTasksOnly,
      taskSearch: taskSearch ?? this.taskSearch,
      selectedTaskId: clearSelectedTask
          ? null
          : (selectedTaskId ?? this.selectedTaskId),
      inspectedProjectId: clearInspectedProject
          ? null
          : (inspectedProjectId ?? this.inspectedProjectId),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Application controller mediating Goals, Projects & Tasks screens with [DomainFoundationService].
final class PlanningController extends Notifier<PlanningState> {
  static const UuidV4Generator _ids = UuidV4Generator();

  @override
  PlanningState build() {
    final storageKey = ref.watch(
      storageBootstrapProvider.select((s) => (s.phase, s.database)),
    );
    if (storageKey.$1 == StorageInitPhase.ready && storageKey.$2 != null) {
      Future.microtask(reload);
      return const PlanningState(isLoading: true);
    }
    return const PlanningState();
  }

  ({
    DriftGoalProjectRepository repo,
    DriftActivityRepository activityRepo,
    DriftLearningRepository learningRepo,
    DomainFoundationService service,
  })?
  _wired() {
    final db = ref.read(storageBootstrapProvider).database;
    if (db == null) return null;
    return (
      repo: DriftGoalProjectRepository(db, _ids),
      activityRepo: DriftActivityRepository(db, _ids),
      learningRepo: DriftLearningRepository(db, _ids),
      service: createDomainFoundationService(db),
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

      final goals = await wired.repo.listGoals(
        includeArchived: true,
        includeDeleted: true,
      );
      final milestones = await wired.repo.listAllMilestones(
        includeArchived: true,
        includeDeleted: true,
      );
      final projects = await wired.repo.listProjects(
        includeArchived: true,
        includeDeleted: true,
      );
      final tasks = await wired.repo.listTasks(
        includeArchived: true,
        includeDeleted: true,
      );
      final deps = await wired.repo.listAllTaskDependencies();
      final resources = await wired.repo.listPlanningResources();
      final categories = await wired.activityRepo.listCategories();
      final tags = await wired.activityRepo.listTags();
      final activities = await wired.activityRepo.listActivities();
      final learningItems = await wired.learningRepo.listLearningItems();
      final allCompletions = await wired.repo.listTaskCompletionEvents();

      final milestonesByGoal = <String, List<Milestone>>{};
      final milestonesByProject = <String, List<Milestone>>{};
      for (final m in milestones) {
        if (m.goalId != null) {
          milestonesByGoal.putIfAbsent(m.goalId!, () => []).add(m);
        }
        if (m.projectId != null) {
          milestonesByProject.putIfAbsent(m.projectId!, () => []).add(m);
        }
      }

      final goalSummaries = <String, GoalProgressSummary>{};
      final evidenceByGoal = <String, List<GoalEvidenceRecord>>{};
      for (final g in goals) {
        goalSummaries[g.id] = await wired.service.evaluateGoalProgressSummary(
          g.id,
        );
        evidenceByGoal[g.id] = await wired.repo.listGoalEvidence(g.id);
      }

      final projectSummaries = <String, ProjectProgressSummary>{};
      for (final p in projects) {
        projectSummaries[p.id] = await wired.service
            .evaluateProjectProgressSummary(p.id, nowUtc: nowUtc);
      }

      final completionsByTask = <String, List<TaskCompletionEvent>>{};
      for (final c in allCompletions) {
        completionsByTask.putIfAbsent(c.taskId, () => []).add(c);
      }
      final correctionsByTask = <String, List<TaskCorrection>>{};
      final taskTagsByTask = <String, List<Tag>>{};
      for (final t in tasks) {
        final corr = await wired.repo.listTaskCorrections(t.id);
        if (corr.isNotEmpty) correctionsByTask[t.id] = corr;
        final tTags = await wired.repo.listTagsForTask(t.id);
        if (tTags.isNotEmpty) taskTagsByTask[t.id] = tTags;
      }

      final reconciliation = await wired.service.computePlanningReconciliation(
        today: today,
        nowUtc: nowUtc,
      );

      state = state.copyWith(
        isLoading: false,
        goals: goals,
        goalSummaries: goalSummaries,
        milestonesByGoalId: milestonesByGoal,
        milestonesByProjectId: milestonesByProject,
        evidenceByGoalId: evidenceByGoal,
        projects: projects,
        projectSummaries: projectSummaries,
        tasks: tasks,
        dependencies: deps,
        completionsByTaskId: completionsByTask,
        correctionsByTaskId: correctionsByTask,
        resources: resources,
        categories: categories,
        tags: tags,
        taskTagsByTaskId: taskTagsByTask,
        activities: activities,
        learningItems: learningItems,
        reconciliation: reconciliation,
        clearSelectedGoal:
            state.selectedGoalId != null &&
            !goals.any((g) => g.id == state.selectedGoalId),
        clearSelectedTask:
            state.selectedTaskId != null &&
            !tasks.any((t) => t.id == state.selectedTaskId),
        clearInspectedProject:
            state.inspectedProjectId != null &&
            !projects.any((p) => p.id == state.inspectedProjectId),
        clearError: true,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
    }
  }

  void setGoalFilter(GoalFilter f) => state = state.copyWith(goalFilter: f);
  void setGoalSearch(String q) => state = state.copyWith(goalSearch: q);
  void selectGoal(String? id) =>
      state = state.copyWith(selectedGoalId: id, clearSelectedGoal: id == null);

  void setViewMode(ProjectsTasksViewMode mode) =>
      state = state.copyWith(viewMode: mode);
  void setTaskScope(TaskScopeFilter scope) =>
      state = state.copyWith(taskScope: scope);
  void setTaskSort(TaskSortOrder sort) =>
      state = state.copyWith(taskSort: sort);
  void setProjectFilter({String? projectId, bool standaloneOnly = false}) =>
      state = state.copyWith(
        selectedProjectId: projectId,
        clearSelectedProject: projectId == null,
        standaloneTasksOnly: standaloneOnly,
      );
  void setTaskSearch(String q) => state = state.copyWith(taskSearch: q);
  void selectTask(String? id) =>
      state = state.copyWith(selectedTaskId: id, clearSelectedTask: id == null);
  void inspectProject(String? id) => state = state.copyWith(
    inspectedProjectId: id,
    clearInspectedProject: id == null,
  );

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

  Future<Goal?> saveGoal({
    required String title,
    GoalHorizon horizon = GoalHorizon.longTerm,
    GoalPriority priority = GoalPriority.medium,
    GoalProgressBasis progressBasis = GoalProgressBasis.milestones,
    String description = '',
    String notes = '',
    String? categoryId,
    LocalDate? startDate,
    LocalDate? targetDate,
    double? manualProgressPercent,
    double? targetNumericValue,
    double? currentNumericValue,
    String? measurementUnit,
    bool isTemplate = false,
    Goal? existing,
  }) async {
    final wired = _wired();
    if (wired == null) return null;
    return _runPersistedWrite(() async {
      final nowUtc = DateTime.now().toUtc();
      final goal = existing == null
          ? Goal(
              id: _ids.nextId(),
              title: title,
              description: description,
              notes: notes,
              categoryId: categoryId,
              horizon: horizon,
              priority: priority,
              progressBasis: progressBasis,
              startDate: startDate,
              targetDate: targetDate,
              manualProgressPercent: manualProgressPercent,
              targetNumericValue: targetNumericValue,
              currentNumericValue: currentNumericValue,
              measurementUnit: measurementUnit,
              isTemplate: isTemplate,
              lifecycle: LifecycleMetadata.created(nowUtc),
            )
          : existing.copyWith(
              title: title,
              description: description,
              notes: notes,
              categoryId: categoryId,
              clearCategory: categoryId == null,
              horizon: horizon,
              priority: priority,
              progressBasis: progressBasis,
              startDate: startDate,
              clearStartDate: startDate == null,
              targetDate: targetDate,
              clearTargetDate: targetDate == null,
              manualProgressPercent: manualProgressPercent,
              clearManualProgress: manualProgressPercent == null,
              targetNumericValue: targetNumericValue,
              clearTargetNumeric: targetNumericValue == null,
              currentNumericValue: currentNumericValue,
              clearCurrentNumeric: currentNumericValue == null,
              measurementUnit: measurementUnit,
              clearMeasurementUnit: measurementUnit == null,
              isTemplate: isTemplate,
              lifecycle: existing.lifecycle.touch(nowUtc),
            );
      await wired.repo.saveGoal(goal);
      return goal;
    });
  }

  Future<Goal?> setGoalStatus(String goalId, GoalStatus status) async {
    final wired = _wired();
    if (wired == null) return null;
    return _runPersistedWrite(
      () => wired.service.setGoalLifecycle(
        goalId: goalId,
        status: status,
        nowUtc: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> setGoalArchived(String goalId, bool archived) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.setGoalLifecycle(
        goalId: goalId,
        archived: archived,
        nowUtc: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> setGoalTrashed(String goalId, bool trashed) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.setGoalLifecycle(
        goalId: goalId,
        trashed: trashed,
        nowUtc: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> purgeGoalPermanently(String goalId) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(() => wired.repo.deleteGoalPermanently(goalId));
  }

  Future<Goal?> createGoalFromTemplate(
    String templateGoalId, {
    String? titleOverride,
  }) async {
    final wired = _wired();
    if (wired == null) return null;
    return _runPersistedWrite(
      () => wired.service.instantiateGoalFromTemplate(
        templateGoalId: templateGoalId,
        titleOverride: titleOverride,
        nowUtc: DateTime.now().toUtc(),
      ),
    );
  }

  Future<Goal?> logGoalProgress({
    required String goalId,
    required String evidenceTitle,
    double? newCurrentNumericValue,
    double? newManualPercent,
    String notes = '',
  }) async {
    final wired = _wired();
    if (wired == null) return null;
    return _runPersistedWrite(
      () => wired.service.recordGoalProgressUpdate(
        goalId: goalId,
        evidenceTitle: evidenceTitle,
        newCurrentNumericValue: newCurrentNumericValue,
        newManualPercent: newManualPercent,
        notes: notes,
        nowUtc: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> linkGoalToCrossModule({
    required String goalId,
    required GoalEvidenceKind kind,
    required String title,
    String? activityId,
    String? learningItemId,
  }) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.repo.addGoalEvidence(
        GoalEvidenceRecord(
          id: _ids.nextId(),
          goalId: goalId,
          evidenceKind: kind,
          title: title,
          activityId: activityId,
          learningItemId: learningItemId,
          recordedAtUtc: DateTime.now().toUtc(),
        ),
      ),
    );
  }

  Future<Milestone?> saveMilestone({
    required String title,
    String? goalId,
    String? projectId,
    String description = '',
    LocalDate? targetDate,
    int? sortOrder,
  }) async {
    final wired = _wired();
    if (wired == null) return null;
    return _runPersistedWrite(() async {
      final nowUtc = DateTime.now().toUtc();
      final existingCount = goalId != null
          ? (state.milestonesByGoalId[goalId]?.length ?? 0)
          : (state.milestonesByProjectId[projectId]?.length ?? 0);
      final milestone = Milestone(
        id: _ids.nextId(),
        goalId: goalId,
        projectId: projectId,
        title: title,
        description: description,
        sortOrder: sortOrder ?? existingCount,
        targetDate: targetDate,
        lifecycle: LifecycleMetadata.created(nowUtc),
      );
      await wired.repo.saveMilestone(milestone);
      return milestone;
    });
  }

  Future<void> toggleMilestone(String milestoneId, bool completed) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(() async {
      final m = await wired.service.toggleMilestoneCompletion(
        milestoneId: milestoneId,
        completed: completed,
        nowUtc: DateTime.now().toUtc(),
      );
      if (completed) {
        await dispatchAutomationTrigger(
          ref,
          triggerType: AutomationTriggerType.goalMilestoneReached,
          triggerEventId: m.id,
          eventContext: <String, dynamic>{
            'entityType': 'milestone',
            'entityId': m.id,
            'status': 'completed',
            'isCompleted': true,
          },
        );
      }
      return m;
    });
  }

  Future<Project?> saveProject({
    required String title,
    String description = '',
    String notes = '',
    String? goalId,
    String? categoryId,
    TaskPriority priority = TaskPriority.medium,
    ProjectStatus status = ProjectStatus.active,
    LocalDate? startDate,
    LocalDate? deadlineDate,
    int? plannedEffortMinutes,
    int? actualEffortMinutes,
    Project? existing,
  }) async {
    final wired = _wired();
    if (wired == null) return null;
    return _runPersistedWrite(() async {
      final nowUtc = DateTime.now().toUtc();
      final project = existing == null
          ? Project(
              id: _ids.nextId(),
              title: title,
              description: description,
              notes: notes,
              goalId: goalId,
              categoryId: categoryId,
              priority: priority,
              status: status,
              startDate: startDate,
              deadlineDate: deadlineDate,
              plannedEffortMinutes: plannedEffortMinutes,
              actualEffortMinutes: actualEffortMinutes,
              lifecycle: LifecycleMetadata.created(nowUtc),
            )
          : existing.copyWith(
              title: title,
              description: description,
              notes: notes,
              goalId: goalId,
              clearGoalId: goalId == null,
              categoryId: categoryId,
              clearCategoryId: categoryId == null,
              priority: priority,
              status: status,
              startDate: startDate,
              clearStartDate: startDate == null,
              deadlineDate: deadlineDate,
              clearDeadlineDate: deadlineDate == null,
              plannedEffortMinutes: plannedEffortMinutes,
              clearPlannedEffort: plannedEffortMinutes == null,
              actualEffortMinutes: actualEffortMinutes,
              clearActualEffort: actualEffortMinutes == null,
              completedAtUtc: status == ProjectStatus.completed ? nowUtc : null,
              clearCompletedAt: status != ProjectStatus.completed,
              lifecycle: existing.lifecycle.touch(nowUtc),
            );
      await wired.repo.saveProject(project);
      return project;
    });
  }

  Future<void> setProjectArchived(String projectId, bool archived) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.setProjectLifecycle(
        projectId: projectId,
        archived: archived,
        nowUtc: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> setProjectTrashed(String projectId, bool trashed) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.setProjectLifecycle(
        projectId: projectId,
        trashed: trashed,
        nowUtc: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> purgeProjectPermanently(String projectId) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.repo.deleteProjectPermanently(projectId),
    );
  }

  Future<TaskItem?> saveTask({
    required String title,
    TaskPriority priority = TaskPriority.medium,
    TaskStatus status = TaskStatus.todo,
    String description = '',
    String notes = '',
    String? projectId,
    String? parentTaskId,
    String? categoryId,
    LocalDate? scheduledDate,
    LocalDate? startDate,
    DateTime? deadlineUtc,
    String? linkedGoalId,
    String? linkedActivityId,
    String? linkedLearningItemId,
    int? plannedEffortMinutes,
    int? actualEffortMinutes,
    RecurrenceFrequency? recurrenceFrequency,
    int recurrenceInterval = 1,
    TaskItem? existing,
  }) async {
    final wired = _wired();
    if (wired == null) return null;
    return _runPersistedWrite(() async {
      final nowUtc = DateTime.now().toUtc();
      RecurrenceRule? rule;
      var ruleId = existing?.recurrenceRuleId;
      if (recurrenceFrequency != null) {
        final anchorDate =
            scheduledDate ?? LocalDate(nowUtc.year, nowUtc.month, nowUtc.day);
        ruleId ??= _ids.nextId();
        rule = RecurrenceRule(
          id: ruleId,
          frequency: recurrenceFrequency,
          interval: recurrenceInterval,
          startLocalDate: anchorDate,
          wallTime: const LocalWallTime(9, 0),
          ianaTimezone: 'UTC',
        );
      }

      final task = existing == null
          ? TaskItem(
              id: _ids.nextId(),
              projectId: projectId,
              parentTaskId: parentTaskId,
              title: title,
              description: description,
              notes: notes,
              categoryId: categoryId,
              status: status,
              priority: priority,
              scheduledDate: scheduledDate,
              startDate: startDate,
              deadlineUtc: deadlineUtc,
              recurrenceRuleId: ruleId,
              linkedGoalId: linkedGoalId,
              linkedActivityId: linkedActivityId,
              linkedLearningItemId: linkedLearningItemId,
              plannedEffortMinutes: plannedEffortMinutes,
              actualEffortMinutes: actualEffortMinutes,
              sortOrder: state.tasks.length,
              lifecycle: LifecycleMetadata.created(nowUtc),
            )
          : existing.copyWith(
              projectId: projectId,
              clearProjectId: projectId == null,
              parentTaskId: parentTaskId,
              clearParentTaskId: parentTaskId == null,
              title: title,
              description: description,
              notes: notes,
              categoryId: categoryId,
              clearCategoryId: categoryId == null,
              status: status,
              priority: priority,
              scheduledDate: scheduledDate,
              clearScheduledDate: scheduledDate == null,
              startDate: startDate,
              clearStartDate: startDate == null,
              deadlineUtc: deadlineUtc,
              clearDeadlineUtc: deadlineUtc == null,
              recurrenceRuleId: ruleId,
              clearRecurrenceRuleId:
                  recurrenceFrequency == null && ruleId == null,
              linkedGoalId: linkedGoalId,
              clearLinkedGoalId: linkedGoalId == null,
              linkedActivityId: linkedActivityId,
              clearLinkedActivityId: linkedActivityId == null,
              linkedLearningItemId: linkedLearningItemId,
              clearLinkedLearningItemId: linkedLearningItemId == null,
              plannedEffortMinutes: plannedEffortMinutes,
              clearPlannedEffort: plannedEffortMinutes == null,
              actualEffortMinutes: actualEffortMinutes,
              clearActualEffort: actualEffortMinutes == null,
              completedAtUtc: status == TaskStatus.completed ? nowUtc : null,
              clearCompletedAt: status != TaskStatus.completed,
              lifecycle: existing.lifecycle.touch(nowUtc),
            );
      return wired.service.saveTaskBundle(
        task: task,
        recurrenceRule: rule,
        nowUtc: nowUtc,
      );
    });
  }

  Future<void> transitionTaskStatus(TaskItem task, TaskStatus next) async {
    final wired = _wired();
    if (wired == null) return;
    if (next == TaskStatus.completed) {
      await _runPersistedWrite(() async {
        final res = await wired.service.completeTask(
          taskId: task.id,
          nowUtc: DateTime.now().toUtc(),
        );
        await dispatchAutomationTrigger(
          ref,
          triggerType: AutomationTriggerType.taskCompleted,
          triggerEventId: '${task.id}_${res.updatedTask.lifecycle.version}',
          eventContext: <String, dynamic>{
            'entityType': 'task',
            'entityId': task.id,
            'priority': task.priority.name,
            'status': 'completed',
            'isCompleted': true,
          },
        );
        return res;
      });
      return;
    }
    await _runPersistedWrite(() async {
      final nowUtc = DateTime.now().toUtc();
      final updated = task.copyWith(
        status: next,
        clearCompletedAt: true,
        lifecycle: task.lifecycle.touch(nowUtc),
      );
      await wired.repo.saveTask(updated);
      return updated;
    });
  }

  Future<void> correctTask({
    required String taskId,
    required TaskStatus correctedStatus,
    required String reason,
    int? correctedActualMinutes,
  }) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.correctTaskWithAudit(
        taskId: taskId,
        correctedStatus: correctedStatus,
        reason: reason,
        correctedActualMinutes: correctedActualMinutes,
        nowUtc: DateTime.now().toUtc(),
      ),
    );
  }

  Future<TaskDependency?> addDependency({
    required String taskId,
    required String dependsOnTaskId,
  }) async {
    final wired = _wired();
    if (wired == null) return null;
    return _runPersistedWrite(
      () => wired.service.addCycleSafeTaskDependency(
        taskId: taskId,
        dependsOnTaskId: dependsOnTaskId,
        nowUtc: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> removeDependency(String dependencyId) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.repo.removeTaskDependency(dependencyId),
    );
  }

  Future<void> setTaskArchived(String taskId, bool archived) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.setTaskLifecycle(
        taskId: taskId,
        archived: archived,
        nowUtc: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> setTaskTrashed(String taskId, bool trashed) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.setTaskLifecycle(
        taskId: taskId,
        trashed: trashed,
        nowUtc: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> purgeTaskPermanently(String taskId) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(() => wired.repo.deleteTaskPermanently(taskId));
  }

  Future<PlanningResource?> addResource({
    required String title,
    required PlanningResourceType resourceType,
    required String urlOrPath,
    String? goalId,
    String? projectId,
    String? taskId,
    String notes = '',
  }) async {
    final wired = _wired();
    if (wired == null) return null;
    return _runPersistedWrite(() async {
      final resource = PlanningResource(
        id: _ids.nextId(),
        goalId: goalId,
        projectId: projectId,
        taskId: taskId,
        title: title,
        resourceType: resourceType,
        urlOrPath: urlOrPath,
        notes: notes,
        createdAtUtc: DateTime.now().toUtc(),
      );
      await wired.repo.savePlanningResource(resource);
      return resource;
    });
  }

  Future<void> deleteResource(String id) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(() => wired.repo.deletePlanningResource(id));
  }
}

final planningControllerProvider =
    NotifierProvider<PlanningController, PlanningState>(PlanningController.new);
