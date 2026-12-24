import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/domain/entities/achievement.dart';
import 'package:activity_learning_tracker/domain/entities/learning.dart';
import 'package:activity_learning_tracker/domain/entities/project_task.dart';
import 'package:activity_learning_tracker/domain/repositories/repositories.dart';
import 'package:activity_learning_tracker/domain/services/achievement_evaluator.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_backup_repository.dart';

/// Snapshot surfaced to Dashboard, Learning, and Settings without ever requiring
/// gamification for core usage.
final class AchievementCenterSnapshot {
  const AchievementCenterSnapshot({
    required this.preferences,
    required this.statuses,
    required this.newlyUnlocked,
    required this.allUnlockEvents,
  });

  final AchievementPreferences preferences;
  final List<AchievementProgressStatus> statuses;
  final List<AchievementUnlockEvent> newlyUnlocked;
  final List<AchievementUnlockEvent> allUnlockEvents;

  int get unlockedCount => statuses.where((s) => s.isUnlocked).length;
}

/// Application coordinator evaluating verifiable positive achievements and
/// respecting user disable/banner controls cleanly.
final class AchievementService {
  const AchievementService({
    required this.achievements,
    required this.learning,
    required this.flashcards,
    required this.planning,
    required this.notes,
    required this.backupRepo,
    required this.ids,
    this.evaluator = const AchievementEvaluator(),
  });

  final AchievementRepository achievements;
  final LearningRepository learning;
  final FlashcardRepository flashcards;
  final GoalProjectRepository planning;
  final NoteJournalRepository notes;
  final DriftBackupRepository backupRepo;
  final IdGenerator ids;
  final AchievementEvaluator evaluator;

  Future<AchievementCenterSnapshot> evaluateAndSync({
    required DateTime nowUtc,
  }) async {
    final prefs = await achievements.loadPreferences();
    final existingUnlocks = await achievements.listUnlockEvents();

    final (
      assessments,
      sessions,
      reviews,
      milestones,
      tasks,
      noteList,
      backups,
    ) = await (
      learning.listAllLearningAssessments(),
      learning.listAllLearningSessions(),
      flashcards.listReviewEvents(limit: 1000),
      planning.listAllMilestones(),
      planning.listTasks(),
      notes.listNotes(),
      backupRepo.listBackupHistory(limit: 100),
    ).wait;

    final journals = await notes.listLegacyJournalEntries();

    final evidence = AchievementEvidenceSnapshot(
      passedAssessmentsCount: assessments.where((a) => a.passed).length,
      completedLearningSessionsCount: sessions
          .where((s) => s.status == LearningSessionStatus.completed)
          .length,
      totalFlashcardReviewsCount: reviews.length,
      completedMilestonesCount: milestones
          .where((m) => m.completedAtUtc != null)
          .length,
      completedTasksCount: tasks
          .where((t) => t.status == TaskStatus.completed)
          .length,
      journalAndStructuredNotesCount: noteList.length + journals.length,
      verifiedBackupsCount: backups
          .where(
            (b) => b.status == 'verified' && b.backupKind != 'preRestoreSafety',
          )
          .length,
    );

    final eval = evaluator.evaluate(
      evidence: evidence,
      existingUnlocks: existingUnlocks,
      preferences: prefs,
    );

    final newlyUnlocked = <AchievementUnlockEvent>[];
    if (prefs.achievementsEnabled && eval.pendingUnlocks.isNotEmpty) {
      final utc = nowUtc.toUtc();
      for (final p in eval.pendingUnlocks) {
        final ev = AchievementUnlockEvent(
          id: ids.nextId(),
          achievementKey: p.definition.key,
          unlockedAtUtc: utc,
          evidenceSummary: p.evidenceSummary,
        );
        final inserted = await achievements.recordUnlockIfAbsent(ev);
        if (inserted) {
          newlyUnlocked.add(ev);
        }
      }
    }

    final refreshedUnlocks = newlyUnlocked.isEmpty
        ? existingUnlocks
        : await achievements.listUnlockEvents();
    final finalEval = evaluator.evaluate(
      evidence: evidence,
      existingUnlocks: refreshedUnlocks,
      preferences: prefs,
    );

    return AchievementCenterSnapshot(
      preferences: prefs,
      statuses: finalEval.statuses,
      newlyUnlocked: newlyUnlocked,
      allUnlockEvents: refreshedUnlocks,
    );
  }

  Future<AchievementPreferences> setEnabled({
    required bool enabled,
    required DateTime nowUtc,
  }) async {
    final current = await achievements.loadPreferences();
    final updated = current.copyWith(
      achievementsEnabled: enabled,
      updatedAtUtc: nowUtc.toUtc(),
    );
    await achievements.savePreferences(updated);
    return updated;
  }

  Future<AchievementPreferences> setShowCelebrationBanners({
    required bool show,
    required DateTime nowUtc,
  }) async {
    final current = await achievements.loadPreferences();
    final updated = current.copyWith(
      showCelebrationBanners: show,
      updatedAtUtc: nowUtc.toUtc(),
    );
    await achievements.savePreferences(updated);
    return updated;
  }

  Future<void> acknowledgeUnlock(String unlockId, DateTime nowUtc) =>
      achievements.acknowledgeUnlock(unlockId, nowUtc.toUtc());
}
