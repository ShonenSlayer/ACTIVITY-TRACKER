import 'package:activity_learning_tracker/domain/entities/achievement.dart';

/// Verifiable domain evidence counts supplied to [AchievementEvaluator].
/// Excludes streaks, missed days, and manipulative urgency metrics.
final class AchievementEvidenceSnapshot {
  const AchievementEvidenceSnapshot({
    this.passedAssessmentsCount = 0,
    this.completedLearningSessionsCount = 0,
    this.totalFlashcardReviewsCount = 0,
    this.completedMilestonesCount = 0,
    this.completedTasksCount = 0,
    this.journalAndStructuredNotesCount = 0,
    this.verifiedBackupsCount = 0,
  });

  final int passedAssessmentsCount;
  final int completedLearningSessionsCount;
  final int totalFlashcardReviewsCount;
  final int completedMilestonesCount;
  final int completedTasksCount;
  final int journalAndStructuredNotesCount;
  final int verifiedBackupsCount;
}

/// Pure-Dart positive, non-manipulative achievement evaluator (`REQ-ACH-01`).
final class AchievementEvaluator {
  const AchievementEvaluator();

  static const List<AchievementDefinition> catalog = <AchievementDefinition>[
    AchievementDefinition(
      key: 'first_verified_skill',
      title: 'Verified Skill Milestone',
      description:
          'Earn your first verified skill or learning assessment pass.',
      category: AchievementCategory.skills,
      conditionSummary: 'Pass 1 explicit assessment or rubric evaluation.',
      targetCount: 1,
    ),
    AchievementDefinition(
      key: 'srs_steady_reviewer',
      title: 'Spaced Recall Builder',
      description: 'Complete 25 transparent SM-2 flashcard recall reviews.',
      category: AchievementCategory.spacedRepetition,
      conditionSummary:
          'Record 25 flashcard review events (any non-punitive pace).',
      targetCount: 25,
    ),
    AchievementDefinition(
      key: 'deep_learning_explorer',
      title: 'Learning Explorer',
      description: 'Finish 5 deliberate study or revision sessions.',
      category: AchievementCategory.learning,
      conditionSummary: 'Complete 5 Learning Center study/revision sessions.',
      targetCount: 5,
    ),
    AchievementDefinition(
      key: 'goal_milestone_shipper',
      title: 'Milestone Reacher',
      description: 'Reach 3 concrete milestones across your goals or projects.',
      category: AchievementCategory.goalsAndProjects,
      conditionSummary: 'Complete 3 milestones.',
      targetCount: 3,
    ),
    AchievementDefinition(
      key: 'project_finisher',
      title: 'Builder & Finisher',
      description: 'Complete 5 tasks across your personal workspace.',
      category: AchievementCategory.goalsAndProjects,
      conditionSummary: 'Complete 5 tasks.',
      targetCount: 5,
    ),
    AchievementDefinition(
      key: 'reflective_journaler',
      title: 'Reflective Writer',
      description: 'Write 5 notes or daily journal entries.',
      category: AchievementCategory.reflectionAndData,
      conditionSummary: 'Author 5 non-deleted notes or journal entries.',
      targetCount: 5,
    ),
    AchievementDefinition(
      key: 'backup_steward',
      title: 'Data Guardian',
      description: 'Create and verify your own local backup snapshot.',
      category: AchievementCategory.reflectionAndData,
      conditionSummary: 'Create 1 verified backup bundle or snapshot.',
      targetCount: 1,
    ),
  ];

  int _metricForKey(String key, AchievementEvidenceSnapshot s) {
    return switch (key) {
      'first_verified_skill' => s.passedAssessmentsCount,
      'srs_steady_reviewer' => s.totalFlashcardReviewsCount,
      'deep_learning_explorer' => s.completedLearningSessionsCount,
      'goal_milestone_shipper' => s.completedMilestonesCount,
      'project_finisher' => s.completedTasksCount,
      'reflective_journaler' => s.journalAndStructuredNotesCount,
      'backup_steward' => s.verifiedBackupsCount,
      _ => 0,
    };
  }

  /// Evaluates current progress across all catalog milestones.
  /// When [preferences.achievementsEnabled] is `false`, `pendingUnlocks` is
  /// always empty while existing [existingUnlocks] remain preserved cleanly.
  ({
    List<AchievementProgressStatus> statuses,
    List<({AchievementDefinition definition, String evidenceSummary})>
    pendingUnlocks,
  })
  evaluate({
    required AchievementEvidenceSnapshot evidence,
    required List<AchievementUnlockEvent> existingUnlocks,
    required AchievementPreferences preferences,
  }) {
    final unlockByKey = <String, AchievementUnlockEvent>{
      for (final u in existingUnlocks) u.achievementKey: u,
    };

    final statuses = <AchievementProgressStatus>[];
    final pendingUnlocks =
        <({AchievementDefinition definition, String evidenceSummary})>[];

    for (final def in catalog) {
      final rawCount = _metricForKey(def.key, evidence);
      final currentCount = rawCount < 0 ? 0 : rawCount;
      final existing = unlockByKey[def.key];
      final alreadyUnlocked = existing != null;

      statuses.add(
        AchievementProgressStatus(
          definition: def,
          currentCount: currentCount,
          isUnlocked: alreadyUnlocked,
          unlockEvent: existing,
        ),
      );

      if (preferences.achievementsEnabled &&
          !alreadyUnlocked &&
          currentCount >= def.targetCount) {
        pendingUnlocks.add((
          definition: def,
          evidenceSummary:
              'Verified count $currentCount / ${def.targetCount} (${def.conditionSummary})',
        ));
      }
    }

    return (
      statuses: List<AchievementProgressStatus>.unmodifiable(statuses),
      pendingUnlocks: pendingUnlocks,
    );
  }
}
