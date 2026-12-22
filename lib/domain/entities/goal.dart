import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/core/validation/input_validators.dart';

enum GoalHorizon { shortTerm, longTerm }

enum GoalPriority { low, medium, high, urgent }

enum GoalStatus { notStarted, active, paused, completed, archived, cancelled }

enum GoalProgressBasis {
  milestones,
  linkedTasks,
  numericTarget,
  manualValue,
  qualitative,
}

enum GoalEvidenceKind {
  progressLog,
  projectLink,
  taskLink,
  activityLink,
  learningLink,
  resourceLink,
  completionRecord,
}

enum PlanningResourceType { link, attachment, document, note }

/// Long-term or short-term goal with explainable calculated vs manual progress.
final class Goal {
  Goal({
    required this.id,
    required String title,
    required this.horizon,
    required this.progressBasis,
    required this.lifecycle,
    this.description = '',
    this.notes = '',
    this.categoryId,
    this.priority = GoalPriority.medium,
    this.status = GoalStatus.active,
    this.startDate,
    this.targetDate,
    this.completedAtUtc,
    this.manualProgressPercent,
    this.targetNumericValue,
    this.currentNumericValue,
    this.measurementUnit,
    this.isTemplate = false,
  }) : title = InputValidators.requireNonEmpty(title, field: 'goal.title') {
    InputValidators.requireUuid(id, field: 'goal.id');
    if (categoryId != null) {
      InputValidators.requireUuid(categoryId!, field: 'goal.categoryId');
    }
    if (manualProgressPercent != null &&
        (manualProgressPercent! < 0 || manualProgressPercent! > 100)) {
      throw const ValidationException(
        'manualProgressPercent must be between 0 and 100.',
        field: 'manualProgressPercent',
      );
    }
    if (targetNumericValue != null && targetNumericValue! <= 0) {
      throw const ValidationException(
        'targetNumericValue must be greater than 0.',
        field: 'targetNumericValue',
      );
    }
    if (currentNumericValue != null && currentNumericValue! < 0) {
      throw const ValidationException(
        'currentNumericValue cannot be negative.',
        field: 'currentNumericValue',
      );
    }
    if (startDate != null &&
        targetDate != null &&
        targetDate!.compareTo(startDate!) < 0) {
      throw const ValidationException(
        'Target date cannot be earlier than start date.',
        field: 'goal.targetDate',
      );
    }
  }

  final String id;
  final String title;
  final String description;
  final String notes;
  final String? categoryId;
  final GoalHorizon horizon;
  final GoalPriority priority;
  final GoalStatus status;
  final GoalProgressBasis progressBasis;
  final LocalDate? startDate;
  final LocalDate? targetDate;
  final DateTime? completedAtUtc;
  final double? manualProgressPercent;
  final double? targetNumericValue;
  final double? currentNumericValue;
  final String? measurementUnit;
  final bool isTemplate;
  final LifecycleMetadata lifecycle;

  bool get isManualBasis => progressBasis == GoalProgressBasis.manualValue;

  bool isOverdueOn(LocalDate today) {
    if (status == GoalStatus.completed ||
        status == GoalStatus.archived ||
        status == GoalStatus.cancelled ||
        isTemplate ||
        lifecycle.deletedAtUtc != null ||
        lifecycle.archivedAtUtc != null) {
      return false;
    }
    return targetDate != null && targetDate!.compareTo(today) < 0;
  }

  /// Computes explainable progress percentage cleanly separating calculated vs manual.
  ({double percent, String explanation, bool isManual}) evaluateProgress(
    List<Milestone> milestones, {
    int linkedTasksTotal = 0,
    int linkedTasksCompleted = 0,
  }) {
    switch (progressBasis) {
      case GoalProgressBasis.milestones:
        final activeMilestones = milestones
            .where((m) => m.lifecycle.deletedAtUtc == null)
            .toList();
        if (activeMilestones.isEmpty) {
          return (
            percent: 0,
            explanation: '0% (0 of 0 milestones completed — insufficient evidence, calculated)',
            isManual: false,
          );
        }
        final done = activeMilestones.where((m) => m.isCompleted).length;
        final pct = (done / activeMilestones.length) * 100.0;
        return (
          percent: pct,
          explanation:
              '${pct.toStringAsFixed(1)}% ($done of ${activeMilestones.length} milestones completed — calculated)',
          isManual: false,
        );
      case GoalProgressBasis.linkedTasks:
        if (linkedTasksTotal <= 0) {
          return (
            percent: 0,
            explanation:
                '0% (0 of 0 unique linked tasks completed — calculated)',
            isManual: false,
          );
        }
        final pct = (linkedTasksCompleted / linkedTasksTotal) * 100.0;
        return (
          percent: pct,
          explanation:
              '${pct.toStringAsFixed(1)}% ($linkedTasksCompleted of $linkedTasksTotal unique linked tasks completed — calculated)',
          isManual: false,
        );
      case GoalProgressBasis.numericTarget:
        if (targetNumericValue == null || targetNumericValue! <= 0) {
          return (
            percent: 0,
            explanation: '0% (no numeric target configured)',
            isManual: false,
          );
        }
        final cur = currentNumericValue ?? 0;
        final pct = (cur / targetNumericValue!).clamp(0.0, 1.0) * 100.0;
        final unitSuffix =
            measurementUnit != null && measurementUnit!.trim().isNotEmpty
            ? ' ${measurementUnit!.trim()}'
            : '';
        return (
          percent: pct,
          explanation:
              '${pct.toStringAsFixed(1)}% (${cur.toStringAsFixed(1)} of ${targetNumericValue!.toStringAsFixed(1)}$unitSuffix — calculated)',
          isManual: false,
        );
      case GoalProgressBasis.manualValue:
        final val = manualProgressPercent ?? 0;
        return (
          percent: val,
          explanation:
              '${val.toStringAsFixed(1)}% (explicit user value — manual)',
          isManual: true,
        );
      case GoalProgressBasis.qualitative:
        return (
          percent: status == GoalStatus.completed ? 100.0 : 0.0,
          explanation: status == GoalStatus.completed
              ? 'Qualitative goal marked completed'
              : 'Qualitative goal (numeric percentage not applicable)',
          isManual: false,
        );
    }
  }

  Goal copyWith({
    String? title,
    String? description,
    String? notes,
    String? categoryId,
    bool clearCategory = false,
    GoalHorizon? horizon,
    GoalPriority? priority,
    GoalStatus? status,
    GoalProgressBasis? progressBasis,
    LocalDate? startDate,
    bool clearStartDate = false,
    LocalDate? targetDate,
    bool clearTargetDate = false,
    DateTime? completedAtUtc,
    bool clearCompletedAt = false,
    double? manualProgressPercent,
    bool clearManualProgress = false,
    double? targetNumericValue,
    bool clearTargetNumeric = false,
    double? currentNumericValue,
    bool clearCurrentNumeric = false,
    String? measurementUnit,
    bool clearMeasurementUnit = false,
    bool? isTemplate,
    LifecycleMetadata? lifecycle,
  }) {
    return Goal(
      id: id,
      title: title ?? this.title,
      description: description ?? this.description,
      notes: notes ?? this.notes,
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      horizon: horizon ?? this.horizon,
      priority: priority ?? this.priority,
      status: status ?? this.status,
      progressBasis: progressBasis ?? this.progressBasis,
      startDate: clearStartDate ? null : (startDate ?? this.startDate),
      targetDate: clearTargetDate ? null : (targetDate ?? this.targetDate),
      completedAtUtc: clearCompletedAt
          ? null
          : (completedAtUtc ?? this.completedAtUtc),
      manualProgressPercent: clearManualProgress
          ? null
          : (manualProgressPercent ?? this.manualProgressPercent),
      targetNumericValue: clearTargetNumeric
          ? null
          : (targetNumericValue ?? this.targetNumericValue),
      currentNumericValue: clearCurrentNumeric
          ? null
          : (currentNumericValue ?? this.currentNumericValue),
      measurementUnit: clearMeasurementUnit
          ? null
          : (measurementUnit ?? this.measurementUnit),
      isTemplate: isTemplate ?? this.isTemplate,
      lifecycle: lifecycle ?? this.lifecycle,
    );
  }
}

/// Ordered milestone contributing evidence toward a [Goal] or standalone [Project].
final class Milestone {
  Milestone({
    required this.id,
    required String title,
    required this.sortOrder,
    required this.lifecycle,
    this.goalId,
    this.projectId,
    this.description = '',
    this.notes = '',
    this.targetDate,
    this.completedAtUtc,
  }) : title = InputValidators.requireNonEmpty(
         title,
         field: 'milestone.title',
       ) {
    InputValidators.requireUuid(id, field: 'milestone.id');
    if (goalId == null && projectId == null) {
      throw const ValidationException(
        'Milestone must belong to a Goal or Project.',
        field: 'milestone.parent',
      );
    }
    if (goalId != null) {
      InputValidators.requireUuid(goalId!, field: 'milestone.goalId');
    }
    if (projectId != null) {
      InputValidators.requireUuid(projectId!, field: 'milestone.projectId');
    }
  }

  final String id;
  final String? goalId;
  final String? projectId;
  final String title;
  final String description;
  final String notes;
  final int sortOrder;
  final LocalDate? targetDate;
  final DateTime? completedAtUtc;
  final LifecycleMetadata lifecycle;

  bool get isCompleted => completedAtUtc != null;

  Milestone copyWith({
    String? goalId,
    String? projectId,
    String? title,
    String? description,
    String? notes,
    int? sortOrder,
    LocalDate? targetDate,
    bool clearTargetDate = false,
    DateTime? completedAtUtc,
    bool clearCompletedAt = false,
    LifecycleMetadata? lifecycle,
  }) {
    return Milestone(
      id: id,
      goalId: goalId ?? this.goalId,
      projectId: projectId ?? this.projectId,
      title: title ?? this.title,
      description: description ?? this.description,
      notes: notes ?? this.notes,
      sortOrder: sortOrder ?? this.sortOrder,
      targetDate: clearTargetDate ? null : (targetDate ?? this.targetDate),
      completedAtUtc: clearCompletedAt
          ? null
          : (completedAtUtc ?? this.completedAtUtc),
      lifecycle: lifecycle ?? this.lifecycle,
    );
  }
}

/// Immutable progress evidence entry & cross-module link record for a [Goal].
final class GoalEvidenceRecord {
  GoalEvidenceRecord({
    required this.id,
    required this.goalId,
    required this.evidenceKind,
    required String title,
    required this.recordedAtUtc,
    this.projectId,
    this.taskId,
    this.activityId,
    this.learningItemId,
    this.numericDelta,
    this.progressPercentSnapshot,
    this.notes = '',
  }) : title = InputValidators.requireNonEmpty(
         title,
         field: 'goalEvidence.title',
       ) {
    InputValidators.requireUuid(id, field: 'goalEvidence.id');
    InputValidators.requireUuid(goalId, field: 'goalEvidence.goalId');
    if (projectId != null) {
      InputValidators.requireUuid(projectId!, field: 'goalEvidence.projectId');
    }
    if (taskId != null) {
      InputValidators.requireUuid(taskId!, field: 'goalEvidence.taskId');
    }
    if (activityId != null) {
      InputValidators.requireUuid(
        activityId!,
        field: 'goalEvidence.activityId',
      );
    }
    if (learningItemId != null) {
      InputValidators.requireUuid(
        learningItemId!,
        field: 'goalEvidence.learningItemId',
      );
    }
    if (progressPercentSnapshot != null &&
        (progressPercentSnapshot! < 0 || progressPercentSnapshot! > 100)) {
      throw const ValidationException(
        'progressPercentSnapshot must be between 0 and 100.',
        field: 'progressPercentSnapshot',
      );
    }
  }

  final String id;
  final String goalId;
  final GoalEvidenceKind evidenceKind;
  final String title;
  final String? projectId;
  final String? taskId;
  final String? activityId;
  final String? learningItemId;
  final double? numericDelta;
  final double? progressPercentSnapshot;
  final String notes;
  final DateTime recordedAtUtc;
}

/// Validated resource reference (link or local path) attached to a Goal, Project, or Task.
final class PlanningResource {
  PlanningResource({
    required this.id,
    required String title,
    required this.resourceType,
    required String urlOrPath,
    required this.createdAtUtc,
    this.goalId,
    this.projectId,
    this.taskId,
    this.notes = '',
  }) : title = InputValidators.requireNonEmpty(
         title,
         field: 'planningResource.title',
       ),
       urlOrPath = InputValidators.validateResourceLocation(
         urlOrPath,
         requireHttpUrl: resourceType == PlanningResourceType.link,
         field: 'planningResource.urlOrPath',
       ) {
    InputValidators.requireUuid(id, field: 'planningResource.id');
    if (goalId == null && projectId == null && taskId == null) {
      throw const ValidationException(
        'PlanningResource must belong to a Goal, Project, or Task.',
        field: 'planningResource.parent',
      );
    }
    if (goalId != null) {
      InputValidators.requireUuid(goalId!, field: 'planningResource.goalId');
    }
    if (projectId != null) {
      InputValidators.requireUuid(
        projectId!,
        field: 'planningResource.projectId',
      );
    }
    if (taskId != null) {
      InputValidators.requireUuid(taskId!, field: 'planningResource.taskId');
    }
  }

  final String id;
  final String? goalId;
  final String? projectId;
  final String? taskId;
  final String title;
  final PlanningResourceType resourceType;
  final String urlOrPath;
  final String notes;
  final DateTime createdAtUtc;
}
