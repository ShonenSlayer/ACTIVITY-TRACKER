import 'package:activity_learning_tracker/core/validation/input_validators.dart';

enum AchievementCategory {
  learning('Learning'),
  spacedRepetition('Spaced Repetition'),
  skills('Skills & Rubrics'),
  goalsAndProjects('Goals & Projects'),
  reflectionAndData('Reflection & Data');

  const AchievementCategory(this.label);

  final String label;
}

/// Static verifiable milestone definition. Never relies on streak anxiety or
/// punitive decay.
final class AchievementDefinition {
  const AchievementDefinition({
    required this.key,
    required this.title,
    required this.description,
    required this.category,
    required this.conditionSummary,
    required this.targetCount,
  });

  final String key;
  final String title;
  final String description;
  final AchievementCategory category;
  final String conditionSummary;
  final int targetCount;
}

/// Persisted immutable unlock event audited against verifiable domain facts.
final class AchievementUnlockEvent {
  AchievementUnlockEvent({
    required this.id,
    required String achievementKey,
    required this.unlockedAtUtc,
    required String evidenceSummary,
    this.acknowledgedAtUtc,
  }) : achievementKey = InputValidators.requireNonEmpty(
         achievementKey,
         field: 'achievementUnlock.achievementKey',
       ),
       evidenceSummary = InputValidators.requireNonEmpty(
         evidenceSummary,
         field: 'achievementUnlock.evidenceSummary',
       ) {
    InputValidators.requireUuid(id, field: 'achievementUnlock.id');
  }

  final String id;
  final String achievementKey;
  final DateTime unlockedAtUtc;
  final String evidenceSummary;
  final DateTime? acknowledgedAtUtc;

  AchievementUnlockEvent copyWith({DateTime? acknowledgedAtUtc}) {
    return AchievementUnlockEvent(
      id: id,
      achievementKey: achievementKey,
      unlockedAtUtc: unlockedAtUtc,
      evidenceSummary: evidenceSummary,
      acknowledgedAtUtc: acknowledgedAtUtc ?? this.acknowledgedAtUtc,
    );
  }
}

/// User preference controlling visibility and notifications for positive achievements.
/// Disabling preserves earned unlock history cleanly without deletion.
final class AchievementPreferences {
  const AchievementPreferences({
    required this.updatedAtUtc,
    this.achievementsEnabled = true,
    this.showCelebrationBanners = true,
  });

  factory AchievementPreferences.defaults(DateTime nowUtc) =>
      AchievementPreferences(
        achievementsEnabled: true,
        showCelebrationBanners: true,
        updatedAtUtc: nowUtc.toUtc(),
      );

  final bool achievementsEnabled;
  final bool showCelebrationBanners;
  final DateTime updatedAtUtc;

  AchievementPreferences copyWith({
    bool? achievementsEnabled,
    bool? showCelebrationBanners,
    DateTime? updatedAtUtc,
  }) {
    return AchievementPreferences(
      achievementsEnabled: achievementsEnabled ?? this.achievementsEnabled,
      showCelebrationBanners:
          showCelebrationBanners ?? this.showCelebrationBanners,
      updatedAtUtc: updatedAtUtc ?? this.updatedAtUtc,
    );
  }
}

/// Current progress toward one verifiable [AchievementDefinition].
final class AchievementProgressStatus {
  const AchievementProgressStatus({
    required this.definition,
    required this.currentCount,
    required this.isUnlocked,
    this.unlockEvent,
  });

  final AchievementDefinition definition;
  final int currentCount;
  final bool isUnlocked;
  final AchievementUnlockEvent? unlockEvent;

  int get targetCount => definition.targetCount;
  double get progressFraction =>
      targetCount <= 0 ? 1.0 : (currentCount / targetCount).clamp(0.0, 1.0);
}
