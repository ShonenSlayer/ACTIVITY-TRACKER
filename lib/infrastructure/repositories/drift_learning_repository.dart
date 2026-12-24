import 'dart:convert';

import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/domain/entities/learning.dart';
import 'package:activity_learning_tracker/domain/entities/skill_competency.dart';
import 'package:activity_learning_tracker/domain/entities/system_records.dart';
import 'package:activity_learning_tracker/domain/repositories/repositories.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/repositories/drift_helpers.dart';
import 'package:drift/drift.dart';

final class DriftLearningRepository implements LearningRepository {
  const DriftLearningRepository(this.db, this.ids);

  final db_schema.AppDatabase db;
  final IdGenerator ids;

  @override
  Future<void> saveLearningSpace(LearningSpace space) async {
    await db.transaction(() async {
      final existing = await (db.select(
        db.learningSpaces,
      )..where((t) => t.id.equals(space.id))).getSingleOrNull();
      DriftRepositoryHelpers.verifyOptimisticVersion(
        existingVersion: existing?.version,
        incomingVersion: space.lifecycle.version,
        entityLabel: 'LearningSpace(${space.id})',
      );
      await db
          .into(db.learningSpaces)
          .insertOnConflictUpdate(
            db_schema.LearningSpacesCompanion.insert(
              id: space.id,
              title: space.title,
              description: Value(space.description),
              version: Value(space.lifecycle.version),
              createdAtUtcMs:
                  space.lifecycle.createdAtUtc.millisecondsSinceEpoch,
              updatedAtUtcMs:
                  space.lifecycle.updatedAtUtc.millisecondsSinceEpoch,
              archivedAtUtcMs: Value(
                space.lifecycle.archivedAtUtc?.millisecondsSinceEpoch,
              ),
              deletedAtUtcMs: Value(
                space.lifecycle.deletedAtUtc?.millisecondsSinceEpoch,
              ),
            ),
          );
    });
  }

  @override
  Future<LearningSpace?> findLearningSpaceById(String id) async {
    final row = await (db.select(
      db.learningSpaces,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _mapSpace(row);
  }

  @override
  Future<List<LearningSpace>> listLearningSpaces({
    bool includeArchived = false,
    bool includeDeleted = false,
  }) async {
    final query = db.select(db.learningSpaces);
    if (!includeDeleted) {
      query.where((t) => t.deletedAtUtcMs.isNull());
    }
    if (!includeArchived) {
      query.where((t) => t.archivedAtUtcMs.isNull());
    }
    final rows = await query.get();
    return rows.map(_mapSpace).toList();
  }

  @override
  Future<void> deleteLearningSpacePermanently(String id) {
    return (db.delete(db.learningSpaces)..where((t) => t.id.equals(id))).go();
  }

  @override
  Future<void> saveLearningItem(LearningItem item) async {
    await db.transaction(() async {
      final existing = await (db.select(
        db.learningItems,
      )..where((t) => t.id.equals(item.id))).getSingleOrNull();
      DriftRepositoryHelpers.verifyOptimisticVersion(
        existingVersion: existing?.version,
        incomingVersion: item.lifecycle.version,
        entityLabel: 'LearningItem(${item.id})',
      );

      await db
          .into(db.learningItems)
          .insertOnConflictUpdate(
            db_schema.LearningItemsCompanion.insert(
              id: item.id,
              spaceId: Value(item.spaceId),
              title: item.title,
              description: Value(item.description),
              summaryNotes: Value(item.summaryNotes),
              kind: item.kind.name,
              customTypeLabel: Value(item.customTypeLabel),
              status: item.status.name,
              masteryEvidenceCount: Value(item.masteryEvidenceCount),
              estimatedMinutes: Value(item.estimatedMinutes),
              isOrdered: Value(item.isOrdered),
              isTemplate: Value(item.isTemplate),
              sortOrder: Value(item.sortOrder),
              linkedGoalId: Value(item.linkedGoalId),
              version: Value(item.lifecycle.version),
              createdAtUtcMs:
                  item.lifecycle.createdAtUtc.millisecondsSinceEpoch,
              updatedAtUtcMs:
                  item.lifecycle.updatedAtUtc.millisecondsSinceEpoch,
              archivedAtUtcMs: Value(
                item.lifecycle.archivedAtUtc?.millisecondsSinceEpoch,
              ),
              deletedAtUtcMs: Value(
                item.lifecycle.deletedAtUtc?.millisecondsSinceEpoch,
              ),
            ),
          );
      final op = existing == null
          ? ChangeOperation.insert
          : (item.lifecycle.deletedAtUtc != null
                ? ChangeOperation.softDelete
                : (item.lifecycle.archivedAtUtc != null
                      ? ChangeOperation.archive
                      : (existing.archivedAtUtcMs != null ||
                                existing.deletedAtUtcMs != null
                            ? ChangeOperation.restore
                            : ChangeOperation.update)));
      await DriftRepositoryHelpers.appendChangeJournal(
        db: db,
        ids: ids,
        entityType: 'learning_item',
        entityId: item.id,
        operation: op,
        entityVersion: item.lifecycle.version,
        changedAtUtc: item.lifecycle.updatedAtUtc,
      );
    });
  }

  @override
  Future<LearningItem?> findLearningItemById(String id) async {
    final row = await (db.select(
      db.learningItems,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _mapItem(row);
  }

  @override
  Future<List<LearningItem>> listLearningItems({
    bool includeArchived = false,
    bool includeDeleted = false,
    bool templatesOnly = false,
  }) async {
    final query = db.select(db.learningItems)
      ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]);
    if (!includeDeleted) {
      query.where((t) => t.deletedAtUtcMs.isNull());
    }
    if (!includeArchived) {
      query.where((t) => t.archivedAtUtcMs.isNull());
    }
    if (templatesOnly) {
      query.where((t) => t.isTemplate.equals(true));
    }
    final rows = await query.get();
    return rows.map(_mapItem).toList();
  }

  @override
  Future<void> addRelationship(LearningRelationship relationship) {
    return db
        .into(db.learningRelationships)
        .insert(
          db_schema.LearningRelationshipsCompanion.insert(
            id: relationship.id,
            sourceItemId: relationship.sourceItemId,
            targetItemId: relationship.targetItemId,
            kind: relationship.kind.name,
            sortOrder: Value(relationship.sortOrder),
            createdAtUtcMs: relationship.createdAtUtc.millisecondsSinceEpoch,
          ),
        );
  }

  @override
  Future<void> updateRelationshipOrder(
    String relationshipId,
    int sortOrder,
  ) async {
    await (db.update(
      db.learningRelationships,
    )..where((t) => t.id.equals(relationshipId))).write(
      db_schema.LearningRelationshipsCompanion(sortOrder: Value(sortOrder)),
    );
  }

  @override
  Future<void> removeRelationship(String relationshipId) {
    return (db.delete(
      db.learningRelationships,
    )..where((t) => t.id.equals(relationshipId))).go();
  }

  @override
  Future<List<LearningRelationship>> listRelationships() async {
    final rows = await (db.select(
      db.learningRelationships,
    )..orderBy([(t) => OrderingTerm.asc(t.sortOrder)])).get();
    return rows
        .map(
          (r) => LearningRelationship(
            id: r.id,
            sourceItemId: r.sourceItemId,
            targetItemId: r.targetItemId,
            kind: LearningRelationshipKind.values.byName(r.kind),
            sortOrder: r.sortOrder,
            createdAtUtc: DateTime.fromMillisecondsSinceEpoch(
              r.createdAtUtcMs,
              isUtc: true,
            ),
          ),
        )
        .toList();
  }

  @override
  Future<void> recordLearningSession(LearningSession session) {
    return saveLearningSession(session);
  }

  @override
  Future<void> saveLearningSession(
    LearningSession session, {
    String? auditCorrectionSummary,
  }) async {
    await db.transaction(() async {
      await db
          .into(db.learningSessions)
          .insertOnConflictUpdate(
            db_schema.LearningSessionsCompanion.insert(
              id: session.id,
              learningItemId: session.learningItemId,
              startedAtUtcMs: session.startedAtUtc.millisecondsSinceEpoch,
              endedAtUtcMs: Value(session.endedAtUtc?.millisecondsSinceEpoch),
              status: Value(session.status.name),
              accumulatedSeconds: Value(session.accumulatedSeconds),
              lastResumedAtUtcMs: Value(
                session.lastResumedAtUtc?.millisecondsSinceEpoch,
              ),
              isRevision: Value(session.isRevision),
              verifiedAssessmentPassed: Value(session.verifiedAssessmentPassed),
              notesSnapshot: Value(session.notesSnapshot),
              correctionReason: Value(session.correctionReason),
            ),
          );
      if (auditCorrectionSummary != null) {
        await DriftRepositoryHelpers.appendAuditEvent(
          db: db,
          ids: ids,
          eventType: 'learning_session_correction',
          entityType: 'learning_session',
          entityId: session.id,
          summary: auditCorrectionSummary,
          occurredAtUtc: DateTime.now().toUtc(),
        );
      }
    });
  }

  @override
  Future<LearningSession?> findLearningSessionById(String id) async {
    final row = await (db.select(
      db.learningSessions,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _mapSession(row);
  }

  @override
  Future<List<LearningSession>> listSessionsForItem(
    String learningItemId,
  ) async {
    final rows =
        await (db.select(db.learningSessions)
              ..where((t) => t.learningItemId.equals(learningItemId))
              ..orderBy([(t) => OrderingTerm.desc(t.startedAtUtcMs)]))
            .get();
    return rows.map(_mapSession).toList();
  }

  @override
  Future<List<LearningSession>> listAllLearningSessions() async {
    final rows = await (db.select(
      db.learningSessions,
    )..orderBy([(t) => OrderingTerm.desc(t.startedAtUtcMs)])).get();
    return rows.map(_mapSession).toList();
  }

  @override
  Future<void> saveLearningResource(LearningResource resource) {
    return db
        .into(db.learningResources)
        .insertOnConflictUpdate(
          db_schema.LearningResourcesCompanion.insert(
            id: resource.id,
            learningItemId: resource.learningItemId,
            title: resource.title,
            resourceType: resource.resourceType.name,
            urlOrPath: resource.urlOrPath,
            attachmentId: Value(resource.attachmentId),
            notes: Value(resource.notes),
            createdAtUtcMs: resource.createdAtUtc.millisecondsSinceEpoch,
          ),
        );
  }

  @override
  Future<List<LearningResource>> listResourcesForItem(
    String learningItemId,
  ) async {
    final rows =
        await (db.select(db.learningResources)
              ..where((t) => t.learningItemId.equals(learningItemId))
              ..orderBy([(t) => OrderingTerm.desc(t.createdAtUtcMs)]))
            .get();
    return rows
        .map(
          (r) => LearningResource(
            id: r.id,
            learningItemId: r.learningItemId,
            title: r.title,
            resourceType: LearningResourceType.values.byName(r.resourceType),
            urlOrPath: r.urlOrPath,
            attachmentId: r.attachmentId,
            notes: r.notes,
            createdAtUtc: DateTime.fromMillisecondsSinceEpoch(
              r.createdAtUtcMs,
              isUtc: true,
            ),
          ),
        )
        .toList();
  }

  @override
  Future<List<LearningResource>> listAllLearningResources() async {
    final rows = await (db.select(
      db.learningResources,
    )..orderBy([(t) => OrderingTerm(expression: t.createdAtUtcMs)])).get();
    return rows
        .map(
          (r) => LearningResource(
            id: r.id,
            learningItemId: r.learningItemId,
            title: r.title,
            resourceType: LearningResourceType.values.byName(r.resourceType),
            urlOrPath: r.urlOrPath,
            attachmentId: r.attachmentId,
            notes: r.notes,
            createdAtUtc: DateTime.fromMillisecondsSinceEpoch(
              r.createdAtUtcMs,
              isUtc: true,
            ),
          ),
        )
        .toList();
  }

  @override
  Future<void> deleteLearningResource(String resourceId) {
    return (db.delete(
      db.learningResources,
    )..where((t) => t.id.equals(resourceId))).go();
  }

  @override
  Future<void> saveLearningAssessment(LearningAssessmentRecord assessment) {
    return db
        .into(db.learningAssessments)
        .insertOnConflictUpdate(
          db_schema.LearningAssessmentsCompanion.insert(
            id: assessment.id,
            learningItemId: assessment.learningItemId,
            title: assessment.title,
            passed: assessment.passed,
            scorePercent: Value(assessment.scorePercent),
            evidenceNotes: Value(assessment.evidenceNotes),
            rubricScoresJson: Value(
              jsonEncode(
                assessment.rubricScores.map((s) => s.toJson()).toList(),
              ),
            ),
            awardedSkillLevel: Value(assessment.awardedSkillLevel?.name),
            assessedAtUtcMs: assessment.assessedAtUtc.millisecondsSinceEpoch,
          ),
        );
  }

  @override
  Future<List<LearningAssessmentRecord>> listAssessmentsForItem(
    String learningItemId,
  ) async {
    final rows =
        await (db.select(db.learningAssessments)
              ..where((t) => t.learningItemId.equals(learningItemId))
              ..orderBy([(t) => OrderingTerm.desc(t.assessedAtUtcMs)]))
            .get();
    return rows.map(_mapAssessment).toList();
  }

  @override
  Future<List<LearningAssessmentRecord>> listAllLearningAssessments() async {
    final rows = await (db.select(
      db.learningAssessments,
    )..orderBy([(t) => OrderingTerm.desc(t.assessedAtUtcMs)])).get();
    return rows.map(_mapAssessment).toList();
  }

  @override
  Future<void> deleteLearningItemPermanently(String id) async {
    await db.transaction(() async {
      await (db.delete(db.learningItems)..where((t) => t.id.equals(id))).go();
      await DriftRepositoryHelpers.appendAuditEvent(
        db: db,
        ids: ids,
        eventType: 'permanent_purge',
        entityType: 'learning_item',
        entityId: id,
        summary: 'Permanently purged learning item',
        occurredAtUtc: DateTime.now().toUtc(),
      );
    });
  }

  @override
  Future<void> saveRubricCriterion(RubricCriterion criterion) async {
    await db
        .into(db.skillRubricCriteria)
        .insertOnConflictUpdate(
          db_schema.SkillRubricCriteriaCompanion.insert(
            id: criterion.id,
            learningItemId: criterion.learningItemId,
            title: criterion.title,
            description: Value(criterion.description),
            weight: Value(criterion.weight),
            passingThresholdPercent: Value(criterion.passingThresholdPercent),
            targetLevel: Value(criterion.targetLevel.name),
            sortOrder: Value(criterion.sortOrder),
            createdAtUtcMs: criterion.createdAtUtc.millisecondsSinceEpoch,
            updatedAtUtcMs: criterion.updatedAtUtc.millisecondsSinceEpoch,
          ),
        );
  }

  @override
  Future<List<RubricCriterion>> listRubricCriteriaForItem(
    String learningItemId,
  ) async {
    final rows =
        await (db.select(db.skillRubricCriteria)
              ..where((t) => t.learningItemId.equals(learningItemId))
              ..orderBy([(t) => OrderingTerm(expression: t.sortOrder)]))
            .get();
    return rows.map(_mapRubricCriterion).toList();
  }

  @override
  Future<List<RubricCriterion>> listAllRubricCriteria() async {
    final rows = await (db.select(
      db.skillRubricCriteria,
    )..orderBy([(t) => OrderingTerm(expression: t.sortOrder)])).get();
    return rows.map(_mapRubricCriterion).toList();
  }

  @override
  Future<void> deleteRubricCriterion(String criterionId) {
    return (db.delete(
      db.skillRubricCriteria,
    )..where((t) => t.id.equals(criterionId))).go();
  }

  RubricCriterion _mapRubricCriterion(db_schema.SkillRubricCriteriaData r) {
    return RubricCriterion(
      id: r.id,
      learningItemId: r.learningItemId,
      title: r.title,
      description: r.description,
      weight: r.weight,
      passingThresholdPercent: r.passingThresholdPercent,
      targetLevel:
          SkillCompetencyLevel.tryParse(r.targetLevel) ??
          SkillCompetencyLevel.proficient,
      sortOrder: r.sortOrder,
      createdAtUtc: DateTime.fromMillisecondsSinceEpoch(
        r.createdAtUtcMs,
        isUtc: true,
      ),
      updatedAtUtc: DateTime.fromMillisecondsSinceEpoch(
        r.updatedAtUtcMs,
        isUtc: true,
      ),
    );
  }

  LearningSpace _mapSpace(db_schema.LearningSpace r) {
    return LearningSpace(
      id: r.id,
      title: r.title,
      description: r.description,
      lifecycle: DriftRepositoryHelpers.lifecycleFromColumns(
        createdAtUtcMs: r.createdAtUtcMs,
        updatedAtUtcMs: r.updatedAtUtcMs,
        archivedAtUtcMs: r.archivedAtUtcMs,
        deletedAtUtcMs: r.deletedAtUtcMs,
        version: r.version,
      ),
    );
  }

  LearningItem _mapItem(db_schema.LearningItem r) {
    return LearningItem(
      id: r.id,
      spaceId: r.spaceId,
      title: r.title,
      description: r.description,
      summaryNotes: r.summaryNotes,
      kind: LearningItemKind.values.byName(r.kind),
      customTypeLabel: r.customTypeLabel,
      status: LearningCompletionStatus.values.byName(r.status),
      masteryEvidenceCount: r.masteryEvidenceCount,
      estimatedMinutes: r.estimatedMinutes,
      isOrdered: r.isOrdered,
      isTemplate: r.isTemplate,
      sortOrder: r.sortOrder,
      linkedGoalId: r.linkedGoalId,
      lifecycle: DriftRepositoryHelpers.lifecycleFromColumns(
        createdAtUtcMs: r.createdAtUtcMs,
        updatedAtUtcMs: r.updatedAtUtcMs,
        archivedAtUtcMs: r.archivedAtUtcMs,
        deletedAtUtcMs: r.deletedAtUtcMs,
        version: r.version,
      ),
    );
  }

  LearningSession _mapSession(db_schema.LearningSession r) {
    return LearningSession(
      id: r.id,
      learningItemId: r.learningItemId,
      startedAtUtc: DateTime.fromMillisecondsSinceEpoch(
        r.startedAtUtcMs,
        isUtc: true,
      ),
      endedAtUtc: r.endedAtUtcMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(r.endedAtUtcMs!, isUtc: true),
      status: LearningSessionStatus.values.byName(r.status),
      accumulatedSeconds: r.accumulatedSeconds,
      lastResumedAtUtc: r.lastResumedAtUtcMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              r.lastResumedAtUtcMs!,
              isUtc: true,
            ),
      isRevision: r.isRevision,
      verifiedAssessmentPassed: r.verifiedAssessmentPassed,
      notesSnapshot: r.notesSnapshot,
      correctionReason: r.correctionReason,
    );
  }

  LearningAssessmentRecord _mapAssessment(db_schema.LearningAssessment r) {
    final scores = <RubricCriterionScore>[];
    try {
      final decoded = jsonDecode(r.rubricScoresJson);
      if (decoded is List) {
        for (final entry in decoded) {
          if (entry is Map) {
            scores.add(
              RubricCriterionScore.fromJson(Map<String, dynamic>.from(entry)),
            );
          }
        }
      }
    } catch (_) {}
    return LearningAssessmentRecord(
      id: r.id,
      learningItemId: r.learningItemId,
      title: r.title,
      passed: r.passed,
      scorePercent: r.scorePercent,
      evidenceNotes: r.evidenceNotes,
      rubricScores: scores,
      awardedSkillLevel: SkillCompetencyLevel.tryParse(r.awardedSkillLevel),
      assessedAtUtc: DateTime.fromMillisecondsSinceEpoch(
        r.assessedAtUtcMs,
        isUtc: true,
      ),
    );
  }
}
