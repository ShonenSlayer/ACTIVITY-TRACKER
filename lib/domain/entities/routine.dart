import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/validation/input_validators.dart';

enum RoutineStepKind {
  activity,
  learning,
  task,
  focus,
  breakStep,
  preparation,
  review,
  custom,
}

enum RoutineRunStatus { active, paused, needsRecovery, completed, cancelled }

enum RoutineStepRunStatus { pending, inProgress, paused, completed, skipped }

/// Ordered reusable step definition inside a [RoutineTemplate].
/// References canonical Activity / Learning / Task / FocusPreset IDs without duplicating them.
final class RoutineStep {
  RoutineStep({
    required this.id,
    required this.routineTemplateId,
    required this.sortOrder,
    required String title,
    required this.stepKind,
    this.description = '',
    this.estimatedMinutes = 10,
    this.isOptional = false,
    this.activityId,
    this.learningItemId,
    this.taskId,
    this.focusPresetId,
  }) : title = InputValidators.requireNonEmpty(
         title,
         field: 'routineStep.title',
       ) {
    InputValidators.requireUuid(id, field: 'routineStep.id');
    InputValidators.requireUuid(
      routineTemplateId,
      field: 'routineStep.routineTemplateId',
    );
    if (sortOrder < 0) {
      throw const ValidationException(
        'Routine step order cannot be negative.',
        field: 'routineStep.sortOrder',
      );
    }
    if (estimatedMinutes < 0) {
      throw const ValidationException(
        'Estimated minutes cannot be negative.',
        field: 'routineStep.estimatedMinutes',
      );
    }
  }

  final String id;
  final String routineTemplateId;
  final int sortOrder;
  final String title;
  final String description;
  final RoutineStepKind stepKind;
  final int estimatedMinutes;
  final bool isOptional;
  final String? activityId;
  final String? learningItemId;
  final String? taskId;
  final String? focusPresetId;

  RoutineStep copyWith({
    int? sortOrder,
    String? title,
    String? description,
    RoutineStepKind? stepKind,
    int? estimatedMinutes,
    bool? isOptional,
    String? activityId,
    bool clearActivityId = false,
    String? learningItemId,
    bool clearLearningItemId = false,
    String? taskId,
    bool clearTaskId = false,
    String? focusPresetId,
    bool clearFocusPresetId = false,
  }) {
    return RoutineStep(
      id: id,
      routineTemplateId: routineTemplateId,
      sortOrder: sortOrder ?? this.sortOrder,
      title: title ?? this.title,
      description: description ?? this.description,
      stepKind: stepKind ?? this.stepKind,
      estimatedMinutes: estimatedMinutes ?? this.estimatedMinutes,
      isOptional: isOptional ?? this.isOptional,
      activityId: clearActivityId ? null : (activityId ?? this.activityId),
      learningItemId: clearLearningItemId
          ? null
          : (learningItemId ?? this.learningItemId),
      taskId: clearTaskId ? null : (taskId ?? this.taskId),
      focusPresetId: clearFocusPresetId
          ? null
          : (focusPresetId ?? this.focusPresetId),
    );
  }
}

/// Reusable routine definition with ordered steps and optional calendar schedule.
final class RoutineTemplate {
  RoutineTemplate({
    required this.id,
    required String title,
    required this.steps,
    required this.lifecycle,
    this.description = '',
    this.notes = '',
    this.categoryId,
    this.recurrenceRuleId,
    this.ianaTimezone = 'UTC',
    this.isTemplate = false,
  }) : title = InputValidators.requireNonEmpty(title, field: 'routine.title') {
    InputValidators.requireUuid(id, field: 'routine.id');
  }

  final String id;
  final String title;
  final String description;
  final String notes;
  final String? categoryId;
  final String? recurrenceRuleId;
  final String ianaTimezone;
  final bool isTemplate;
  final List<RoutineStep> steps;
  final LifecycleMetadata lifecycle;

  int get totalEstimatedMinutes =>
      steps.fold<int>(0, (sum, s) => sum + s.estimatedMinutes);

  RoutineTemplate reorderSteps(
    int oldIndex,
    int newIndex, {
    required DateTime nowUtc,
  }) {
    if (oldIndex < 0 ||
        oldIndex >= steps.length ||
        newIndex < 0 ||
        newIndex >= steps.length) {
      throw const ValidationException('Invalid step index for reordering.');
    }
    final list = List<RoutineStep>.of(steps);
    final moved = list.removeAt(oldIndex);
    list.insert(newIndex, moved);
    final normalized = [
      for (var i = 0; i < list.length; i++) list[i].copyWith(sortOrder: i),
    ];
    return copyWith(steps: normalized, lifecycle: lifecycle.touch(nowUtc));
  }

  RoutineTemplate duplicate({
    required IdGenerator ids,
    required DateTime nowUtc,
    String? overrideTitle,
    bool asTemplate = false,
  }) {
    final newId = ids.nextId();
    final utc = nowUtc.toUtc();
    return RoutineTemplate(
      id: newId,
      title: overrideTitle ?? '$title (Copy)',
      description: description,
      notes: notes,
      categoryId: categoryId,
      ianaTimezone: ianaTimezone,
      isTemplate: asTemplate,
      lifecycle: LifecycleMetadata.created(utc),
      steps: [
        for (var i = 0; i < steps.length; i++)
          RoutineStep(
            id: ids.nextId(),
            routineTemplateId: newId,
            sortOrder: i,
            title: steps[i].title,
            description: steps[i].description,
            stepKind: steps[i].stepKind,
            estimatedMinutes: steps[i].estimatedMinutes,
            isOptional: steps[i].isOptional,
            activityId: steps[i].activityId,
            learningItemId: steps[i].learningItemId,
            taskId: steps[i].taskId,
            focusPresetId: steps[i].focusPresetId,
          ),
      ],
    );
  }

  RoutineTemplate copyWith({
    String? title,
    String? description,
    String? notes,
    String? categoryId,
    bool clearCategory = false,
    String? recurrenceRuleId,
    bool clearRecurrence = false,
    String? ianaTimezone,
    bool? isTemplate,
    List<RoutineStep>? steps,
    LifecycleMetadata? lifecycle,
  }) {
    return RoutineTemplate(
      id: id,
      title: title ?? this.title,
      description: description ?? this.description,
      notes: notes ?? this.notes,
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      recurrenceRuleId: clearRecurrence
          ? null
          : (recurrenceRuleId ?? this.recurrenceRuleId),
      ianaTimezone: ianaTimezone ?? this.ianaTimezone,
      isTemplate: isTemplate ?? this.isTemplate,
      steps: steps ?? this.steps,
      lifecycle: lifecycle ?? this.lifecycle,
    );
  }
}

/// Immutable per-step execution snapshot belonging to a [RoutineRun].
/// Completing or skipping a step NEVER automatically marks linked tasks/activities completed.
final class RoutineStepRun {
  RoutineStepRun({
    required this.id,
    required this.routineRunId,
    required this.stepOrder,
    required String titleSnapshot,
    required this.stepKind,
    required this.estimatedMinutes,
    required this.isOptional,
    required this.status,
    this.sourceStepId,
    this.activityId,
    this.learningItemId,
    this.taskId,
    this.linkedFocusSessionId,
    this.accumulatedActiveSeconds = 0,
    this.lastResumedAtUtc,
    this.completedAtUtc,
    this.notes = '',
  }) : titleSnapshot = InputValidators.requireNonEmpty(
         titleSnapshot,
         field: 'routineStepRun.titleSnapshot',
       ) {
    InputValidators.requireUuid(id, field: 'routineStepRun.id');
    InputValidators.requireUuid(
      routineRunId,
      field: 'routineStepRun.routineRunId',
    );
    if (accumulatedActiveSeconds < 0) {
      throw const ValidationException(
        'Accumulated seconds cannot be negative.',
      );
    }
  }

  final String id;
  final String routineRunId;
  final String? sourceStepId;
  final int stepOrder;
  final String titleSnapshot;
  final RoutineStepKind stepKind;
  final int estimatedMinutes;
  final bool isOptional;
  final String? activityId;
  final String? learningItemId;
  final String? taskId;
  final String? linkedFocusSessionId;
  final RoutineStepRunStatus status;
  final int accumulatedActiveSeconds;
  final DateTime? lastResumedAtUtc;
  final DateTime? completedAtUtc;
  final String notes;

  /// Explicitly documents that finishing a routine step never auto-completes linked domain work.
  bool get autoCompletesLinkedWork => false;

  Duration trackedDurationAt(DateTime nowUtc) {
    var total = Duration(seconds: accumulatedActiveSeconds);
    if (status == RoutineStepRunStatus.inProgress && lastResumedAtUtc != null) {
      final delta = nowUtc.toUtc().difference(lastResumedAtUtc!);
      if (!delta.isNegative) {
        total += delta;
      }
    }
    return total;
  }

  RoutineStepRun freezeAt(DateTime endUtc, {RoutineStepRunStatus? nextStatus}) {
    var accumulated = accumulatedActiveSeconds;
    if (status == RoutineStepRunStatus.inProgress && lastResumedAtUtc != null) {
      final delta = endUtc.toUtc().difference(lastResumedAtUtc!).inSeconds;
      if (delta > 0) {
        accumulated += delta;
      }
    }
    return copyWith(
      status: nextStatus ?? status,
      accumulatedActiveSeconds: accumulated,
      clearLastResumed: true,
    );
  }

  RoutineStepRun copyWith({
    int? stepOrder,
    String? linkedFocusSessionId,
    RoutineStepRunStatus? status,
    int? accumulatedActiveSeconds,
    DateTime? lastResumedAtUtc,
    bool clearLastResumed = false,
    DateTime? completedAtUtc,
    String? notes,
  }) {
    return RoutineStepRun(
      id: id,
      routineRunId: routineRunId,
      sourceStepId: sourceStepId,
      stepOrder: stepOrder ?? this.stepOrder,
      titleSnapshot: titleSnapshot,
      stepKind: stepKind,
      estimatedMinutes: estimatedMinutes,
      isOptional: isOptional,
      activityId: activityId,
      learningItemId: learningItemId,
      taskId: taskId,
      linkedFocusSessionId: linkedFocusSessionId ?? this.linkedFocusSessionId,
      status: status ?? this.status,
      accumulatedActiveSeconds:
          accumulatedActiveSeconds ?? this.accumulatedActiveSeconds,
      lastResumedAtUtc: clearLastResumed
          ? null
          : (lastResumedAtUtc ?? this.lastResumedAtUtc),
      completedAtUtc: completedAtUtc ?? this.completedAtUtc,
      notes: notes ?? this.notes,
    );
  }
}

/// Historical & recoverable execution record of a [RoutineTemplate].
/// Editing or deleting the template NEVER alters recorded [RoutineRun] snapshots.
final class RoutineRun {
  RoutineRun({
    required this.id,
    required String titleSnapshot,
    required this.status,
    required this.startedAtUtc,
    required this.steps,
    required this.lifecycle,
    this.routineTemplateId,
    this.endedAtUtc,
    this.lastHeartbeatUtc,
    this.currentStepIndex = 0,
    this.notes = '',
  }) : titleSnapshot = InputValidators.requireNonEmpty(
         titleSnapshot,
         field: 'routineRun.titleSnapshot',
       ) {
    InputValidators.requireUuid(id, field: 'routineRun.id');
  }

  final String id;
  final String? routineTemplateId;
  final String titleSnapshot;
  final RoutineRunStatus status;
  final DateTime startedAtUtc;
  final DateTime? endedAtUtc;
  final DateTime? lastHeartbeatUtc;
  final int currentStepIndex;
  final String notes;
  final List<RoutineStepRun> steps;
  final LifecycleMetadata lifecycle;

  int get completedStepsCount =>
      steps.where((s) => s.status == RoutineStepRunStatus.completed).length;

  int get skippedStepsCount =>
      steps.where((s) => s.status == RoutineStepRunStatus.skipped).length;

  int get totalTrackedSeconds =>
      steps.fold<int>(0, (sum, s) => sum + s.accumulatedActiveSeconds);

  static RoutineRun startFromTemplate({
    required RoutineTemplate template,
    required IdGenerator ids,
    required DateTime nowUtc,
    required bool hasAnotherActiveRun,
    bool allowSimultaneous = false,
  }) {
    if (hasAnotherActiveRun && !allowSimultaneous) {
      throw const DuplicateActiveSessionException(
        'Another active routine run is already in progress.',
      );
    }
    if (template.steps.isEmpty) {
      throw const ValidationException(
        'Routine must have at least one step before starting a run.',
        field: 'routine.steps',
      );
    }
    final utc = nowUtc.toUtc();
    final runId = ids.nextId();
    final ordered = List<RoutineStep>.of(template.steps)
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

    final stepRuns = [
      for (var i = 0; i < ordered.length; i++)
        RoutineStepRun(
          id: ids.nextId(),
          routineRunId: runId,
          sourceStepId: ordered[i].id,
          stepOrder: i,
          titleSnapshot: ordered[i].title,
          stepKind: ordered[i].stepKind,
          estimatedMinutes: ordered[i].estimatedMinutes,
          isOptional: ordered[i].isOptional,
          activityId: ordered[i].activityId,
          learningItemId: ordered[i].learningItemId,
          taskId: ordered[i].taskId,
          status: i == 0
              ? RoutineStepRunStatus.inProgress
              : RoutineStepRunStatus.pending,
          lastResumedAtUtc: i == 0 ? utc : null,
        ),
    ];

    return RoutineRun(
      id: runId,
      routineTemplateId: template.id,
      titleSnapshot: template.title,
      status: RoutineRunStatus.active,
      startedAtUtc: utc,
      lastHeartbeatUtc: utc,
      currentStepIndex: 0,
      steps: stepRuns,
      lifecycle: LifecycleMetadata.created(utc),
    );
  }

  RoutineRun recordHeartbeat(DateTime nowUtc) {
    if (status != RoutineRunStatus.active) return this;
    final utc = nowUtc.toUtc();
    return copyWith(lastHeartbeatUtc: utc, lifecycle: lifecycle.touch(utc));
  }

  RoutineRun pauseRun(DateTime nowUtc) {
    if (status != RoutineRunStatus.active) {
      throw InvalidStateTransitionException(
        'Cannot pause routine run from $status.',
      );
    }
    final utc = nowUtc.toUtc();
    final updated = [
      for (final s in steps)
        s.status == RoutineStepRunStatus.inProgress
            ? s.freezeAt(utc, nextStatus: RoutineStepRunStatus.paused)
            : s,
    ];
    return copyWith(
      status: RoutineRunStatus.paused,
      lastHeartbeatUtc: utc,
      steps: updated,
      lifecycle: lifecycle.touch(utc),
    );
  }

  RoutineRun resumeRun(DateTime nowUtc) {
    if (status != RoutineRunStatus.paused &&
        status != RoutineRunStatus.needsRecovery) {
      throw InvalidStateTransitionException(
        'Cannot resume routine run from $status.',
      );
    }
    final utc = nowUtc.toUtc();
    var targetIdx = steps.indexWhere(
      (s) =>
          s.status == RoutineStepRunStatus.paused ||
          s.status == RoutineStepRunStatus.pending,
    );
    if (targetIdx < 0) {
      targetIdx = 0;
    }
    final updated = [
      for (var i = 0; i < steps.length; i++)
        i == targetIdx &&
                steps[i].status != RoutineStepRunStatus.completed &&
                steps[i].status != RoutineStepRunStatus.skipped
            ? steps[i].copyWith(
                status: RoutineStepRunStatus.inProgress,
                lastResumedAtUtc: utc,
              )
            : steps[i],
    ];
    return copyWith(
      status: RoutineRunStatus.active,
      lastHeartbeatUtc: utc,
      currentStepIndex: targetIdx,
      steps: updated,
      lifecycle: lifecycle.touch(utc),
    );
  }

  RoutineRun recoverAfterInterruption(DateTime recoveryNowUtc) {
    if (status != RoutineRunStatus.active) return this;
    final utc = recoveryNowUtc.toUtc();
    final safeFreezeUtc = (lastHeartbeatUtc ?? startedAtUtc).toUtc();
    final updated = [
      for (final s in steps)
        s.status == RoutineStepRunStatus.inProgress
            ? s.freezeAt(
                safeFreezeUtc.isBefore(s.lastResumedAtUtc ?? safeFreezeUtc)
                    ? s.lastResumedAtUtc!
                    : safeFreezeUtc,
                nextStatus: RoutineStepRunStatus.paused,
              )
            : s,
    ];
    return copyWith(
      status: RoutineRunStatus.needsRecovery,
      lastHeartbeatUtc: utc,
      steps: updated,
      lifecycle: lifecycle.touch(utc),
    );
  }

  RoutineRun startStep(String stepRunId, DateTime nowUtc) {
    _ensureEditable();
    final utc = nowUtc.toUtc();
    final targetIdx = steps.indexWhere((s) => s.id == stepRunId);
    if (targetIdx < 0) {
      throw const NotFoundException('Routine step run not found.');
    }
    if (steps[targetIdx].status == RoutineStepRunStatus.completed ||
        steps[targetIdx].status == RoutineStepRunStatus.skipped) {
      throw const InvalidStateTransitionException(
        'Cannot restart an already completed or skipped step.',
      );
    }
    final updated = <RoutineStepRun>[];
    for (var i = 0; i < steps.length; i++) {
      final s = steps[i];
      if (i == targetIdx) {
        updated.add(
          s.copyWith(
            status: RoutineStepRunStatus.inProgress,
            lastResumedAtUtc: utc,
          ),
        );
      } else if (s.status == RoutineStepRunStatus.inProgress) {
        updated.add(s.freezeAt(utc, nextStatus: RoutineStepRunStatus.paused));
      } else {
        updated.add(s);
      }
    }
    return copyWith(
      status: RoutineRunStatus.active,
      lastHeartbeatUtc: utc,
      currentStepIndex: targetIdx,
      steps: updated,
      lifecycle: lifecycle.touch(utc),
    );
  }

  RoutineRun pauseStep(String stepRunId, DateTime nowUtc) {
    _ensureEditable();
    final utc = nowUtc.toUtc();
    final updated = [
      for (final s in steps)
        s.id == stepRunId && s.status == RoutineStepRunStatus.inProgress
            ? s.freezeAt(utc, nextStatus: RoutineStepRunStatus.paused)
            : s,
    ];
    return copyWith(
      lastHeartbeatUtc: utc,
      steps: updated,
      lifecycle: lifecycle.touch(utc),
    );
  }

  RoutineRun completeStep(
    String stepRunId,
    DateTime nowUtc, {
    bool autoStartNext = true,
  }) {
    _ensureEditable();
    final utc = nowUtc.toUtc();
    final targetIdx = steps.indexWhere((s) => s.id == stepRunId);
    if (targetIdx < 0) {
      throw const NotFoundException('Routine step run not found.');
    }
    final updated = List<RoutineStepRun>.of(steps);
    updated[targetIdx] = updated[targetIdx]
        .freezeAt(utc, nextStatus: RoutineStepRunStatus.completed)
        .copyWith(completedAtUtc: utc);

    var nextIdx = currentStepIndex;
    final pendingAfter = updated.indexWhere(
      (s) =>
          s.status == RoutineStepRunStatus.pending ||
          s.status == RoutineStepRunStatus.paused,
    );
    if (pendingAfter >= 0) {
      nextIdx = pendingAfter;
      if (autoStartNext && status == RoutineRunStatus.active) {
        updated[pendingAfter] = updated[pendingAfter].copyWith(
          status: RoutineStepRunStatus.inProgress,
          lastResumedAtUtc: utc,
        );
      }
    }
    return copyWith(
      lastHeartbeatUtc: utc,
      currentStepIndex: nextIdx,
      steps: updated,
      lifecycle: lifecycle.touch(utc),
    );
  }

  RoutineRun skipStep(
    String stepRunId,
    DateTime nowUtc, {
    bool autoStartNext = true,
  }) {
    _ensureEditable();
    final utc = nowUtc.toUtc();
    final targetIdx = steps.indexWhere((s) => s.id == stepRunId);
    if (targetIdx < 0) {
      throw const NotFoundException('Routine step run not found.');
    }
    if (steps[targetIdx].status == RoutineStepRunStatus.completed) {
      throw const InvalidStateTransitionException(
        'Cannot skip a step that is already completed.',
      );
    }
    final updated = List<RoutineStepRun>.of(steps);
    updated[targetIdx] = updated[targetIdx].freezeAt(
      utc,
      nextStatus: RoutineStepRunStatus.skipped,
    );

    var nextIdx = currentStepIndex;
    final pendingAfter = updated.indexWhere(
      (s) =>
          s.status == RoutineStepRunStatus.pending ||
          s.status == RoutineStepRunStatus.paused,
    );
    if (pendingAfter >= 0) {
      nextIdx = pendingAfter;
      if (autoStartNext && status == RoutineRunStatus.active) {
        updated[pendingAfter] = updated[pendingAfter].copyWith(
          status: RoutineStepRunStatus.inProgress,
          lastResumedAtUtc: utc,
        );
      }
    }
    return copyWith(
      lastHeartbeatUtc: utc,
      currentStepIndex: nextIdx,
      steps: updated,
      lifecycle: lifecycle.touch(utc),
    );
  }

  RoutineRun reorderRunSteps(int oldIndex, int newIndex, DateTime nowUtc) {
    _ensureEditable();
    if (oldIndex < 0 ||
        oldIndex >= steps.length ||
        newIndex < 0 ||
        newIndex >= steps.length) {
      throw const ValidationException('Invalid step run index.');
    }
    final activeId = currentStepIndex >= 0 && currentStepIndex < steps.length
        ? steps[currentStepIndex].id
        : null;
    final list = List<RoutineStepRun>.of(steps);
    final moved = list.removeAt(oldIndex);
    list.insert(newIndex, moved);
    final normalized = [
      for (var i = 0; i < list.length; i++) list[i].copyWith(stepOrder: i),
    ];
    final nextIdx = activeId == null
        ? 0
        : normalized
              .indexWhere((s) => s.id == activeId)
              .clamp(0, list.length - 1);
    return copyWith(
      currentStepIndex: nextIdx,
      steps: normalized,
      lifecycle: lifecycle.touch(nowUtc.toUtc()),
    );
  }

  /// Finishes the routine run cleanly while NEVER falsely marking unfinished pending/paused steps completed.
  RoutineRun completeRun(DateTime nowUtc) {
    if (status == RoutineRunStatus.completed ||
        status == RoutineRunStatus.cancelled) {
      throw InvalidStateTransitionException(
        'Routine run is already terminal ($status).',
      );
    }
    final utc = nowUtc.toUtc();
    final updated = [
      for (final s in steps)
        s.status == RoutineStepRunStatus.inProgress
            ? s.freezeAt(utc, nextStatus: RoutineStepRunStatus.paused)
            : s,
    ];
    return copyWith(
      status: RoutineRunStatus.completed,
      endedAtUtc: utc,
      lastHeartbeatUtc: utc,
      steps: updated,
      lifecycle: lifecycle.touch(utc),
    );
  }

  /// Cancels the run cleanly without marking unfinished steps completed.
  RoutineRun cancelRun(DateTime nowUtc) {
    if (status == RoutineRunStatus.completed ||
        status == RoutineRunStatus.cancelled) {
      throw InvalidStateTransitionException(
        'Cannot cancel routine run from $status.',
      );
    }
    final utc = nowUtc.toUtc();
    final updated = [
      for (final s in steps)
        s.status == RoutineStepRunStatus.inProgress
            ? s.freezeAt(utc, nextStatus: RoutineStepRunStatus.paused)
            : s,
    ];
    return copyWith(
      status: RoutineRunStatus.cancelled,
      endedAtUtc: utc,
      lastHeartbeatUtc: utc,
      steps: updated,
      lifecycle: lifecycle.touch(utc),
    );
  }

  void _ensureEditable() {
    if (status == RoutineRunStatus.completed ||
        status == RoutineRunStatus.cancelled) {
      throw InvalidStateTransitionException(
        'Routine run in state $status cannot be modified.',
      );
    }
  }

  RoutineRun copyWith({
    RoutineRunStatus? status,
    DateTime? endedAtUtc,
    DateTime? lastHeartbeatUtc,
    int? currentStepIndex,
    String? notes,
    List<RoutineStepRun>? steps,
    LifecycleMetadata? lifecycle,
  }) {
    return RoutineRun(
      id: id,
      routineTemplateId: routineTemplateId,
      titleSnapshot: titleSnapshot,
      status: status ?? this.status,
      startedAtUtc: startedAtUtc,
      endedAtUtc: endedAtUtc ?? this.endedAtUtc,
      lastHeartbeatUtc: lastHeartbeatUtc ?? this.lastHeartbeatUtc,
      currentStepIndex: currentStepIndex ?? this.currentStepIndex,
      notes: notes ?? this.notes,
      steps: steps ?? this.steps,
      lifecycle: lifecycle ?? this.lifecycle,
    );
  }
}
