import 'dart:math' as math;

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

/// Deterministic reconciliation snapshot derived from canonical Activity records.
final class ActivityReconciliationSummary {
  const ActivityReconciliationSummary({
    required this.activeCount,
    required this.habitCount,
    required this.templateCount,
    required this.archivedCount,
    required this.trashedCount,
    required this.completedTodayCount,
    required this.completedOccurrencesCount,
    required this.totalCompletionEvents,
    required this.activeTimerCount,
    required this.totalTrackedSessionDuration,
    required this.unitTotals,
  });

  final int activeCount;
  final int habitCount;
  final int templateCount;
  final int archivedCount;
  final int trashedCount;
  final int completedTodayCount;
  final int completedOccurrencesCount;
  final int totalCompletionEvents;
  final int activeTimerCount;
  final Duration totalTrackedSessionDuration;
  final Map<String, double> unitTotals;
}

/// Deterministic progress and study-vs-mastery summary across the Learning Center.
final class LearningReconciliationSummary {
  const LearningReconciliationSummary({
    required this.spacesCount,
    required this.activeItemsCount,
    required this.pathsCount,
    required this.coursesCount,
    required this.lessonsAndTopicsCount,
    required this.completedItemsCount,
    required this.templatesCount,
    required this.archivedCount,
    required this.trashedCount,
    required this.totalStudyDuration,
    required this.totalRevisionDuration,
    required this.totalSessionCount,
    required this.revisionSessionCount,
    required this.activeOrPausedSessionCount,
    required this.masteredItemsCount,
    required this.passedAssessmentsCount,
    required this.totalAssessmentsCount,
    required this.calculationBasis,
  });

  final int spacesCount;
  final int activeItemsCount;
  final int pathsCount;
  final int coursesCount;
  final int lessonsAndTopicsCount;
  final int completedItemsCount;
  final int templatesCount;
  final int archivedCount;
  final int trashedCount;
  final Duration totalStudyDuration;
  final Duration totalRevisionDuration;
  final int totalSessionCount;
  final int revisionSessionCount;
  final int activeOrPausedSessionCount;
  final int masteredItemsCount;
  final int passedAssessmentsCount;
  final int totalAssessmentsCount;
  final String calculationBasis;
}

/// Deterministic progress summary for one [Goal] without task double-counting.
final class GoalProgressSummary {
  const GoalProgressSummary({
    required this.goalId,
    required this.percent,
    required this.isManual,
    required this.explanation,
    required this.milestonesTotal,
    required this.milestonesCompleted,
    required this.uniqueLinkedProjectCount,
    required this.uniqueLinkedTaskCount,
    required this.uniqueLinkedTaskCompletedCount,
    required this.evidenceCount,
  });

  final String goalId;
  final double percent;
  final bool isManual;
  final String explanation;
  final int milestonesTotal;
  final int milestonesCompleted;
  final int uniqueLinkedProjectCount;
  final int uniqueLinkedTaskCount;
  final int uniqueLinkedTaskCompletedCount;
  final int evidenceCount;
}

/// Deterministic progress and effort summary for one [Project].
final class ProjectProgressSummary {
  const ProjectProgressSummary({
    required this.projectId,
    required this.totalTasks,
    required this.completedTasks,
    required this.blockedTasks,
    required this.overdueTasks,
    required this.plannedEffortMinutes,
    required this.actualEffortMinutes,
    required this.percent,
    required this.explanation,
  });

  final String projectId;
  final int totalTasks;
  final int completedTasks;
  final int blockedTasks;
  final int overdueTasks;
  final int plannedEffortMinutes;
  final int actualEffortMinutes;
  final double percent;
  final String explanation;
}

/// Deterministic aggregate summary across Goals, Milestones, Projects, and Tasks.
final class PlanningReconciliationSummary {
  const PlanningReconciliationSummary({
    required this.activeGoalsCount,
    required this.completedGoalsCount,
    required this.goalTemplatesCount,
    required this.milestonesTotal,
    required this.milestonesCompleted,
    required this.activeProjectsCount,
    required this.completedProjectsCount,
    required this.activeTasksCount,
    required this.todayTasksCount,
    required this.upcomingTasksCount,
    required this.overdueTasksCount,
    required this.blockedTasksCount,
    required this.completedTasksCount,
    required this.totalPlannedEffortMinutes,
    required this.totalActualEffortMinutes,
    required this.archivedItemsCount,
    required this.trashedItemsCount,
    required this.calculationBasis,
  });

  final int activeGoalsCount;
  final int completedGoalsCount;
  final int goalTemplatesCount;
  final int milestonesTotal;
  final int milestonesCompleted;
  final int activeProjectsCount;
  final int completedProjectsCount;
  final int activeTasksCount;
  final int todayTasksCount;
  final int upcomingTasksCount;
  final int overdueTasksCount;
  final int blockedTasksCount;
  final int completedTasksCount;
  final int totalPlannedEffortMinutes;
  final int totalActualEffortMinutes;
  final int archivedItemsCount;
  final int trashedItemsCount;
  final String calculationBasis;
}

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

  /// Starts a persisted timestamped session for [activityId], blocking duplicates.
  Future<ActivitySession> startActivitySession({
    required String activityId,
    required DateTime nowUtc,
    String notes = '',
  }) {
    return tx.runInTransaction(() async {
      final def = await activities.findActivityById(activityId);
      if (def == null) {
        throw NotFoundException('Activity "$activityId" not found.');
      }
      final existing = await activities.listSessionsForActivity(activityId);
      if (existing.any((s) => s.endedAtUtc == null)) {
        throw const InvalidStateTransitionException(
          'An active session is already running for this activity.',
        );
      }
      final session = ActivitySession(
        id: ids.nextId(),
        activityId: activityId,
        startedAtUtc: nowUtc.toUtc(),
        notesSnapshot: notes,
      );
      await activities.saveActivitySession(session);
      return session;
    });
  }

  /// Stops a running [ActivitySession] and optionally records an occurrence completion.
  Future<ActivitySession> stopActivitySession({
    required String sessionId,
    required DateTime nowUtc,
    bool completeOccurrence = false,
    LocalDate? localDate,
  }) {
    return tx.runInTransaction(() async {
      final all = await activities.listAllSessions();
      final active = all.where((s) => s.id == sessionId).firstOrNull;
      if (active == null) {
        throw NotFoundException('Session "$sessionId" not found.');
      }
      if (active.endedAtUtc != null) {
        throw const InvalidStateTransitionException(
          'Session is already stopped.',
        );
      }
      final endUtc = nowUtc.toUtc();
      final stopped = ActivitySession(
        id: active.id,
        activityId: active.activityId,
        startedAtUtc: active.startedAtUtc,
        endedAtUtc: endUtc,
        notesSnapshot: active.notesSnapshot,
      );
      await activities.saveActivitySession(stopped);

      if (completeOccurrence) {
        final def = await activities.findActivityById(active.activityId);
        if (def != null && !def.isTemplate) {
          final elapsedMinutes =
              endUtc.difference(active.startedAtUtc).inSeconds / 60.0;
          final measuredValue = def.measurement.kind == MeasurementKind.duration
              ? elapsedMinutes.clamp(
                  def.measurement.minValue,
                  def.measurement.maxValue ?? double.infinity,
                )
              : null;
          final localNow = endUtc.toLocal();
          final targetDate =
              localDate ??
              LocalDate(localNow.year, localNow.month, localNow.day);
          await completeActivityForDate(
            activityId: def.id,
            localDate: targetDate,
            nowUtc: endUtc,
            value: measuredValue,
          );
        }
      }
      return stopped;
    });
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

    var activeTimers = 0;
    var totalSessionDuration = Duration.zero;
    for (final s in sessions) {
      if (s.endedAtUtc == null) {
        activeTimers++;
      } else {
        totalSessionDuration += s.endedAtUtc!.difference(s.startedAtUtc);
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
      totalTrackedSessionDuration: totalSessionDuration,
      unitTotals: unitTotals,
    );
  }
}
