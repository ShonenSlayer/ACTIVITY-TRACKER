import 'dart:math' as math;

import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/validation/input_validators.dart';
import 'package:activity_learning_tracker/domain/entities/skill_competency.dart';

enum LearningItemKind {
  learningPath,
  subject,
  course,
  module,
  chapter,
  lesson,
  topic,
  subtopic,
  skill,
  exercise,
  assignment,
  practical,
  assessment,
  milestone,
  custom,
}

enum LearningRelationshipKind { contains, prerequisite, alternative, related }

enum LearningCompletionStatus { notStarted, inProgress, completed, archived }

enum LearningSessionStatus { active, paused, completed, cancelled }

enum LearningResourceType { link, attachment, book, video, note }

/// Top-level container grouping related learning items (optional; never forced).
final class LearningSpace {
  LearningSpace({
    required this.id,
    required String title,
    required this.lifecycle,
    this.description = '',
  }) : title = InputValidators.requireNonEmpty(
         title,
         field: 'learningSpace.title',
       ) {
    InputValidators.requireUuid(id, field: 'learningSpace.id');
  }

  final String id;
  final String title;
  final String description;
  final LifecycleMetadata lifecycle;

  LearningSpace copyWith({
    String? title,
    String? description,
    LifecycleMetadata? lifecycle,
  }) {
    return LearningSpace(
      id: id,
      title: title ?? this.title,
      description: description ?? this.description,
      lifecycle: lifecycle ?? this.lifecycle,
    );
  }
}

/// Flexible learning entity supporting standalone lessons as well as nested courses/paths.
final class LearningItem {
  LearningItem({
    required this.id,
    required String title,
    required this.kind,
    required this.lifecycle,
    this.spaceId,
    this.description = '',
    this.summaryNotes = '',
    this.customTypeLabel,
    this.status = LearningCompletionStatus.notStarted,
    this.masteryEvidenceCount = 0,
    this.estimatedMinutes,
    this.isOrdered = true,
    this.isTemplate = false,
    this.sortOrder = 0,
    this.linkedGoalId,
  }) : title = InputValidators.requireNonEmpty(
         title,
         field: 'learningItem.title',
       ) {
    InputValidators.requireUuid(id, field: 'learningItem.id');
    if (spaceId != null) {
      InputValidators.requireUuid(spaceId!, field: 'learningItem.spaceId');
    }
    if (linkedGoalId != null) {
      InputValidators.requireUuid(
        linkedGoalId!,
        field: 'learningItem.linkedGoalId',
      );
    }
    if (kind == LearningItemKind.custom &&
        (customTypeLabel == null || customTypeLabel!.trim().isEmpty)) {
      throw const ValidationException(
        'Custom learning items require a customTypeLabel.',
        field: 'learningItem.customTypeLabel',
      );
    }
    if (masteryEvidenceCount < 0) {
      throw const ValidationException(
        'masteryEvidenceCount cannot be negative.',
      );
    }
    if (estimatedMinutes != null && estimatedMinutes! < 0) {
      throw const ValidationException('estimatedMinutes cannot be negative.');
    }
  }

  final String id;
  final String? spaceId;
  final String title;
  final String description;
  final String summaryNotes;
  final LearningItemKind kind;
  final String? customTypeLabel;
  final LearningCompletionStatus status;
  final int masteryEvidenceCount;
  final int? estimatedMinutes;
  final bool isOrdered;
  final bool isTemplate;
  final int sortOrder;
  final String? linkedGoalId;
  final LifecycleMetadata lifecycle;

  /// Explicitly records mastery evidence (assessment, revision, or milestone) —
  /// study duration alone is NEVER treated as mastery.
  bool get hasMasteryEvidence => masteryEvidenceCount > 0;

  String get displayTypeLabel =>
      kind == LearningItemKind.custom && customTypeLabel != null
      ? customTypeLabel!
      : kind.name;

  LearningItem copyWith({
    String? spaceId,
    bool clearSpaceId = false,
    String? title,
    String? description,
    String? summaryNotes,
    LearningItemKind? kind,
    String? customTypeLabel,
    bool clearCustomTypeLabel = false,
    LearningCompletionStatus? status,
    int? masteryEvidenceCount,
    int? estimatedMinutes,
    bool clearEstimatedMinutes = false,
    bool? isOrdered,
    bool? isTemplate,
    int? sortOrder,
    String? linkedGoalId,
    bool clearLinkedGoalId = false,
    LifecycleMetadata? lifecycle,
  }) {
    return LearningItem(
      id: id,
      spaceId: clearSpaceId ? null : (spaceId ?? this.spaceId),
      title: title ?? this.title,
      description: description ?? this.description,
      summaryNotes: summaryNotes ?? this.summaryNotes,
      kind: kind ?? this.kind,
      customTypeLabel: clearCustomTypeLabel
          ? null
          : (customTypeLabel ?? this.customTypeLabel),
      status: status ?? this.status,
      masteryEvidenceCount: masteryEvidenceCount ?? this.masteryEvidenceCount,
      estimatedMinutes: clearEstimatedMinutes
          ? null
          : (estimatedMinutes ?? this.estimatedMinutes),
      isOrdered: isOrdered ?? this.isOrdered,
      isTemplate: isTemplate ?? this.isTemplate,
      sortOrder: sortOrder ?? this.sortOrder,
      linkedGoalId: clearLinkedGoalId
          ? null
          : (linkedGoalId ?? this.linkedGoalId),
      lifecycle: lifecycle ?? this.lifecycle,
    );
  }
}

/// Directed edge between learning items (`source -> target`).
final class LearningRelationship {
  LearningRelationship({
    required this.id,
    required this.sourceItemId,
    required this.targetItemId,
    required this.kind,
    required this.createdAtUtc,
    this.sortOrder = 0,
  }) {
    InputValidators.requireUuid(id, field: 'learningRelationship.id');
    InputValidators.requireUuid(sourceItemId, field: 'sourceItemId');
    InputValidators.requireUuid(targetItemId, field: 'targetItemId');
    if (sourceItemId == targetItemId) {
      throw const CycleDetectedException(
        'LearningRelationship cannot reference the same item.',
      );
    }
  }

  final String id;
  final String sourceItemId;
  final String targetItemId;
  final LearningRelationshipKind kind;
  final int sortOrder;
  final DateTime createdAtUtc;

  LearningRelationship copyWith({int? sortOrder}) {
    return LearningRelationship(
      id: id,
      sourceItemId: sourceItemId,
      targetItemId: targetItemId,
      kind: kind,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAtUtc: createdAtUtc,
    );
  }
}

/// Recorded or in-flight study/revision session linked to a learning item.
final class LearningSession {
  LearningSession({
    required this.id,
    required this.learningItemId,
    required this.startedAtUtc,
    this.endedAtUtc,
    LearningSessionStatus? status,
    int? accumulatedSeconds,
    this.lastResumedAtUtc,
    this.isRevision = false,
    this.verifiedAssessmentPassed = false,
    this.notesSnapshot = '',
    this.correctionReason,
  }) : status =
           status ??
           (endedAtUtc != null
               ? LearningSessionStatus.completed
               : LearningSessionStatus.active),
       accumulatedSeconds =
           accumulatedSeconds ??
           (endedAtUtc != null
               ? math.max(0, endedAtUtc.difference(startedAtUtc).inSeconds)
               : 0) {
    InputValidators.requireUuid(id, field: 'learningSession.id');
    InputValidators.requireUuid(learningItemId, field: 'learningItemId');
    if (endedAtUtc != null && endedAtUtc!.isBefore(startedAtUtc)) {
      throw const ValidationException(
        'LearningSession endedAtUtc cannot precede startedAtUtc.',
      );
    }
    if (this.accumulatedSeconds < 0) {
      throw const ValidationException(
        'LearningSession accumulatedSeconds cannot be negative.',
      );
    }
    if (this.status == LearningSessionStatus.completed && endedAtUtc == null) {
      throw const ValidationException(
        'Completed LearningSession requires endedAtUtc.',
      );
    }
  }

  final String id;
  final String learningItemId;
  final DateTime startedAtUtc;
  final DateTime? endedAtUtc;
  final LearningSessionStatus status;
  final int accumulatedSeconds;
  final DateTime? lastResumedAtUtc;
  final bool isRevision;
  final bool verifiedAssessmentPassed;
  final String notesSnapshot;
  final String? correctionReason;

  Duration get duration => Duration(seconds: accumulatedSeconds);

  /// Elapsed active time accounting for pause/resume boundaries without trusting unverified gaps.
  Duration activeDurationAt(DateTime nowUtc) {
    if (status == LearningSessionStatus.active && lastResumedAtUtc != null) {
      final delta = nowUtc.toUtc().difference(lastResumedAtUtc!).inSeconds;
      return Duration(seconds: accumulatedSeconds + math.max(0, delta));
    }
    return duration;
  }
}

/// Validated resource link or local attachment reference linked to a learning item.
final class LearningResource {
  LearningResource({
    required this.id,
    required this.learningItemId,
    required String title,
    required this.resourceType,
    required String urlOrPath,
    required this.createdAtUtc,
    this.attachmentId,
    this.notes = '',
  }) : title = InputValidators.requireNonEmpty(
         title,
         field: 'learningResource.title',
       ),
       urlOrPath = _validateLocation(resourceType, urlOrPath) {
    InputValidators.requireUuid(id, field: 'learningResource.id');
    InputValidators.requireUuid(
      learningItemId,
      field: 'learningResource.learningItemId',
    );
    if (attachmentId != null) {
      InputValidators.requireUuid(
        attachmentId!,
        field: 'learningResource.attachmentId',
      );
    }
  }

  static String _validateLocation(LearningResourceType type, String raw) {
    final trimmed = InputValidators.requireNonEmpty(
      raw,
      field: 'learningResource.urlOrPath',
    );
    if (trimmed.contains('..')) {
      throw const ValidationException(
        'Resource path cannot contain traversal sequences.',
        field: 'learningResource.urlOrPath',
      );
    }
    if (type == LearningResourceType.link ||
        type == LearningResourceType.video) {
      final uri = Uri.tryParse(trimmed);
      if (uri == null ||
          !uri.hasScheme ||
          (uri.scheme != 'https' && uri.scheme != 'http')) {
        throw const ValidationException(
          'Web resources must use a valid http:// or https:// URL.',
          field: 'learningResource.urlOrPath',
        );
      }
    }
    return trimmed;
  }

  final String id;
  final String learningItemId;
  final String title;
  final LearningResourceType resourceType;
  final String urlOrPath;
  final String? attachmentId;
  final String notes;
  final DateTime createdAtUtc;
}

/// Explicit assessment or skill-demonstration record proving mastery.
final class LearningAssessmentRecord {
  LearningAssessmentRecord({
    required this.id,
    required this.learningItemId,
    required String title,
    required this.passed,
    required this.assessedAtUtc,
    this.scorePercent,
    this.evidenceNotes = '',
    List<RubricCriterionScore> rubricScores = const <RubricCriterionScore>[],
    this.awardedSkillLevel,
  }) : rubricScores = List<RubricCriterionScore>.unmodifiable(rubricScores),
       title = InputValidators.requireNonEmpty(
         title,
         field: 'learningAssessment.title',
       ) {
    InputValidators.requireUuid(id, field: 'learningAssessment.id');
    InputValidators.requireUuid(
      learningItemId,
      field: 'learningAssessment.learningItemId',
    );
    if (scorePercent != null && (scorePercent! < 0 || scorePercent! > 100)) {
      throw const ValidationException(
        'Assessment scorePercent must stay within 0..100.',
        field: 'learningAssessment.scorePercent',
      );
    }
  }

  final String id;
  final String learningItemId;
  final String title;
  final bool passed;
  final double? scorePercent;
  final String evidenceNotes;
  final DateTime assessedAtUtc;
  final List<RubricCriterionScore> rubricScores;
  final SkillCompetencyLevel? awardedSkillLevel;
}

/// Explicit progress report distinguishing time logged from verified mastery evidence.
final class LearningProgressSummary {
  const LearningProgressSummary({
    required this.learningItemId,
    required this.totalStudyDuration,
    required this.sessionCount,
    required this.masteryEvidenceCount,
    required this.calculationBasis,
  });

  final String learningItemId;
  final Duration totalStudyDuration;
  final int sessionCount;
  final int masteryEvidenceCount;
  final String calculationBasis;

  bool get isMasteryDemonstrated => masteryEvidenceCount > 0;
}
