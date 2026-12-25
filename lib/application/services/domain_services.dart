import 'dart:math' as math;

import 'package:activity_learning_tracker/application/services/reconciliation_summaries.dart';
import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/core/units/measurement.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/goal.dart';
import 'package:activity_learning_tracker/domain/entities/learning.dart';
import 'package:activity_learning_tracker/domain/entities/project_task.dart';
import 'package:activity_learning_tracker/domain/entities/taxonomy.dart';
import 'package:activity_learning_tracker/domain/policies/graph_cycle_policy.dart';
import 'package:activity_learning_tracker/domain/repositories/repositories.dart';
import 'package:activity_learning_tracker/domain/services/recurrence_engine.dart';

export 'package:activity_learning_tracker/application/services/reconciliation_summaries.dart';

/// Application service enforcing cross-entity invariants & transaction boundaries.
final class DomainFoundationService {
  const DomainFoundationService({
    required this.tx,
    required this.ids,
    required this.activities,
    required this.learning,
    required this.planning,
  });

  final TransactionRunner tx;
  final IdGenerator ids;
  final ActivityRepository activities;
  final LearningRepository learning;
  final GoalProjectRepository planning;

  /// Atomically completes an occurrence and appends an immutable completion snapshot.
  Future<ActivityOccurrence> completeOccurrence({
    required String occurrenceId,
    required DateTime nowUtc,
    double? value,
  }) {
    return tx.runInTransaction(() async {
      final occ = await activities.findOccurrenceById(occurrenceId);
      if (occ == null) {
        throw NotFoundException('Occurrence "$occurrenceId" not found.');
      }
      final def = await activities.findActivityById(occ.activityId);
      if (def == null) {
        throw NotFoundException(
          'Parent activity "${occ.activityId}" not found.',
        );
      }
      final updated = occ.complete(
        nowUtc: nowUtc,
        value: value,
        measurement: def.measurement,
      );
      await activities.saveOccurrence(updated);
      await activities.recordCompletionEvent(
        ActivityCompletionEvent(
          id: ids.nextId(),
          activityId: def.id,
          occurrenceId: updated.id,
          completedAtUtc: nowUtc.toUtc(),
          titleSnapshot: def.title,
          unitSnapshot: def.measurement.unit,
          numericValue: updated.recordedValue,
        ),
      );
      return updated;
    });
  }

  /// Corrects an occurrence's state/value while preserving an immutable correction log.
  Future<ActivityOccurrence> correctOccurrence({
    required String occurrenceId,
    required ActivityExecutionStatus correctedStatus,
    required String reason,
    required DateTime nowUtc,
    double? correctedValue,
  }) {
    return tx.runInTransaction(() async {
      final occ = await activities.findOccurrenceById(occurrenceId);
      if (occ == null) {
        throw NotFoundException('Occurrence "$occurrenceId" not found.');
      }
      final def = await activities.findActivityById(occ.activityId);
      if (def == null) {
        throw NotFoundException(
          'Parent activity "${occ.activityId}" not found.',
        );
      }
      if (correctedValue != null) {
        def.measurement.validateValue(correctedValue);
      }
      final correction = ActivityCorrection(
        id: ids.nextId(),
        occurrenceId: occ.id,
        previousStatus: occ.status,
        correctedStatus: correctedStatus,
        previousValue: occ.recordedValue,
        correctedValue: correctedValue,
        reason: reason,
        correctedAtUtc: nowUtc.toUtc(),
      );
      final updated = ActivityOccurrence(
        id: occ.id,
        activityId: occ.activityId,
        localDate: occ.localDate,
        scheduledUtc: occ.scheduledUtc,
        status: correctedStatus,
        recordedValue: correctedValue,
        lifecycle: occ.lifecycle.touch(nowUtc),
      );
      await activities.saveOccurrence(updated);
      await activities.recordCorrection(correction);
      return updated;
    });
  }

  /// Adds a learning prerequisite/parent/route link, preventing cycles on structural & prerequisite edges.
  Future<LearningRelationship> addCycleSafeLearningRelationship({
    required String sourceItemId,
    required String targetItemId,
    required LearningRelationshipKind kind,
    required DateTime nowUtc,
    int sortOrder = 0,
  }) {
    return tx.runInTransaction(() async {
      final existing = await learning.listRelationships();
      final duplicate = existing.any(
        (r) =>
            r.sourceItemId == sourceItemId &&
            r.targetItemId == targetItemId &&
            r.kind == kind,
      );
      if (duplicate) {
        throw ValidationException(
          'Relationship "${kind.name}" already exists between these learning items.',
        );
      }

      if (kind == LearningRelationshipKind.contains ||
          kind == LearningRelationshipKind.prerequisite) {
        final adjacency = <String, List<String>>{};
        for (final rel in existing) {
          if (rel.kind == kind) {
            adjacency
                .putIfAbsent(rel.sourceItemId, () => [])
                .add(rel.targetItemId);
          }
        }
        GraphCyclePolicy.assertAcyclicEdge(
          fromId: sourceItemId,
          toId: targetItemId,
          adjacency: adjacency,
          relationLabel: 'learning ${kind.name}',
        );
      }
      final rel = LearningRelationship(
        id: ids.nextId(),
        sourceItemId: sourceItemId,
        targetItemId: targetItemId,
        kind: kind,
        sortOrder: sortOrder,
        createdAtUtc: nowUtc.toUtc(),
      );
      await learning.addRelationship(rel);
      return rel;
    });
  }

  /// Reorders child relationships deterministically inside one transaction.
  Future<void> reorderLearningRelationships(
    List<String> orderedRelationshipIds,
  ) {
    return tx.runInTransaction(() async {
      for (var i = 0; i < orderedRelationshipIds.length; i++) {
        await learning.updateRelationshipOrder(orderedRelationshipIds[i], i);
      }
    });
  }

  /// Starts an in-flight study or revision session, preventing duplicate open sessions.
  Future<LearningSession> startLearningSession({
    required String learningItemId,
    required DateTime nowUtc,
    bool isRevision = false,
    String notesSnapshot = '',
  }) {
    return tx.runInTransaction(() async {
      final item = await learning.findLearningItemById(learningItemId);
      if (item == null) {
        throw NotFoundException('LearningItem "$learningItemId" not found.');
      }
      if (item.isTemplate) {
        throw const ValidationException(
          'Templates cannot host active study sessions; instantiate a real learning item first.',
        );
      }
      final existing = await learning.listSessionsForItem(learningItemId);
      final openSession = existing
          .where(
            (s) =>
                s.status == LearningSessionStatus.active ||
                s.status == LearningSessionStatus.paused,
          )
          .firstOrNull;
      if (openSession != null) {
        throw const InvalidStateTransitionException(
          'An active or paused learning session already exists for this item.',
        );
      }
      final utc = nowUtc.toUtc();
      final session = LearningSession(
        id: ids.nextId(),
        learningItemId: learningItemId,
        startedAtUtc: utc,
        status: LearningSessionStatus.active,
        accumulatedSeconds: 0,
        lastResumedAtUtc: utc,
        isRevision: isRevision,
        notesSnapshot: notesSnapshot,
      );
      await learning.saveLearningSession(session);
      if (item.status == LearningCompletionStatus.notStarted) {
        await learning.saveLearningItem(
          item.copyWith(
            status: LearningCompletionStatus.inProgress,
            lifecycle: item.lifecycle.touch(utc),
          ),
        );
      }
      return session;
    });
  }

  /// Pauses a running learning session, persisting verified elapsed seconds.
  Future<LearningSession> pauseLearningSession({
    required String sessionId,
    required DateTime nowUtc,
  }) {
    return tx.runInTransaction(() async {
      final session = await learning.findLearningSessionById(sessionId);
      if (session == null) {
        throw NotFoundException('LearningSession "$sessionId" not found.');
      }
      if (session.status != LearningSessionStatus.active) {
        throw const InvalidStateTransitionException(
          'Only an active learning session can be paused.',
        );
      }
      final utc = nowUtc.toUtc();
      final delta = session.lastResumedAtUtc == null
          ? 0
          : math.max(0, utc.difference(session.lastResumedAtUtc!).inSeconds);
      final paused = LearningSession(
        id: session.id,
        learningItemId: session.learningItemId,
        startedAtUtc: session.startedAtUtc,
        status: LearningSessionStatus.paused,
        accumulatedSeconds: session.accumulatedSeconds + delta,
        lastResumedAtUtc: null,
        isRevision: session.isRevision,
        verifiedAssessmentPassed: session.verifiedAssessmentPassed,
        notesSnapshot: session.notesSnapshot,
        correctionReason: session.correctionReason,
      );
      await learning.saveLearningSession(paused);
      return paused;
    });
  }

  /// Resumes a paused learning session cleanly (including after app restart).
  Future<LearningSession> resumeLearningSession({
    required String sessionId,
    required DateTime nowUtc,
  }) {
    return tx.runInTransaction(() async {
      final session = await learning.findLearningSessionById(sessionId);
      if (session == null) {
        throw NotFoundException('LearningSession "$sessionId" not found.');
      }
      if (session.status != LearningSessionStatus.paused) {
        throw const InvalidStateTransitionException(
          'Only a paused learning session can be resumed.',
        );
      }
      final utc = nowUtc.toUtc();
      final resumed = LearningSession(
        id: session.id,
        learningItemId: session.learningItemId,
        startedAtUtc: session.startedAtUtc,
        status: LearningSessionStatus.active,
        accumulatedSeconds: session.accumulatedSeconds,
        lastResumedAtUtc: utc,
        isRevision: session.isRevision,
        verifiedAssessmentPassed: session.verifiedAssessmentPassed,
        notesSnapshot: session.notesSnapshot,
        correctionReason: session.correctionReason,
      );
      await learning.saveLearningSession(resumed);
      return resumed;
    });
  }

  /// Completes an active or paused session without conflating study time with mastery.
  Future<LearningProgressSummary> completeLearningSession({
    required String sessionId,
    required DateTime nowUtc,
    String? notesSnapshot,
    bool? isRevisionOverride,
  }) {
    return tx.runInTransaction(() async {
      final session = await learning.findLearningSessionById(sessionId);
      if (session == null) {
        throw NotFoundException('LearningSession "$sessionId" not found.');
      }
      if (session.status != LearningSessionStatus.active &&
          session.status != LearningSessionStatus.paused) {
        throw const InvalidStateTransitionException(
          'Only active or paused learning sessions can be completed.',
        );
      }
      final utc = nowUtc.toUtc();
      final extraSeconds =
          session.status == LearningSessionStatus.active &&
              session.lastResumedAtUtc != null
          ? math.max(0, utc.difference(session.lastResumedAtUtc!).inSeconds)
          : 0;
      final completed = LearningSession(
        id: session.id,
        learningItemId: session.learningItemId,
        startedAtUtc: session.startedAtUtc,
        endedAtUtc: utc,
        status: LearningSessionStatus.completed,
        accumulatedSeconds: session.accumulatedSeconds + extraSeconds,
        lastResumedAtUtc: null,
        isRevision: isRevisionOverride ?? session.isRevision,
        verifiedAssessmentPassed: session.verifiedAssessmentPassed,
        notesSnapshot: notesSnapshot ?? session.notesSnapshot,
        correctionReason: session.correctionReason,
      );
      await learning.saveLearningSession(completed);
      return _buildItemProgressSummary(completed.learningItemId);
    });
  }

  /// Records a manual correction to an existing learning session with mandatory audit reason.
  Future<LearningSession> correctLearningSession({
    required String sessionId,
    required int correctedMinutes,
    required String reason,
    required DateTime nowUtc,
    bool? isRevision,
    String? notesSnapshot,
  }) {
    if (reason.trim().isEmpty) {
      throw const ValidationException(
        'Correction reason is required.',
        field: 'correctionReason',
      );
    }
    if (correctedMinutes < 0) {
      throw const ValidationException(
        'Corrected duration cannot be negative.',
        field: 'correctedMinutes',
      );
    }
    return tx.runInTransaction(() async {
      final existing = await learning.findLearningSessionById(sessionId);
      if (existing == null) {
        throw NotFoundException('LearningSession "$sessionId" not found.');
      }
      final utc = nowUtc.toUtc();
      final corrected = LearningSession(
        id: existing.id,
        learningItemId: existing.learningItemId,
        startedAtUtc: existing.startedAtUtc,
        endedAtUtc: existing.endedAtUtc ?? utc,
        status: LearningSessionStatus.completed,
        accumulatedSeconds: correctedMinutes * 60,
        lastResumedAtUtc: null,
        isRevision: isRevision ?? existing.isRevision,
        verifiedAssessmentPassed: existing.verifiedAssessmentPassed,
        notesSnapshot: notesSnapshot ?? existing.notesSnapshot,
        correctionReason: reason.trim(),
      );
      await learning.saveLearningSession(
        corrected,
        auditCorrectionSummary:
            'Corrected learning session ${existing.id} -> ${correctedMinutes}m: ${reason.trim()}',
      );
      return corrected;
    });
  }

  /// Logs a study session; increments mastery evidence ONLY on verified assessments.
  Future<LearningProgressSummary> logStudySession({
    required LearningSession session,
  }) {
    return tx.runInTransaction(() async {
      final item = await learning.findLearningItemById(session.learningItemId);
      if (item == null) {
        throw NotFoundException(
          'LearningItem "${session.learningItemId}" not found.',
        );
      }
      await learning.recordLearningSession(session);
      if (session.verifiedAssessmentPassed) {
        await learning.saveLearningItem(
          item.copyWith(
            masteryEvidenceCount: item.masteryEvidenceCount + 1,
            lifecycle: item.lifecycle.touch(
              session.endedAtUtc ?? session.startedAtUtc,
            ),
          ),
        );
      } else if (item.status == LearningCompletionStatus.notStarted) {
        await learning.saveLearningItem(
          item.copyWith(
            status: LearningCompletionStatus.inProgress,
            lifecycle: item.lifecycle.touch(
              session.endedAtUtc ?? session.startedAtUtc,
            ),
          ),
        );
      }
      return _buildItemProgressSummary(item.id);
    });
  }

  /// Records an explicit assessment/skill check; only passed checks demonstrate mastery.
  Future<LearningProgressSummary> recordLearningAssessment({
    required LearningAssessmentRecord assessment,
    required DateTime nowUtc,
  }) {
    return tx.runInTransaction(() async {
      final item = await learning.findLearningItemById(
        assessment.learningItemId,
      );
      if (item == null) {
        throw NotFoundException(
          'LearningItem "${assessment.learningItemId}" not found.',
        );
      }
      await learning.saveLearningAssessment(assessment);
      if (assessment.passed) {
        await learning.saveLearningItem(
          item.copyWith(
            masteryEvidenceCount: item.masteryEvidenceCount + 1,
            lifecycle: item.lifecycle.touch(nowUtc),
          ),
        );
      }
      return _buildItemProgressSummary(item.id);
    });
  }

  /// Clones a reusable learning template and its direct child structure cleanly.
  Future<LearningItem> instantiateLearningFromTemplate({
    required String templateId,
    required DateTime nowUtc,
    String? titleOverride,
    String? targetSpaceId,
  }) {
    return tx.runInTransaction(() async {
      final template = await learning.findLearningItemById(templateId);
      if (template == null) {
        throw NotFoundException('Learning template "$templateId" not found.');
      }
      final newRootId = ids.nextId();
      final rootCopy = template.copyWith(
        spaceId: targetSpaceId ?? template.spaceId,
        clearSpaceId: (targetSpaceId ?? template.spaceId) == null,
        title: titleOverride ?? template.title,
        status: LearningCompletionStatus.notStarted,
        masteryEvidenceCount: 0,
        isTemplate: false,
        lifecycle: LifecycleMetadata.created(nowUtc),
      );
      final clonedRoot = LearningItem(
        id: newRootId,
        spaceId: rootCopy.spaceId,
        title: rootCopy.title,
        description: rootCopy.description,
        summaryNotes: rootCopy.summaryNotes,
        kind: rootCopy.kind,
        customTypeLabel: rootCopy.customTypeLabel,
        status: LearningCompletionStatus.notStarted,
        masteryEvidenceCount: 0,
        estimatedMinutes: rootCopy.estimatedMinutes,
        isOrdered: rootCopy.isOrdered,
        isTemplate: false,
        sortOrder: rootCopy.sortOrder,
        linkedGoalId: rootCopy.linkedGoalId,
        lifecycle: LifecycleMetadata.created(nowUtc),
      );
      await learning.saveLearningItem(clonedRoot);

      final rels = await learning.listRelationships();
      final childRels = rels
          .where(
            (r) =>
                r.sourceItemId == template.id &&
                r.kind == LearningRelationshipKind.contains,
          )
          .toList();
      for (final rel in childRels) {
        final child = await learning.findLearningItemById(rel.targetItemId);
        if (child == null || child.lifecycle.deletedAtUtc != null) continue;
        final childCopyId = ids.nextId();
        await learning.saveLearningItem(
          LearningItem(
            id: childCopyId,
            spaceId: clonedRoot.spaceId,
            title: child.title,
            description: child.description,
            summaryNotes: child.summaryNotes,
            kind: child.kind,
            customTypeLabel: child.customTypeLabel,
            status: LearningCompletionStatus.notStarted,
            masteryEvidenceCount: 0,
            estimatedMinutes: child.estimatedMinutes,
            isOrdered: child.isOrdered,
            isTemplate: false,
            sortOrder: child.sortOrder,
            linkedGoalId: child.linkedGoalId,
            lifecycle: LifecycleMetadata.created(nowUtc),
          ),
        );
        await learning.addRelationship(
          LearningRelationship(
            id: ids.nextId(),
            sourceItemId: clonedRoot.id,
            targetItemId: childCopyId,
            kind: LearningRelationshipKind.contains,
            sortOrder: rel.sortOrder,
            createdAtUtc: nowUtc.toUtc(),
          ),
        );
      }
      return clonedRoot;
    });
  }

  /// Archives/restores or trashes/restores a learning item atomically.
  Future<LearningItem> setLearningItemLifecycle({
    required String itemId,
    required DateTime nowUtc,
    bool? archived,
    bool? trashed,
  }) {
    return tx.runInTransaction(() async {
      final existing = await learning.findLearningItemById(itemId);
      if (existing == null) {
        throw NotFoundException('LearningItem "$itemId" not found.');
      }
      var nextLifecycle = existing.lifecycle;
      var nextStatus = existing.status;
      if (trashed != null) {
        nextLifecycle = trashed
            ? existing.lifecycle.softDelete(nowUtc)
            : existing.lifecycle.restore(nowUtc);
      } else if (archived != null) {
        nextLifecycle = archived
            ? existing.lifecycle.archive(nowUtc)
            : existing.lifecycle.restore(nowUtc);
        nextStatus = archived
            ? LearningCompletionStatus.archived
            : LearningCompletionStatus.inProgress;
      }
      final updated = existing.copyWith(
        status: nextStatus,
        lifecycle: nextLifecycle,
      );
      await learning.saveLearningItem(updated);
      return updated;
    });
  }

  Future<LearningProgressSummary> _buildItemProgressSummary(
    String learningItemId,
  ) async {
    final item = await learning.findLearningItemById(learningItemId);
    if (item == null) {
      throw NotFoundException('LearningItem "$learningItemId" not found.');
    }
    final allSessions = await learning.listSessionsForItem(item.id);
    final totalDuration = allSessions.fold<Duration>(
      Duration.zero,
      (acc, s) => acc + s.duration,
    );
    return LearningProgressSummary(
      learningItemId: item.id,
      totalStudyDuration: totalDuration,
      sessionCount: allSessions.length,
      masteryEvidenceCount: item.masteryEvidenceCount,
      calculationBasis: item.masteryEvidenceCount > 0
          ? '${item.masteryEvidenceCount} verified mastery evidence record(s); '
                '${allSessions.length} session(s) logged (${totalDuration.inMinutes}m)'
          : 'Study/revision time logged (${totalDuration.inMinutes}m) — 0 verified mastery assessments',
    );
  }

  /// Computes deterministic Learning Center metrics distinguishing completion, time, and mastery.
  Future<LearningReconciliationSummary> computeLearningReconciliation() async {
    final spaces = await learning.listLearningSpaces();
    final items = await learning.listLearningItems(
      includeArchived: true,
      includeDeleted: true,
    );
    final sessions = await learning.listAllLearningSessions();
    final assessments = await learning.listAllLearningAssessments();

    var activeCount = 0;
    var pathsCount = 0;
    var coursesCount = 0;
    var lessonsAndTopicsCount = 0;
    var completedCount = 0;
    var templatesCount = 0;
    var archivedCount = 0;
    var trashedCount = 0;
    var masteredCount = 0;

    for (final item in items) {
      if (item.lifecycle.deletedAtUtc != null) {
        trashedCount++;
      } else if (item.lifecycle.archivedAtUtc != null) {
        archivedCount++;
      } else if (item.isTemplate) {
        templatesCount++;
      } else {
        activeCount++;
        if (item.status == LearningCompletionStatus.completed) {
          completedCount++;
        }
        if (item.hasMasteryEvidence) {
          masteredCount++;
        }
        switch (item.kind) {
          case LearningItemKind.learningPath:
            pathsCount++;
          case LearningItemKind.course || LearningItemKind.subject:
            coursesCount++;
          case LearningItemKind.lesson ||
              LearningItemKind.topic ||
              LearningItemKind.subtopic ||
              LearningItemKind.chapter ||
              LearningItemKind.module:
            lessonsAndTopicsCount++;
          case LearningItemKind.skill ||
              LearningItemKind.exercise ||
              LearningItemKind.assignment ||
              LearningItemKind.practical ||
              LearningItemKind.assessment ||
              LearningItemKind.milestone ||
              LearningItemKind.custom:
            break;
        }
      }
    }

    var studyDuration = Duration.zero;
    var revisionDuration = Duration.zero;
    var revisionSessions = 0;
    var openSessions = 0;
    for (final s in sessions) {
      if (s.status == LearningSessionStatus.active ||
          s.status == LearningSessionStatus.paused) {
        openSessions++;
      }
      if (s.isRevision) {
        revisionSessions++;
        revisionDuration += s.duration;
      } else {
        studyDuration += s.duration;
      }
    }

    final passedAssessments = assessments.where((a) => a.passed).length;
    final basis = activeCount == 0
        ? 'No active learning items yet.'
        : '$completedCount/$activeCount item(s) marked completed • '
              '$masteredCount item(s) with verified mastery evidence ($passedAssessments/${assessments.length} passed assessments) • '
              '${studyDuration.inMinutes}m study + ${revisionDuration.inMinutes}m revision logged.';

    return LearningReconciliationSummary(
      spacesCount: spaces.length,
      activeItemsCount: activeCount,
      pathsCount: pathsCount,
      coursesCount: coursesCount,
      lessonsAndTopicsCount: lessonsAndTopicsCount,
      completedItemsCount: completedCount,
      templatesCount: templatesCount,
      archivedCount: archivedCount,
      trashedCount: trashedCount,
      totalStudyDuration: studyDuration,
      totalRevisionDuration: revisionDuration,
      totalSessionCount: sessions.length,
      revisionSessionCount: revisionSessions,
      activeOrPausedSessionCount: openSessions,
      masteredItemsCount: masteredCount,
      passedAssessmentsCount: passedAssessments,
      totalAssessmentsCount: assessments.length,
      calculationBasis: basis,
    );
  }

  /// Adds a task dependency only if the task graph remains cycle-free and unique.
  Future<TaskDependency> addCycleSafeTaskDependency({
    required String taskId,
    required String dependsOnTaskId,
    required DateTime nowUtc,
  }) {
    return tx.runInTransaction(() async {
      final existing = await planning.listAllTaskDependencies();
      final duplicate = existing.any(
        (d) => d.taskId == taskId && d.dependsOnTaskId == dependsOnTaskId,
      );
      if (duplicate) {
        throw const ValidationException('This task dependency already exists.');
      }
      final adjacency = <String, List<String>>{};
      for (final dep in existing) {
        adjacency.putIfAbsent(dep.taskId, () => []).add(dep.dependsOnTaskId);
      }
      GraphCyclePolicy.assertAcyclicEdge(
        fromId: taskId,
        toId: dependsOnTaskId,
        adjacency: adjacency,
        relationLabel: 'task dependency',
      );
      final dep = TaskDependency(
        id: ids.nextId(),
        taskId: taskId,
        dependsOnTaskId: dependsOnTaskId,
        createdAtUtc: nowUtc.toUtc(),
      );
      await planning.addTaskDependency(dep);
      return dep;
    });
  }

  /// Saves a task cleanly inside a transaction after checking subtask parentage for cycles.
  Future<TaskItem> saveTaskBundle({
    required TaskItem task,
    required DateTime nowUtc,
    RecurrenceRule? recurrenceRule,
    List<String>? tagIds,
  }) {
    return tx.runInTransaction(() async {
      if (task.parentTaskId != null) {
        final allTasks = await planning.listTasks(
          includeArchived: true,
          includeDeleted: true,
        );
        final adjacency = <String, List<String>>{};
        for (final existing in allTasks) {
          if (existing.id != task.id && existing.parentTaskId != null) {
            adjacency
                .putIfAbsent(existing.id, () => [])
                .add(existing.parentTaskId!);
          }
        }
        GraphCyclePolicy.assertAcyclicEdge(
          fromId: task.id,
          toId: task.parentTaskId!,
          adjacency: adjacency,
          relationLabel: 'subtask hierarchy',
        );
      }
      if (recurrenceRule != null) {
        await activities.saveRecurrenceRule(recurrenceRule);
      }
      await planning.saveTask(task);
      if (tagIds != null) {
        await planning.setTaskTags(
          taskId: task.id,
          tagIds: tagIds,
          nowUtc: nowUtc,
        );
      }
      return task;
    });
  }

  /// Completes a task (after enforcing unresolved dependencies), logs [TaskCompletionEvent],
  /// and if recurring (`recurrenceRuleId != null`), schedules the next occurrence cleanly.
  Future<({TaskItem updatedTask, LocalDate? nextScheduledDate})> completeTask({
    required String taskId,
    required DateTime nowUtc,
    int? actualEffortMinutes,
    String notesSnapshot = '',
    bool allowOverrideBlocked = false,
  }) {
    return tx.runInTransaction(() async {
      final task = await planning.findTaskById(taskId);
      if (task == null) {
        throw NotFoundException('TaskItem "$taskId" not found.');
      }
      final utc = nowUtc.toUtc();
      final deps = await planning.listAllTaskDependencies();
      final blockingIds = deps
          .where((d) => d.taskId == task.id)
          .map((d) => d.dependsOnTaskId)
          .toList();
      if (!allowOverrideBlocked && blockingIds.isNotEmpty) {
        for (final depId in blockingIds) {
          final blocker = await planning.findTaskById(depId);
          if (blocker != null &&
              blocker.lifecycle.deletedAtUtc == null &&
              blocker.status != TaskStatus.completed) {
            throw InvalidStateTransitionException(
              'Task "${task.title}" is blocked by incomplete task "${blocker.title}".',
            );
          }
        }
      }

      await planning.recordTaskCompletion(
        TaskCompletionEvent(
          id: ids.nextId(),
          taskId: task.id,
          completedAtUtc: utc,
          titleSnapshot: task.title,
          actualEffortMinutes: actualEffortMinutes ?? task.actualEffortMinutes,
          notesSnapshot: notesSnapshot.isNotEmpty ? notesSnapshot : task.notes,
        ),
      );

      LocalDate? nextDate;
      if (task.recurrenceRuleId != null) {
        final rule = await activities.findRecurrenceRuleById(
          task.recurrenceRuleId!,
        );
        if (rule != null) {
          final baseDate =
              task.scheduledDate ?? LocalDate(utc.year, utc.month, utc.day);
          final nextCandidates = RecurrenceEngine.generateOccurrences(
            rule: rule,
            rangeStart: baseDate.addDays(1),
            rangeEnd: baseDate.addDays(370),
          );
          if (nextCandidates.isNotEmpty) {
            nextDate = nextCandidates.first.localDate;
          }
        }
      }

      final updated = nextDate != null
          ? task.copyWith(
              status: TaskStatus.todo,
              scheduledDate: nextDate,
              actualEffortMinutes:
                  actualEffortMinutes ?? task.actualEffortMinutes,
              clearCompletedAt: true,
              lifecycle: task.lifecycle.touch(utc),
            )
          : task.copyWith(
              status: TaskStatus.completed,
              actualEffortMinutes:
                  actualEffortMinutes ?? task.actualEffortMinutes,
              completedAtUtc: utc,
              lifecycle: task.lifecycle.touch(utc),
            );
      await planning.saveTask(updated);
      return (updatedTask: updated, nextScheduledDate: nextDate);
    });
  }

  /// Applies an audited status or actual-effort correction to an existing [TaskItem].
  Future<TaskItem> correctTaskWithAudit({
    required String taskId,
    required TaskStatus correctedStatus,
    required String reason,
    required DateTime nowUtc,
    int? correctedActualMinutes,
  }) {
    if (reason.trim().isEmpty) {
      throw const ValidationException(
        'Correction reason is required.',
        field: 'taskCorrection.reason',
      );
    }
    return tx.runInTransaction(() async {
      final existing = await planning.findTaskById(taskId);
      if (existing == null) {
        throw NotFoundException('TaskItem "$taskId" not found.');
      }
      final utc = nowUtc.toUtc();
      await planning.recordTaskCorrection(
        TaskCorrection(
          id: ids.nextId(),
          taskId: existing.id,
          previousStatus: existing.status,
          correctedStatus: correctedStatus,
          previousActualMinutes: existing.actualEffortMinutes,
          correctedActualMinutes:
              correctedActualMinutes ?? existing.actualEffortMinutes,
          reason: reason.trim(),
          correctedAtUtc: utc,
        ),
      );
      final updated = existing.copyWith(
        status: correctedStatus,
        actualEffortMinutes:
            correctedActualMinutes ?? existing.actualEffortMinutes,
        completedAtUtc: correctedStatus == TaskStatus.completed
            ? (existing.completedAtUtc ?? utc)
            : null,
        clearCompletedAt: correctedStatus != TaskStatus.completed,
        lifecycle: existing.lifecycle.touch(utc),
      );
      await planning.saveTask(updated);
      return updated;
    });
  }

  /// Archives/restores or trashes/restores a [TaskItem].
  Future<TaskItem> setTaskLifecycle({
    required String taskId,
    required DateTime nowUtc,
    bool? archived,
    bool? trashed,
  }) {
    return tx.runInTransaction(() async {
      final existing = await planning.findTaskById(taskId);
      if (existing == null) {
        throw NotFoundException('TaskItem "$taskId" not found.');
      }
      var nextLifecycle = existing.lifecycle;
      if (trashed != null) {
        nextLifecycle = trashed
            ? existing.lifecycle.softDelete(nowUtc)
            : existing.lifecycle.restore(nowUtc);
      } else if (archived != null) {
        nextLifecycle = archived
            ? existing.lifecycle.archive(nowUtc)
            : existing.lifecycle.restore(nowUtc);
      }
      final updated = existing.copyWith(lifecycle: nextLifecycle);
      await planning.saveTask(updated);
      return updated;
    });
  }

  /// Archives/restores or trashes/restores a [Project].
  Future<Project> setProjectLifecycle({
    required String projectId,
    required DateTime nowUtc,
    bool? archived,
    bool? trashed,
  }) {
    return tx.runInTransaction(() async {
      final existing = await planning.findProjectById(projectId);
      if (existing == null) {
        throw NotFoundException('Project "$projectId" not found.');
      }
      var nextLifecycle = existing.lifecycle;
      var nextStatus = existing.status;
      if (trashed != null) {
        nextLifecycle = trashed
            ? existing.lifecycle.softDelete(nowUtc)
            : existing.lifecycle.restore(nowUtc);
        if (trashed) {
          nextStatus = ProjectStatus.cancelled;
        } else if (nextStatus == ProjectStatus.cancelled) {
          nextStatus = ProjectStatus.active;
        }
      } else if (archived != null) {
        nextLifecycle = archived
            ? existing.lifecycle.archive(nowUtc)
            : existing.lifecycle.restore(nowUtc);
        nextStatus = archived ? ProjectStatus.archived : ProjectStatus.active;
      }
      final updated = existing.copyWith(
        status: nextStatus,
        lifecycle: nextLifecycle,
      );
      await planning.saveProject(updated);
      return updated;
    });
  }

  /// Records a measurable numeric or progress update + immutable [GoalEvidenceRecord].
  Future<Goal> recordGoalProgressUpdate({
    required String goalId,
    required String evidenceTitle,
    required DateTime nowUtc,
    double? newCurrentNumericValue,
    double? newManualPercent,
    String notes = '',
  }) {
    return tx.runInTransaction(() async {
      final goal = await planning.findGoalById(goalId);
      if (goal == null) {
        throw NotFoundException('Goal "$goalId" not found.');
      }
      final utc = nowUtc.toUtc();
      double? delta;
      if (newCurrentNumericValue != null) {
        delta = newCurrentNumericValue - (goal.currentNumericValue ?? 0);
      }
      final updated = goal.copyWith(
        currentNumericValue: newCurrentNumericValue ?? goal.currentNumericValue,
        manualProgressPercent: newManualPercent ?? goal.manualProgressPercent,
        lifecycle: goal.lifecycle.touch(utc),
      );
      await planning.saveGoal(updated);
      final milestones = await planning.listMilestonesForGoal(goal.id);
      final summary = await evaluateGoalProgressSummary(goal.id);
      await planning.addGoalEvidence(
        GoalEvidenceRecord(
          id: ids.nextId(),
          goalId: goal.id,
          evidenceKind: GoalEvidenceKind.progressLog,
          title: evidenceTitle,
          numericDelta: delta,
          progressPercentSnapshot: newManualPercent ?? summary.percent,
          notes: notes,
          recordedAtUtc: utc,
        ),
      );
      // Re-evaluate milestone count safely if needed
      milestones.length;
      return updated;
    });
  }

  /// Toggles completion of a [Milestone] and records a [GoalEvidenceRecord] when linked to a Goal.
  Future<Milestone> toggleMilestoneCompletion({
    required String milestoneId,
    required bool completed,
    required DateTime nowUtc,
  }) {
    return tx.runInTransaction(() async {
      final all = await planning.listAllMilestones(
        includeArchived: true,
        includeDeleted: true,
      );
      final existing = all.where((m) => m.id == milestoneId).firstOrNull;
      if (existing == null) {
        throw NotFoundException('Milestone "$milestoneId" not found.');
      }
      final utc = nowUtc.toUtc();
      final updated = existing.copyWith(
        completedAtUtc: completed ? utc : null,
        clearCompletedAt: !completed,
        lifecycle: existing.lifecycle.touch(utc),
      );
      await planning.saveMilestone(updated);
      if (updated.goalId != null) {
        final summary = await evaluateGoalProgressSummary(updated.goalId!);
        await planning.addGoalEvidence(
          GoalEvidenceRecord(
            id: ids.nextId(),
            goalId: updated.goalId!,
            evidenceKind: completed
                ? GoalEvidenceKind.completionRecord
                : GoalEvidenceKind.progressLog,
            title: completed
                ? 'Milestone completed: ${updated.title}'
                : 'Milestone reopened: ${updated.title}',
            progressPercentSnapshot: summary.percent,
            recordedAtUtc: utc,
          ),
        );
      }
      return updated;
    });
  }

  /// Clones a reusable [Goal] template and its milestones into an active [Goal].
  Future<Goal> instantiateGoalFromTemplate({
    required String templateGoalId,
    required DateTime nowUtc,
    String? titleOverride,
  }) {
    return tx.runInTransaction(() async {
      final template = await planning.findGoalById(templateGoalId);
      if (template == null) {
        throw NotFoundException('Goal template "$templateGoalId" not found.');
      }
      final utc = nowUtc.toUtc();
      final clonedGoal = Goal(
        id: ids.nextId(),
        title: titleOverride ?? template.title,
        description: template.description,
        notes: template.notes,
        categoryId: template.categoryId,
        horizon: template.horizon,
        priority: template.priority,
        status: GoalStatus.active,
        progressBasis: template.progressBasis,
        startDate: template.startDate,
        targetDate: template.targetDate,
        targetNumericValue: template.targetNumericValue,
        currentNumericValue:
            template.progressBasis == GoalProgressBasis.numericTarget
            ? 0
            : null,
        measurementUnit: template.measurementUnit,
        isTemplate: false,
        lifecycle: LifecycleMetadata.created(utc),
      );
      await planning.saveGoal(clonedGoal);
      final templateMilestones = await planning.listMilestonesForGoal(
        template.id,
      );
      for (final m in templateMilestones.where(
        (x) => x.lifecycle.deletedAtUtc == null,
      )) {
        await planning.saveMilestone(
          Milestone(
            id: ids.nextId(),
            goalId: clonedGoal.id,
            title: m.title,
            description: m.description,
            notes: m.notes,
            sortOrder: m.sortOrder,
            targetDate: m.targetDate,
            lifecycle: LifecycleMetadata.created(utc),
          ),
        );
      }
      return clonedGoal;
    });
  }

  /// Transitions Goal lifecycle (Pause, Resume, Complete, Archive, Trash, Restore).
  Future<Goal> setGoalLifecycle({
    required String goalId,
    required DateTime nowUtc,
    GoalStatus? status,
    bool? archived,
    bool? trashed,
  }) {
    return tx.runInTransaction(() async {
      final existing = await planning.findGoalById(goalId);
      if (existing == null) {
        throw NotFoundException('Goal "$goalId" not found.');
      }
      final utc = nowUtc.toUtc();
      var nextLifecycle = existing.lifecycle.touch(utc);
      var nextStatus = status ?? existing.status;
      DateTime? nextCompletedAt = existing.completedAtUtc;
      var clearCompleted = false;

      if (trashed != null) {
        nextLifecycle = trashed
            ? existing.lifecycle.softDelete(utc)
            : existing.lifecycle.restore(utc);
        if (trashed) {
          nextStatus = GoalStatus.cancelled;
        } else if (nextStatus == GoalStatus.cancelled ||
            nextStatus == GoalStatus.archived) {
          nextStatus = GoalStatus.active;
        }
      } else if (archived != null) {
        nextLifecycle = archived
            ? existing.lifecycle.archive(utc)
            : existing.lifecycle.restore(utc);
        nextStatus = archived ? GoalStatus.archived : GoalStatus.active;
      } else if (status != null) {
        if (status == GoalStatus.completed) {
          nextCompletedAt = utc;
        } else {
          clearCompleted = true;
        }
      }

      final updated = existing.copyWith(
        status: nextStatus,
        completedAtUtc: nextCompletedAt,
        clearCompletedAt: clearCompleted,
        lifecycle: nextLifecycle,
      );
      await planning.saveGoal(updated);
      return updated;
    });
  }

  /// Evaluates deterministic progress for a [Goal] without double-counting tasks
  /// shared across linked projects and direct goal task links.
  Future<GoalProgressSummary> evaluateGoalProgressSummary(String goalId) async {
    final goal = await planning.findGoalById(goalId);
    if (goal == null) {
      throw NotFoundException('Goal "$goalId" not found.');
    }
    final milestones = await planning.listMilestonesForGoal(goal.id);
    final activeMilestones = milestones
        .where((m) => m.lifecycle.deletedAtUtc == null)
        .toList();
    final completedMilestones = activeMilestones
        .where((m) => m.isCompleted)
        .length;
    final projects = await planning.listProjects(includeArchived: true);
    final linkedProjectIds = projects
        .where((p) => p.goalId == goal.id)
        .map((p) => p.id)
        .toSet();
    final allTasks = await planning.listTasks(includeArchived: true);
    final evidence = await planning.listGoalEvidence(goal.id);
    final evidenceTaskIds = evidence
        .where((e) => e.taskId != null)
        .map((e) => e.taskId!)
        .toSet();

    // Deduplicate linked tasks strictly by task.id so direct + project links never double-count.
    final uniqueTasks = <String, TaskItem>{};
    for (final t in allTasks) {
      if (t.status == TaskStatus.cancelled) continue;
      if (t.linkedGoalId == goal.id ||
          (t.projectId != null && linkedProjectIds.contains(t.projectId)) ||
          evidenceTaskIds.contains(t.id)) {
        uniqueTasks[t.id] = t;
      }
    }
    final uniqueDoneCount = uniqueTasks.values
        .where((t) => t.status == TaskStatus.completed)
        .length;

    final eval = goal.evaluateProgress(
      activeMilestones,
      linkedTasksTotal: uniqueTasks.length,
      linkedTasksCompleted: uniqueDoneCount,
    );
    return GoalProgressSummary(
      goalId: goal.id,
      percent: eval.percent,
      isManual: eval.isManual,
      explanation: eval.explanation,
      milestonesTotal: activeMilestones.length,
      milestonesCompleted: completedMilestones,
      uniqueLinkedProjectCount: linkedProjectIds.length,
      uniqueLinkedTaskCount: uniqueTasks.length,
      uniqueLinkedTaskCompletedCount: uniqueDoneCount,
      evidenceCount: evidence.length,
    );
  }

  /// Evaluates deterministic progress and effort comparison for one [Project].
  Future<ProjectProgressSummary> evaluateProjectProgressSummary(
    String projectId, {
    required DateTime nowUtc,
  }) async {
    final project = await planning.findProjectById(projectId);
    if (project == null) {
      throw NotFoundException('Project "$projectId" not found.');
    }
    final tasks = (await planning.listTasksForProject(projectId))
        .where((t) => t.status != TaskStatus.cancelled)
        .toList();
    final deps = await planning.listAllTaskDependencies();
    final allTasks = await planning.listTasks();
    final taskById = {for (final t in allTasks) t.id: t};

    var completed = 0;
    var blocked = 0;
    var overdue = 0;
    var planned = project.plannedEffortMinutes ?? 0;
    var actual = project.actualEffortMinutes ?? 0;
    final hasTaskEfforts = tasks.any(
      (t) => t.plannedEffortMinutes != null || t.actualEffortMinutes != null,
    );
    if (hasTaskEfforts) {
      planned = tasks.fold<int>(0, (s, t) => s + (t.plannedEffortMinutes ?? 0));
      actual = tasks.fold<int>(0, (s, t) => s + (t.actualEffortMinutes ?? 0));
    }

    for (final t in tasks) {
      if (t.status == TaskStatus.completed) {
        completed++;
        continue;
      }
      if (t.isOverdueAt(nowUtc)) overdue++;
      final hasOpenDep = deps.any((d) {
        if (d.taskId != t.id) return false;
        final upstream = taskById[d.dependsOnTaskId];
        return upstream != null && upstream.status != TaskStatus.completed;
      });
      if (t.status == TaskStatus.blocked || hasOpenDep) blocked++;
    }

    final pct = tasks.isEmpty
        ? (project.status == ProjectStatus.completed ? 100.0 : 0.0)
        : (completed / tasks.length) * 100.0;
    final basis = tasks.isEmpty
        ? '0% (no active tasks yet — effort logged does not fabricate completion)'
        : '${pct.toStringAsFixed(1)}% ($completed/${tasks.length} tasks done • Est ${planned}m vs Act ${actual}m)';

    return ProjectProgressSummary(
      projectId: project.id,
      totalTasks: tasks.length,
      completedTasks: completed,
      blockedTasks: blocked,
      overdueTasks: overdue,
      plannedEffortMinutes: planned,
      actualEffortMinutes: actual,
      percent: pct,
      explanation: basis,
    );
  }

  /// Computes cross-module Goals, Milestones, Projects, and Tasks reconciliation.
  Future<PlanningReconciliationSummary> computePlanningReconciliation({
    required LocalDate today,
    required DateTime nowUtc,
  }) async {
    final goals = await planning.listGoals(
      includeArchived: true,
      includeDeleted: true,
    );
    final milestones = await planning.listAllMilestones(
      includeArchived: true,
      includeDeleted: true,
    );
    final projects = await planning.listProjects(
      includeArchived: true,
      includeDeleted: true,
    );
    final tasks = await planning.listTasks(
      includeArchived: true,
      includeDeleted: true,
    );
    final deps = await planning.listAllTaskDependencies();
    final activeTaskMap = {
      for (final t in tasks)
        if (t.lifecycle.deletedAtUtc == null &&
            t.lifecycle.archivedAtUtc == null)
          t.id: t,
    };

    var activeGoals = 0;
    var completedGoals = 0;
    var goalTemplates = 0;
    var archivedCount = 0;
    var trashedCount = 0;
    for (final g in goals) {
      if (g.lifecycle.deletedAtUtc != null) {
        trashedCount++;
      } else if (g.lifecycle.archivedAtUtc != null) {
        archivedCount++;
      } else if (g.isTemplate) {
        goalTemplates++;
      } else {
        activeGoals++;
        if (g.status == GoalStatus.completed) completedGoals++;
      }
    }

    final activeMilestones = milestones
        .where(
          (m) =>
              m.lifecycle.deletedAtUtc == null &&
              m.lifecycle.archivedAtUtc == null,
        )
        .toList();
    final completedMilestones = activeMilestones
        .where((m) => m.isCompleted)
        .length;

    var activeProjects = 0;
    var completedProjects = 0;
    for (final p in projects) {
      if (p.lifecycle.deletedAtUtc != null) {
        trashedCount++;
      } else if (p.lifecycle.archivedAtUtc != null) {
        archivedCount++;
      } else {
        activeProjects++;
        if (p.status == ProjectStatus.completed) completedProjects++;
      }
    }

    var activeTasks = 0;
    var todayTasks = 0;
    var upcomingTasks = 0;
    var overdueTasks = 0;
    var blockedTasks = 0;
    var completedTasks = 0;
    var plannedMinutes = 0;
    var actualMinutes = 0;

    for (final t in tasks) {
      if (t.lifecycle.deletedAtUtc != null) {
        trashedCount++;
        continue;
      }
      if (t.lifecycle.archivedAtUtc != null) {
        archivedCount++;
        continue;
      }
      plannedMinutes += t.plannedEffortMinutes ?? 0;
      actualMinutes += t.actualEffortMinutes ?? 0;
      if (t.status == TaskStatus.completed) {
        completedTasks++;
        continue;
      }
      if (t.status == TaskStatus.cancelled) continue;
      activeTasks++;

      final dueLocal = t.deadlineUtc == null
          ? t.scheduledDate
          : LocalDate(
              t.deadlineUtc!.toLocal().year,
              t.deadlineUtc!.toLocal().month,
              t.deadlineUtc!.toLocal().day,
            );
      if (t.isOverdueAt(nowUtc)) {
        overdueTasks++;
      } else if (dueLocal != null) {
        final cmp = dueLocal.compareTo(today);
        if (cmp == 0) {
          todayTasks++;
        } else if (cmp > 0) {
          upcomingTasks++;
        }
      }

      final hasOpenDep = deps.any((d) {
        if (d.taskId != t.id) return false;
        final up = activeTaskMap[d.dependsOnTaskId];
        return up != null && up.status != TaskStatus.completed;
      });
      if (t.status == TaskStatus.blocked || hasOpenDep) {
        blockedTasks++;
      }
    }

    final basis =
        'Goals: $completedGoals/$activeGoals done ($completedMilestones/${activeMilestones.length} milestones) • '
        'Projects: $completedProjects/$activeProjects done • '
        'Tasks: $activeTasks open ($overdueTasks overdue, $blockedTasks blocked, $completedTasks done) • '
        'Effort Est ${plannedMinutes}m vs Act ${actualMinutes}m.';

    return PlanningReconciliationSummary(
      activeGoalsCount: activeGoals,
      completedGoalsCount: completedGoals,
      goalTemplatesCount: goalTemplates,
      milestonesTotal: activeMilestones.length,
      milestonesCompleted: completedMilestones,
      activeProjectsCount: activeProjects,
      completedProjectsCount: completedProjects,
      activeTasksCount: activeTasks,
      todayTasksCount: todayTasks,
      upcomingTasksCount: upcomingTasks,
      overdueTasksCount: overdueTasks,
      blockedTasksCount: blockedTasks,
      completedTasksCount: completedTasks,
      totalPlannedEffortMinutes: plannedMinutes,
      totalActualEffortMinutes: actualMinutes,
      archivedItemsCount: archivedCount,
      trashedItemsCount: trashedCount,
      calculationBasis: basis,
    );
  }

  /// Archives and restores an activity atomically via LifecycleMetadata.
  Future<ActivityDefinition> setActivityArchived({
    required String activityId,
    required bool archived,
    required DateTime nowUtc,
  }) {
    return tx.runInTransaction(() async {
      final existing = await activities.findActivityById(activityId);
      if (existing == null) {
        throw NotFoundException('Activity "$activityId" not found.');
      }
      final nextLifecycle = archived
          ? existing.lifecycle.archive(nowUtc)
          : existing.lifecycle.restore(nowUtc);
      final updated = existing.copyWith(
        status: archived
            ? ActivityExecutionStatus.archived
            : ActivityExecutionStatus.planned,
        lifecycle: nextLifecycle,
      );
      await activities.saveActivity(updated);
      return updated;
    });
  }

  /// Moves an activity to Trash (soft-delete) or restores it from Archive/Trash.
  Future<ActivityDefinition> setActivityTrashed({
    required String activityId,
    required bool trashed,
    required DateTime nowUtc,
  }) {
    return tx.runInTransaction(() async {
      final existing = await activities.findActivityById(activityId);
      if (existing == null) {
        throw NotFoundException('Activity "$activityId" not found.');
      }
      final nextLifecycle = trashed
          ? existing.lifecycle.softDelete(nowUtc)
          : existing.lifecycle.restore(nowUtc);
      final updated = existing.copyWith(
        status: trashed
            ? ActivityExecutionStatus.cancelled
            : ActivityExecutionStatus.planned,
        lifecycle: nextLifecycle,
      );
      await activities.saveActivity(updated);
      return updated;
    });
  }

  /// Atomically persists an activity with optional recurrence rule, tags, and custom fields.
  Future<ActivityDefinition> saveActivityBundle({
    required ActivityDefinition activity,
    required DateTime nowUtc,
    RecurrenceRule? recurrenceRule,
    List<String>? tagIds,
    List<ActivityCustomFieldValue>? customFieldValues,
  }) {
    return tx.runInTransaction(() async {
      if (recurrenceRule != null) {
        await activities.saveRecurrenceRule(recurrenceRule);
      }
      await activities.saveActivity(activity);
      if (tagIds != null) {
        await activities.setActivityTags(
          activityId: activity.id,
          tagIds: tagIds,
          nowUtc: nowUtc,
        );
      }
      if (customFieldValues != null) {
        await activities.setActivityCustomFieldValues(
          activityId: activity.id,
          values: customFieldValues,
        );
      }
      return activity;
    });
  }

  /// Completes or logs a measured value for [activityId] on [localDate].
  ///
  /// Materializes the date occurrence if absent, updates status atomically, and
  /// appends an immutable [ActivityCompletionEvent] snapshot.
  Future<ActivityOccurrence> completeActivityForDate({
    required String activityId,
    required LocalDate localDate,
    required DateTime nowUtc,
    double? value,
  }) {
    return tx.runInTransaction(() async {
      final def = await activities.findActivityById(activityId);
      if (def == null) {
        throw NotFoundException('Activity "$activityId" not found.');
      }
      if (def.isTemplate) {
        throw const ValidationException(
          'Templates cannot be completed directly; create an activity from the template first.',
        );
      }
      if (value != null) {
        def.measurement.validateValue(value);
      }

      final existingOccurrences = await activities.listOccurrencesForActivity(
        activityId,
      );
      final existing = existingOccurrences
          .where(
            (o) => o.localDate == localDate && o.lifecycle.deletedAtUtc == null,
          )
          .firstOrNull;

      final targetOcc =
          existing ??
          ActivityOccurrence(
            id: ids.nextId(),
            activityId: def.id,
            localDate: localDate,
            scheduledUtc: nowUtc.toUtc(),
            status: ActivityExecutionStatus.planned,
            lifecycle: LifecycleMetadata.created(nowUtc),
          );

      final completed = targetOcc.complete(
        nowUtc: nowUtc,
        value: value,
        measurement: def.measurement,
      );
      await activities.saveOccurrence(completed);
      await activities.recordCompletionEvent(
        ActivityCompletionEvent(
          id: ids.nextId(),
          activityId: def.id,
          occurrenceId: completed.id,
          completedAtUtc: nowUtc.toUtc(),
          titleSnapshot: def.title,
          unitSnapshot: def.measurement.unit,
          numericValue: completed.recordedValue,
        ),
      );
      if (def.kind == ActivityKind.oneTime &&
          def.status != ActivityExecutionStatus.completed) {
        await activities.saveActivity(
          def.copyWith(
            status: ActivityExecutionStatus.completed,
            lifecycle: def.lifecycle.touch(nowUtc),
          ),
        );
      }
      return completed;
    });
  }

  /// Marks an activity occurrence as skipped on [localDate] without fabricating completions.
  Future<ActivityOccurrence> skipActivityForDate({
    required String activityId,
    required LocalDate localDate,
    required DateTime nowUtc,
  }) {
    return tx.runInTransaction(() async {
      final def = await activities.findActivityById(activityId);
      if (def == null) {
        throw NotFoundException('Activity "$activityId" not found.');
      }
      final existingOccurrences = await activities.listOccurrencesForActivity(
        activityId,
      );
      final existing = existingOccurrences
          .where(
            (o) => o.localDate == localDate && o.lifecycle.deletedAtUtc == null,
          )
          .firstOrNull;
      final skipped = existing == null
          ? ActivityOccurrence(
              id: ids.nextId(),
              activityId: def.id,
              localDate: localDate,
              scheduledUtc: nowUtc.toUtc(),
              status: ActivityExecutionStatus.skipped,
              lifecycle: LifecycleMetadata.created(nowUtc),
            )
          : ActivityOccurrence(
              id: existing.id,
              activityId: existing.activityId,
              localDate: existing.localDate,
              scheduledUtc: existing.scheduledUtc,
              status: ActivityExecutionStatus.skipped,
              recordedValue: existing.recordedValue,
              lifecycle: existing.lifecycle.touch(nowUtc),
            );
      await activities.saveOccurrence(skipped);
      return skipped;
    });
  }

  /// Starts a persisted timestamped session for [activityId], blocking duplicates
  /// and capturing immutable parent snapshots so template edits never corrupt history.
  Future<ActivitySession> startActivitySession({
    required String activityId,
    required DateTime nowUtc,
    int? plannedDurationMinutes,
    String timezoneName = 'UTC',
    String notes = '',
    String? idempotencyKey,
  }) {
    return tx.runInTransaction(() async {
      final def = await activities.findActivityById(activityId);
      if (def == null) {
        throw NotFoundException('Activity "$activityId" not found.');
      }
      if (def.isTemplate) {
        throw const ValidationException(
          'Templates cannot host active activity sessions; instantiate a real activity first.',
        );
      }
      if (def.lifecycle.deletedAtUtc != null ||
          def.lifecycle.archivedAtUtc != null) {
        throw const InvalidStateTransitionException(
          'Archived or trashed activities cannot start new timer sessions.',
        );
      }
      final normalizedKey =
          (idempotencyKey == null || idempotencyKey.trim().isEmpty)
          ? null
          : idempotencyKey.trim();
      if (normalizedKey != null) {
        final dup = await activities.findSessionTransitionByIdempotencyKey(
          normalizedKey,
        );
        if (dup != null) {
          final existingSession = await activities.findActivitySessionById(
            dup.sessionId,
          );
          if (existingSession != null) {
            if (existingSession.activityId != activityId) {
              throw const ValidationException(
                'Idempotency key is already bound to another activity.',
              );
            }
            return existingSession;
          }
        }
      }
      final existing = await activities.listSessionsForActivity(activityId);
      if (existing.any((s) => s.isOpen)) {
        throw const InvalidStateTransitionException(
          'An active, paused, or unrecovered session already exists for this activity.',
        );
      }
      final utc = nowUtc.toUtc();
      final planned =
          plannedDurationMinutes ??
          (def.measurement.kind == MeasurementKind.duration &&
                  def.measurement.targetValue != null &&
                  def.measurement.targetValue! >= 1
              ? def.measurement.targetValue!.round()
              : null);
      final session = ActivitySession(
        id: ids.nextId(),
        activityId: activityId,
        titleSnapshot: def.title,
        unitSnapshot: def.measurement.unit,
        plannedDurationMinutes: planned,
        status: ActivitySessionStatus.active,
        startedAtUtc: utc,
        accumulatedActiveSeconds: 0,
        lastResumedAtUtc: utc,
        lastHeartbeatUtc: utc,
        timezoneName: timezoneName,
        notesSnapshot: notes,
        updatedAtUtc: utc,
      );
      await activities.saveActivitySession(session);
      await activities.appendSessionTransition(
        ActivitySessionTransition(
          id: ids.nextId(),
          sessionId: session.id,
          kind: ActivitySessionTransitionKind.started,
          occurredAtUtc: utc,
          note: 'Started timer (${def.title})',
          idempotencyKey: normalizedKey,
        ),
      );
      return session;
    });
  }

  /// Pauses a running [ActivitySession] and commits verified elapsed seconds.
  Future<ActivitySession> pauseActivitySession({
    required String sessionId,
    required DateTime nowUtc,
  }) {
    return tx.runInTransaction(() async {
      final current = await activities.findActivitySessionById(sessionId);
      if (current == null) {
        throw NotFoundException('Session "$sessionId" not found.');
      }
      final res = current.pause(nowUtc);
      await activities.saveActivitySession(res.session);
      await activities.appendSessionTransition(
        ActivitySessionTransition(
          id: ids.nextId(),
          sessionId: res.session.id,
          kind: ActivitySessionTransitionKind.paused,
          occurredAtUtc: nowUtc.toUtc(),
          deltaActiveSeconds: res.deltaActiveSeconds,
          note: 'Paused (+${res.deltaActiveSeconds}s verified)',
        ),
      );
      return res.session;
    });
  }

  /// Resumes a paused [ActivitySession] without losing pre-pause verified minutes.
  Future<ActivitySession> resumeActivitySession({
    required String sessionId,
    required DateTime nowUtc,
  }) {
    return tx.runInTransaction(() async {
      final current = await activities.findActivitySessionById(sessionId);
      if (current == null) {
        throw NotFoundException('Session "$sessionId" not found.');
      }
      final res = current.resume(nowUtc);
      await activities.saveActivitySession(res.session);
      await activities.appendSessionTransition(
        ActivitySessionTransition(
          id: ids.nextId(),
          sessionId: res.session.id,
          kind: ActivitySessionTransitionKind.resumed,
          occurredAtUtc: nowUtc.toUtc(),
          deltaPausedSeconds: res.deltaPausedSeconds,
          note: 'Resumed after ${res.deltaPausedSeconds}s paused',
        ),
      );
      return res.session;
    });
  }

  /// Persists a periodic durability heartbeat on an active [ActivitySession].
  Future<ActivitySession> recordActivitySessionHeartbeat({
    required String sessionId,
    required DateTime nowUtc,
  }) {
    return tx.runInTransaction(() async {
      final current = await activities.findActivitySessionById(sessionId);
      if (current == null || current.status != ActivitySessionStatus.active) {
        return current ??
            (throw NotFoundException('Session "$sessionId" not found.'));
      }
      final hb = current.recordHeartbeat(nowUtc);
      await activities.saveActivitySession(hb.session);
      if (hb.clockAnomaly) {
        await activities.appendSessionTransition(
          ActivitySessionTransition(
            id: ids.nextId(),
            sessionId: hb.session.id,
            kind: ActivitySessionTransitionKind.interruptedDetected,
            occurredAtUtc: nowUtc.toUtc(),
            note: hb.session.interruptionReason ?? 'Clock skew detected.',
          ),
        );
      }
      return hb.session;
    });
  }

  /// Explicitly cancels an open or unrecovered [ActivitySession] preserving history.
  Future<ActivitySession> cancelActivitySession({
    required String sessionId,
    required DateTime nowUtc,
    String note = 'Cancelled by user',
  }) {
    return tx.runInTransaction(() async {
      final current = await activities.findActivitySessionById(sessionId);
      if (current == null) {
        throw NotFoundException('Session "$sessionId" not found.');
      }
      final cancelled = current.cancel(nowUtc);
      await activities.saveActivitySession(cancelled);
      await activities.appendSessionTransition(
        ActivitySessionTransition(
          id: ids.nextId(),
          sessionId: cancelled.id,
          kind: ActivitySessionTransitionKind.cancelled,
          occurredAtUtc: nowUtc.toUtc(),
          note: note,
        ),
      );
      return cancelled;
    });
  }

  /// Idempotent startup sweep converting abandoned active sessions into `needsRecovery`.
  ///
  /// Preserves verified active seconds up to the last heartbeat without ever
  /// fabricating elapsed offline/crash duration as verified activity time.
  Future<int> recoverInterruptedActivitySessionsOnStartup(
    DateTime recoveryNowUtc,
  ) {
    return tx.runInTransaction(() async {
      final utc = recoveryNowUtc.toUtc();
      final openSessions = await activities.listOpenActivitySessions();
      var recoveredCount = 0;
      for (final s in openSessions) {
        if (s.status != ActivitySessionStatus.active) continue;
        final anchorMs =
            (s.lastHeartbeatUtc ?? s.lastResumedAtUtc ?? s.startedAtUtc)
                .millisecondsSinceEpoch;
        final idemKey = 'act_recovery:${s.id}:${s.version}:$anchorMs';
        final existingTransition = await activities
            .findSessionTransitionByIdempotencyKey(idemKey);
        if (existingTransition != null) continue;

        final recovered = s.detectCrashOrInterruption(utc);
        await activities.saveActivitySession(recovered);
        await activities.appendSessionTransition(
          ActivitySessionTransition(
            id: ids.nextId(),
            sessionId: recovered.id,
            kind: ActivitySessionTransitionKind.interruptedDetected,
            occurredAtUtc: utc,
            deltaActiveSeconds:
                recovered.accumulatedActiveSeconds - s.accumulatedActiveSeconds,
            uncertainSeconds: recovered.uncertainGapSeconds,
            note:
                recovered.interruptionReason ??
                'Interrupted active timer recovered safely on startup.',
            idempotencyKey: idemKey,
          ),
        );
        recoveredCount++;
      }
      return recoveredCount;
    });
  }

  /// Resolves an interrupted [needsRecovery] session according to explicit user intent.
  Future<ActivitySession> resolveRecoveredActivitySession({
    required String sessionId,
    required ActivitySessionRecoveryResolution resolution,
    required DateTime nowUtc,
    int? manualActiveSeconds,
    String? correctionReason,
    bool completeOccurrence = false,
    LocalDate? localDate,
    String? idempotencyKey,
  }) {
    return tx.runInTransaction(() async {
      final current = await activities.findActivitySessionById(sessionId);
      if (current == null) {
        throw NotFoundException('Session "$sessionId" not found.');
      }
      final normalizedKey =
          (idempotencyKey == null || idempotencyKey.trim().isEmpty)
          ? null
          : idempotencyKey.trim();
      if (normalizedKey != null) {
        final dup = await activities.findSessionTransitionByIdempotencyKey(
          normalizedKey,
        );
        if (dup != null && dup.sessionId == sessionId) {
          return current;
        }
      }
      final previousVerified = current
          .verifiedActiveDurationAt(nowUtc)
          .inSeconds;
      final resolved = current.resolveRecovery(
        resolution: resolution,
        nowUtc: nowUtc,
        manualActiveSeconds: manualActiveSeconds,
        correctionReasonOverride: correctionReason,
      );
      await activities.saveActivitySession(resolved);

      final kind = switch (resolution) {
        ActivitySessionRecoveryResolution.continuedActive =>
          ActivitySessionTransitionKind.recoveredContinue,
        ActivitySessionRecoveryResolution.confirmedActive =>
          ActivitySessionTransitionKind.confirmedGap,
        ActivitySessionRecoveryResolution.manualCorrected =>
          ActivitySessionTransitionKind.corrected,
        ActivitySessionRecoveryResolution.cancelled =>
          ActivitySessionTransitionKind.cancelled,
        ActivitySessionRecoveryResolution.discardedGap =>
          ActivitySessionTransitionKind.recoveredFinish,
      };
      await activities.appendSessionTransition(
        ActivitySessionTransition(
          id: ids.nextId(),
          sessionId: resolved.id,
          kind: kind,
          occurredAtUtc: nowUtc.toUtc(),
          note: 'Recovery resolution: ${resolution.name}',
          idempotencyKey: normalizedKey,
        ),
      );
      if (resolution == ActivitySessionRecoveryResolution.manualCorrected &&
          resolved.correctedActiveSeconds != null) {
        await activities.recordSessionCorrection(
          ActivitySessionCorrection(
            id: ids.nextId(),
            sessionId: resolved.id,
            previousActiveSeconds: previousVerified,
            newActiveSeconds: resolved.correctedActiveSeconds!,
            reason: resolved.correctionReason ?? 'Recovered session correction',
            correctedAtUtc: nowUtc.toUtc(),
          ),
        );
      }
      if (completeOccurrence &&
          resolved.status == ActivitySessionStatus.completed) {
        await _completeLinkedActivityFromSession(
          resolved,
          endUtc: nowUtc.toUtc(),
          localDate: localDate,
        );
      }
      return resolved;
    });
  }

  /// Applies an explicit manual duration correction with immutable audit trail.
  Future<({ActivitySession session, ActivitySessionCorrection correction})>
  correctActivitySessionDuration({
    required String sessionId,
    required int newActiveSeconds,
    required String reason,
    required DateTime nowUtc,
  }) {
    return tx.runInTransaction(() async {
      final current = await activities.findActivitySessionById(sessionId);
      if (current == null) {
        throw NotFoundException('Session "$sessionId" not found.');
      }
      final prevSec = current.verifiedActiveDurationAt(nowUtc).inSeconds;
      final updated = current.applyManualCorrection(
        newActiveSeconds: newActiveSeconds,
        reason: reason,
        nowUtc: nowUtc,
      );
      final correction = ActivitySessionCorrection(
        id: ids.nextId(),
        sessionId: updated.id,
        previousActiveSeconds: prevSec,
        newActiveSeconds: updated.correctedActiveSeconds ?? newActiveSeconds,
        reason: updated.correctionReason ?? reason,
        correctedAtUtc: nowUtc.toUtc(),
      );
      await activities.saveActivitySession(updated);
      await activities.recordSessionCorrection(correction);
      await activities.appendSessionTransition(
        ActivitySessionTransition(
          id: ids.nextId(),
          sessionId: updated.id,
          kind: ActivitySessionTransitionKind.corrected,
          occurredAtUtc: nowUtc.toUtc(),
          note:
              'Manual correction -> ${correction.newActiveSeconds}s ($reason)',
        ),
      );
      return (session: updated, correction: correction);
    });
  }

  /// Finishes a running or paused [ActivitySession] using verified active duration.
  Future<ActivitySession> stopActivitySession({
    required String sessionId,
    required DateTime nowUtc,
    bool completeOccurrence = false,
    LocalDate? localDate,
  }) {
    return tx.runInTransaction(() async {
      final active = await activities.findActivitySessionById(sessionId);
      if (active == null) {
        throw NotFoundException('Session "$sessionId" not found.');
      }
      final finished = active.finish(nowUtc);
      await activities.saveActivitySession(finished.session);
      await activities.appendSessionTransition(
        ActivitySessionTransition(
          id: ids.nextId(),
          sessionId: finished.session.id,
          kind: ActivitySessionTransitionKind.recoveredFinish,
          occurredAtUtc: nowUtc.toUtc(),
          deltaActiveSeconds: finished.deltaActiveSeconds,
          deltaPausedSeconds: finished.deltaPausedSeconds,
          note:
              'Completed (${finished.session.verifiedActiveDurationAt(nowUtc).inMinutes}m verified active)',
        ),
      );
      if (completeOccurrence) {
        await _completeLinkedActivityFromSession(
          finished.session,
          endUtc: nowUtc.toUtc(),
          localDate: localDate,
        );
      }
      return finished.session;
    });
  }

  Future<void> _completeLinkedActivityFromSession(
    ActivitySession session, {
    required DateTime endUtc,
    LocalDate? localDate,
  }) async {
    final def = await activities.findActivityById(session.activityId);
    if (def == null ||
        def.isTemplate ||
        def.lifecycle.deletedAtUtc != null ||
        def.lifecycle.archivedAtUtc != null) {
      return;
    }
    final activeMinutes =
        session.verifiedActiveDurationAt(endUtc).inSeconds / 60.0;
    final measuredValue = def.measurement.kind == MeasurementKind.duration
        ? activeMinutes.clamp(
            def.measurement.minValue,
            def.measurement.maxValue ?? double.infinity,
          )
        : null;
    final localNow = endUtc.toLocal();
    final targetDate =
        localDate ?? LocalDate(localNow.year, localNow.month, localNow.day);
    await completeActivityForDate(
      activityId: def.id,
      localDate: targetDate,
      nowUtc: endUtc,
      value: measuredValue,
    );
  }

  /// Creates a non-template activity instance cloned from a saved template.
  Future<ActivityDefinition> instantiateActivityFromTemplate({
    required String templateId,
    required DateTime nowUtc,
    String? titleOverride,
  }) {
    return tx.runInTransaction(() async {
      final template = await activities.findActivityById(templateId);
      if (template == null) {
        throw NotFoundException('Template "$templateId" not found.');
      }
      final newId = ids.nextId();
      String? copiedRuleId;
      if (template.recurrenceRuleId != null) {
        final rule = await activities.findRecurrenceRuleById(
          template.recurrenceRuleId!,
        );
        if (rule != null) {
          copiedRuleId = ids.nextId();
          await activities.saveRecurrenceRule(
            RecurrenceRule(
              id: copiedRuleId,
              frequency: rule.frequency,
              interval: rule.interval,
              startLocalDate: rule.startLocalDate,
              wallTime: rule.wallTime,
              ianaTimezone: rule.ianaTimezone,
              untilLocalDate: rule.untilLocalDate,
              byWeekdays: rule.byWeekdays,
              byMonthDay: rule.byMonthDay,
              byNthWeekday: rule.byNthWeekday,
              excludedDates: rule.excludedDates,
            ),
          );
        }
      }
      final created = ActivityDefinition(
        id: newId,
        title: titleOverride ?? template.title,
        description: template.description,
        kind: template.kind,
        measurement: template.measurement,
        categoryId: template.categoryId,
        recurrenceRuleId: copiedRuleId,
        status: ActivityExecutionStatus.planned,
        isTemplate: false,
        lifecycle: LifecycleMetadata.created(nowUtc),
      );
      await activities.saveActivity(created);
      final tags = await activities.listTagsForActivity(template.id);
      if (tags.isNotEmpty) {
        await activities.setActivityTags(
          activityId: created.id,
          tagIds: tags.map((t) => t.id).toList(),
          nowUtc: nowUtc,
        );
      }
      return created;
    });
  }

  /// Reconciles deterministic counts and per-unit totals from persisted records.
  Future<ActivityReconciliationSummary> computeActivityReconciliation({
    required LocalDate today,
  }) async {
    final allDefs = await activities.listActivities(
      includeArchived: true,
      includeDeleted: true,
    );
    final occurrences = await activities.listAllOccurrences();
    final events = await activities.listAllCompletionEvents();
    final sessions = await activities.listAllSessions();

    final defById = {for (final d in allDefs) d.id: d};

    var activeCount = 0;
    var habitCount = 0;
    var templateCount = 0;
    var archivedCount = 0;
    var trashedCount = 0;

    for (final d in allDefs) {
      if (d.lifecycle.deletedAtUtc != null) {
        trashedCount++;
      } else if (d.lifecycle.archivedAtUtc != null) {
        archivedCount++;
      } else if (d.isTemplate) {
        templateCount++;
      } else {
        activeCount++;
        if (d.kind == ActivityKind.habit) habitCount++;
      }
    }

    final completedOccurrences = occurrences
        .where((o) => o.status == ActivityExecutionStatus.completed)
        .toList();
    final completedToday = completedOccurrences
        .where((o) => o.localDate == today)
        .length;

    final nowUtc = DateTime.now().toUtc();
    var activeTimers = 0;
    var pausedTimers = 0;
    var needsRecoveryTimers = 0;
    var totalSessionDuration = Duration.zero;
    for (final s in sessions) {
      if (s.status == ActivitySessionStatus.active) {
        activeTimers++;
      } else if (s.status == ActivitySessionStatus.paused) {
        pausedTimers++;
      } else if (s.status == ActivitySessionStatus.needsRecovery) {
        needsRecoveryTimers++;
      } else if (s.status == ActivitySessionStatus.completed) {
        totalSessionDuration += s.verifiedActiveDurationAt(nowUtc);
      }
    }

    // Group measured values strictly by (MeasurementKind, unit) so incompatible units never sum.
    final grouped = <String, List<MeasurementValue>>{};
    for (final occ in completedOccurrences) {
      if (occ.recordedValue == null) continue;
      final def = defById[occ.activityId];
      if (def == null) continue;
      final key = '${def.measurement.kind.name}:${def.measurement.unit}';
      grouped
          .putIfAbsent(key, () => [])
          .add(
            MeasurementValue(
              kind: def.measurement.kind,
              unit: def.measurement.unit,
              numericValue: occ.recordedValue!,
            ),
          );
    }

    final unitTotals = <String, double>{};
    for (final entry in grouped.entries) {
      final sum = MeasurementValue.sumSameUnit(entry.value);
      unitTotals['${sum.kind.name} (${sum.unit})'] = sum.numericValue;
    }

    return ActivityReconciliationSummary(
      activeCount: activeCount,
      habitCount: habitCount,
      templateCount: templateCount,
      archivedCount: archivedCount,
      trashedCount: trashedCount,
      completedTodayCount: completedToday,
      completedOccurrencesCount: completedOccurrences.length,
      totalCompletionEvents: events.length,
      activeTimerCount: activeTimers,
      pausedTimerCount: pausedTimers,
      needsRecoverySessionCount: needsRecoveryTimers,
      totalTrackedSessionDuration: totalSessionDuration,
      unitTotals: unitTotals,
    );
  }
}
