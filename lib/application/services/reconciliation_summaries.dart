/// Deterministic reconciliation summary DTOs produced by [DomainFoundationService].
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
    this.pausedTimerCount = 0,
    this.needsRecoverySessionCount = 0,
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
  final int pausedTimerCount;
  final int needsRecoverySessionCount;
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
