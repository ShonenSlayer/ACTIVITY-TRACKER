import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/domain/entities/learning.dart';
import 'package:activity_learning_tracker/domain/entities/skill_competency.dart';
import 'package:activity_learning_tracker/domain/repositories/repositories.dart';

/// Application service managing [RubricCriterion] definitions, rubric-based
/// assessments, and deterministic [SkillCompetencyProfile] views.
///
/// Strictly separates logged study duration from verified competency levels.
final class SkillCompetencyService {
  const SkillCompetencyService({
    required this.tx,
    required this.learning,
    required this.ids,
    this.evaluator = const SkillRubricEvaluator(),
  });

  final TransactionRunner tx;
  final LearningRepository learning;
  final IdGenerator ids;
  final SkillRubricEvaluator evaluator;

  Future<RubricCriterion> addRubricCriterion({
    required String learningItemId,
    required String title,
    required DateTime nowUtc,
    String description = '',
    int weight = 1,
    double passingThresholdPercent = 70.0,
    SkillCompetencyLevel targetLevel = SkillCompetencyLevel.proficient,
  }) async {
    final item = await learning.findLearningItemById(learningItemId);
    if (item == null || item.lifecycle.deletedAtUtc != null) {
      throw NotFoundException('LearningItem "$learningItemId" not found.');
    }
    final existing = await learning.listRubricCriteriaForItem(learningItemId);
    final utc = nowUtc.toUtc();
    final criterion = RubricCriterion(
      id: ids.nextId(),
      learningItemId: learningItemId,
      title: title,
      description: description.trim(),
      weight: weight,
      passingThresholdPercent: passingThresholdPercent,
      targetLevel: targetLevel,
      sortOrder: existing.length,
      createdAtUtc: utc,
      updatedAtUtc: utc,
    );
    await learning.saveRubricCriterion(criterion);
    return criterion;
  }

  Future<void> deleteRubricCriterion(String criterionId) =>
      learning.deleteRubricCriterion(criterionId);

  /// Evaluates criteria inside a single transaction, appending a new immutable
  /// [LearningAssessmentRecord] without rewriting older assessments.
  Future<LearningAssessmentRecord> evaluateAndRecordRubricAssessment({
    required String learningItemId,
    required String title,
    required Map<String, double> scoreByCriterionId,
    required DateTime nowUtc,
    Map<String, String> evidenceByCriterionId = const <String, String>{},
    String additionalEvidenceNotes = '',
  }) {
    return tx.runInTransaction(() async {
      final item = await learning.findLearningItemById(learningItemId);
      if (item == null || item.lifecycle.deletedAtUtc != null) {
        throw NotFoundException('LearningItem "$learningItemId" not found.');
      }
      final criteria = await learning.listRubricCriteriaForItem(learningItemId);
      final outcome = evaluator.evaluateRubric(
        criteria: criteria,
        scoreByCriterionId: scoreByCriterionId,
        evidenceByCriterionId: evidenceByCriterionId,
      );
      final utc = nowUtc.toUtc();
      final combinedNotes = additionalEvidenceNotes.trim().isEmpty
          ? outcome.summaryNotes
          : '${outcome.summaryNotes} Evidence: ${additionalEvidenceNotes.trim()}';
      final record = LearningAssessmentRecord(
        id: ids.nextId(),
        learningItemId: learningItemId,
        title: title,
        passed: outcome.passed,
        scorePercent: outcome.weightedScorePercent,
        evidenceNotes: combinedNotes,
        rubricScores: outcome.scores,
        awardedSkillLevel: outcome.awardedLevel,
        assessedAtUtc: utc,
      );
      await learning.saveLearningAssessment(record);
      if (record.passed) {
        await learning.saveLearningItem(
          item.copyWith(
            masteryEvidenceCount: item.masteryEvidenceCount + 1,
            lifecycle: item.lifecycle.touch(utc),
          ),
        );
      }
      return record;
    });
  }

  /// Builds the cross-item Skills & Competency Matrix keeping study duration
  /// strictly distinct from verified competency proof.
  Future<List<SkillCompetencyProfile>> buildCompetencyMatrix() async {
    final spaces = await learning.listLearningSpaces();
    final items = await learning.listLearningItems();
    final rels = await learning.listRelationships();
    final sessions = await learning.listAllLearningSessions();
    final criteria = await learning.listAllRubricCriteria();
    final assessments = await learning.listAllLearningAssessments();

    final spaceById = {for (final s in spaces) s.id: s.title};
    final itemById = {for (final i in items) i.id: i};
    final criteriaByItem = <String, List<RubricCriterion>>{};
    for (final c in criteria) {
      criteriaByItem.putIfAbsent(c.learningItemId, () => []).add(c);
    }
    final assessByItem = <String, List<LearningAssessmentRecord>>{};
    for (final a in assessments) {
      assessByItem.putIfAbsent(a.learningItemId, () => []).add(a);
    }
    final secondsByItem = <String, int>{};
    for (final s in sessions) {
      secondsByItem[s.learningItemId] =
          (secondsByItem[s.learningItemId] ?? 0) + s.accumulatedSeconds;
    }

    final profiles = <SkillCompetencyProfile>[];
    for (final item in items) {
      final itemCriteria = criteriaByItem[item.id] ?? const <RubricCriterion>[];
      final itemAssess =
          assessByItem[item.id] ?? const <LearningAssessmentRecord>[];
      if (item.kind != LearningItemKind.skill &&
          itemCriteria.isEmpty &&
          itemAssess.isEmpty) {
        continue;
      }

      var targetLevel = SkillCompetencyLevel.proficient;
      for (final c in itemCriteria) {
        if (c.targetLevel.rank > targetLevel.rank) {
          targetLevel = c.targetLevel;
        }
      }

      final sortedAssess = List<LearningAssessmentRecord>.of(itemAssess)
        ..sort((a, b) => b.assessedAtUtc.compareTo(a.assessedAtUtc));
      final verifiedLevel = evaluator.deriveCurrentVerifiedLevel(sortedAssess);
      final passedCount = sortedAssess.where((a) => a.passed).length;

      final linkedTitles = <String>{};
      for (final r in rels) {
        if (r.targetItemId == item.id && itemById.containsKey(r.sourceItemId)) {
          linkedTitles.add(itemById[r.sourceItemId]!.title);
        } else if (r.sourceItemId == item.id &&
            itemById.containsKey(r.targetItemId)) {
          linkedTitles.add(itemById[r.targetItemId]!.title);
        }
      }

      final studySec = secondsByItem[item.id] ?? 0;
      final basis = passedCount > 0
          ? '$passedCount passed assessment(s) verified level ${verifiedLevel.label} '
                '(excludes ${studySec ~/ 60}m study time).'
          : 'Unassessed: $passedCount passed assessments '
                '(${studySec ~/ 60}m logged time never proves mastery).';

      profiles.add(
        SkillCompetencyProfile(
          learningItemId: item.id,
          skillTitle: item.title,
          spaceId: item.spaceId,
          spaceTitle: item.spaceId == null ? null : spaceById[item.spaceId!],
          linkedContextTitles: linkedTitles.toList(growable: false),
          targetLevel: targetLevel,
          currentVerifiedLevel: verifiedLevel,
          assessmentCount: sortedAssess.length,
          passedAssessmentCount: passedCount,
          criteriaCount: itemCriteria.length,
          totalStudySeconds: studySec,
          latestScorePercent: sortedAssess.isEmpty
              ? null
              : sortedAssess.first.scorePercent,
          lastAssessedAtUtc: sortedAssess.isEmpty
              ? null
              : sortedAssess.first.assessedAtUtc,
          verificationBasis: basis,
        ),
      );
    }
    return profiles;
  }
}
