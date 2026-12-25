import 'dart:collection';

import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/achievement.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/calendar_reminder.dart';
import 'package:activity_learning_tracker/domain/entities/flashcard.dart';
import 'package:activity_learning_tracker/domain/entities/focus.dart';
import 'package:activity_learning_tracker/domain/entities/routine.dart';
import 'package:activity_learning_tracker/domain/repositories/repositories.dart';
import 'package:activity_learning_tracker/domain/services/analytics_engine.dart';

/// Actionable attention items surfaced cleanly on Dashboard & Analytics without guilt.
final class AttentionInsight {
  const AttentionInsight({
    required this.title,
    required this.detail,
    required this.route,
    required this.kind,
  });

  final String title;
  final String detail;
  final String route;
  final String kind;
}

/// Shared application service computing deterministic reports via [UnifiedAnalyticsEngine]
/// with bounded epoch-invalidated caching so Dashboard & Analytics stay 100% consistent.
final class AnalyticsService {
  AnalyticsService({
    required this.activities,
    required this.learning,
    required this.planning,
    required this.calendarRepo,
    required this.focusRepo,
    required this.routineRepo,
    required this.notesRepo,
    this.flashcardsRepo,
    this.achievementsRepo,
  });

  final ActivityRepository activities;
  final LearningRepository learning;
  final GoalProjectRepository planning;
  final CalendarReminderRepository calendarRepo;
  final FocusRepository focusRepo;
  final RoutineRepository routineRepo;
  final NoteJournalRepository notesRepo;
  final FlashcardRepository? flashcardsRepo;
  final AchievementRepository? achievementsRepo;

  int _cacheEpoch = 0;
  final LinkedHashMap<String, UnifiedAnalyticsReport> _cache = LinkedHashMap();
  static const int _maxCacheEntries = 16;

  /// Invalidates all cached analytics snapshots immediately after DB mutations.
  void invalidateCache() {
    _cacheEpoch++;
    _cache.clear();
  }

  Future<UnifiedAnalyticsReport> computeReport({
    required AnalyticsFilter filter,
    required LocalDate today,
    required DateTime nowUtc,
    String? displayTimezone,
  }) async {
    final prefs = await calendarRepo.loadPreferences();
    final tzName = displayTimezone ?? prefs.preferredTimezone;
    final key = '$_cacheEpoch|${filter.cacheKey(today, tzName)}';
    final cached = _cache.remove(key);
    if (cached != null) {
      _cache[key] = cached;
      return cached;
    }

    final (
      (
        actList,
        occList,
        completionEvents,
        actSessions,
        actTags,
        categories,
        tags,
        learnItems,
        learnSessions,
      ),
      (
        learnAssess,
        goals,
        milestones,
        projects,
        tasks,
        taskCorrections,
        taskTags,
        focusSessions,
        routineRuns,
      ),
      (
        notes,
        noteFolders,
        noteCollections,
        noteTags,
        internalLinks,
        entityLinks,
        flashcardsList,
        flashcardReviewsList,
        achievementUnlocksList,
      ),
    ) = await (
      (
        activities.listActivities(),
        activities.listAllOccurrences(),
        activities.listAllCompletionEvents(),
        activities.listAllSessions(),
        activities.listAllActivityTagIds(),
        activities.listCategories(),
        activities.listTags(),
        learning.listLearningItems(),
        learning.listAllLearningSessions(),
      ).wait,
      (
        learning.listAllLearningAssessments(),
        planning.listGoals(),
        planning.listAllMilestones(),
        planning.listProjects(),
        planning.listTasks(),
        planning.listAllTaskCorrections(),
        planning.listAllTaskTagIds(),
        focusRepo.listAllFocusSessions(),
        routineRepo.listAllRoutineRuns(),
      ).wait,
      (
        notesRepo.listNotes(),
        notesRepo.listFolders(),
        notesRepo.listCollections(),
        notesRepo.listAllNoteTagIds(),
        notesRepo.listAllInternalLinks(),
        notesRepo.listAllNoteLinks(),
        flashcardsRepo?.listCards() ?? Future.value(const <Flashcard>[]),
        flashcardsRepo?.listReviewEvents(limit: 2000) ??
            Future.value(const <FlashcardReviewEvent>[]),
        achievementsRepo?.listUnlockEvents() ??
            Future.value(const <AchievementUnlockEvent>[]),
      ).wait,
    ).wait;

    final report = UnifiedAnalyticsEngine.compute(
      filter: filter,
      today: today,
      nowUtc: nowUtc,
      displayTimezone: tzName,
      activities: actList,
      occurrences: occList,
      completionEvents: completionEvents,
      activitySessions: actSessions,
      activityTagIds: actTags,
      categories: categories,
      tags: tags,
      learningItems: learnItems,
      learningSessions: learnSessions,
      learningAssessments: learnAssess,
      goals: goals,
      milestones: milestones,
      projects: projects,
      tasks: tasks,
      taskCorrections: taskCorrections,
      taskTagIds: taskTags,
      focusSessions: focusSessions,
      routineRuns: routineRuns,
      notes: notes,
      noteFolders: noteFolders,
      noteCollections: noteCollections,
      noteTagIds: noteTags,
      noteInternalLinks: internalLinks,
      noteEntityLinks: entityLinks,
      flashcards: flashcardsList,
      flashcardReviews: flashcardReviewsList,
      achievementUnlocks: achievementUnlocksList,
    );

    _cache[key] = report;
    while (_cache.length > _maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
    return report;
  }

  /// Derives prioritized non-punitive attention signals across modules cleanly.
  Future<List<AttentionInsight>> computeAttentionInsights({
    required LocalDate today,
    required DateTime nowUtc,
  }) async {
    final insights = <AttentionInsight>[];

    final tasks = await planning.listTasks();
    final overdueTasks = tasks.where((t) => t.isOverdueAt(nowUtc)).toList();
    if (overdueTasks.isNotEmpty) {
      insights.add(
        AttentionInsight(
          title: '${overdueTasks.length} overdue task(s)',
          detail: overdueTasks.take(2).map((t) => t.title).join(', '),
          route: '/projects',
          kind: 'Overdue Work',
        ),
      );
    }

    final reminders = await calendarRepo.listReminders();
    final missedRems = reminders
        .where((r) => r.deliveryStatus == ReminderDeliveryStatus.missed)
        .toList();
    if (missedRems.isNotEmpty) {
      insights.add(
        AttentionInsight(
          title: '${missedRems.length} missed reminder(s)',
          detail: missedRems.take(2).map((r) => r.title).join(', '),
          route: '/notifications',
          kind: 'Reminders',
        ),
      );
    }

    final activitySessions = await activities.listOpenActivitySessions();
    final recoverActivities = activitySessions
        .where((s) => s.status == ActivitySessionStatus.needsRecovery)
        .length;
    if (recoverActivities > 0) {
      insights.add(
        AttentionInsight(
          title: 'Interrupted activity timer recovery waiting',
          detail: '$recoverActivities activity timer(s) interrupted',
          route: '/activities',
          kind: 'Recovery',
        ),
      );
    }

    final focus = await focusRepo.listAllFocusSessions();
    final recoverFocus = focus
        .where((f) => f.status == FocusSessionStatus.needsRecovery)
        .length;
    final runs = await routineRepo.listActiveRoutineRuns();
    final recoverRuns = runs
        .where((r) => r.status == RoutineRunStatus.needsRecovery)
        .length;
    if (recoverFocus > 0 || recoverRuns > 0) {
      insights.add(
        AttentionInsight(
          title: 'Interrupted timer recovery waiting',
          detail: 'Focus: $recoverFocus • Routines: $recoverRuns',
          route: '/focus',
          kind: 'Recovery',
        ),
      );
    }

    final todayReport = await computeReport(
      filter: const AnalyticsFilter(preset: AnalyticsDateRangePreset.last7Days),
      today: today,
      nowUtc: nowUtc,
    );
    if (todayReport.learning.topicsNeedingReviewCount > 0) {
      insights.add(
        AttentionInsight(
          title:
              '${todayReport.learning.topicsNeedingReviewCount} learning topic(s) need review',
          detail: todayReport.learning.topicsNeedingReviewTitles
              .take(2)
              .join(', '),
          route: '/learning',
          kind: 'Learning Review',
        ),
      );
    }
    if (todayReport.activities.missedOccurrences > 0) {
      insights.add(
        AttentionInsight(
          title:
              '${todayReport.activities.missedOccurrences} missed occurrence(s) in last 7 days',
          detail:
              'Missed entries remain uncompleted unless explicitly corrected.',
          route: '/activities',
          kind: 'Activities',
        ),
      );
    }

    return insights;
  }
}
