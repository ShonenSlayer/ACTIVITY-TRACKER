import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/validation/input_validators.dart';
import 'package:activity_learning_tracker/domain/entities/learning.dart';

/// Ordered verifiable competency levels — never derived from raw study duration.
enum SkillCompetencyLevel {
  unassessed(0, 'Unassessed'),
  novice(1, 'Novice'),
  developing(2, 'Developing'),
  proficient(3, 'Proficient'),
  advanced(4, 'Advanced'),
  mastered(5, 'Mastered');

  const SkillCompetencyLevel(this.rank, this.label);

  final int rank;
  final String label;

  static SkillCompetencyLevel? tryParse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    for (final v in values) {
      if (v.name == raw) return v;
    }
    return null;
  }
}

/// Explicit rubric criterion attached to a skill or learning item.
final class RubricCriterion {
  RubricCriterion({
    required this.id,
    required this.learningItemId,
    required String title,
    required this.createdAtUtc,
    required this.updatedAtUtc,
    this.description = '',
    int weight = 1,
    double passingThresholdPercent = 70.0,
    this.targetLevel = SkillCompetencyLevel.proficient,
    this.sortOrder = 0,
  }) : title = InputValidators.requireNonEmpty(
         title,
         field: 'rubricCriterion.title',
       ),
       weight = weight < 1 ? 1 : weight,
       passingThresholdPercent = passingThresholdPercent.clamp(0.0, 100.0) {
    InputValidators.requireUuid(id, field: 'rubricCriterion.id');
    InputValidators.requireUuid(
      learningItemId,
      field: 'rubricCriterion.learningItemId',
    );
    if (!passingThresholdPercent.isFinite) {
      throw const ValidationException(
        'passingThresholdPercent must be finite.',
        field: 'rubricCriterion.passingThresholdPercent',
      );
    }
  }

  final String id;
  final String learningItemId;
  final String title;
  final String description;
  final int weight;
  final double passingThresholdPercent;
  final SkillCompetencyLevel targetLevel;
  final int sortOrder;
  final DateTime createdAtUtc;
  final DateTime updatedAtUtc;
}

/// Scored outcome for a single [RubricCriterion] inside one assessment.
final class RubricCriterionScore {
  const RubricCriterionScore({
    required this.criterionId,
    required this.criterionTitle,
    required this.scorePercent,
    required this.weight,
    required this.passed,
    this.evidenceNote = '',
  });

  final String criterionId;
  final String criterionTitle;
  final double scorePercent;
  final int weight;
  final bool passed;
  final String evidenceNote;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'criterionId': criterionId,
    'criterionTitle': criterionTitle,
    'scorePercent': scorePercent,
    'weight': weight,
    'passed': passed,
    if (evidenceNote.isNotEmpty) 'evidenceNote': evidenceNote,
  };

  factory RubricCriterionScore.fromJson(Map<String, dynamic> json) {
    final rawScore = (json['scorePercent'] as num?)?.toDouble() ?? 0.0;
    final cleanScore = rawScore.isFinite ? rawScore.clamp(0.0, 100.0) : 0.0;
    final weight = ((json['weight'] as num?)?.toInt() ?? 1).clamp(1, 100);
    return RubricCriterionScore(
      criterionId: (json['criterionId'] ?? '').toString(),
      criterionTitle: (json['criterionTitle'] ?? 'Criterion').toString(),
      scorePercent: cleanScore,
      weight: weight,
      passed: json['passed'] == true,
      evidenceNote: (json['evidenceNote'] ?? '').toString(),
    );
  }
}

/// Verifiable skill profile distinguishing time invested from assessed competency.
final class SkillCompetencyProfile {
  const SkillCompetencyProfile({
    required this.learningItemId,
    required this.skillTitle,
    required this.targetLevel,
    required this.currentVerifiedLevel,
    required this.assessmentCount,
    required this.passedAssessmentCount,
    required this.criteriaCount,
    required this.totalStudySeconds,
    required this.verificationBasis,
    this.spaceId,
    this.spaceTitle,
    this.linkedContextTitles = const <String>[],
    this.latestScorePercent,
    this.lastAssessedAtUtc,
  });

  final String learningItemId;
  final String skillTitle;
  final String? spaceId;
  final String? spaceTitle;
  final List<String> linkedContextTitles;
  final SkillCompetencyLevel targetLevel;
  final SkillCompetencyLevel currentVerifiedLevel;
  final int assessmentCount;
  final int passedAssessmentCount;
  final int criteriaCount;
  final int totalStudySeconds;
  final double? latestScorePercent;
  final DateTime? lastAssessedAtUtc;
  final String verificationBasis;

  int get totalStudyMinutes => totalStudySeconds ~/ 60;
}

/// Deterministic rubric evaluator enforcing evidence-backed competency levels.
final class SkillRubricEvaluator {
  const SkillRubricEvaluator();

  ({
    bool passed,
    double weightedScorePercent,
    SkillCompetencyLevel? awardedLevel,
    List<RubricCriterionScore> scores,
    String summaryNotes,
  })
  evaluateRubric({
    required List<RubricCriterion> criteria,
    required Map<String, double> scoreByCriterionId,
    Map<String, String> evidenceByCriterionId = const <String, String>{},
  }) {
    if (criteria.isEmpty) {
      throw const ValidationException(
        'At least one rubric criterion is required for rubric evaluation.',
        field: 'rubric.criteria',
      );
    }

    var weightedSum = 0.0;
    var totalWeight = 0;
    var allPassed = true;
    var maxTargetRank = SkillCompetencyLevel.novice.rank;
    final scored = <RubricCriterionScore>[];

    for (final c in criteria) {
      final raw = scoreByCriterionId[c.id];
      if (raw == null || !raw.isFinite || raw < 0 || raw > 100) {
        throw ValidationException(
          'Score for criterion "${c.title}" must be between 0 and 100.',
          field: 'rubric.score.${c.id}',
        );
      }
      final passed = raw >= c.passingThresholdPercent;
      if (!passed) {
        allPassed = false;
      }
      if (c.targetLevel.rank > maxTargetRank) {
        maxTargetRank = c.targetLevel.rank;
      }
      weightedSum += raw * c.weight;
      totalWeight += c.weight;
      scored.add(
        RubricCriterionScore(
          criterionId: c.id,
          criterionTitle: c.title,
          scorePercent: raw,
          weight: c.weight,
          passed: passed,
          evidenceNote: (evidenceByCriterionId[c.id] ?? '').trim(),
        ),
      );
    }

    final weighted = totalWeight == 0 ? 0.0 : (weightedSum / totalWeight);
    SkillCompetencyLevel? awarded;
    if (allPassed) {
      final band = switch (weighted) {
        >= 95.0 => SkillCompetencyLevel.mastered,
        >= 85.0 => SkillCompetencyLevel.advanced,
        >= 70.0 => SkillCompetencyLevel.proficient,
        >= 55.0 => SkillCompetencyLevel.developing,
        _ => SkillCompetencyLevel.novice,
      };
      final effectiveRank = band.rank > maxTargetRank
          ? maxTargetRank
          : band.rank;
      awarded = SkillCompetencyLevel.values.firstWhere(
        (l) => l.rank == effectiveRank,
        orElse: () => band,
      );
    }

    final passedCount = scored.where((s) => s.passed).length;
    final summary =
        'Rubric result: ${weighted.toStringAsFixed(1)}% weighted '
        '($passedCount/${scored.length} criteria passed)'
        '${awarded != null ? ' -> verified ${awarded.label}' : ' -> not yet verified'}.';

    return (
      passed: allPassed,
      weightedScorePercent: weighted,
      awardedLevel: awarded,
      scores: List<RubricCriterionScore>.unmodifiable(scored),
      summaryNotes: summary,
    );
  }

  /// Resolves current verified competency solely from assessment history.
  ///
  /// Time invested (`totalStudySeconds`) NEVER promotes competency when `0` passed
  /// assessments exist.
  SkillCompetencyLevel deriveCurrentVerifiedLevel(
    List<LearningAssessmentRecord> assessmentsDescNewestFirst,
  ) {
    final sorted = List<LearningAssessmentRecord>.of(assessmentsDescNewestFirst)
      ..sort((a, b) => b.assessedAtUtc.compareTo(a.assessedAtUtc));
    for (final a in sorted) {
      if (!a.passed) continue;
      if (a.awardedSkillLevel != null) {
        return a.awardedSkillLevel!;
      }
      final pct = a.scorePercent;
      if (pct == null) return SkillCompetencyLevel.proficient;
      if (pct >= 95.0) return SkillCompetencyLevel.mastered;
      if (pct >= 85.0) return SkillCompetencyLevel.advanced;
      if (pct >= 70.0) return SkillCompetencyLevel.proficient;
      if (pct >= 55.0) return SkillCompetencyLevel.developing;
      return SkillCompetencyLevel.novice;
    }
    return SkillCompetencyLevel.unassessed;
  }
}
