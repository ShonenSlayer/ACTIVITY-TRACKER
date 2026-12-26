import 'package:drift/drift.dart';

part 'app_database.g.dart';

class Categories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get parentId => text().nullable().references(
    Categories,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get colorHex => text().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get createdAtUtcMs => integer()();
  IntColumn get updatedAtUtcMs => integer()();
  IntColumn get archivedAtUtcMs => integer().nullable()();
  IntColumn get deletedAtUtcMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Tags extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().unique()();
  IntColumn get createdAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class RecurrenceRules extends Table {
  TextColumn get id => text()();
  TextColumn get frequency => text()();
  IntColumn get interval => integer()();
  TextColumn get startLocalDate => text()();
  TextColumn get wallTime => text()();
  TextColumn get ianaTimezone => text()();
  TextColumn get untilLocalDate => text().nullable()();
  IntColumn get maxOccurrences => integer().nullable()();
  TextColumn get byWeekdaysJson => text().withDefault(const Constant('[]'))();
  IntColumn get byMonthDay => integer().nullable()();
  IntColumn get byNthWeekdayNth => integer().nullable()();
  IntColumn get byNthWeekdayDay => integer().nullable()();
  TextColumn get excludedDatesJson =>
      text().withDefault(const Constant('[]'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class ActivityDefinitions extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get kind => text()();
  TextColumn get measurementKind => text()();
  TextColumn get measurementUnit => text()();
  IntColumn get measurementPrecision =>
      integer().withDefault(const Constant(0))();
  RealColumn get measurementMin => real().withDefault(const Constant(0))();
  RealColumn get measurementMax => real().nullable()();
  RealColumn get measurementTarget => real().nullable()();
  TextColumn get targetDirection => text()();
  TextColumn get displayFormat =>
      text().withDefault(const Constant('{value} {unit}'))();
  TextColumn get categoryId => text().nullable().references(
    Categories,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get recurrenceRuleId => text().nullable().references(
    RecurrenceRules,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get status => text()();
  BoolColumn get isTemplate => boolean().withDefault(const Constant(false))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get createdAtUtcMs => integer()();
  IntColumn get updatedAtUtcMs => integer()();
  IntColumn get archivedAtUtcMs => integer().nullable()();
  IntColumn get deletedAtUtcMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class OccurrenceOverrides extends Table {
  TextColumn get id => text()();
  TextColumn get ruleId =>
      text().references(RecurrenceRules, #id, onDelete: KeyAction.cascade)();
  TextColumn get originalDate => text()();
  TextColumn get rescheduledDate => text().nullable()();
  TextColumn get overrideWallTime => text().nullable()();
  BoolColumn get cancelled => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class ActivityOccurrences extends Table {
  TextColumn get id => text()();
  TextColumn get activityId => text().references(
    ActivityDefinitions,
    #id,
    onDelete: KeyAction.cascade,
  )();
  TextColumn get localDate => text()();
  IntColumn get scheduledUtcMs => integer()();
  TextColumn get status => text()();
  RealColumn get recordedValue => real().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get createdAtUtcMs => integer()();
  IntColumn get updatedAtUtcMs => integer()();
  IntColumn get archivedAtUtcMs => integer().nullable()();
  IntColumn get deletedAtUtcMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class ActivityCompletionEvents extends Table {
  TextColumn get id => text()();
  TextColumn get activityId => text().references(
    ActivityDefinitions,
    #id,
    onDelete: KeyAction.cascade,
  )();
  TextColumn get occurrenceId => text().nullable().references(
    ActivityOccurrences,
    #id,
    onDelete: KeyAction.setNull,
  )();
  IntColumn get completedAtUtcMs => integer()();
  TextColumn get titleSnapshot => text()();
  TextColumn get unitSnapshot => text()();
  RealColumn get numericValue => real().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class ActivityCorrections extends Table {
  TextColumn get id => text()();
  TextColumn get occurrenceId => text().references(
    ActivityOccurrences,
    #id,
    onDelete: KeyAction.cascade,
  )();
  TextColumn get previousStatus => text()();
  TextColumn get correctedStatus => text()();
  RealColumn get previousValue => real().nullable()();
  RealColumn get correctedValue => real().nullable()();
  TextColumn get reason => text()();
  IntColumn get correctedAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class ActivitySessions extends Table {
  TextColumn get id => text()();
  TextColumn get activityId => text().references(
    ActivityDefinitions,
    #id,
    onDelete: KeyAction.cascade,
  )();
  TextColumn get titleSnapshot => text().withDefault(const Constant(''))();
  TextColumn get unitSnapshot => text().withDefault(const Constant('min'))();
  IntColumn get plannedDurationMinutes => integer().nullable()();
  TextColumn get status => text().withDefault(const Constant('active'))();
  IntColumn get startedAtUtcMs => integer()();
  IntColumn get endedAtUtcMs => integer().nullable()();
  IntColumn get accumulatedActiveSeconds =>
      integer().withDefault(const Constant(0))();
  IntColumn get accumulatedPausedSeconds =>
      integer().withDefault(const Constant(0))();
  IntColumn get lastResumedAtUtcMs => integer().nullable()();
  IntColumn get pausedAtUtcMs => integer().nullable()();
  IntColumn get lastHeartbeatUtcMs => integer().nullable()();
  IntColumn get interruptedAtUtcMs => integer().nullable()();
  IntColumn get uncertainGapSeconds =>
      integer().withDefault(const Constant(0))();
  TextColumn get interruptionReason => text().nullable()();
  IntColumn get correctedActiveSeconds => integer().nullable()();
  TextColumn get correctionReason => text().nullable()();
  TextColumn get recoveryResolution => text().nullable()();
  TextColumn get timezoneName => text().withDefault(const Constant('UTC'))();
  TextColumn get notesSnapshot => text().withDefault(const Constant(''))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get updatedAtUtcMs => integer().withDefault(const Constant(0))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class ActivitySessionTransitions extends Table {
  TextColumn get id => text()();
  TextColumn get sessionId =>
      text().references(ActivitySessions, #id, onDelete: KeyAction.cascade)();
  TextColumn get transitionKind => text()();
  IntColumn get occurredAtUtcMs => integer()();
  IntColumn get deltaActiveSeconds =>
      integer().withDefault(const Constant(0))();
  IntColumn get deltaPausedSeconds =>
      integer().withDefault(const Constant(0))();
  IntColumn get uncertainSeconds => integer().withDefault(const Constant(0))();
  TextColumn get note => text().withDefault(const Constant(''))();
  TextColumn get idempotencyKey => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class ActivitySessionCorrections extends Table {
  TextColumn get id => text()();
  TextColumn get sessionId =>
      text().references(ActivitySessions, #id, onDelete: KeyAction.cascade)();
  IntColumn get previousActiveSeconds => integer()();
  IntColumn get newActiveSeconds => integer()();
  TextColumn get reason => text()();
  IntColumn get correctedAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class LearningSpaces extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get createdAtUtcMs => integer()();
  IntColumn get updatedAtUtcMs => integer()();
  IntColumn get archivedAtUtcMs => integer().nullable()();
  IntColumn get deletedAtUtcMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class LearningItems extends Table {
  TextColumn get id => text()();
  TextColumn get spaceId => text().nullable().references(
    LearningSpaces,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get title => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get summaryNotes => text().withDefault(const Constant(''))();
  TextColumn get kind => text()();
  TextColumn get customTypeLabel => text().nullable()();
  TextColumn get status => text()();
  IntColumn get masteryEvidenceCount =>
      integer().withDefault(const Constant(0))();
  IntColumn get estimatedMinutes => integer().nullable()();
  BoolColumn get isOrdered => boolean().withDefault(const Constant(true))();
  BoolColumn get isTemplate => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  TextColumn get linkedGoalId =>
      text().nullable().references(Goals, #id, onDelete: KeyAction.setNull)();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get createdAtUtcMs => integer()();
  IntColumn get updatedAtUtcMs => integer()();
  IntColumn get archivedAtUtcMs => integer().nullable()();
  IntColumn get deletedAtUtcMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class LearningRelationships extends Table {
  TextColumn get id => text()();
  TextColumn get sourceItemId =>
      text().references(LearningItems, #id, onDelete: KeyAction.cascade)();
  TextColumn get targetItemId =>
      text().references(LearningItems, #id, onDelete: KeyAction.cascade)();
  TextColumn get kind => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get createdAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class LearningSessions extends Table {
  TextColumn get id => text()();
  TextColumn get learningItemId =>
      text().references(LearningItems, #id, onDelete: KeyAction.cascade)();
  IntColumn get startedAtUtcMs => integer()();
  IntColumn get endedAtUtcMs => integer().nullable()();
  TextColumn get status => text().withDefault(const Constant('completed'))();
  IntColumn get accumulatedSeconds =>
      integer().withDefault(const Constant(0))();
  IntColumn get lastResumedAtUtcMs => integer().nullable()();
  BoolColumn get isRevision => boolean().withDefault(const Constant(false))();
  BoolColumn get verifiedAssessmentPassed =>
      boolean().withDefault(const Constant(false))();
  TextColumn get notesSnapshot => text().withDefault(const Constant(''))();
  TextColumn get correctionReason => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class LearningResources extends Table {
  TextColumn get id => text()();
  TextColumn get learningItemId =>
      text().references(LearningItems, #id, onDelete: KeyAction.cascade)();
  TextColumn get title => text()();
  TextColumn get resourceType => text()();
  TextColumn get urlOrPath => text()();
  TextColumn get attachmentId => text().nullable().references(
    Attachments,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get notes => text().withDefault(const Constant(''))();
  IntColumn get createdAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class LearningAssessments extends Table {
  TextColumn get id => text()();
  TextColumn get learningItemId =>
      text().references(LearningItems, #id, onDelete: KeyAction.cascade)();
  TextColumn get title => text()();
  BoolColumn get passed => boolean()();
  RealColumn get scorePercent => real().nullable()();
  TextColumn get evidenceNotes => text().withDefault(const Constant(''))();
  TextColumn get rubricScoresJson => text().withDefault(const Constant('[]'))();
  TextColumn get awardedSkillLevel => text().nullable()();
  IntColumn get assessedAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class FlashcardDecks extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get learningItemId => text().nullable().references(
    LearningItems,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get category => text().withDefault(const Constant(''))();
  IntColumn get targetRetentionPercent =>
      integer().withDefault(const Constant(90))();
  IntColumn get newCardsPerDayLimit => integer().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get createdAtUtcMs => integer()();
  IntColumn get updatedAtUtcMs => integer()();
  IntColumn get archivedAtUtcMs => integer().nullable()();
  IntColumn get deletedAtUtcMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Flashcards extends Table {
  TextColumn get id => text()();
  TextColumn get deckId =>
      text().references(FlashcardDecks, #id, onDelete: KeyAction.cascade)();
  TextColumn get learningItemId => text().nullable().references(
    LearningItems,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get frontMarkdown => text()();
  TextColumn get backMarkdown => text()();
  TextColumn get hintText => text().withDefault(const Constant(''))();
  TextColumn get tagsJson => text().withDefault(const Constant('[]'))();
  TextColumn get cardKind => text().withDefault(const Constant('basic'))();
  IntColumn get repetitionCount => integer().withDefault(const Constant(0))();
  RealColumn get easeFactor => real().withDefault(const Constant(2.5))();
  IntColumn get intervalDays => integer().withDefault(const Constant(0))();
  IntColumn get dueAtUtcMs => integer()();
  IntColumn get lastReviewedAtUtcMs => integer().nullable()();
  IntColumn get totalReviews => integer().withDefault(const Constant(0))();
  IntColumn get lapsesCount => integer().withDefault(const Constant(0))();
  IntColumn get knownStreak => integer().withDefault(const Constant(0))();
  TextColumn get difficultyStatus =>
      text().withDefault(const Constant('newCard'))();
  BoolColumn get isSuspended => boolean().withDefault(const Constant(false))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get createdAtUtcMs => integer()();
  IntColumn get updatedAtUtcMs => integer()();
  IntColumn get archivedAtUtcMs => integer().nullable()();
  IntColumn get deletedAtUtcMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class FlashcardReviewEvents extends Table {
  TextColumn get id => text()();
  TextColumn get cardId =>
      text().references(Flashcards, #id, onDelete: KeyAction.cascade)();
  TextColumn get deckId =>
      text().references(FlashcardDecks, #id, onDelete: KeyAction.cascade)();
  TextColumn get sessionId => text().nullable().references(
    LearningSessions,
    #id,
    onDelete: KeyAction.setNull,
  )();
  IntColumn get reviewedAtUtcMs => integer()();
  TextColumn get rating => text()();
  IntColumn get qualityScore => integer()();
  IntColumn get previousIntervalDays => integer()();
  IntColumn get newIntervalDays => integer()();
  RealColumn get previousEaseFactor => real()();
  RealColumn get newEaseFactor => real()();
  IntColumn get responseMillis => integer().nullable()();
  TextColumn get algorithmVersion =>
      text().withDefault(const Constant('sm2-v1'))();
  TextColumn get algorithmExplanation => text()();
  TextColumn get idempotencyKey => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class SkillRubricCriteria extends Table {
  TextColumn get id => text()();
  TextColumn get learningItemId =>
      text().references(LearningItems, #id, onDelete: KeyAction.cascade)();
  TextColumn get title => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  IntColumn get weight => integer().withDefault(const Constant(1))();
  RealColumn get passingThresholdPercent =>
      real().withDefault(const Constant(70.0))();
  TextColumn get targetLevel =>
      text().withDefault(const Constant('proficient'))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get createdAtUtcMs => integer()();
  IntColumn get updatedAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class AchievementPreferences extends Table {
  TextColumn get id => text()();
  BoolColumn get achievementsEnabled =>
      boolean().withDefault(const Constant(true))();
  BoolColumn get showCelebrationBanners =>
      boolean().withDefault(const Constant(true))();
  IntColumn get updatedAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class AchievementUnlockEvents extends Table {
  TextColumn get id => text()();
  TextColumn get achievementKey => text()();
  IntColumn get unlockedAtUtcMs => integer()();
  TextColumn get evidenceSummary => text()();
  IntColumn get acknowledgedAtUtcMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Goals extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get categoryId => text().nullable().references(
    Categories,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get horizon => text()();
  TextColumn get priority => text().withDefault(const Constant('medium'))();
  TextColumn get status => text().withDefault(const Constant('active'))();
  TextColumn get progressBasis => text()();
  TextColumn get startDate => text().nullable()();
  TextColumn get targetDate => text().nullable()();
  IntColumn get completedAtUtcMs => integer().nullable()();
  RealColumn get manualProgressPercent => real().nullable()();
  RealColumn get targetNumericValue => real().nullable()();
  RealColumn get currentNumericValue => real().nullable()();
  TextColumn get measurementUnit => text().nullable()();
  BoolColumn get isTemplate => boolean().withDefault(const Constant(false))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get createdAtUtcMs => integer()();
  IntColumn get updatedAtUtcMs => integer()();
  IntColumn get archivedAtUtcMs => integer().nullable()();
  IntColumn get deletedAtUtcMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Milestones extends Table {
  TextColumn get id => text()();
  TextColumn get goalId =>
      text().nullable().references(Goals, #id, onDelete: KeyAction.cascade)();
  TextColumn get projectId => text().nullable().references(
    Projects,
    #id,
    onDelete: KeyAction.cascade,
  )();
  TextColumn get title => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  IntColumn get sortOrder => integer()();
  TextColumn get targetDate => text().nullable()();
  IntColumn get completedAtUtcMs => integer().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get createdAtUtcMs => integer()();
  IntColumn get updatedAtUtcMs => integer()();
  IntColumn get archivedAtUtcMs => integer().nullable()();
  IntColumn get deletedAtUtcMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Projects extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get goalId =>
      text().nullable().references(Goals, #id, onDelete: KeyAction.setNull)();
  TextColumn get categoryId => text().nullable().references(
    Categories,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get priority => text().withDefault(const Constant('medium'))();
  TextColumn get status => text().withDefault(const Constant('active'))();
  TextColumn get startDate => text().nullable()();
  TextColumn get deadlineDate => text().nullable()();
  IntColumn get completedAtUtcMs => integer().nullable()();
  IntColumn get plannedEffortMinutes => integer().nullable()();
  IntColumn get actualEffortMinutes => integer().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get createdAtUtcMs => integer()();
  IntColumn get updatedAtUtcMs => integer()();
  IntColumn get archivedAtUtcMs => integer().nullable()();
  IntColumn get deletedAtUtcMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Tasks extends Table {
  TextColumn get id => text()();
  TextColumn get projectId => text().nullable().references(
    Projects,
    #id,
    onDelete: KeyAction.cascade,
  )();
  TextColumn get parentTaskId =>
      text().nullable().references(Tasks, #id, onDelete: KeyAction.cascade)();
  TextColumn get title => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get categoryId => text().nullable().references(
    Categories,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get status => text()();
  TextColumn get priority => text()();
  TextColumn get scheduledDate => text().nullable()();
  TextColumn get startDate => text().nullable()();
  IntColumn get deadlineUtcMs => integer().nullable()();
  TextColumn get recurrenceRuleId => text().nullable().references(
    RecurrenceRules,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get linkedGoalId =>
      text().nullable().references(Goals, #id, onDelete: KeyAction.setNull)();
  TextColumn get linkedActivityId => text().nullable().references(
    ActivityDefinitions,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get linkedLearningItemId => text().nullable().references(
    LearningItems,
    #id,
    onDelete: KeyAction.setNull,
  )();
  IntColumn get plannedEffortMinutes => integer().nullable()();
  IntColumn get actualEffortMinutes => integer().nullable()();
  IntColumn get completedAtUtcMs => integer().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get createdAtUtcMs => integer()();
  IntColumn get updatedAtUtcMs => integer()();
  IntColumn get archivedAtUtcMs => integer().nullable()();
  IntColumn get deletedAtUtcMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class TaskDependencies extends Table {
  TextColumn get id => text()();
  TextColumn get taskId =>
      text().references(Tasks, #id, onDelete: KeyAction.cascade)();
  TextColumn get dependsOnTaskId =>
      text().references(Tasks, #id, onDelete: KeyAction.cascade)();
  IntColumn get createdAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class GoalProgressEvents extends Table {
  TextColumn get id => text()();
  TextColumn get goalId =>
      text().references(Goals, #id, onDelete: KeyAction.cascade)();
  TextColumn get evidenceKind => text()();
  TextColumn get title => text()();
  TextColumn get projectId => text().nullable().references(
    Projects,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get taskId =>
      text().nullable().references(Tasks, #id, onDelete: KeyAction.setNull)();
  TextColumn get activityId => text().nullable().references(
    ActivityDefinitions,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get learningItemId => text().nullable().references(
    LearningItems,
    #id,
    onDelete: KeyAction.setNull,
  )();
  RealColumn get numericDelta => real().nullable()();
  RealColumn get progressPercentSnapshot => real().nullable()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  IntColumn get recordedAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class PlanningResources extends Table {
  TextColumn get id => text()();
  TextColumn get goalId =>
      text().nullable().references(Goals, #id, onDelete: KeyAction.cascade)();
  TextColumn get projectId => text().nullable().references(
    Projects,
    #id,
    onDelete: KeyAction.cascade,
  )();
  TextColumn get taskId =>
      text().nullable().references(Tasks, #id, onDelete: KeyAction.cascade)();
  TextColumn get title => text()();
  TextColumn get resourceType => text()();
  TextColumn get urlOrPath => text()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  IntColumn get createdAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class TaskCompletionEvents extends Table {
  TextColumn get id => text()();
  TextColumn get taskId =>
      text().references(Tasks, #id, onDelete: KeyAction.cascade)();
  IntColumn get completedAtUtcMs => integer()();
  TextColumn get titleSnapshot => text()();
  IntColumn get actualEffortMinutes => integer().nullable()();
  TextColumn get notesSnapshot => text().withDefault(const Constant(''))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class TaskCorrections extends Table {
  TextColumn get id => text()();
  TextColumn get taskId =>
      text().references(Tasks, #id, onDelete: KeyAction.cascade)();
  TextColumn get previousStatus => text()();
  TextColumn get correctedStatus => text()();
  IntColumn get previousActualMinutes => integer().nullable()();
  IntColumn get correctedActualMinutes => integer().nullable()();
  TextColumn get reason => text()();
  IntColumn get correctedAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class TaskTags extends Table {
  TextColumn get id => text()();
  TextColumn get taskId =>
      text().references(Tasks, #id, onDelete: KeyAction.cascade)();
  TextColumn get tagId =>
      text().references(Tags, #id, onDelete: KeyAction.cascade)();
  IntColumn get createdAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class FocusSessions extends Table {
  TextColumn get id => text()();
  TextColumn get title => text().withDefault(const Constant('Focus Session'))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get timerMode => text().withDefault(const Constant('countdown'))();
  IntColumn get plannedFocusMinutes => integer().nullable()();
  IntColumn get plannedBreakMinutes => integer().nullable()();
  TextColumn get status => text()();
  TextColumn get categoryId => text().nullable().references(
    Categories,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get linkedTaskId =>
      text().nullable().references(Tasks, #id, onDelete: KeyAction.setNull)();
  TextColumn get linkedLearningItemId => text().nullable().references(
    LearningItems,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get linkedActivityId => text().nullable().references(
    ActivityDefinitions,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get linkedGoalId =>
      text().nullable().references(Goals, #id, onDelete: KeyAction.setNull)();
  TextColumn get linkedProjectId => text().nullable().references(
    Projects,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get linkedRoutineRunId => text().nullable()();
  BoolColumn get distractionFree =>
      boolean().withDefault(const Constant(false))();
  IntColumn get lastHeartbeatUtcMs => integer().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get createdAtUtcMs => integer()();
  IntColumn get updatedAtUtcMs => integer()();
  IntColumn get archivedAtUtcMs => integer().nullable()();
  IntColumn get deletedAtUtcMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class FocusSegments extends Table {
  TextColumn get id => text()();
  TextColumn get sessionId =>
      text().references(FocusSessions, #id, onDelete: KeyAction.cascade)();
  TextColumn get kind => text()();
  IntColumn get startedAtUtcMs => integer()();
  IntColumn get endedAtUtcMs => integer().nullable()();
  BoolColumn get isUncertain => boolean().withDefault(const Constant(false))();
  TextColumn get uncertaintyReason => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class FocusPresets extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get focusMinutes => integer()();
  IntColumn get shortBreakMinutes => integer()();
  IntColumn get longBreakMinutes => integer()();
  IntColumn get sessionsBeforeLongBreak => integer()();
  TextColumn get timerMode => text().withDefault(const Constant('countdown'))();
  BoolColumn get autoStartBreak =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get soundEnabled => boolean().withDefault(const Constant(false))();
  BoolColumn get notificationsEnabled =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get createdAtUtcMs => integer()();
  IntColumn get updatedAtUtcMs => integer()();
  IntColumn get archivedAtUtcMs => integer().nullable()();
  IntColumn get deletedAtUtcMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class FocusCorrections extends Table {
  TextColumn get id => text()();
  TextColumn get sessionId =>
      text().references(FocusSessions, #id, onDelete: KeyAction.cascade)();
  IntColumn get previousVerifiedSeconds => integer()();
  IntColumn get newVerifiedSeconds => integer()();
  TextColumn get reason => text()();
  IntColumn get correctedAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class RoutineTemplates extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get categoryId => text().nullable().references(
    Categories,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get recurrenceRuleId => text().nullable().references(
    RecurrenceRules,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get ianaTimezone => text().withDefault(const Constant('UTC'))();
  BoolColumn get isTemplate => boolean().withDefault(const Constant(false))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get createdAtUtcMs => integer()();
  IntColumn get updatedAtUtcMs => integer()();
  IntColumn get archivedAtUtcMs => integer().nullable()();
  IntColumn get deletedAtUtcMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class RoutineSteps extends Table {
  TextColumn get id => text()();
  TextColumn get routineTemplateId =>
      text().references(RoutineTemplates, #id, onDelete: KeyAction.cascade)();
  IntColumn get sortOrder => integer()();
  TextColumn get title => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get stepKind => text()();
  IntColumn get estimatedMinutes => integer().withDefault(const Constant(10))();
  BoolColumn get isOptional => boolean().withDefault(const Constant(false))();
  TextColumn get activityId => text().nullable().references(
    ActivityDefinitions,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get learningItemId => text().nullable().references(
    LearningItems,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get taskId =>
      text().nullable().references(Tasks, #id, onDelete: KeyAction.setNull)();
  TextColumn get focusPresetId => text().nullable().references(
    FocusPresets,
    #id,
    onDelete: KeyAction.setNull,
  )();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class RoutineRuns extends Table {
  TextColumn get id => text()();
  TextColumn get routineTemplateId => text().nullable().references(
    RoutineTemplates,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get titleSnapshot => text()();
  TextColumn get status => text()();
  IntColumn get startedAtUtcMs => integer()();
  IntColumn get endedAtUtcMs => integer().nullable()();
  IntColumn get lastHeartbeatUtcMs => integer().nullable()();
  IntColumn get currentStepIndex => integer().withDefault(const Constant(0))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get createdAtUtcMs => integer()();
  IntColumn get updatedAtUtcMs => integer()();
  IntColumn get archivedAtUtcMs => integer().nullable()();
  IntColumn get deletedAtUtcMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class RoutineStepRuns extends Table {
  TextColumn get id => text()();
  TextColumn get routineRunId =>
      text().references(RoutineRuns, #id, onDelete: KeyAction.cascade)();
  TextColumn get sourceStepId => text().nullable()();
  IntColumn get stepOrder => integer()();
  TextColumn get titleSnapshot => text()();
  TextColumn get stepKind => text()();
  IntColumn get estimatedMinutes => integer().withDefault(const Constant(10))();
  BoolColumn get isOptional => boolean().withDefault(const Constant(false))();
  TextColumn get activityId => text().nullable().references(
    ActivityDefinitions,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get learningItemId => text().nullable().references(
    LearningItems,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get taskId =>
      text().nullable().references(Tasks, #id, onDelete: KeyAction.setNull)();
  TextColumn get linkedFocusSessionId => text().nullable().references(
    FocusSessions,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get status => text()();
  IntColumn get accumulatedActiveSeconds =>
      integer().withDefault(const Constant(0))();
  IntColumn get lastResumedAtUtcMs => integer().nullable()();
  IntColumn get completedAtUtcMs => integer().nullable()();
  TextColumn get notes => text().withDefault(const Constant(''))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class NoteFolders extends Table {
  TextColumn get id => text()();
  TextColumn get parentFolderId => text().nullable().references(
    NoteFolders,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get name => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get createdAtUtcMs => integer()();
  IntColumn get updatedAtUtcMs => integer()();
  IntColumn get archivedAtUtcMs => integer().nullable()();
  IntColumn get deletedAtUtcMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class NoteCollections extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get createdAtUtcMs => integer()();
  IntColumn get updatedAtUtcMs => integer()();
  IntColumn get archivedAtUtcMs => integer().nullable()();
  IntColumn get deletedAtUtcMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Notes extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get body => text()();
  TextColumn get folderName => text().nullable()();
  TextColumn get folderId => text().nullable().references(
    NoteFolders,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get collectionId => text().nullable().references(
    NoteCollections,
    #id,
    onDelete: KeyAction.setNull,
  )();
  BoolColumn get isPinned => boolean().withDefault(const Constant(false))();
  BoolColumn get isDraft => boolean().withDefault(const Constant(false))();
  BoolColumn get isTemplate => boolean().withDefault(const Constant(false))();
  BoolColumn get isJournalEntry =>
      boolean().withDefault(const Constant(false))();
  TextColumn get journalDate => text().nullable()();
  TextColumn get moodTag => text().nullable()();
  TextColumn get contentFormat =>
      text().withDefault(const Constant('markdown'))();
  IntColumn get lastAccessedAtUtcMs => integer().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get createdAtUtcMs => integer()();
  IntColumn get updatedAtUtcMs => integer()();
  IntColumn get archivedAtUtcMs => integer().nullable()();
  IntColumn get deletedAtUtcMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class NoteTags extends Table {
  TextColumn get noteId =>
      text().references(Notes, #id, onDelete: KeyAction.cascade)();
  TextColumn get tagId =>
      text().references(Tags, #id, onDelete: KeyAction.cascade)();
  IntColumn get createdAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {noteId, tagId};
}

class NoteRevisions extends Table {
  TextColumn get id => text()();
  TextColumn get noteId =>
      text().references(Notes, #id, onDelete: KeyAction.cascade)();
  IntColumn get noteVersion => integer()();
  TextColumn get titleSnapshot => text()();
  TextColumn get bodySnapshot => text()();
  TextColumn get changeSummary => text()();
  IntColumn get createdAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class NoteInternalLinks extends Table {
  TextColumn get id => text()();
  TextColumn get sourceNoteId =>
      text().references(Notes, #id, onDelete: KeyAction.cascade)();
  TextColumn get targetNoteId =>
      text().references(Notes, #id, onDelete: KeyAction.cascade)();
  IntColumn get createdAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class JournalEntries extends Table {
  TextColumn get id => text()();
  TextColumn get entryDate => text()();
  TextColumn get content => text()();
  TextColumn get moodTag => text().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get createdAtUtcMs => integer()();
  IntColumn get updatedAtUtcMs => integer()();
  IntColumn get archivedAtUtcMs => integer().nullable()();
  IntColumn get deletedAtUtcMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Attachments extends Table {
  TextColumn get id => text()();
  TextColumn get noteId =>
      text().nullable().references(Notes, #id, onDelete: KeyAction.cascade)();
  TextColumn get fileName => text()();
  TextColumn get mimeType => text()();
  IntColumn get sizeBytes => integer()();
  TextColumn get sha256Hex => text()();
  TextColumn get relativeStoragePath => text()();
  TextColumn get storageStatus =>
      text().withDefault(const Constant('recordedMetadataOnly'))();
  IntColumn get createdAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Typed link table preserving Note independence when target records are deleted.
class NoteLinks extends Table {
  TextColumn get id => text()();
  TextColumn get noteId =>
      text().references(Notes, #id, onDelete: KeyAction.cascade)();
  TextColumn get targetKind => text()();
  TextColumn get activityId => text().nullable().references(
    ActivityDefinitions,
    #id,
    onDelete: KeyAction.cascade,
  )();
  TextColumn get learningItemId => text().nullable().references(
    LearningItems,
    #id,
    onDelete: KeyAction.cascade,
  )();
  TextColumn get goalId =>
      text().nullable().references(Goals, #id, onDelete: KeyAction.cascade)();
  TextColumn get projectId => text().nullable().references(
    Projects,
    #id,
    onDelete: KeyAction.cascade,
  )();
  TextColumn get taskId =>
      text().nullable().references(Tasks, #id, onDelete: KeyAction.cascade)();
  TextColumn get focusSessionId => text().nullable().references(
    FocusSessions,
    #id,
    onDelete: KeyAction.cascade,
  )();
  TextColumn get routineTemplateId => text().nullable().references(
    RoutineTemplates,
    #id,
    onDelete: KeyAction.cascade,
  )();
  TextColumn get calendarEventId => text().nullable().references(
    CalendarEvents,
    #id,
    onDelete: KeyAction.cascade,
  )();
  IntColumn get createdAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class ChangeJournalEntries extends Table {
  TextColumn get id => text()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get operation => text()();
  IntColumn get entityVersion => integer()();
  IntColumn get changedAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class AuditEvents extends Table {
  TextColumn get id => text()();
  TextColumn get eventType => text()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get summary => text()();
  IntColumn get occurredAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class ActivityTags extends Table {
  TextColumn get id => text()();
  TextColumn get activityId => text().references(
    ActivityDefinitions,
    #id,
    onDelete: KeyAction.cascade,
  )();
  TextColumn get tagId =>
      text().references(Tags, #id, onDelete: KeyAction.cascade)();
  IntColumn get createdAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class CustomFieldDefinitions extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get fieldType => text()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get createdAtUtcMs => integer()();
  IntColumn get updatedAtUtcMs => integer()();
  IntColumn get archivedAtUtcMs => integer().nullable()();
  IntColumn get deletedAtUtcMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class ActivityCustomFieldValues extends Table {
  TextColumn get id => text()();
  TextColumn get activityId => text().references(
    ActivityDefinitions,
    #id,
    onDelete: KeyAction.cascade,
  )();
  TextColumn get fieldId => text().references(
    CustomFieldDefinitions,
    #id,
    onDelete: KeyAction.cascade,
  )();
  TextColumn get valueText => text()();
  IntColumn get updatedAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class CalendarEvents extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get categoryId => text().nullable().references(
    Categories,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get startDate => text()();
  TextColumn get endDate => text()();
  BoolColumn get isAllDay => boolean().withDefault(const Constant(false))();
  TextColumn get startWallTime => text().nullable()();
  TextColumn get endWallTime => text().nullable()();
  TextColumn get ianaTimezone => text().withDefault(const Constant('UTC'))();
  TextColumn get recurrenceRuleId => text().nullable().references(
    RecurrenceRules,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get timeSemantics =>
      text().withDefault(const Constant('scheduled'))();
  TextColumn get status => text().withDefault(const Constant('planned'))();
  IntColumn get completedAtUtcMs => integer().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get createdAtUtcMs => integer()();
  IntColumn get updatedAtUtcMs => integer()();
  IntColumn get archivedAtUtcMs => integer().nullable()();
  IntColumn get deletedAtUtcMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Reminders extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get category => text().withDefault(const Constant('general'))();
  TextColumn get triggerType => text()();
  IntColumn get offsetMinutesBefore => integer().nullable()();
  IntColumn get exactScheduledUtcMs => integer().nullable()();
  IntColumn get scheduledForUtcMs => integer()();
  IntColumn get effectiveDeliveryUtcMs => integer()();
  BoolColumn get deferredByQuietHours =>
      boolean().withDefault(const Constant(false))();
  TextColumn get deliveryStatus =>
      text().withDefault(const Constant('scheduled'))();
  TextColumn get deduplicationKey => text()();
  IntColumn get snoozedUntilUtcMs => integer().nullable()();
  IntColumn get deliveredAtUtcMs => integer().nullable()();
  IntColumn get dismissedAtUtcMs => integer().nullable()();
  IntColumn get lastEvaluatedUtcMs => integer().nullable()();
  TextColumn get calendarEventId => text().nullable().references(
    CalendarEvents,
    #id,
    onDelete: KeyAction.cascade,
  )();
  TextColumn get activityId => text().nullable().references(
    ActivityDefinitions,
    #id,
    onDelete: KeyAction.cascade,
  )();
  TextColumn get learningItemId => text().nullable().references(
    LearningItems,
    #id,
    onDelete: KeyAction.cascade,
  )();
  TextColumn get goalId =>
      text().nullable().references(Goals, #id, onDelete: KeyAction.cascade)();
  TextColumn get milestoneId => text().nullable().references(
    Milestones,
    #id,
    onDelete: KeyAction.cascade,
  )();
  TextColumn get projectId => text().nullable().references(
    Projects,
    #id,
    onDelete: KeyAction.cascade,
  )();
  TextColumn get taskId =>
      text().nullable().references(Tasks, #id, onDelete: KeyAction.cascade)();
  TextColumn get routineTemplateId => text().nullable().references(
    RoutineTemplates,
    #id,
    onDelete: KeyAction.cascade,
  )();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get createdAtUtcMs => integer()();
  IntColumn get updatedAtUtcMs => integer()();
  IntColumn get archivedAtUtcMs => integer().nullable()();
  IntColumn get deletedAtUtcMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class ReminderHistoryEvents extends Table {
  TextColumn get id => text()();
  TextColumn get reminderId =>
      text().references(Reminders, #id, onDelete: KeyAction.cascade)();
  TextColumn get status => text()();
  TextColumn get summary => text()();
  IntColumn get occurredAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class CalendarPreferences extends Table {
  TextColumn get id => text()();
  IntColumn get weekStartWeekday => integer().withDefault(const Constant(1))();
  TextColumn get preferredTimezone =>
      text().withDefault(const Constant('UTC'))();
  BoolColumn get use24HourFormat =>
      boolean().withDefault(const Constant(true))();
  BoolColumn get quietHoursEnabled =>
      boolean().withDefault(const Constant(true))();
  IntColumn get quietHoursStartMinutes =>
      integer().withDefault(const Constant(1320))();
  IntColumn get quietHoursEndMinutes =>
      integer().withDefault(const Constant(420))();
  IntColumn get defaultLeadMinutes =>
      integer().withDefault(const Constant(15))();
  TextColumn get permissionStatus =>
      text().withDefault(const Constant('unsupported'))();
  TextColumn get enabledCategoriesJson =>
      text().withDefault(const Constant('[]'))();
  IntColumn get updatedAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class DashboardPreferences extends Table {
  TextColumn get id => text()();
  TextColumn get widgetOrderJson => text().withDefault(const Constant('[]'))();
  TextColumn get hiddenWidgetIdsJson =>
      text().withDefault(const Constant('[]'))();
  TextColumn get wideWidgetIdsJson =>
      text().withDefault(const Constant('[]'))();
  TextColumn get widgetSizesJson => text().withDefault(const Constant('{}'))();
  BoolColumn get showSamplePreview =>
      boolean().withDefault(const Constant(false))();
  TextColumn get recentSearchesJson =>
      text().withDefault(const Constant('[]'))();
  IntColumn get updatedAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class AppearancePreferences extends Table {
  TextColumn get id => text()();
  TextColumn get themePreference =>
      text().withDefault(const Constant('system'))();
  TextColumn get densityMode =>
      text().withDefault(const Constant('comfortable'))();
  TextColumn get accentPreset =>
      text().withDefault(const Constant('tealSlate'))();
  RealColumn get textScale => real().withDefault(const Constant(1.0))();
  BoolColumn get reduceMotion => boolean().withDefault(const Constant(false))();
  TextColumn get localeCode => text().withDefault(const Constant('system'))();
  IntColumn get updatedAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class BackupRecords extends Table {
  TextColumn get id => text()();
  TextColumn get backupKind => text()();
  TextColumn get fileName => text()();
  TextColumn get filePath => text().nullable()();
  BoolColumn get isEncrypted => boolean().withDefault(const Constant(false))();
  BoolColumn get isAutoBackup => boolean().withDefault(const Constant(false))();
  IntColumn get schemaVersionAtCreation => integer()();
  TextColumn get bundleFormatVersion =>
      text().withDefault(const Constant('alt-backup/v1'))();
  IntColumn get sizeBytes => integer().withDefault(const Constant(0))();
  IntColumn get recordCount => integer().withDefault(const Constant(0))();
  IntColumn get attachmentCount => integer().withDefault(const Constant(0))();
  TextColumn get includedModulesJson =>
      text().withDefault(const Constant('[]'))();
  TextColumn get manifestSha256 => text().withDefault(const Constant(''))();
  TextColumn get status => text().withDefault(const Constant('verified'))();
  TextColumn get failureReason => text().nullable()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  IntColumn get createdAtUtcMs => integer()();
  IntColumn get verifiedAtUtcMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class BackupPreferences extends Table {
  TextColumn get id => text()();
  BoolColumn get autoBackupEnabled =>
      boolean().withDefault(const Constant(false))();
  IntColumn get autoBackupIntervalHours =>
      integer().withDefault(const Constant(24))();
  IntColumn get retentionCount => integer().withDefault(const Constant(5))();
  TextColumn get customDestinationDir => text().nullable()();
  BoolColumn get defaultEncrypt =>
      boolean().withDefault(const Constant(false))();
  IntColumn get lastAutoBackupAtUtcMs => integer().nullable()();
  IntColumn get lastSuccessfulBackupAtUtcMs => integer().nullable()();
  TextColumn get lastBackupError => text().nullable()();
  IntColumn get updatedAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class AiPreferences extends Table {
  TextColumn get id => text()();
  BoolColumn get assistantEnabled =>
      boolean().withDefault(const Constant(false))();
  TextColumn get selectedProviderKind =>
      text().withDefault(const Constant('disabled'))();
  TextColumn get selectedEndpointUrl =>
      text().withDefault(const Constant('http://127.0.0.1:11434/v1'))();
  TextColumn get selectedModelId =>
      text().withDefault(const Constant('deterministic-parser-v1'))();
  BoolColumn get externalTransmissionConsented =>
      boolean().withDefault(const Constant(false))();
  TextColumn get permittedCategoriesJson => text().withDefault(
    const Constant(
      '["activity_metadata","activity_history","learning_paths","learning_sessions","goals_projects","tasks_schedule","focus_history","analytics_summaries"]',
    ),
  )();
  IntColumn get maxContextChars =>
      integer().withDefault(const Constant(4000))();
  IntColumn get maxRequestsPerHour =>
      integer().withDefault(const Constant(20))();
  IntColumn get requestTimeoutSeconds =>
      integer().withDefault(const Constant(25))();
  BoolColumn get persistConversationHistory =>
      boolean().withDefault(const Constant(false))();
  IntColumn get updatedAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class AiConversations extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get providerKind => text()();
  TextColumn get modelId => text()();
  IntColumn get createdAtUtcMs => integer()();
  IntColumn get updatedAtUtcMs => integer()();
  IntColumn get archivedAtUtcMs => integer().nullable()();
  IntColumn get deletedAtUtcMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class AiMessages extends Table {
  TextColumn get id => text()();
  TextColumn get conversationId =>
      text().references(AiConversations, #id, onDelete: KeyAction.cascade)();
  TextColumn get role => text()();
  TextColumn get content => text()();
  TextColumn get structuredProposalJson => text().nullable()();
  TextColumn get proposalStatus => text().withDefault(const Constant('none'))();
  BoolColumn get isAiGenerated =>
      boolean().withDefault(const Constant(false))();
  IntColumn get latencyMs => integer().nullable()();
  IntColumn get promptTokens => integer().nullable()();
  IntColumn get completionTokens => integer().nullable()();
  TextColumn get errorMessage => text().nullable()();
  IntColumn get createdAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class AutomationRules extends Table {
  TextColumn get id => text()();
  IntColumn get ruleVersion => integer().withDefault(const Constant(1))();
  TextColumn get name => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  IntColumn get pausedUntilUtcMs => integer().nullable()();
  TextColumn get triggerType => text()();
  TextColumn get triggerConfigJson =>
      text().withDefault(const Constant('{}'))();
  TextColumn get conditionsJson => text().withDefault(const Constant('[]'))();
  TextColumn get actionType => text()();
  TextColumn get actionConfigJson => text().withDefault(const Constant('{}'))();
  IntColumn get riskLevel => integer().withDefault(const Constant(1))();
  BoolColumn get requiresConfirmation =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get allowPrivateNotesAccess =>
      boolean().withDefault(const Constant(false))();
  IntColumn get maxExecutionsPerHour =>
      integer().withDefault(const Constant(10))();
  IntColumn get maxRetries => integer().withDefault(const Constant(2))();
  IntColumn get retryBackoffSeconds =>
      integer().withDefault(const Constant(60))();
  IntColumn get nextScheduledUtcMs => integer().nullable()();
  IntColumn get lastExecutedUtcMs => integer().nullable()();
  TextColumn get lastStatus => text().nullable()();
  TextColumn get lastFailureMessage => text().nullable()();
  IntColumn get createdAtUtcMs => integer()();
  IntColumn get updatedAtUtcMs => integer()();
  IntColumn get deletedAtUtcMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class AutomationExecutions extends Table {
  TextColumn get id => text()();
  TextColumn get ruleId =>
      text().references(AutomationRules, #id, onDelete: KeyAction.cascade)();
  IntColumn get ruleVersionAtExecution => integer()();
  TextColumn get idempotencyKey => text()();
  TextColumn get correlationChainJson =>
      text().withDefault(const Constant('[]'))();
  TextColumn get triggerSource => text()();
  TextColumn get eventPayloadJson => text().withDefault(const Constant('{}'))();
  TextColumn get status => text()();
  TextColumn get failureCategory =>
      text().withDefault(const Constant('none'))();
  IntColumn get attemptCount => integer().withDefault(const Constant(1))();
  TextColumn get resultSummary => text().withDefault(const Constant(''))();
  TextColumn get createdTargetId => text().nullable()();
  TextColumn get createdTargetKind => text().nullable()();
  TextColumn get compensatingUndoJson =>
      text().withDefault(const Constant('{}'))();
  IntColumn get executedAtUtcMs => integer()();
  IntColumn get completedAtUtcMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class DeviceSyncProfiles extends Table {
  TextColumn get id => text()();
  TextColumn get accountLabel => text().withDefault(const Constant(''))();
  TextColumn get deviceId => text()();
  TextColumn get transportKind =>
      text().withDefault(const Constant('unlinked'))();
  TextColumn get endpointOrPath => text().withDefault(const Constant(''))();
  TextColumn get keyFingerprintSha256 =>
      text().withDefault(const Constant(''))();
  BoolColumn get encryptionEnabled =>
      boolean().withDefault(const Constant(true))();
  IntColumn get lastSyncedAtUtcMs => integer().nullable()();
  IntColumn get lastSyncedSeq => integer().withDefault(const Constant(0))();
  IntColumn get updatedAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class SyncPeerCursors extends Table {
  TextColumn get peerDeviceId => text()();
  TextColumn get peerLabel => text().withDefault(const Constant(''))();
  IntColumn get lastReceivedSeq => integer().withDefault(const Constant(0))();
  TextColumn get lastPacketSha256 => text().withDefault(const Constant(''))();
  IntColumn get updatedAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {peerDeviceId};
}

class SyncConflictRecords extends Table {
  TextColumn get id => text()();
  TextColumn get entityTableName => text()();
  TextColumn get entityId => text()();
  IntColumn get localVersion => integer().withDefault(const Constant(1))();
  IntColumn get remoteVersion => integer().withDefault(const Constant(1))();
  TextColumn get localJson => text()();
  TextColumn get remoteJson => text()();
  IntColumn get detectedAtUtcMs => integer()();
  IntColumn get resolvedAtUtcMs => integer().nullable()();
  TextColumn get resolutionChoice =>
      text().withDefault(const Constant('pending'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class SavedAnalyticsReports extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get periodKind => text().withDefault(const Constant('week'))();
  TextColumn get moduleFilter => text().withDefault(const Constant('all'))();
  TextColumn get metricsJson => text().withDefault(const Constant('[]'))();
  TextColumn get columnsJson => text().withDefault(const Constant('[]'))();
  BoolColumn get includeBreakdown =>
      boolean().withDefault(const Constant(true))();
  IntColumn get createdAtUtcMs => integer()();
  IntColumn get updatedAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Canonical Drift relational database with ordered migrations v1 -> ... -> v17.
@DriftDatabase(
  tables: [
    Categories,
    Tags,
    RecurrenceRules,
    ActivityDefinitions,
    OccurrenceOverrides,
    ActivityOccurrences,
    ActivityCompletionEvents,
    ActivityCorrections,
    ActivitySessions,
    ActivitySessionTransitions,
    ActivitySessionCorrections,
    LearningSpaces,
    LearningItems,
    LearningRelationships,
    LearningSessions,
    LearningResources,
    LearningAssessments,
    FlashcardDecks,
    Flashcards,
    FlashcardReviewEvents,
    SkillRubricCriteria,
    AchievementPreferences,
    AchievementUnlockEvents,
    Goals,
    Milestones,
    Projects,
    Tasks,
    TaskDependencies,
    GoalProgressEvents,
    PlanningResources,
    TaskCompletionEvents,
    TaskCorrections,
    TaskTags,
    FocusSessions,
    FocusSegments,
    FocusPresets,
    FocusCorrections,
    RoutineTemplates,
    RoutineSteps,
    RoutineRuns,
    RoutineStepRuns,
    NoteFolders,
    NoteCollections,
    Notes,
    NoteTags,
    NoteRevisions,
    NoteInternalLinks,
    JournalEntries,
    Attachments,
    NoteLinks,
    ChangeJournalEntries,
    AuditEvents,
    ActivityTags,
    CustomFieldDefinitions,
    ActivityCustomFieldValues,
    CalendarEvents,
    Reminders,
    ReminderHistoryEvents,
    CalendarPreferences,
    DashboardPreferences,
    AppearancePreferences,
    BackupRecords,
    BackupPreferences,
    AiPreferences,
    AiConversations,
    AiMessages,
    AutomationRules,
    AutomationExecutions,
    DeviceSyncProfiles,
    SyncPeerCursors,
    SyncConflictRecords,
    SavedAnalyticsReports,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e, {this.simulateFailOnMigrationToV3 = false});

  final bool simulateFailOnMigrationToV3;

  @override
  int get schemaVersion => 17;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
      await _createFtsAndIndexes();
    },
    onUpgrade: (Migrator m, int from, int to) async {
      if (from < 2) {
        await m.addColumn(focusSegments, focusSegments.uncertaintyReason);
        await m.addColumn(learningItems, learningItems.masteryEvidenceCount);
        await customStatement(
          'CREATE VIRTUAL TABLE IF NOT EXISTS notes_fts '
          'USING fts5(note_id UNINDEXED, title, body);',
        );
        await customStatement(
          'INSERT INTO notes_fts(note_id, title, body) '
          'SELECT id, title, body FROM notes WHERE deleted_at_utc_ms IS NULL;',
        );
      }
      if (from < 3) {
        if (simulateFailOnMigrationToV3) {
          throw StateError('Simulated interrupted migration to schema v3');
        }
        await m.createTable(changeJournalEntries);
        await m.createTable(auditEvents);
        await _createPerformanceIndexes();
      }
      if (from < 4) {
        await m.addColumn(activityDefinitions, activityDefinitions.isTemplate);
        await m.createTable(activityTags);
        await m.createTable(customFieldDefinitions);
        await m.createTable(activityCustomFieldValues);
        await _createV4Indexes();
      }
      if (from < 5) {
        if (!await _tableExists('learning_spaces')) {
          await m.createTable(learningSpaces);
        }
        if (!await _tableExists('learning_items')) {
          await m.createTable(learningItems);
        } else {
          await m.addColumn(learningItems, learningItems.description);
          await m.addColumn(learningItems, learningItems.summaryNotes);
          await m.addColumn(learningItems, learningItems.customTypeLabel);
          await m.addColumn(learningItems, learningItems.isOrdered);
          await m.addColumn(learningItems, learningItems.isTemplate);
          await m.addColumn(learningItems, learningItems.sortOrder);
          await m.addColumn(learningItems, learningItems.linkedGoalId);
        }
        if (!await _tableExists('learning_relationships')) {
          await m.createTable(learningRelationships);
        } else {
          await m.addColumn(
            learningRelationships,
            learningRelationships.sortOrder,
          );
        }
        if (!await _tableExists('learning_sessions')) {
          await m.createTable(learningSessions);
        } else {
          await _migrateLearningSessionsToV5();
        }
        if (!await _tableExists('learning_resources')) {
          await m.createTable(learningResources);
        }
        if (!await _tableExists('learning_assessments')) {
          await m.createTable(learningAssessments);
        }
        await _createV5Indexes();
      }
      if (from < 6) {
        if (!await _tableExists('goals')) {
          await m.createTable(goals);
        } else {
          await _addColumnIfMissing(
            m,
            'goals',
            'notes',
            () => m.addColumn(goals, goals.notes),
          );
          await _addColumnIfMissing(
            m,
            'goals',
            'category_id',
            () => m.addColumn(goals, goals.categoryId),
          );
          await _addColumnIfMissing(
            m,
            'goals',
            'priority',
            () => m.addColumn(goals, goals.priority),
          );
          await _addColumnIfMissing(
            m,
            'goals',
            'status',
            () => m.addColumn(goals, goals.status),
          );
          await _addColumnIfMissing(
            m,
            'goals',
            'start_date',
            () => m.addColumn(goals, goals.startDate),
          );
          await _addColumnIfMissing(
            m,
            'goals',
            'completed_at_utc_ms',
            () => m.addColumn(goals, goals.completedAtUtcMs),
          );
          await _addColumnIfMissing(
            m,
            'goals',
            'target_numeric_value',
            () => m.addColumn(goals, goals.targetNumericValue),
          );
          await _addColumnIfMissing(
            m,
            'goals',
            'current_numeric_value',
            () => m.addColumn(goals, goals.currentNumericValue),
          );
          await _addColumnIfMissing(
            m,
            'goals',
            'measurement_unit',
            () => m.addColumn(goals, goals.measurementUnit),
          );
          await _addColumnIfMissing(
            m,
            'goals',
            'is_template',
            () => m.addColumn(goals, goals.isTemplate),
          );
        }
        if (!await _tableExists('projects')) {
          await m.createTable(projects);
        } else {
          await _addColumnIfMissing(
            m,
            'projects',
            'notes',
            () => m.addColumn(projects, projects.notes),
          );
          await _addColumnIfMissing(
            m,
            'projects',
            'category_id',
            () => m.addColumn(projects, projects.categoryId),
          );
          await _addColumnIfMissing(
            m,
            'projects',
            'priority',
            () => m.addColumn(projects, projects.priority),
          );
          await _addColumnIfMissing(
            m,
            'projects',
            'status',
            () => m.addColumn(projects, projects.status),
          );
          await _addColumnIfMissing(
            m,
            'projects',
            'start_date',
            () => m.addColumn(projects, projects.startDate),
          );
          await _addColumnIfMissing(
            m,
            'projects',
            'deadline_date',
            () => m.addColumn(projects, projects.deadlineDate),
          );
          await _addColumnIfMissing(
            m,
            'projects',
            'completed_at_utc_ms',
            () => m.addColumn(projects, projects.completedAtUtcMs),
          );
          await _addColumnIfMissing(
            m,
            'projects',
            'planned_effort_minutes',
            () => m.addColumn(projects, projects.plannedEffortMinutes),
          );
          await _addColumnIfMissing(
            m,
            'projects',
            'actual_effort_minutes',
            () => m.addColumn(projects, projects.actualEffortMinutes),
          );
        }
        if (!await _tableExists('milestones')) {
          await m.createTable(milestones);
        } else {
          await _migrateMilestonesToV6();
        }
        if (!await _tableExists('tasks')) {
          await m.createTable(tasks);
        } else {
          await _addColumnIfMissing(
            m,
            'tasks',
            'description',
            () => m.addColumn(tasks, tasks.description),
          );
          await _addColumnIfMissing(
            m,
            'tasks',
            'notes',
            () => m.addColumn(tasks, tasks.notes),
          );
          await _addColumnIfMissing(
            m,
            'tasks',
            'category_id',
            () => m.addColumn(tasks, tasks.categoryId),
          );
          await _addColumnIfMissing(
            m,
            'tasks',
            'scheduled_date',
            () => m.addColumn(tasks, tasks.scheduledDate),
          );
          await _addColumnIfMissing(
            m,
            'tasks',
            'start_date',
            () => m.addColumn(tasks, tasks.startDate),
          );
          await _addColumnIfMissing(
            m,
            'tasks',
            'recurrence_rule_id',
            () => m.addColumn(tasks, tasks.recurrenceRuleId),
          );
          await _addColumnIfMissing(
            m,
            'tasks',
            'linked_goal_id',
            () => m.addColumn(tasks, tasks.linkedGoalId),
          );
          await _addColumnIfMissing(
            m,
            'tasks',
            'linked_activity_id',
            () => m.addColumn(tasks, tasks.linkedActivityId),
          );
          await _addColumnIfMissing(
            m,
            'tasks',
            'linked_learning_item_id',
            () => m.addColumn(tasks, tasks.linkedLearningItemId),
          );
          await _addColumnIfMissing(
            m,
            'tasks',
            'sort_order',
            () => m.addColumn(tasks, tasks.sortOrder),
          );
        }
        if (!await _tableExists('task_dependencies')) {
          await m.createTable(taskDependencies);
        }
        if (!await _tableExists('goal_progress_events')) {
          await m.createTable(goalProgressEvents);
        }
        if (!await _tableExists('planning_resources')) {
          await m.createTable(planningResources);
        }
        if (!await _tableExists('task_completion_events')) {
          await m.createTable(taskCompletionEvents);
        }
        if (!await _tableExists('task_corrections')) {
          await m.createTable(taskCorrections);
        }
        if (!await _tableExists('task_tags')) {
          await m.createTable(taskTags);
        }
        await _createV6Indexes();
      }
      if (from < 7) {
        if (!await _tableExists('recurrence_rules')) {
          await m.createTable(recurrenceRules);
        } else {
          await _addColumnIfMissing(
            m,
            'recurrence_rules',
            'max_occurrences',
            () => m.addColumn(recurrenceRules, recurrenceRules.maxOccurrences),
          );
        }
        if (!await _tableExists('calendar_events')) {
          await m.createTable(calendarEvents);
        }
        if (!await _tableExists('reminders')) {
          await m.createTable(reminders);
        }
        if (!await _tableExists('reminder_history_events')) {
          await m.createTable(reminderHistoryEvents);
        }
        if (!await _tableExists('calendar_preferences')) {
          await m.createTable(calendarPreferences);
        }
        await _createV7Indexes();
      }
      if (from < 8) {
        if (!await _tableExists('focus_presets')) {
          await m.createTable(focusPresets);
        }
        if (!await _tableExists('routine_templates')) {
          await m.createTable(routineTemplates);
        }
        if (!await _tableExists('routine_steps')) {
          await m.createTable(routineSteps);
        }
        if (!await _tableExists('routine_runs')) {
          await m.createTable(routineRuns);
        }
        if (!await _tableExists('focus_sessions')) {
          await m.createTable(focusSessions);
        } else {
          await _addColumnIfMissing(
            m,
            'focus_sessions',
            'title',
            () => m.addColumn(focusSessions, focusSessions.title),
          );
          await _addColumnIfMissing(
            m,
            'focus_sessions',
            'notes',
            () => m.addColumn(focusSessions, focusSessions.notes),
          );
          await _addColumnIfMissing(
            m,
            'focus_sessions',
            'timer_mode',
            () => m.addColumn(focusSessions, focusSessions.timerMode),
          );
          await _addColumnIfMissing(
            m,
            'focus_sessions',
            'planned_focus_minutes',
            () => m.addColumn(focusSessions, focusSessions.plannedFocusMinutes),
          );
          await _addColumnIfMissing(
            m,
            'focus_sessions',
            'planned_break_minutes',
            () => m.addColumn(focusSessions, focusSessions.plannedBreakMinutes),
          );
          await _addColumnIfMissing(
            m,
            'focus_sessions',
            'category_id',
            () => m.addColumn(focusSessions, focusSessions.categoryId),
          );
          await _addColumnIfMissing(
            m,
            'focus_sessions',
            'linked_activity_id',
            () => m.addColumn(focusSessions, focusSessions.linkedActivityId),
          );
          await _addColumnIfMissing(
            m,
            'focus_sessions',
            'linked_goal_id',
            () => m.addColumn(focusSessions, focusSessions.linkedGoalId),
          );
          await _addColumnIfMissing(
            m,
            'focus_sessions',
            'linked_project_id',
            () => m.addColumn(focusSessions, focusSessions.linkedProjectId),
          );
          await _addColumnIfMissing(
            m,
            'focus_sessions',
            'linked_routine_run_id',
            () => m.addColumn(focusSessions, focusSessions.linkedRoutineRunId),
          );
          await _addColumnIfMissing(
            m,
            'focus_sessions',
            'distraction_free',
            () => m.addColumn(focusSessions, focusSessions.distractionFree),
          );
        }
        if (!await _tableExists('focus_corrections')) {
          await m.createTable(focusCorrections);
        }
        if (!await _tableExists('routine_step_runs')) {
          await m.createTable(routineStepRuns);
        }
        if (await _tableExists('reminders')) {
          await _addColumnIfMissing(
            m,
            'reminders',
            'routine_template_id',
            () => m.addColumn(reminders, reminders.routineTemplateId),
          );
        }
        await _createV8Indexes();
      }
      if (from < 9) {
        if (!await _tableExists('note_folders')) {
          await m.createTable(noteFolders);
        }
        if (!await _tableExists('note_collections')) {
          await m.createTable(noteCollections);
        }
        if (!await _tableExists('notes')) {
          await m.createTable(notes);
        } else {
          await _addColumnIfMissing(
            m,
            'notes',
            'folder_id',
            () => m.addColumn(notes, notes.folderId),
          );
          await _addColumnIfMissing(
            m,
            'notes',
            'collection_id',
            () => m.addColumn(notes, notes.collectionId),
          );
          await _addColumnIfMissing(
            m,
            'notes',
            'is_draft',
            () => m.addColumn(notes, notes.isDraft),
          );
          await _addColumnIfMissing(
            m,
            'notes',
            'is_template',
            () => m.addColumn(notes, notes.isTemplate),
          );
          await _addColumnIfMissing(
            m,
            'notes',
            'is_journal_entry',
            () => m.addColumn(notes, notes.isJournalEntry),
          );
          await _addColumnIfMissing(
            m,
            'notes',
            'journal_date',
            () => m.addColumn(notes, notes.journalDate),
          );
          await _addColumnIfMissing(
            m,
            'notes',
            'mood_tag',
            () => m.addColumn(notes, notes.moodTag),
          );
          await _addColumnIfMissing(
            m,
            'notes',
            'content_format',
            () => m.addColumn(notes, notes.contentFormat),
          );
          await _addColumnIfMissing(
            m,
            'notes',
            'last_accessed_at_utc_ms',
            () => m.addColumn(notes, notes.lastAccessedAtUtcMs),
          );
        }
        if (!await _tableExists('note_tags')) {
          await m.createTable(noteTags);
        }
        if (!await _tableExists('note_revisions')) {
          await m.createTable(noteRevisions);
        }
        if (!await _tableExists('note_internal_links')) {
          await m.createTable(noteInternalLinks);
        }
        if (!await _tableExists('attachments')) {
          await m.createTable(attachments);
        } else {
          await _addColumnIfMissing(
            m,
            'attachments',
            'storage_status',
            () => m.addColumn(attachments, attachments.storageStatus),
          );
        }
        if (!await _tableExists('note_links')) {
          await m.createTable(noteLinks);
        } else {
          await _addColumnIfMissing(
            m,
            'note_links',
            'focus_session_id',
            () => m.addColumn(noteLinks, noteLinks.focusSessionId),
          );
          await _addColumnIfMissing(
            m,
            'note_links',
            'routine_template_id',
            () => m.addColumn(noteLinks, noteLinks.routineTemplateId),
          );
          await _addColumnIfMissing(
            m,
            'note_links',
            'calendar_event_id',
            () => m.addColumn(noteLinks, noteLinks.calendarEventId),
          );
        }
        await customStatement(
          'CREATE VIRTUAL TABLE IF NOT EXISTS notes_fts '
          'USING fts5(note_id UNINDEXED, title, body);',
        );
        await customStatement('DELETE FROM notes_fts;');
        await customStatement(
          'INSERT INTO notes_fts(note_id, title, body) '
          'SELECT id, title, body FROM notes '
          'WHERE deleted_at_utc_ms IS NULL AND archived_at_utc_ms IS NULL;',
        );
        await _createV9Indexes();
      }
      if (from < 10) {
        if (!await _tableExists('dashboard_preferences')) {
          await m.createTable(dashboardPreferences);
        }
        await _createV10Indexes();
      }
      if (from < 11) {
        if (!await _tableExists('backup_records')) {
          await m.createTable(backupRecords);
        }
        if (!await _tableExists('backup_preferences')) {
          await m.createTable(backupPreferences);
        }
        await _createV11Indexes();
      }
      if (from < 12) {
        if (!await _tableExists('ai_preferences')) {
          await m.createTable(aiPreferences);
        }
        if (!await _tableExists('ai_conversations')) {
          await m.createTable(aiConversations);
        }
        if (!await _tableExists('ai_messages')) {
          await m.createTable(aiMessages);
        }
        if (!await _tableExists('automation_rules')) {
          await m.createTable(automationRules);
        }
        if (!await _tableExists('automation_executions')) {
          await m.createTable(automationExecutions);
        }
        await _createV12Indexes();
      }
      if (from < 13) {
        if (!await _tableExists('appearance_preferences')) {
          await m.createTable(appearancePreferences);
        }
      }
      if (from < 14) {
        if (await _tableExists('learning_assessments')) {
          await _addColumnIfMissing(
            m,
            'learning_assessments',
            'rubric_scores_json',
            () => m.addColumn(
              learningAssessments,
              learningAssessments.rubricScoresJson,
            ),
          );
          await _addColumnIfMissing(
            m,
            'learning_assessments',
            'awarded_skill_level',
            () => m.addColumn(
              learningAssessments,
              learningAssessments.awardedSkillLevel,
            ),
          );
        }
        if (!await _tableExists('flashcard_decks')) {
          await m.createTable(flashcardDecks);
        }
        if (!await _tableExists('flashcards')) {
          await m.createTable(flashcards);
        }
        if (!await _tableExists('flashcard_review_events')) {
          await m.createTable(flashcardReviewEvents);
        }
        if (!await _tableExists('skill_rubric_criteria')) {
          await m.createTable(skillRubricCriteria);
        }
        if (!await _tableExists('achievement_preferences')) {
          await m.createTable(achievementPreferences);
        }
        if (!await _tableExists('achievement_unlock_events')) {
          await m.createTable(achievementUnlockEvents);
        }
        await _createV14Indexes();
      }
      if (from < 15) {
        if (await _tableExists('activity_sessions')) {
          await _addColumnIfMissing(
            m,
            'activity_sessions',
            'title_snapshot',
            () => m.addColumn(activitySessions, activitySessions.titleSnapshot),
          );
          await _addColumnIfMissing(
            m,
            'activity_sessions',
            'unit_snapshot',
            () => m.addColumn(activitySessions, activitySessions.unitSnapshot),
          );
          await _addColumnIfMissing(
            m,
            'activity_sessions',
            'planned_duration_minutes',
            () => m.addColumn(
              activitySessions,
              activitySessions.plannedDurationMinutes,
            ),
          );
          await _addColumnIfMissing(
            m,
            'activity_sessions',
            'status',
            () => m.addColumn(activitySessions, activitySessions.status),
          );
          await _addColumnIfMissing(
            m,
            'activity_sessions',
            'accumulated_active_seconds',
            () => m.addColumn(
              activitySessions,
              activitySessions.accumulatedActiveSeconds,
            ),
          );
          await _addColumnIfMissing(
            m,
            'activity_sessions',
            'accumulated_paused_seconds',
            () => m.addColumn(
              activitySessions,
              activitySessions.accumulatedPausedSeconds,
            ),
          );
          await _addColumnIfMissing(
            m,
            'activity_sessions',
            'last_resumed_at_utc_ms',
            () => m.addColumn(
              activitySessions,
              activitySessions.lastResumedAtUtcMs,
            ),
          );
          await _addColumnIfMissing(
            m,
            'activity_sessions',
            'paused_at_utc_ms',
            () => m.addColumn(activitySessions, activitySessions.pausedAtUtcMs),
          );
          await _addColumnIfMissing(
            m,
            'activity_sessions',
            'last_heartbeat_utc_ms',
            () => m.addColumn(
              activitySessions,
              activitySessions.lastHeartbeatUtcMs,
            ),
          );
          await _addColumnIfMissing(
            m,
            'activity_sessions',
            'interrupted_at_utc_ms',
            () => m.addColumn(
              activitySessions,
              activitySessions.interruptedAtUtcMs,
            ),
          );
          await _addColumnIfMissing(
            m,
            'activity_sessions',
            'uncertain_gap_seconds',
            () => m.addColumn(
              activitySessions,
              activitySessions.uncertainGapSeconds,
            ),
          );
          await _addColumnIfMissing(
            m,
            'activity_sessions',
            'interruption_reason',
            () => m.addColumn(
              activitySessions,
              activitySessions.interruptionReason,
            ),
          );
          await _addColumnIfMissing(
            m,
            'activity_sessions',
            'corrected_active_seconds',
            () => m.addColumn(
              activitySessions,
              activitySessions.correctedActiveSeconds,
            ),
          );
          await _addColumnIfMissing(
            m,
            'activity_sessions',
            'correction_reason',
            () => m.addColumn(
              activitySessions,
              activitySessions.correctionReason,
            ),
          );
          await _addColumnIfMissing(
            m,
            'activity_sessions',
            'recovery_resolution',
            () => m.addColumn(
              activitySessions,
              activitySessions.recoveryResolution,
            ),
          );
          await _addColumnIfMissing(
            m,
            'activity_sessions',
            'timezone_name',
            () => m.addColumn(activitySessions, activitySessions.timezoneName),
          );
          await _addColumnIfMissing(
            m,
            'activity_sessions',
            'version',
            () => m.addColumn(activitySessions, activitySessions.version),
          );
          await _addColumnIfMissing(
            m,
            'activity_sessions',
            'updated_at_utc_ms',
            () =>
                m.addColumn(activitySessions, activitySessions.updatedAtUtcMs),
          );
          await customStatement('''
            UPDATE activity_sessions
            SET status = CASE
                  WHEN status IN ('paused', 'needsRecovery', 'cancelled') THEN status
                  WHEN ended_at_utc_ms IS NOT NULL THEN 'completed'
                  ELSE 'active'
                END,
                accumulated_active_seconds = CASE
                  WHEN accumulated_active_seconds = 0 AND ended_at_utc_ms IS NOT NULL AND ended_at_utc_ms >= started_at_utc_ms
                    THEN (ended_at_utc_ms - started_at_utc_ms) / 1000
                  ELSE accumulated_active_seconds
                END,
                last_resumed_at_utc_ms = CASE
                  WHEN ended_at_utc_ms IS NULL AND last_resumed_at_utc_ms IS NULL
                    THEN started_at_utc_ms
                  ELSE last_resumed_at_utc_ms
                END,
                last_heartbeat_utc_ms = CASE
                  WHEN ended_at_utc_ms IS NULL AND last_heartbeat_utc_ms IS NULL
                    THEN started_at_utc_ms
                  ELSE last_heartbeat_utc_ms
                END,
                updated_at_utc_ms = CASE
                  WHEN updated_at_utc_ms = 0 THEN COALESCE(ended_at_utc_ms, started_at_utc_ms)
                  ELSE updated_at_utc_ms
                END
            WHERE updated_at_utc_ms = 0
               OR status IS NULL
               OR TRIM(status) = ''
               OR (ended_at_utc_ms IS NULL AND (last_resumed_at_utc_ms IS NULL OR last_heartbeat_utc_ms IS NULL))
               OR (status = 'active' AND ended_at_utc_ms IS NOT NULL);
          ''');
        }
        if (!await _tableExists('activity_session_transitions')) {
          await m.createTable(activitySessionTransitions);
        }
        if (!await _tableExists('activity_session_corrections')) {
          await m.createTable(activitySessionCorrections);
        }
        await _createV15Indexes();
      }
      if (from < 16) {
        if (await _tableExists('appearance_preferences')) {
          await _addColumnIfMissing(
            m,
            'appearance_preferences',
            'locale_code',
            () => m.addColumn(
              appearancePreferences,
              appearancePreferences.localeCode,
            ),
          );
        }
      }
      if (from < 17) {
        if (await _tableExists('dashboard_preferences')) {
          await _addColumnIfMissing(
            m,
            'dashboard_preferences',
            'widget_sizes_json',
            () => m.addColumn(
              dashboardPreferences,
              dashboardPreferences.widgetSizesJson,
            ),
          );
        }
        if (!await _tableExists('device_sync_profiles')) {
          await m.createTable(deviceSyncProfiles);
        }
        if (!await _tableExists('sync_peer_cursors')) {
          await m.createTable(syncPeerCursors);
        }
        if (!await _tableExists('sync_conflict_records')) {
          await m.createTable(syncConflictRecords);
        }
        if (!await _tableExists('saved_analytics_reports')) {
          await m.createTable(savedAnalyticsReports);
        }
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON;');
    },
  );

  Future<bool> _tableExists(String tableName) async {
    final rows = await customSelect(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
      variables: [Variable.withString(tableName)],
    ).get();
    return rows.isNotEmpty;
  }

  Future<bool> _columnExists(String tableName, String columnName) async {
    final rows = await customSelect('PRAGMA table_info("$tableName");').get();
    return rows.any((r) => r.read<String>('name') == columnName);
  }

  Future<void> _addColumnIfMissing(
    Migrator m,
    String tableName,
    String columnName,
    Future<void> Function() addColumn,
  ) async {
    if (!await _columnExists(tableName, columnName)) {
      await addColumn();
    }
  }

  Future<void> _migrateMilestonesToV6() async {
    if (await _columnExists('milestones', 'project_id')) return;
    await customStatement('''
      CREATE TABLE milestones_v6 (
        id TEXT NOT NULL PRIMARY KEY,
        goal_id TEXT REFERENCES goals(id) ON DELETE CASCADE,
        project_id TEXT REFERENCES projects(id) ON DELETE CASCADE,
        title TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        notes TEXT NOT NULL DEFAULT '',
        sort_order INTEGER NOT NULL,
        target_date TEXT,
        completed_at_utc_ms INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        created_at_utc_ms INTEGER NOT NULL,
        updated_at_utc_ms INTEGER NOT NULL,
        archived_at_utc_ms INTEGER,
        deleted_at_utc_ms INTEGER
      );
    ''');
    await customStatement('''
      INSERT INTO milestones_v6(
        id, goal_id, title, sort_order, target_date, completed_at_utc_ms,
        version, created_at_utc_ms, updated_at_utc_ms, archived_at_utc_ms, deleted_at_utc_ms
      )
      SELECT
        id, goal_id, title, sort_order, target_date, completed_at_utc_ms,
        version, created_at_utc_ms, updated_at_utc_ms, archived_at_utc_ms, deleted_at_utc_ms
      FROM milestones;
    ''');
    await customStatement('DROP TABLE milestones;');
    await customStatement('ALTER TABLE milestones_v6 RENAME TO milestones;');
  }

  Future<void> _migrateLearningSessionsToV5() async {
    await customStatement('''
      CREATE TABLE learning_sessions_v5 (
        id TEXT NOT NULL PRIMARY KEY,
        learning_item_id TEXT NOT NULL REFERENCES learning_items(id) ON DELETE CASCADE,
        started_at_utc_ms INTEGER NOT NULL,
        ended_at_utc_ms INTEGER,
        status TEXT NOT NULL DEFAULT 'completed',
        accumulated_seconds INTEGER NOT NULL DEFAULT 0,
        last_resumed_at_utc_ms INTEGER,
        is_revision INTEGER NOT NULL DEFAULT 0 CHECK (is_revision IN (0, 1)),
        verified_assessment_passed INTEGER NOT NULL DEFAULT 0 CHECK (verified_assessment_passed IN (0, 1)),
        notes_snapshot TEXT NOT NULL DEFAULT '',
        correction_reason TEXT
      );
    ''');
    await customStatement('''
      INSERT INTO learning_sessions_v5(
        id, learning_item_id, started_at_utc_ms, ended_at_utc_ms,
        status, accumulated_seconds, is_revision,
        verified_assessment_passed, notes_snapshot
      )
      SELECT
        id, learning_item_id, started_at_utc_ms, ended_at_utc_ms,
        'completed',
        MAX(0, (ended_at_utc_ms - started_at_utc_ms) / 1000),
        is_revision, verified_assessment_passed, notes_snapshot
      FROM learning_sessions;
    ''');
    await customStatement('DROP TABLE learning_sessions;');
    await customStatement(
      'ALTER TABLE learning_sessions_v5 RENAME TO learning_sessions;',
    );
  }

  Future<void> _createFtsAndIndexes() async {
    await customStatement(
      'CREATE VIRTUAL TABLE IF NOT EXISTS notes_fts '
      'USING fts5(note_id UNINDEXED, title, body);',
    );
    await _createPerformanceIndexes();
    await _createV4Indexes();
    await _createV5Indexes();
    await _createV6Indexes();
    await _createV7Indexes();
    await _createV8Indexes();
    await _createV9Indexes();
    await _createV10Indexes();
    await _createV11Indexes();
    await _createV12Indexes();
    await _createV14Indexes();
    await _createV15Indexes();
  }

  Future<void> _createV15Indexes() async {
    if (await _tableExists('activity_sessions')) {
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_activity_sessions_activity_status '
        'ON activity_sessions(activity_id, status);',
      );
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_activity_sessions_status '
        'ON activity_sessions(status);',
      );
    }
    if (await _tableExists('activity_session_transitions')) {
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_activity_session_transitions_session '
        'ON activity_session_transitions(session_id, occurred_at_utc_ms);',
      );
      await customStatement(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_activity_session_transitions_idem '
        'ON activity_session_transitions(idempotency_key) WHERE idempotency_key IS NOT NULL;',
      );
    }
    if (await _tableExists('activity_session_corrections')) {
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_activity_session_corrections_session '
        'ON activity_session_corrections(session_id, corrected_at_utc_ms);',
      );
    }
  }

  Future<void> _createV14Indexes() async {
    if (await _tableExists('flashcards')) {
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_flashcards_deck_due '
        'ON flashcards(deck_id, due_at_utc_ms);',
      );
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_flashcards_deck_status '
        'ON flashcards(deck_id, difficulty_status);',
      );
    }
    if (await _tableExists('flashcard_review_events')) {
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_flashcard_reviews_card_time '
        'ON flashcard_review_events(card_id, reviewed_at_utc_ms DESC);',
      );
      await customStatement(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_flashcard_reviews_idempotency '
        'ON flashcard_review_events(idempotency_key) WHERE idempotency_key IS NOT NULL;',
      );
    }
    if (await _tableExists('skill_rubric_criteria')) {
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_skill_rubric_item_order '
        'ON skill_rubric_criteria(learning_item_id, sort_order);',
      );
    }
    if (await _tableExists('achievement_unlock_events')) {
      await customStatement(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_achievement_unlock_key '
        'ON achievement_unlock_events(achievement_key);',
      );
    }
  }

  Future<void> _createV12Indexes() async {
    if (await _tableExists('ai_messages')) {
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_ai_messages_conv '
        'ON ai_messages(conversation_id, created_at_utc_ms);',
      );
    }
    if (await _tableExists('automation_rules')) {
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_automation_rules_sched '
        'ON automation_rules(enabled, next_scheduled_utc_ms);',
      );
    }
    if (await _tableExists('automation_executions')) {
      await customStatement(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_auto_exec_idempotency '
        'ON automation_executions(idempotency_key);',
      );
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_auto_exec_rule_time '
        'ON automation_executions(rule_id, executed_at_utc_ms DESC);',
      );
    }
  }

  Future<void> _createV11Indexes() async {
    if (await _tableExists('backup_records')) {
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_backup_records_created '
        'ON backup_records(created_at_utc_ms DESC);',
      );
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_backup_records_kind_status '
        'ON backup_records(backup_kind, status);',
      );
    }
  }

  Future<void> _createV10Indexes() async {
    if (await _tableExists('activity_occurrences')) {
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_occ_date_status '
        'ON activity_occurrences(local_date, status);',
      );
    }
    if (await _tableExists('learning_assessments')) {
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_learning_assessments_time '
        'ON learning_assessments(assessed_at_utc_ms);',
      );
    }
    if (await _tableExists('focus_sessions')) {
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_focus_sessions_updated '
        'ON focus_sessions(updated_at_utc_ms);',
      );
    }
    if (await _tableExists('notes')) {
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_notes_updated '
        'ON notes(updated_at_utc_ms);',
      );
    }
  }

  Future<void> _createV9Indexes() async {
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_notes_folder '
      'ON notes(folder_id, updated_at_utc_ms);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_notes_collection '
      'ON notes(collection_id, updated_at_utc_ms);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_notes_journal_date '
      'ON notes(is_journal_entry, journal_date);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_note_revisions_note '
      'ON note_revisions(note_id, note_version);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_note_internal_target '
      'ON note_internal_links(target_note_id, source_note_id);',
    );
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_note_tags_pair '
      'ON note_tags(note_id, tag_id);',
    );
  }

  Future<void> _createV8Indexes() async {
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_focus_sessions_status '
      'ON focus_sessions(status, updated_at_utc_ms);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_focus_corrections_session '
      'ON focus_corrections(session_id, corrected_at_utc_ms);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_routine_steps_template '
      'ON routine_steps(routine_template_id, sort_order);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_routine_runs_status '
      'ON routine_runs(status, started_at_utc_ms);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_routine_step_runs_run '
      'ON routine_step_runs(routine_run_id, step_order);',
    );
  }

  Future<void> _createV7Indexes() async {
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_calendar_events_dates '
      'ON calendar_events(start_date, end_date);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_reminders_status_delivery '
      'ON reminders(delivery_status, effective_delivery_utc_ms);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_reminders_dedup_key '
      'ON reminders(deduplication_key);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_reminder_history_time '
      'ON reminder_history_events(reminder_id, occurred_at_utc_ms);',
    );
  }

  Future<void> _createV6Indexes() async {
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_goals_status_horizon '
      'ON goals(status, horizon);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_projects_goal_status '
      'ON projects(goal_id, status);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_tasks_status_deadline '
      'ON tasks(status, deadline_utc_ms);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_tasks_goal_scheduled '
      'ON tasks(linked_goal_id, scheduled_date);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_goal_events_goal_time '
      'ON goal_progress_events(goal_id, recorded_at_utc_ms);',
    );
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_task_tags_pair '
      'ON task_tags(task_id, tag_id);',
    );
  }

  Future<void> _createV4Indexes() async {
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_activity_tags_pair '
      'ON activity_tags(activity_id, tag_id);',
    );
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_custom_field_activity_pair '
      'ON activity_custom_field_values(activity_id, field_id);',
    );
  }

  Future<void> _createV5Indexes() async {
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_learning_items_space_status '
      'ON learning_items(space_id, status);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_learning_sessions_item_status '
      'ON learning_sessions(learning_item_id, status);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_learning_resources_item '
      'ON learning_resources(learning_item_id);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_learning_assessments_item '
      'ON learning_assessments(learning_item_id);',
    );
  }

  Future<void> _createPerformanceIndexes() async {
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_occ_activity_date '
      'ON activity_occurrences(activity_id, local_date);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_tasks_project_status '
      'ON tasks(project_id, status);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_journal_entry_date '
      'ON journal_entries(entry_date);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_change_journal_time '
      'ON change_journal_entries(changed_at_utc_ms);',
    );
  }

  /// Rebuilds the FTS5 search table strictly from canonical `notes` records.
  Future<void> rebuildNotesFts() async {
    await transaction(() async {
      await customStatement('DELETE FROM notes_fts;');
      await customStatement(
        'INSERT INTO notes_fts(note_id, title, body) '
        'SELECT id, title, body FROM notes WHERE deleted_at_utc_ms IS NULL;',
      );
    });
  }
}
