import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/achievement.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/flashcard.dart';
import 'package:activity_learning_tracker/domain/entities/focus.dart';
import 'package:activity_learning_tracker/domain/entities/goal.dart';
import 'package:activity_learning_tracker/domain/entities/learning.dart';
import 'package:activity_learning_tracker/domain/entities/note.dart';
import 'package:activity_learning_tracker/domain/entities/project_task.dart';
import 'package:activity_learning_tracker/domain/entities/routine.dart';
import 'package:activity_learning_tracker/domain/entities/taxonomy.dart';
import 'package:activity_learning_tracker/domain/services/focus_routine_analytics.dart';
import 'package:timezone/timezone.dart' as tz;

enum AnalyticsDateRangePreset {
  today('Today'),
  yesterday('Yesterday'),
  last7Days('Last 7 Days'),
  last30Days('Last 30 Days'),
  thisWeek('This Week'),
  thisMonth('This Month'),
  thisYear('This Year'),
  allTime('All Time'),
  custom('Custom Range');

  const AnalyticsDateRangePreset(this.label);
  final String label;
}

enum AnalyticsModuleScope {
  all('All Modules'),
  activities('Activities & Habits'),
  learning('Learning'),
  planning('Goals, Projects & Tasks'),
  focus('Focus & Routines'),
  notes('Notes & Journal');

  const AnalyticsModuleScope(this.label);
  final String label;
}

enum AnalyticsMetricProvenance {
  directlyRecorded('Recorded'),
  calculated('Calculated'),
  estimated('Estimated / Planned');

  const AnalyticsMetricProvenance(this.label);
  final String label;
}

/// Shared transparent definition for every metric displayed on Dashboard & Analytics.
final class AnalyticsMetricDefinition {
  const AnalyticsMetricDefinition({
    required this.id,
    required this.name,
    required this.module,
    required this.definition,
    required this.includedRecords,
    required this.excludedRecords,
    required this.dateBoundaryRule,
    required this.provenance,
  });

  final String id;
  final String name;
  final String module;
  final String definition;
  final String includedRecords;
  final String excludedRecords;
  final String dateBoundaryRule;
  final AnalyticsMetricProvenance provenance;
}

final class AnalyticsFilter {
  const AnalyticsFilter({
    this.preset = AnalyticsDateRangePreset.last7Days,
    this.customStart,
    this.customEnd,
    this.weekStartWeekday = 1,
    this.includeComparison = false,
    this.moduleScope = AnalyticsModuleScope.all,
    this.categoryId,
    this.tagId,
    this.goalId,
    this.projectId,
    this.learningItemId,
    this.activityId,
    this.focusOnly = false,
  });

  final AnalyticsDateRangePreset preset;
  final LocalDate? customStart;
  final LocalDate? customEnd;
  final int weekStartWeekday;
  final bool includeComparison;
  final AnalyticsModuleScope moduleScope;
  final String? categoryId;
  final String? tagId;
  final String? goalId;
  final String? projectId;
  final String? learningItemId;
  final String? activityId;
  final bool focusOnly;

  String cacheKey(LocalDate today, String timezoneName) => [
    preset.name,
    customStart?.toIsoDate() ?? '',
    customEnd?.toIsoDate() ?? '',
    weekStartWeekday,
    includeComparison,
    moduleScope.name,
    categoryId ?? '',
    tagId ?? '',
    goalId ?? '',
    projectId ?? '',
    learningItemId ?? '',
    activityId ?? '',
    focusOnly,
    today.toIsoDate(),
    timezoneName,
  ].join('|');
}

final class DailyAnalyticsTrendPoint {
  const DailyAnalyticsTrendPoint({
    required this.date,
    required this.completedOccurrences,
    required this.tasksCompleted,
    required this.focusMinutes,
    required this.learningMinutes,
    required this.journalEntries,
  });

  final LocalDate date;
  final int completedOccurrences;
  final int tasksCompleted;
  final int focusMinutes;
  final int learningMinutes;
  final int journalEntries;
}

final class ActivityAnalyticsMetrics {
  const ActivityAnalyticsMetrics({
    required this.activeActivitiesCount,
    required this.activeHabitsCount,
    required this.recurringActivitiesCount,
    required this.totalOccurrences,
    required this.completedOccurrences,
    required this.skippedOccurrences,
    required this.missedOccurrences,
    required this.plannedOpenOccurrences,
    required this.completionRatePercent,
    required this.activeSessionCount,
    required this.activeSessionMinutes,
    required this.quantityByUnit,
    required this.targetAchievementsCount,
    required this.categoryBreakdown,
    required this.tagBreakdown,
    required this.timeOfDayDistribution,
  });

  final int activeActivitiesCount;
  final int activeHabitsCount;
  final int recurringActivitiesCount;
  final int totalOccurrences;
  final int completedOccurrences;
  final int skippedOccurrences;
  final int missedOccurrences;
  final int plannedOpenOccurrences;
  final double? completionRatePercent;
  final int activeSessionCount;
  final int activeSessionMinutes;
  final Map<String, double> quantityByUnit;
  final int targetAchievementsCount;
  final Map<String, int> categoryBreakdown;
  final Map<String, int> tagBreakdown;
  final Map<String, int> timeOfDayDistribution;
}

final class LearningAnalyticsMetrics {
  const LearningAnalyticsMetrics({
    required this.totalItemsCount,
    required this.completedItemsCount,
    required this.totalStudyMinutes,
    required this.totalRevisionMinutes,
    required this.studySessionCount,
    required this.revisionSessionCount,
    required this.minutesByItemOrCourse,
    required this.learningPathProgressPercent,
    required this.assessmentsCount,
    required this.assessmentsPassedCount,
    required this.averageAssessmentScore,
    required this.scoreTrend,
    required this.topicsWithEvidenceCount,
    required this.topicsNeedingReviewCount,
    required this.topicsNeedingReviewTitles,
    this.srsDueCardsCount = 0,
    this.srsTotalReviewsCount = 0,
    this.srsKnownCardsCount = 0,
    this.srsMissedOrDifficultCount = 0,
    this.verifiedSkillsCount = 0,
    this.achievementsUnlockedCount = 0,
  });

  final int totalItemsCount;
  final int completedItemsCount;
  final int totalStudyMinutes;
  final int totalRevisionMinutes;
  final int studySessionCount;
  final int revisionSessionCount;
  final Map<String, int> minutesByItemOrCourse;
  final double? learningPathProgressPercent;
  final int assessmentsCount;
  final int assessmentsPassedCount;
  final double? averageAssessmentScore;
  final List<({LocalDate date, String title, double score, bool passed})>
  scoreTrend;
  final int topicsWithEvidenceCount;
  final int topicsNeedingReviewCount;
  final List<String> topicsNeedingReviewTitles;
  final int srsDueCardsCount;
  final int srsTotalReviewsCount;
  final int srsKnownCardsCount;
  final int srsMissedOrDifficultCount;
  final int verifiedSkillsCount;
  final int achievementsUnlockedCount;

  bool get impliesMasteryFromTimeOnly => false;
}

final class PlanningAnalyticsMetrics {
  const PlanningAnalyticsMetrics({
    required this.activeGoalsCount,
    required this.completedGoalsCount,
    required this.manualProgressGoalsCount,
    required this.calculatedProgressGoalsCount,
    required this.qualitativeGoalsCount,
    required this.milestonesCompleted,
    required this.milestonesTotal,
    required this.activeProjectsCount,
    required this.completedProjectsCount,
    required this.tasksInScopeCount,
    required this.tasksCompletedInRange,
    required this.tasksOpenNowCount,
    required this.tasksOverdueNowCount,
    required this.tasksBlockedNowCount,
    required this.tasksRescheduledOrCorrectedCount,
    required this.plannedEffortMinutes,
    required this.actualEffortMinutes,
    required this.projectBreakdown,
    required this.workloadByDate,
  });

  final int activeGoalsCount;
  final int completedGoalsCount;
  final int manualProgressGoalsCount;
  final int calculatedProgressGoalsCount;
  final int qualitativeGoalsCount;
  final int milestonesCompleted;
  final int milestonesTotal;
  final int activeProjectsCount;
  final int completedProjectsCount;
  final int tasksInScopeCount;
  final int tasksCompletedInRange;
  final int tasksOpenNowCount;
  final int tasksOverdueNowCount;
  final int tasksBlockedNowCount;
  final int tasksRescheduledOrCorrectedCount;
  final int plannedEffortMinutes;
  final int actualEffortMinutes;
  final List<({String title, int completedTasks, int totalTasks, double pct})>
  projectBreakdown;
  final Map<LocalDate, int> workloadByDate;
}

final class NotesJournalAnalyticsMetrics {
  const NotesJournalAnalyticsMetrics({
    required this.activeNotesCount,
    required this.notesCreatedInRange,
    required this.notesUpdatedInRange,
    required this.journalEntriesInRange,
    required this.distinctJournalDaysInRange,
    required this.pinnedNotesCount,
    required this.folderBreakdown,
    required this.collectionBreakdown,
    required this.tagBreakdown,
    required this.knowledgeConnectionsCount,
  });

  final int activeNotesCount;
  final int notesCreatedInRange;
  final int notesUpdatedInRange;
  final int journalEntriesInRange;
  final int distinctJournalDaysInRange;
  final int pinnedNotesCount;
  final Map<String, int> folderBreakdown;
  final Map<String, int> collectionBreakdown;
  final Map<String, int> tagBreakdown;
  final int knowledgeConnectionsCount;
}

final class AnalyticsComparisonSummary {
  const AnalyticsComparisonSummary({
    required this.previousStart,
    required this.previousEnd,
    required this.isEquivalentDuration,
    required this.isPartialCurrentPeriod,
    required this.completedOccurrencesDelta,
    required this.focusMinutesDelta,
    required this.learningMinutesDelta,
    required this.tasksCompletedDelta,
    required this.journalEntriesDelta,
  });

  final LocalDate previousStart;
  final LocalDate previousEnd;
  final bool isEquivalentDuration;
  final bool isPartialCurrentPeriod;
  final int completedOccurrencesDelta;
  final int focusMinutesDelta;
  final int learningMinutesDelta;
  final int tasksCompletedDelta;
  final int journalEntriesDelta;
}

final class UnifiedAnalyticsReport {
  const UnifiedAnalyticsReport({
    required this.filter,
    required this.rangeStart,
    required this.rangeEnd,
    required this.displayTimezone,
    required this.isPartialPeriod,
    required this.activities,
    required this.learning,
    required this.planning,
    required this.focusRoutines,
    required this.notesJournal,
    required this.dailyTrends,
    required this.metricDefinitions,
    this.comparison,
  });

  final AnalyticsFilter filter;
  final LocalDate rangeStart;
  final LocalDate rangeEnd;
  final String displayTimezone;
  final bool isPartialPeriod;
  final ActivityAnalyticsMetrics activities;
  final LearningAnalyticsMetrics learning;
  final PlanningAnalyticsMetrics planning;
  final FocusRoutineInsightsSummary focusRoutines;
  final NotesJournalAnalyticsMetrics notesJournal;
  final List<DailyAnalyticsTrendPoint> dailyTrends;
  final List<AnalyticsMetricDefinition> metricDefinitions;
  final AnalyticsComparisonSummary? comparison;
}

/// Pure-Dart deterministic cross-module analytics engine reusing
/// [FocusRoutineAnalytics] without creating any parallel analytics implementation.
abstract final class UnifiedAnalyticsEngine {
  static const List<AnalyticsMetricDefinition> canonicalMetricDefinitions = [
    AnalyticsMetricDefinition(
      id: 'activity_completion_rate',
      name: 'Activity Completion Rate',
      module: 'Activities & Habits',
      definition: 'Completed occurrences divided by total recorded + planned occurrences in range (%). Missed occurrences are never auto-completed or treated as skipped.',
      includedRecords: 'Active non-template activity occurrences in range.',
      excludedRecords:
          'Deleted or archived activities and unmaterialized future templates.',
      dateBoundaryRule:
          'LocalDate within [rangeStart..rangeEnd] in displayTimezone.',
      provenance: AnalyticsMetricProvenance.calculated,
    ),
    AnalyticsMetricDefinition(
      id: 'learning_study_vs_mastery',
      name: 'Study / Revision Time vs. Assessment Evidence',
      module: 'Learning',
      definition: 'Sums accumulated study & revision session durations separately from passed assessment records. Time spent never infers mastery.',
      includedRecords: 'Non-deleted learning items, sessions, and assessments.',
      excludedRecords: 'Archived or deleted items and template structures.',
      dateBoundaryRule: 'Session startedAtUtc and assessment assessedAtUtc mapped to displayTimezone date.',
      provenance: AnalyticsMetricProvenance.directlyRecorded,
    ),
    AnalyticsMetricDefinition(
      id: 'planning_progress_distinction',
      name: 'Goals & Tasks Progress (Manual vs. Calculated)',
      module: 'Goals, Projects & Tasks',
      definition: 'Deduplicates linked tasks by unique task ID so tasks attached to both a goal and project are never double-counted, and distinguishes manual-progress goals from calculated goals.',
      includedRecords: 'Non-template, non-archived, non-deleted goals, milestones, projects, and tasks.',
      excludedRecords: 'Archived, deleted/trashed, and template records.',
      dateBoundaryRule:
          'Task completedAtUtc / scheduledDate mapped to displayTimezone.',
      provenance: AnalyticsMetricProvenance.calculated,
    ),
    AnalyticsMetricDefinition(
      id: 'planning_effort_planned_vs_actual',
      name: 'Planned vs. Actual Effort',
      module: 'Goals, Projects & Tasks',
      definition: 'Planned minutes come from user task estimates; actual minutes sum explicitly recorded task actual effort.',
      includedRecords:
          'Tasks with plannedEffortMinutes or actualEffortMinutes recorded.',
      excludedRecords: 'Missing estimates are not invented or imputed.',
      dateBoundaryRule: 'Scoped tasks with completed/scheduled dates in range or open active scope.',
      provenance: AnalyticsMetricProvenance.estimated,
    ),
    AnalyticsMetricDefinition(
      id: 'focus_verified_active_time',
      name: 'Verified Focus Duration',
      module: 'Focus & Routines',
      definition: 'Computed by Phase 08 FocusRoutineAnalytics.compute from closed activeWork segments only. Breaks and unconfirmed clock/crash gaps are tracked separately and excluded.',
      includedRecords:
          'Non-archived, non-deleted FocusSessions anchored in range.',
      excludedRecords:
          'Break intervals, uncertain intervals, and trashed sessions.',
      dateBoundaryRule:
          'First segment startedAtUtc mapped to UTC/local date range.',
      provenance: AnalyticsMetricProvenance.directlyRecorded,
    ),
    AnalyticsMetricDefinition(
      id: 'notes_journal_counts',
      name: 'Notes & Journal Activity Counts',
      module: 'Notes & Journal',
      definition: 'Factual counts of created/updated notes, journal entries, folders, collections, tags, and knowledge links without sentiment or psychological scoring.',
      includedRecords:
          'Non-deleted notes and journal entries matching filters.',
      excludedRecords: 'Deleted/trashed notes and archived items.',
      dateBoundaryRule:
          'journalDate or note updatedAtUtc mapped to displayTimezone.',
      provenance: AnalyticsMetricProvenance.directlyRecorded,
    ),
  ];

  static ({LocalDate start, LocalDate end, bool isPartial}) resolveDateRange({
    required AnalyticsFilter filter,
    required LocalDate today,
  }) {
    switch (filter.preset) {
      case AnalyticsDateRangePreset.today:
        return (start: today, end: today, isPartial: false);
      case AnalyticsDateRangePreset.yesterday:
        final y = today.addDays(-1);
        return (start: y, end: y, isPartial: false);
      case AnalyticsDateRangePreset.last7Days:
        return (start: today.addDays(-6), end: today, isPartial: false);
      case AnalyticsDateRangePreset.last30Days:
        return (start: today.addDays(-29), end: today, isPartial: false);
      case AnalyticsDateRangePreset.thisWeek:
        final diff = (today.weekday - filter.weekStartWeekday) % 7;
        final start = today.addDays(-diff);
        return (
          start: start,
          end: today,
          isPartial: today.weekday != ((filter.weekStartWeekday + 5) % 7 + 1),
        );
      case AnalyticsDateRangePreset.thisMonth:
        final start = LocalDate(today.year, today.month, 1);
        final lastDay = daysInCalendarMonth(today.year, today.month);
        return (start: start, end: today, isPartial: today.day < lastDay);
      case AnalyticsDateRangePreset.thisYear:
        final start = LocalDate(today.year, 1, 1);
        return (
          start: start,
          end: today,
          isPartial: !(today.month == 12 && today.day == 31),
        );
      case AnalyticsDateRangePreset.allTime:
        return (
          start: const LocalDate(1970, 1, 1),
          end: today,
          isPartial: false,
        );
      case AnalyticsDateRangePreset.custom:
        final s = filter.customStart ?? today.addDays(-6);
        final e = filter.customEnd ?? today;
        return s.compareTo(e) <= 0
            ? (start: s, end: e, isPartial: e.compareTo(today) == 0)
            : (start: e, end: s, isPartial: s.compareTo(today) == 0);
    }
  }

  static LocalDate _toLocalDateInTz(DateTime utc, tz.Location loc) {
    final z = tz.TZDateTime.from(utc.toUtc(), loc);
    return LocalDate(z.year, z.month, z.day);
  }

  static int _hourInTz(DateTime utc, tz.Location loc) =>
      tz.TZDateTime.from(utc.toUtc(), loc).hour;

  static UnifiedAnalyticsReport compute({
    required AnalyticsFilter filter,
    required LocalDate today,
    required DateTime nowUtc,
    String displayTimezone = 'UTC',
    List<ActivityDefinition> activities = const [],
    List<ActivityOccurrence> occurrences = const [],
    List<ActivityCompletionEvent> completionEvents = const [],
    List<ActivitySession> activitySessions = const [],
    Map<String, List<String>> activityTagIds = const {},
    List<Category> categories = const [],
    List<Tag> tags = const [],
    List<LearningItem> learningItems = const [],
    List<LearningSession> learningSessions = const [],
    List<LearningAssessmentRecord> learningAssessments = const [],
    List<Flashcard> flashcards = const [],
    List<FlashcardReviewEvent> flashcardReviews = const [],
    List<AchievementUnlockEvent> achievementUnlocks = const [],
    List<Goal> goals = const [],
    List<Milestone> milestones = const [],
    List<Project> projects = const [],
    List<TaskItem> tasks = const [],
    List<TaskCorrection> taskCorrections = const [],
    Map<String, List<String>> taskTagIds = const {},
    List<FocusSession> focusSessions = const [],
    List<RoutineRun> routineRuns = const [],
    List<Note> notes = const [],
    List<NoteFolder> noteFolders = const [],
    List<NoteCollection> noteCollections = const [],
    Map<String, List<String>> noteTagIds = const {},
    List<NoteInternalLink> noteInternalLinks = const [],
    List<NoteLink> noteEntityLinks = const [],
  }) {
    ensureTimeZonesInitialized();
    final loc = resolveIanaLocation(displayTimezone);
    final resolved = resolveDateRange(filter: filter, today: today);

    final baseReport = _computeRange(
      filter: filter,
      rangeStart: resolved.start,
      rangeEnd: resolved.end,
      isPartialPeriod: resolved.isPartial,
      displayTimezone: displayTimezone,
      loc: loc,
      nowUtc: nowUtc,
      activities: activities,
      occurrences: occurrences,
      completionEvents: completionEvents,
      activitySessions: activitySessions,
      activityTagIds: activityTagIds,
      categories: categories,
      tags: tags,
      learningItems: learningItems,
      learningSessions: learningSessions,
      learningAssessments: learningAssessments,
      flashcards: flashcards,
      flashcardReviews: flashcardReviews,
      achievementUnlocks: achievementUnlocks,
      goals: goals,
      milestones: milestones,
      projects: projects,
      tasks: tasks,
      taskCorrections: taskCorrections,
      taskTagIds: taskTagIds,
      focusSessions: focusSessions,
      routineRuns: routineRuns,
      notes: notes,
      noteFolders: noteFolders,
      noteCollections: noteCollections,
      noteTagIds: noteTagIds,
      noteInternalLinks: noteInternalLinks,
      noteEntityLinks: noteEntityLinks,
    );

    AnalyticsComparisonSummary? comparison;
    if (filter.includeComparison &&
        filter.preset != AnalyticsDateRangePreset.allTime) {
      final spanDays =
          resolved.end
              .toUtcMidnight()
              .difference(resolved.start.toUtcMidnight())
              .inDays +
          1;
      final prevEnd = resolved.start.addDays(-1);
      final prevStart = prevEnd.addDays(-(spanDays - 1));
      final prevReport = _computeRange(
        filter: filter,
        rangeStart: prevStart,
        rangeEnd: prevEnd,
        isPartialPeriod: false,
        displayTimezone: displayTimezone,
        loc: loc,
        nowUtc: nowUtc,
        activities: activities,
        occurrences: occurrences,
        completionEvents: completionEvents,
        activitySessions: activitySessions,
        activityTagIds: activityTagIds,
        categories: categories,
        tags: tags,
        learningItems: learningItems,
        learningSessions: learningSessions,
        learningAssessments: learningAssessments,
        flashcards: flashcards,
        flashcardReviews: flashcardReviews,
        achievementUnlocks: achievementUnlocks,
        goals: goals,
        milestones: milestones,
        projects: projects,
        tasks: tasks,
        taskCorrections: taskCorrections,
        taskTagIds: taskTagIds,
        focusSessions: focusSessions,
        routineRuns: routineRuns,
        notes: notes,
        noteFolders: noteFolders,
        noteCollections: noteCollections,
        noteTagIds: noteTagIds,
        noteInternalLinks: noteInternalLinks,
        noteEntityLinks: noteEntityLinks,
      );
      comparison = AnalyticsComparisonSummary(
        previousStart: prevStart,
        previousEnd: prevEnd,
        isEquivalentDuration: true,
        isPartialCurrentPeriod: resolved.isPartial,
        completedOccurrencesDelta:
            baseReport.activities.completedOccurrences -
            prevReport.activities.completedOccurrences,
        focusMinutesDelta:
            baseReport.focusRoutines.totalVerifiedActiveDuration.inMinutes -
            prevReport.focusRoutines.totalVerifiedActiveDuration.inMinutes,
        learningMinutesDelta:
            (baseReport.learning.totalStudyMinutes +
                baseReport.learning.totalRevisionMinutes) -
            (prevReport.learning.totalStudyMinutes +
                prevReport.learning.totalRevisionMinutes),
        tasksCompletedDelta:
            baseReport.planning.tasksCompletedInRange -
            prevReport.planning.tasksCompletedInRange,
        journalEntriesDelta:
            baseReport.notesJournal.journalEntriesInRange -
            prevReport.notesJournal.journalEntriesInRange,
      );
    }

    return UnifiedAnalyticsReport(
      filter: baseReport.filter,
      rangeStart: baseReport.rangeStart,
      rangeEnd: baseReport.rangeEnd,
      displayTimezone: baseReport.displayTimezone,
      isPartialPeriod: baseReport.isPartialPeriod,
      activities: baseReport.activities,
      learning: baseReport.learning,
      planning: baseReport.planning,
      focusRoutines: baseReport.focusRoutines,
      notesJournal: baseReport.notesJournal,
      dailyTrends: baseReport.dailyTrends,
      metricDefinitions: canonicalMetricDefinitions,
      comparison: comparison,
    );
  }

  static UnifiedAnalyticsReport _computeRange({
    required AnalyticsFilter filter,
    required LocalDate rangeStart,
    required LocalDate rangeEnd,
    required bool isPartialPeriod,
    required String displayTimezone,
    required tz.Location loc,
    required DateTime nowUtc,
    required List<ActivityDefinition> activities,
    required List<ActivityOccurrence> occurrences,
    required List<ActivityCompletionEvent> completionEvents,
    required List<ActivitySession> activitySessions,
    required Map<String, List<String>> activityTagIds,
    required List<Category> categories,
    required List<Tag> tags,
    required List<LearningItem> learningItems,
    required List<LearningSession> learningSessions,
    required List<LearningAssessmentRecord> learningAssessments,
    required List<Flashcard> flashcards,
    required List<FlashcardReviewEvent> flashcardReviews,
    required List<AchievementUnlockEvent> achievementUnlocks,
    required List<Goal> goals,
    required List<Milestone> milestones,
    required List<Project> projects,
    required List<TaskItem> tasks,
    required List<TaskCorrection> taskCorrections,
    required Map<String, List<String>> taskTagIds,
    required List<FocusSession> focusSessions,
    required List<RoutineRun> routineRuns,
    required List<Note> notes,
    required List<NoteFolder> noteFolders,
    required List<NoteCollection> noteCollections,
    required Map<String, List<String>> noteTagIds,
    required List<NoteInternalLink> noteInternalLinks,
    required List<NoteLink> noteEntityLinks,
  }) {
    bool inDateRange(LocalDate d) =>
        d.compareTo(rangeStart) >= 0 && d.compareTo(rangeEnd) <= 0;

    final rangeStartUtc = tz.TZDateTime(
      loc,
      rangeStart.year,
      rangeStart.month,
      rangeStart.day,
    ).toUtc();
    final nextAfterEnd = rangeEnd.addDays(1);
    final rangeEndExclusiveUtc = tz.TZDateTime(
      loc,
      nextAfterEnd.year,
      nextAfterEnd.month,
      nextAfterEnd.day,
    ).toUtc();

    final categoryNames = {for (final c in categories) c.id: c.name};
    final tagNames = {for (final t in tags) t.id: t.name};

    // 1. Activities & Habits
    final activeActs = activities.where((a) {
      if (a.lifecycle.deletedAtUtc != null ||
          a.lifecycle.archivedAtUtc != null ||
          a.isTemplate) {
        return false;
      }
      if (filter.activityId != null && a.id != filter.activityId) return false;
      if (filter.categoryId != null && a.categoryId != filter.categoryId) {
        return false;
      }
      if (filter.tagId != null) {
        final tIds = activityTagIds[a.id] ?? const [];
        if (!tIds.contains(filter.tagId)) return false;
      }
      return true;
    }).toList();
    final actIds = {for (final a in activeActs) a.id};
    final actById = {for (final a in activeActs) a.id: a};

    var totalOcc = 0;
    var completedOcc = 0;
    var skippedOcc = 0;
    var missedOcc = 0;
    var plannedOpenOcc = 0;
    final catCounts = <String, int>{};
    final tagCounts = <String, int>{};
    final todCounts = <String, int>{
      'Morning (05–11)': 0,
      'Afternoon (12–16)': 0,
      'Evening (17–21)': 0,
      'Night (22–04)': 0,
    };
    final completedOccByDay = <LocalDate, int>{};

    for (final occ in occurrences) {
      if (!actIds.contains(occ.activityId) ||
          occ.lifecycle.deletedAtUtc != null ||
          !inDateRange(occ.localDate)) {
        continue;
      }
      totalOcc++;
      switch (occ.status) {
        case ActivityExecutionStatus.completed:
          completedOcc++;
          completedOccByDay[occ.localDate] =
              (completedOccByDay[occ.localDate] ?? 0) + 1;
          final hr = _hourInTz(occ.scheduledUtc, loc);
          final bucket = hr >= 5 && hr <= 11
              ? 'Morning (05–11)'
              : (hr >= 12 && hr <= 16
                    ? 'Afternoon (12–16)'
                    : (hr >= 17 && hr <= 21
                          ? 'Evening (17–21)'
                          : 'Night (22–04)'));
          todCounts[bucket] = (todCounts[bucket] ?? 0) + 1;
          final act = actById[occ.activityId];
          final catLabel = act?.categoryId == null
              ? 'Uncategorized'
              : (categoryNames[act!.categoryId!] ?? 'Category');
          catCounts[catLabel] = (catCounts[catLabel] ?? 0) + 1;
          for (final tId
              in activityTagIds[occ.activityId] ?? const <String>[]) {
            final tName = tagNames[tId] ?? tId;
            tagCounts[tName] = (tagCounts[tName] ?? 0) + 1;
          }
        case ActivityExecutionStatus.skipped:
          skippedOcc++;
        case ActivityExecutionStatus.missed:
          missedOcc++;
        case ActivityExecutionStatus.notStarted:
        case ActivityExecutionStatus.planned:
        case ActivityExecutionStatus.inProgress:
        case ActivityExecutionStatus.paused:
        case ActivityExecutionStatus.archived:
        case ActivityExecutionStatus.cancelled:
          plannedOpenOcc++;
      }
    }

    final quantityByUnit = <String, double>{};
    var targetAchievements = 0;
    for (final ev in completionEvents) {
      if (!actIds.contains(ev.activityId)) continue;
      final d = _toLocalDateInTz(ev.completedAtUtc, loc);
      if (!inDateRange(d)) continue;
      if (ev.numericValue != null) {
        final unit = ev.unitSnapshot.trim().isEmpty
            ? 'count'
            : ev.unitSnapshot.trim();
        quantityByUnit[unit] = (quantityByUnit[unit] ?? 0) + ev.numericValue!;
        final act = actById[ev.activityId];
        if (act?.measurement.targetValue != null &&
            ev.numericValue! >= act!.measurement.targetValue!) {
          targetAchievements++;
        }
      }
    }

    var actSessionCount = 0;
    var actSessionSec = 0;
    for (final s in activitySessions) {
      if (!actIds.contains(s.activityId)) continue;
      final d = _toLocalDateInTz(s.startedAtUtc, loc);
      if (!inDateRange(d)) continue;
      actSessionCount++;
      final end = s.endedAtUtc ?? nowUtc;
      if (!end.isBefore(s.startedAtUtc)) {
        actSessionSec += end.difference(s.startedAtUtc).inSeconds;
      }
    }

    final actMetrics = ActivityAnalyticsMetrics(
      activeActivitiesCount: activeActs.length,
      activeHabitsCount: activeActs
          .where((a) => a.kind == ActivityKind.habit)
          .length,
      recurringActivitiesCount: activeActs
          .where((a) => a.recurrenceRuleId != null)
          .length,
      totalOccurrences: totalOcc,
      completedOccurrences: completedOcc,
      skippedOccurrences: skippedOcc,
      missedOccurrences: missedOcc,
      plannedOpenOccurrences: plannedOpenOcc,
      completionRatePercent: totalOcc == 0
          ? null
          : (completedOcc / totalOcc) * 100.0,
      activeSessionCount: actSessionCount,
      activeSessionMinutes: actSessionSec ~/ 60,
      quantityByUnit: quantityByUnit,
      targetAchievementsCount: targetAchievements,
      categoryBreakdown: catCounts,
      tagBreakdown: tagCounts,
      timeOfDayDistribution: todCounts,
    );

    // 2. Learning (study duration strictly separated from verified mastery)
    final activeLearning = learningItems.where((l) {
      if (l.lifecycle.deletedAtUtc != null ||
          l.lifecycle.archivedAtUtc != null ||
          l.isTemplate) {
        return false;
      }
      if (filter.learningItemId != null && l.id != filter.learningItemId) {
        return false;
      }
      if (filter.goalId != null && l.linkedGoalId != filter.goalId) {
        return false;
      }
      return true;
    }).toList();
    final learnIds = {for (final l in activeLearning) l.id};
    final learnById = {for (final l in activeLearning) l.id: l};

    var studySec = 0;
    var revSec = 0;
    var studySessions = 0;
    var revSessions = 0;
    final minutesByItem = <String, int>{};
    final learningMinByDay = <LocalDate, int>{};

    for (final s in learningSessions) {
      if (!learnIds.contains(s.learningItemId)) continue;
      final d = _toLocalDateInTz(s.startedAtUtc, loc);
      if (!inDateRange(d)) continue;
      final sec = s.accumulatedSeconds;
      if (s.isRevision) {
        revSessions++;
        revSec += sec;
      } else {
        studySessions++;
        studySec += sec;
      }
      final mins = sec ~/ 60;
      final title = learnById[s.learningItemId]?.title ?? 'Learning item';
      minutesByItem[title] = (minutesByItem[title] ?? 0) + mins;
      learningMinByDay[d] = (learningMinByDay[d] ?? 0) + mins;
    }

    var assessCount = 0;
    var assessPassed = 0;
    var scoreSum = 0.0;
    var scoreSamples = 0;
    final scoreTrend =
        <({LocalDate date, String title, double score, bool passed})>[];
    final failedAssessmentItemIds = <String>{};

    for (final a in learningAssessments) {
      if (!learnIds.contains(a.learningItemId)) continue;
      final d = _toLocalDateInTz(a.assessedAtUtc, loc);
      if (!inDateRange(d)) continue;
      assessCount++;
      if (a.passed) {
        assessPassed++;
      } else {
        failedAssessmentItemIds.add(a.learningItemId);
      }
      if (a.scorePercent != null) {
        scoreSum += a.scorePercent!;
        scoreSamples++;
        scoreTrend.add((
          date: d,
          title: a.title,
          score: a.scorePercent!,
          passed: a.passed,
        ));
      }
    }
    scoreTrend.sort((a, b) => a.date.compareTo(b.date));

    final completedLearningCount = activeLearning
        .where((i) => i.status == LearningCompletionStatus.completed)
        .length;
    final orderedItems = activeLearning.where((i) => i.isOrdered).toList();
    final orderedCompleted = orderedItems
        .where((i) => i.status == LearningCompletionStatus.completed)
        .length;
    final reviewCandidates = activeLearning.where((i) {
      if (failedAssessmentItemIds.contains(i.id)) return true;
      return i.status == LearningCompletionStatus.inProgress &&
          !i.hasMasteryEvidence;
    }).toList();

    final activeCards = flashcards.where(
      (c) =>
          c.lifecycle.deletedAtUtc == null && c.lifecycle.archivedAtUtc == null,
    );
    var srsDue = 0;
    var srsKnown = 0;
    var srsMissedOrDiff = 0;
    for (final c in activeCards) {
      if (c.srsState.isDueAt(nowUtc)) srsDue++;
      if (!c.srsState.isSuspended) {
        if (c.srsState.difficultyStatus == FlashcardDifficultyStatus.known) {
          srsKnown++;
        } else if (c.srsState.isMissedOrDifficult()) {
          srsMissedOrDiff++;
        }
      }
    }
    final srsReviewsInRange = flashcardReviews
        .where((r) => inDateRange(_toLocalDateInTz(r.reviewedAtUtc, loc)))
        .length;
    final verifiedSkills = activeLearning
        .where((i) => i.kind == LearningItemKind.skill && i.hasMasteryEvidence)
        .length;

    final learnMetrics = LearningAnalyticsMetrics(
      totalItemsCount: activeLearning.length,
      completedItemsCount: completedLearningCount,
      totalStudyMinutes: studySec ~/ 60,
      totalRevisionMinutes: revSec ~/ 60,
      studySessionCount: studySessions,
      revisionSessionCount: revSessions,
      minutesByItemOrCourse: minutesByItem,
      learningPathProgressPercent: orderedItems.isEmpty
          ? null
          : (orderedCompleted / orderedItems.length) * 100.0,
      assessmentsCount: assessCount,
      assessmentsPassedCount: assessPassed,
      averageAssessmentScore: scoreSamples == 0
          ? null
          : scoreSum / scoreSamples,
      scoreTrend: scoreTrend,
      topicsWithEvidenceCount: activeLearning
          .where((i) => i.hasMasteryEvidence)
          .length,
      topicsNeedingReviewCount: reviewCandidates.length,
      topicsNeedingReviewTitles: reviewCandidates
          .take(6)
          .map((i) => i.title)
          .toList(),
      srsDueCardsCount: srsDue,
      srsTotalReviewsCount: srsReviewsInRange,
      srsKnownCardsCount: srsKnown,
      srsMissedOrDifficultCount: srsMissedOrDiff,
      verifiedSkillsCount: verifiedSkills,
      achievementsUnlockedCount: achievementUnlocks.length,
    );

    // 3. Goals, Projects & Tasks (zero double-counting by task ID!)
    final activeGoals = goals.where((g) {
      if (g.lifecycle.deletedAtUtc != null ||
          g.lifecycle.archivedAtUtc != null ||
          g.isTemplate) {
        return false;
      }
      if (filter.goalId != null && g.id != filter.goalId) return false;
      if (filter.categoryId != null && g.categoryId != filter.categoryId) {
        return false;
      }
      return true;
    }).toList();
    final goalIds = {for (final g in activeGoals) g.id};

    final activeProjects = projects.where((p) {
      if (p.lifecycle.deletedAtUtc != null ||
          p.lifecycle.archivedAtUtc != null) {
        return false;
      }
      if (filter.projectId != null && p.id != filter.projectId) return false;
      if (filter.goalId != null && p.goalId != filter.goalId) return false;
      if (filter.categoryId != null && p.categoryId != filter.categoryId) {
        return false;
      }
      return true;
    }).toList();
    final projectIds = {for (final p in activeProjects) p.id};

    final scopedMilestones = milestones.where((m) {
      if (m.goalId != null && !goalIds.contains(m.goalId)) return false;
      if (m.projectId != null && !projectIds.contains(m.projectId)) {
        return false;
      }
      if (m.goalId == null && m.projectId == null) return false;
      return true;
    }).toList();

    final seenTaskIds = <String>{};
    final scopedTasks = <TaskItem>[];
    for (final t in tasks) {
      if (t.lifecycle.deletedAtUtc != null ||
          t.lifecycle.archivedAtUtc != null) {
        continue;
      }
      if (filter.projectId != null && t.projectId != filter.projectId) {
        continue;
      }
      if (filter.goalId != null && t.linkedGoalId != filter.goalId) {
        continue;
      }
      if (filter.categoryId != null && t.categoryId != filter.categoryId) {
        continue;
      }
      if (filter.activityId != null &&
          t.linkedActivityId != filter.activityId) {
        continue;
      }
      if (filter.learningItemId != null &&
          t.linkedLearningItemId != filter.learningItemId) {
        continue;
      }
      if (filter.tagId != null) {
        final tTags = taskTagIds[t.id] ?? const [];
        if (!tTags.contains(filter.tagId)) continue;
      }
      if (seenTaskIds.add(t.id)) {
        scopedTasks.add(t);
      }
    }

    var tasksCompletedRange = 0;
    var plannedEffortMin = 0;
    var actualEffortMin = 0;
    final workloadByDate = <LocalDate, int>{};
    final tasksCompletedByDay = <LocalDate, int>{};

    for (final t in scopedTasks) {
      if (t.plannedEffortMinutes != null) {
        plannedEffortMin += t.plannedEffortMinutes!;
      }
      if (t.actualEffortMinutes != null) {
        actualEffortMin += t.actualEffortMinutes!;
      }
      if (t.scheduledDate != null && inDateRange(t.scheduledDate!)) {
        workloadByDate[t.scheduledDate!] =
            (workloadByDate[t.scheduledDate!] ?? 0) + 1;
      }
      if (t.status == TaskStatus.completed && t.completedAtUtc != null) {
        final cd = _toLocalDateInTz(t.completedAtUtc!, loc);
        if (inDateRange(cd)) {
          tasksCompletedRange++;
          tasksCompletedByDay[cd] = (tasksCompletedByDay[cd] ?? 0) + 1;
        }
      }
    }

    final correctionsCount = taskCorrections.where((c) {
      if (!seenTaskIds.contains(c.taskId)) return false;
      final cd = _toLocalDateInTz(c.correctedAtUtc, loc);
      return inDateRange(cd);
    }).length;

    final projectBreakdown = activeProjects.map((p) {
      final pt = scopedTasks.where((t) => t.projectId == p.id).toList();
      final done = pt.where((t) => t.status == TaskStatus.completed).length;
      final pct = pt.isEmpty ? 0.0 : (done / pt.length) * 100.0;
      return (
        title: p.title,
        completedTasks: done,
        totalTasks: pt.length,
        pct: pct,
      );
    }).toList();

    final planningMetrics = PlanningAnalyticsMetrics(
      activeGoalsCount: activeGoals.length,
      completedGoalsCount: activeGoals
          .where((g) => g.status == GoalStatus.completed)
          .length,
      manualProgressGoalsCount: activeGoals
          .where((g) => g.progressBasis == GoalProgressBasis.manualValue)
          .length,
      calculatedProgressGoalsCount: activeGoals
          .where(
            (g) =>
                g.progressBasis == GoalProgressBasis.milestones ||
                g.progressBasis == GoalProgressBasis.linkedTasks ||
                g.progressBasis == GoalProgressBasis.numericTarget,
          )
          .length,
      qualitativeGoalsCount: activeGoals
          .where((g) => g.progressBasis == GoalProgressBasis.qualitative)
          .length,
      milestonesCompleted: scopedMilestones.where((m) => m.isCompleted).length,
      milestonesTotal: scopedMilestones.length,
      activeProjectsCount: activeProjects.length,
      completedProjectsCount: activeProjects
          .where((p) => p.status == ProjectStatus.completed)
          .length,
      tasksInScopeCount: scopedTasks.length,
      tasksCompletedInRange: tasksCompletedRange,
      tasksOpenNowCount: scopedTasks
          .where(
            (t) =>
                t.status != TaskStatus.completed &&
                t.status != TaskStatus.cancelled,
          )
          .length,
      tasksOverdueNowCount: scopedTasks
          .where((t) => t.isOverdueAt(nowUtc))
          .length,
      tasksBlockedNowCount: scopedTasks
          .where((t) => t.status == TaskStatus.blocked)
          .length,
      tasksRescheduledOrCorrectedCount: correctionsCount,
      plannedEffortMinutes: plannedEffortMin,
      actualEffortMinutes: actualEffortMin,
      projectBreakdown: projectBreakdown,
      workloadByDate: workloadByDate,
    );

    // 4. Focus & Routines — REUSE Phase 08 FocusRoutineAnalytics directly!
    final eligibleFocus = focusSessions.where((s) {
      if (s.lifecycle.deletedAtUtc != null ||
          s.lifecycle.archivedAtUtc != null) {
        return false;
      }
      if (filter.activityId != null &&
          s.linkedActivityId != filter.activityId) {
        return false;
      }
      if (filter.learningItemId != null &&
          s.linkedLearningItemId != filter.learningItemId) {
        return false;
      }
      if (filter.goalId != null && s.linkedGoalId != filter.goalId) {
        return false;
      }
      if (filter.projectId != null && s.linkedProjectId != filter.projectId) {
        return false;
      }
      return true;
    }).toList();
    final eligibleRuns = routineRuns
        .where(
          (r) =>
              r.lifecycle.deletedAtUtc == null &&
              r.lifecycle.archivedAtUtc == null,
        )
        .toList();

    final focusSummary = FocusRoutineAnalytics.compute(
      sessions: eligibleFocus,
      routineRuns: eligibleRuns,
      taskTitles: {for (final t in tasks) t.id: t.title},
      learningTitles: {for (final l in learningItems) l.id: l.title},
      activityTitles: {for (final a in activities) a.id: a.title},
      goalTitles: {for (final g in goals) g.id: g.title},
      projectTitles: {for (final p in projects) p.id: p.title},
      rangeStartUtc: rangeStartUtc,
      rangeEndUtc: rangeEndExclusiveUtc.subtract(
        const Duration(milliseconds: 1),
      ),
    );

    // 5. Notes & Daily Journal (descriptive metadata counts only)
    final activeNotes = notes.where((n) {
      if (n.lifecycle.deletedAtUtc != null ||
          n.lifecycle.archivedAtUtc != null ||
          n.isTemplate) {
        return false;
      }
      if (filter.tagId != null) {
        final tIds = noteTagIds[n.id] ?? const [];
        if (!tIds.contains(filter.tagId)) return false;
      }
      return true;
    }).toList();

    final folderNames = {for (final f in noteFolders) f.id: f.name};
    final collectionNames = {for (final c in noteCollections) c.id: c.name};
    var createdRange = 0;
    var updatedRange = 0;
    var journalRange = 0;
    final journalDays = <LocalDate>{};
    final journalByDay = <LocalDate, int>{};
    final folderBreakdown = <String, int>{};
    final collectionBreakdown = <String, int>{};
    final noteTagBreakdown = <String, int>{};
    final activeNoteIds = <String>{};

    for (final n in activeNotes) {
      activeNoteIds.add(n.id);
      final cd = _toLocalDateInTz(n.lifecycle.createdAtUtc, loc);
      final ud = _toLocalDateInTz(n.lifecycle.updatedAtUtc, loc);
      if (inDateRange(cd)) createdRange++;
      if (inDateRange(ud)) updatedRange++;
      final folderLabel = n.folderId == null
          ? 'Unfiled'
          : (folderNames[n.folderId!] ?? 'Folder');
      folderBreakdown[folderLabel] = (folderBreakdown[folderLabel] ?? 0) + 1;
      if (n.collectionId != null) {
        final cLabel = collectionNames[n.collectionId!] ?? 'Collection';
        collectionBreakdown[cLabel] = (collectionBreakdown[cLabel] ?? 0) + 1;
      }
      for (final tId in noteTagIds[n.id] ?? const <String>[]) {
        final name = tagNames[tId] ?? tId;
        noteTagBreakdown[name] = (noteTagBreakdown[name] ?? 0) + 1;
      }
      if (n.isJournalEntry) {
        final jd = n.journalDate ?? cd;
        if (inDateRange(jd)) {
          journalRange++;
          journalDays.add(jd);
          journalByDay[jd] = (journalByDay[jd] ?? 0) + 1;
        }
      }
    }

    final knowledgeLinksCount =
        noteInternalLinks
            .where((l) => activeNoteIds.contains(l.sourceNoteId))
            .length +
        noteEntityLinks.where((l) => activeNoteIds.contains(l.noteId)).length;

    final notesMetrics = NotesJournalAnalyticsMetrics(
      activeNotesCount: activeNotes.length,
      notesCreatedInRange: createdRange,
      notesUpdatedInRange: updatedRange,
      journalEntriesInRange: journalRange,
      distinctJournalDaysInRange: journalDays.length,
      pinnedNotesCount: activeNotes.where((n) => n.isPinned).length,
      folderBreakdown: folderBreakdown,
      collectionBreakdown: collectionBreakdown,
      tagBreakdown: noteTagBreakdown,
      knowledgeConnectionsCount: knowledgeLinksCount,
    );

    // 6. Daily Trend Points (bounded to max 60 recent days in range)
    final allTrendDates = <LocalDate>{
      ...completedOccByDay.keys,
      ...tasksCompletedByDay.keys,
      ...learningMinByDay.keys,
      ...journalByDay.keys,
      for (final key in focusSummary.focusMinutesByDay.keys)
        LocalDate.parse(key),
    }.toList()..sort();

    final boundedTrendDates = allTrendDates.length > 60
        ? allTrendDates.sublist(allTrendDates.length - 60)
        : allTrendDates;
    final trends = [
      for (final d in boundedTrendDates)
        DailyAnalyticsTrendPoint(
          date: d,
          completedOccurrences: completedOccByDay[d] ?? 0,
          tasksCompleted: tasksCompletedByDay[d] ?? 0,
          focusMinutes: focusSummary.focusMinutesByDay[d.toIsoDate()] ?? 0,
          learningMinutes: learningMinByDay[d] ?? 0,
          journalEntries: journalByDay[d] ?? 0,
        ),
    ];

    return UnifiedAnalyticsReport(
      filter: filter,
      rangeStart: rangeStart,
      rangeEnd: rangeEnd,
      displayTimezone: displayTimezone,
      isPartialPeriod: isPartialPeriod,
      activities: actMetrics,
      learning: learnMetrics,
      planning: planningMetrics,
      focusRoutines: focusSummary,
      notesJournal: notesMetrics,
      dailyTrends: trends,
      metricDefinitions: canonicalMetricDefinitions,
    );
  }
}
