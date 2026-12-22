import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/core/validation/input_validators.dart';

enum ProjectStatus {
  notStarted,
  active,
  paused,
  completed,
  archived,
  cancelled,
}

enum TaskStatus { todo, inProgress, blocked, completed, cancelled }

enum TaskPriority { low, medium, high, urgent }

/// Project container optionally linked to a [Goal], useful with or without goals.
final class Project {
  Project({
    required this.id,
    required String title,
    required this.lifecycle,
    this.description = '',
    this.notes = '',
    this.goalId,
    this.categoryId,
    this.priority = TaskPriority.medium,
    this.status = ProjectStatus.active,
    this.startDate,
    this.deadlineDate,
    this.completedAtUtc,
    this.plannedEffortMinutes,
    this.actualEffortMinutes,
  }) : title = InputValidators.requireNonEmpty(title, field: 'project.title') {
    InputValidators.requireUuid(id, field: 'project.id');
    if (goalId != null) {
      InputValidators.requireUuid(goalId!, field: 'project.goalId');
    }
    if (categoryId != null) {
      InputValidators.requireUuid(categoryId!, field: 'project.categoryId');
    }
    if (plannedEffortMinutes != null && plannedEffortMinutes! < 0) {
      throw const ValidationException(
        'Project plannedEffortMinutes cannot be < 0.',
      );
    }
    if (actualEffortMinutes != null && actualEffortMinutes! < 0) {
      throw const ValidationException(
        'Project actualEffortMinutes cannot be < 0.',
      );
    }
    if (startDate != null &&
        deadlineDate != null &&
        deadlineDate!.compareTo(startDate!) < 0) {
      throw const ValidationException(
        'Project deadline cannot precede start date.',
        field: 'project.deadlineDate',
      );
    }
  }

  final String id;
  final String title;
  final String description;
  final String notes;
  final String? goalId;
  final String? categoryId;
  final TaskPriority priority;
  final ProjectStatus status;
  final LocalDate? startDate;
  final LocalDate? deadlineDate;
  final DateTime? completedAtUtc;
  final int? plannedEffortMinutes;
  final int? actualEffortMinutes;
  final LifecycleMetadata lifecycle;

  Project copyWith({
    String? title,
    String? description,
    String? notes,
    String? goalId,
    bool clearGoalId = false,
    String? categoryId,
    bool clearCategoryId = false,
    TaskPriority? priority,
    ProjectStatus? status,
    LocalDate? startDate,
    bool clearStartDate = false,
    LocalDate? deadlineDate,
    bool clearDeadlineDate = false,
    DateTime? completedAtUtc,
    bool clearCompletedAt = false,
    int? plannedEffortMinutes,
    bool clearPlannedEffort = false,
    int? actualEffortMinutes,
    bool clearActualEffort = false,
    LifecycleMetadata? lifecycle,
  }) {
    return Project(
      id: id,
      title: title ?? this.title,
      description: description ?? this.description,
      notes: notes ?? this.notes,
      goalId: clearGoalId ? null : (goalId ?? this.goalId),
      categoryId: clearCategoryId ? null : (categoryId ?? this.categoryId),
      priority: priority ?? this.priority,
      status: status ?? this.status,
      startDate: clearStartDate ? null : (startDate ?? this.startDate),
      deadlineDate: clearDeadlineDate
          ? null
          : (deadlineDate ?? this.deadlineDate),
      completedAtUtc: clearCompletedAt
          ? null
          : (completedAtUtc ?? this.completedAtUtc),
      plannedEffortMinutes: clearPlannedEffort
          ? null
          : (plannedEffortMinutes ?? this.plannedEffortMinutes),
      actualEffortMinutes: clearActualEffort
          ? null
          : (actualEffortMinutes ?? this.actualEffortMinutes),
      lifecycle: lifecycle ?? this.lifecycle,
    );
  }
}

/// Task or subtask belonging optionally to a [Project], parent [TaskItem], [Goal], Activity, or LearningItem.
final class TaskItem {
  TaskItem({
    required this.id,
    required String title,
    required this.status,
    required this.priority,
    required this.lifecycle,
    this.projectId,
    this.parentTaskId,
    this.description = '',
    this.notes = '',
    this.categoryId,
    this.scheduledDate,
    this.startDate,
    this.deadlineUtc,
    this.recurrenceRuleId,
    this.linkedGoalId,
    this.linkedActivityId,
    this.linkedLearningItemId,
    this.plannedEffortMinutes,
    this.actualEffortMinutes,
    this.completedAtUtc,
    this.sortOrder = 0,
  }) : title = InputValidators.requireNonEmpty(title, field: 'task.title') {
    InputValidators.requireUuid(id, field: 'task.id');
    if (projectId != null) {
      InputValidators.requireUuid(projectId!, field: 'task.projectId');
    }
    if (parentTaskId != null) {
      InputValidators.requireUuid(parentTaskId!, field: 'task.parentTaskId');
    }
    if (parentTaskId == id) {
      throw const CycleDetectedException('Task cannot be its own subtask.');
    }
    if (categoryId != null) {
      InputValidators.requireUuid(categoryId!, field: 'task.categoryId');
    }
    if (recurrenceRuleId != null) {
      InputValidators.requireUuid(
        recurrenceRuleId!,
        field: 'task.recurrenceRuleId',
      );
    }
    if (linkedGoalId != null) {
      InputValidators.requireUuid(linkedGoalId!, field: 'task.linkedGoalId');
    }
    if (linkedActivityId != null) {
      InputValidators.requireUuid(
        linkedActivityId!,
        field: 'task.linkedActivityId',
      );
    }
    if (linkedLearningItemId != null) {
      InputValidators.requireUuid(
        linkedLearningItemId!,
        field: 'task.linkedLearningItemId',
      );
    }
    if (plannedEffortMinutes != null && plannedEffortMinutes! < 0) {
      throw const ValidationException('plannedEffortMinutes cannot be < 0.');
    }
    if (actualEffortMinutes != null && actualEffortMinutes! < 0) {
      throw const ValidationException('actualEffortMinutes cannot be < 0.');
    }
  }

  final String id;
  final String? projectId;
  final String? parentTaskId;
  final String title;
  final String description;
  final String notes;
  final String? categoryId;
  final TaskStatus status;
  final TaskPriority priority;
  final LocalDate? scheduledDate;
  final LocalDate? startDate;
  final DateTime? deadlineUtc;
  final String? recurrenceRuleId;
  final String? linkedGoalId;
  final String? linkedActivityId;
  final String? linkedLearningItemId;
  final int? plannedEffortMinutes;
  final int? actualEffortMinutes;
  final DateTime? completedAtUtc;
  final int sortOrder;
  final LifecycleMetadata lifecycle;

  bool get isCompleted => status == TaskStatus.completed;

  bool isOverdueAt(DateTime nowUtc) {
    if (status == TaskStatus.completed ||
        status == TaskStatus.cancelled ||
        lifecycle.deletedAtUtc != null ||
        lifecycle.archivedAtUtc != null) {
      return false;
    }
    if (deadlineUtc != null) {
      return deadlineUtc!.isBefore(nowUtc);
    }
    return false;
  }

  TaskItem copyWith({
    String? projectId,
    bool clearProjectId = false,
    String? parentTaskId,
    bool clearParentTaskId = false,
    String? title,
    String? description,
    String? notes,
    String? categoryId,
    bool clearCategoryId = false,
    TaskStatus? status,
    TaskPriority? priority,
    LocalDate? scheduledDate,
    bool clearScheduledDate = false,
    LocalDate? startDate,
    bool clearStartDate = false,
    DateTime? deadlineUtc,
    bool clearDeadlineUtc = false,
    String? recurrenceRuleId,
    bool clearRecurrenceRuleId = false,
    String? linkedGoalId,
    bool clearLinkedGoalId = false,
    String? linkedActivityId,
    bool clearLinkedActivityId = false,
    String? linkedLearningItemId,
    bool clearLinkedLearningItemId = false,
    int? plannedEffortMinutes,
    bool clearPlannedEffort = false,
    int? actualEffortMinutes,
    bool clearActualEffort = false,
    DateTime? completedAtUtc,
    bool clearCompletedAt = false,
    int? sortOrder,
    LifecycleMetadata? lifecycle,
  }) {
    return TaskItem(
      id: id,
      projectId: clearProjectId ? null : (projectId ?? this.projectId),
      parentTaskId: clearParentTaskId
          ? null
          : (parentTaskId ?? this.parentTaskId),
      title: title ?? this.title,
      description: description ?? this.description,
      notes: notes ?? this.notes,
      categoryId: clearCategoryId ? null : (categoryId ?? this.categoryId),
      status: status ?? this.status,
      priority: priority ?? this.priority,
      scheduledDate: clearScheduledDate
          ? null
          : (scheduledDate ?? this.scheduledDate),
      startDate: clearStartDate ? null : (startDate ?? this.startDate),
      deadlineUtc: clearDeadlineUtc ? null : (deadlineUtc ?? this.deadlineUtc),
      recurrenceRuleId: clearRecurrenceRuleId
          ? null
          : (recurrenceRuleId ?? this.recurrenceRuleId),
      linkedGoalId: clearLinkedGoalId
          ? null
          : (linkedGoalId ?? this.linkedGoalId),
      linkedActivityId: clearLinkedActivityId
          ? null
          : (linkedActivityId ?? this.linkedActivityId),
      linkedLearningItemId: clearLinkedLearningItemId
          ? null
          : (linkedLearningItemId ?? this.linkedLearningItemId),
      plannedEffortMinutes: clearPlannedEffort
          ? null
          : (plannedEffortMinutes ?? this.plannedEffortMinutes),
      actualEffortMinutes: clearActualEffort
          ? null
          : (actualEffortMinutes ?? this.actualEffortMinutes),
      completedAtUtc: clearCompletedAt
          ? null
          : (completedAtUtc ?? this.completedAtUtc),
      sortOrder: sortOrder ?? this.sortOrder,
      lifecycle: lifecycle ?? this.lifecycle,
    );
  }
}

/// Cycle-free dependency: [taskId] depends on [dependsOnTaskId].
final class TaskDependency {
  TaskDependency({
    required this.id,
    required this.taskId,
    required this.dependsOnTaskId,
    required this.createdAtUtc,
  }) {
    InputValidators.requireUuid(id, field: 'taskDependency.id');
    InputValidators.requireUuid(taskId, field: 'taskId');
    InputValidators.requireUuid(dependsOnTaskId, field: 'dependsOnTaskId');
    if (taskId == dependsOnTaskId) {
      throw const CycleDetectedException('Task cannot depend on itself.');
    }
  }

  final String id;
  final String taskId;
  final String dependsOnTaskId;
  final DateTime createdAtUtc;
}

/// Immutable completion history snapshot for a [TaskItem].
final class TaskCompletionEvent {
  TaskCompletionEvent({
    required this.id,
    required this.taskId,
    required this.completedAtUtc,
    required String titleSnapshot,
    this.actualEffortMinutes,
    this.notesSnapshot = '',
  }) : titleSnapshot = InputValidators.requireNonEmpty(
         titleSnapshot,
         field: 'taskCompletionEvent.titleSnapshot',
       ) {
    InputValidators.requireUuid(id, field: 'taskCompletionEvent.id');
    InputValidators.requireUuid(taskId, field: 'taskCompletionEvent.taskId');
  }

  final String id;
  final String taskId;
  final DateTime completedAtUtc;
  final String titleSnapshot;
  final int? actualEffortMinutes;
  final String notesSnapshot;
}

/// Audited correction record modifying a [TaskItem]'s status or logged effort.
final class TaskCorrection {
  TaskCorrection({
    required this.id,
    required this.taskId,
    required this.previousStatus,
    required this.correctedStatus,
    required String reason,
    required this.correctedAtUtc,
    this.previousActualMinutes,
    this.correctedActualMinutes,
  }) : reason = InputValidators.requireNonEmpty(
         reason,
         field: 'taskCorrection.reason',
       ) {
    InputValidators.requireUuid(id, field: 'taskCorrection.id');
    InputValidators.requireUuid(taskId, field: 'taskCorrection.taskId');
  }

  final String id;
  final String taskId;
  final TaskStatus previousStatus;
  final TaskStatus correctedStatus;
  final int? previousActualMinutes;
  final int? correctedActualMinutes;
  final String reason;
  final DateTime correctedAtUtc;
}
