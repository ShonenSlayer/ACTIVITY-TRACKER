import 'package:activity_learning_tracker/domain/entities/achievement.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/calendar_reminder.dart';
import 'package:activity_learning_tracker/domain/entities/flashcard.dart';
import 'package:activity_learning_tracker/domain/entities/focus.dart';
import 'package:activity_learning_tracker/domain/entities/goal.dart';
import 'package:activity_learning_tracker/domain/entities/learning.dart';
import 'package:activity_learning_tracker/domain/entities/note.dart';
import 'package:activity_learning_tracker/domain/entities/project_task.dart';
import 'package:activity_learning_tracker/domain/entities/routine.dart';
import 'package:activity_learning_tracker/domain/entities/skill_competency.dart';
import 'package:activity_learning_tracker/domain/entities/system_records.dart';
import 'package:activity_learning_tracker/domain/entities/taxonomy.dart';

/// Atomically executes multi-repository operations inside one database transaction.
abstract interface class TransactionRunner {
  Future<T> runInTransaction<T>(Future<T> Function() action);
}

/// Persistence contract for activities, occurrences, completions, and corrections.
abstract interface class ActivityRepository {
  Future<void> saveActivity(ActivityDefinition activity);
  Future<ActivityDefinition?> findActivityById(String id);
  Future<List<ActivityDefinition>> listActivities({
    bool includeArchived = false,
    bool includeDeleted = false,
    bool templatesOnly = false,
  });

  Future<void> saveCategory(Category category);
  Future<List<Category>> listCategories({bool includeArchived = false});

  Future<void> saveTag(Tag tag);
  Future<List<Tag>> listTags();
  Future<void> setActivityTags({
    required String activityId,
    required List<String> tagIds,
    required DateTime nowUtc,
  });
  Future<List<Tag>> listTagsForActivity(String activityId);
  Future<Map<String, List<String>>> listAllActivityTagIds();

  Future<void> saveCustomFieldDefinition(CustomFieldDefinition field);
  Future<List<CustomFieldDefinition>> listCustomFieldDefinitions();
  Future<void> setActivityCustomFieldValues({
    required String activityId,
    required List<ActivityCustomFieldValue> values,
  });
  Future<List<ActivityCustomFieldValue>> listCustomFieldValuesForActivity(
    String activityId,
  );

  Future<void> saveRecurrenceRule(RecurrenceRule rule);
  Future<RecurrenceRule?> findRecurrenceRuleById(String id);
  Future<List<RecurrenceRule>> listRecurrenceRules();

  Future<void> saveOccurrenceOverride(OccurrenceOverride override);
  Future<List<OccurrenceOverride>> listOverridesForRule(String ruleId);

  Future<void> saveOccurrence(ActivityOccurrence occurrence);
  Future<ActivityOccurrence?> findOccurrenceById(String id);
  Future<List<ActivityOccurrence>> listOccurrencesForActivity(
    String activityId,
  );
  Future<List<ActivityOccurrence>> listAllOccurrences();

  Future<void> recordCompletionEvent(ActivityCompletionEvent event);
  Future<List<ActivityCompletionEvent>> listCompletionEvents(String activityId);
  Future<List<ActivityCompletionEvent>> listAllCompletionEvents();

  Future<void> recordCorrection(ActivityCorrection correction);
  Future<List<ActivityCorrection>> listCorrectionsForOccurrence(
    String occurrenceId,
  );

  Future<void> saveActivitySession(ActivitySession session);
  Future<ActivitySession?> findActivitySessionById(String id);
  Future<List<ActivitySession>> listSessionsForActivity(String activityId);
  Future<List<ActivitySession>> listAllSessions();
  Future<List<ActivitySession>> listOpenActivitySessions();
  Future<void> appendSessionTransition(ActivitySessionTransition transition);
  Future<ActivitySessionTransition?> findSessionTransitionByIdempotencyKey(
    String idempotencyKey,
  );
  Future<List<ActivitySessionTransition>> listSessionTransitions(
    String sessionId,
  );
  Future<void> recordSessionCorrection(ActivitySessionCorrection correction);
  Future<List<ActivitySessionCorrection>> listSessionCorrections(
    String sessionId,
  );

  Future<void> purgeActivityPermanently(String id);
}

/// Persistence contract for flexible learning hierarchies, links, sessions, resources, and assessments.
abstract interface class LearningRepository {
  Future<void> saveLearningSpace(LearningSpace space);
  Future<LearningSpace?> findLearningSpaceById(String id);
  Future<List<LearningSpace>> listLearningSpaces({
    bool includeArchived = false,
    bool includeDeleted = false,
  });
  Future<void> deleteLearningSpacePermanently(String id);

  Future<void> saveLearningItem(LearningItem item);
  Future<LearningItem?> findLearningItemById(String id);
  Future<List<LearningItem>> listLearningItems({
    bool includeArchived = false,
    bool includeDeleted = false,
    bool templatesOnly = false,
  });

  Future<void> addRelationship(LearningRelationship relationship);
  Future<void> updateRelationshipOrder(String relationshipId, int sortOrder);
  Future<void> removeRelationship(String relationshipId);
  Future<List<LearningRelationship>> listRelationships();

  Future<void> recordLearningSession(LearningSession session);
  Future<void> saveLearningSession(
    LearningSession session, {
    String? auditCorrectionSummary,
  });
  Future<LearningSession?> findLearningSessionById(String id);
  Future<List<LearningSession>> listSessionsForItem(String learningItemId);
  Future<List<LearningSession>> listAllLearningSessions();

  Future<void> saveLearningResource(LearningResource resource);
  Future<List<LearningResource>> listResourcesForItem(String learningItemId);
  Future<List<LearningResource>> listAllLearningResources();
  Future<void> deleteLearningResource(String resourceId);

  Future<void> saveLearningAssessment(LearningAssessmentRecord assessment);
  Future<List<LearningAssessmentRecord>> listAssessmentsForItem(
    String learningItemId,
  );
  Future<List<LearningAssessmentRecord>> listAllLearningAssessments();

  Future<void> deleteLearningItemPermanently(String id);

  Future<void> saveRubricCriterion(RubricCriterion criterion);
  Future<List<RubricCriterion>> listRubricCriteriaForItem(
    String learningItemId,
  );
  Future<List<RubricCriterion>> listAllRubricCriteria();
  Future<void> deleteRubricCriterion(String criterionId);
}

/// Persistence contract for Flashcard decks, SM-2 cards, and immutable review history.
abstract interface class FlashcardRepository {
  Future<void> saveDeck(FlashcardDeck deck);
  Future<FlashcardDeck?> findDeckById(String id);
  Future<List<FlashcardDeck>> listDecks({
    bool includeArchived = false,
    bool includeDeleted = false,
  });
  Future<void> deleteDeckPermanently(String deckId);

  Future<void> saveCard(Flashcard card);
  Future<Flashcard?> findCardById(String id);
  Future<List<Flashcard>> listCards({
    String? deckId,
    bool includeArchived = false,
    bool includeDeleted = false,
  });
  Future<void> deleteCardPermanently(String cardId);

  Future<FlashcardReviewEvent?> findReviewByIdempotencyKey(
    String idempotencyKey,
  );
  Future<void> recordReviewInTx({
    required Flashcard updatedCard,
    required FlashcardReviewEvent reviewEvent,
  });
  Future<List<FlashcardReviewEvent>> listReviewEvents({
    String? deckId,
    String? cardId,
    int limit = 200,
  });
}

/// Persistence contract for opt-out positive achievements and unlock history.
abstract interface class AchievementRepository {
  Future<AchievementPreferences> loadPreferences();
  Future<void> savePreferences(AchievementPreferences preferences);
  Future<List<AchievementUnlockEvent>> listUnlockEvents();
  Future<bool> recordUnlockIfAbsent(AchievementUnlockEvent event);
  Future<void> acknowledgeUnlock(String unlockId, DateTime acknowledgedAtUtc);
}

/// Persistence contract for goals, milestones, projects, tasks, dependencies, evidence, and resources.
abstract interface class GoalProjectRepository {
  Future<void> saveGoal(Goal goal);
  Future<Goal?> findGoalById(String id);
  Future<List<Goal>> listGoals({
    bool includeArchived = false,
    bool includeDeleted = false,
    bool templatesOnly = false,
  });
  Future<void> deleteGoalPermanently(String id);

  Future<void> saveMilestone(Milestone milestone);
  Future<List<Milestone>> listMilestonesForGoal(String goalId);
  Future<List<Milestone>> listMilestonesForProject(String projectId);
  Future<List<Milestone>> listAllMilestones({
    bool includeArchived = false,
    bool includeDeleted = false,
  });
  Future<void> deleteMilestonePermanently(String id);

  Future<void> addGoalEvidence(GoalEvidenceRecord record);
  Future<List<GoalEvidenceRecord>> listGoalEvidence(String goalId);

  Future<void> saveProject(Project project);
  Future<Project?> findProjectById(String id);
  Future<List<Project>> listProjects({
    bool includeArchived = false,
    bool includeDeleted = false,
  });
  Future<void> deleteProjectPermanently(String id);

  Future<void> saveTask(TaskItem task);
  Future<TaskItem?> findTaskById(String id);
  Future<List<TaskItem>> listTasks({
    bool includeArchived = false,
    bool includeDeleted = false,
  });
  Future<List<TaskItem>> listTasksForProject(String projectId);
  Future<List<TaskItem>> listSubtasks(String parentTaskId);
  Future<void> deleteTaskPermanently(String id);

  Future<void> addTaskDependency(TaskDependency dependency);
  Future<void> removeTaskDependency(String dependencyId);
  Future<List<TaskDependency>> listAllTaskDependencies();

  Future<void> recordTaskCompletion(TaskCompletionEvent event);
  Future<List<TaskCompletionEvent>> listTaskCompletionEvents({String? taskId});
  Future<void> recordTaskCorrection(TaskCorrection correction);
  Future<List<TaskCorrection>> listTaskCorrections(String taskId);
  Future<List<TaskCorrection>> listAllTaskCorrections();

  Future<void> setTaskTags({
    required String taskId,
    required List<String> tagIds,
    required DateTime nowUtc,
  });
  Future<List<Tag>> listTagsForTask(String taskId);
  Future<Map<String, List<String>>> listAllTaskTagIds();

  Future<void> savePlanningResource(PlanningResource resource);
  Future<List<PlanningResource>> listPlanningResources({
    String? goalId,
    String? projectId,
    String? taskId,
  });
  Future<void> deletePlanningResource(String id);
}

/// Persistence contract for timestamped focus sessions, segments, presets, and corrections.
abstract interface class FocusRepository {
  Future<void> saveFocusSession(FocusSession session);
  Future<FocusSession?> findFocusSessionById(String id);
  Future<List<FocusSession>> listActiveFocusSessions();
  Future<List<FocusSession>> listAllFocusSessions({
    bool includeArchived = false,
    bool includeDeleted = false,
  });
  Future<void> deleteFocusSessionPermanently(String id);

  Future<void> saveFocusPreset(FocusPreset preset);
  Future<FocusPreset?> findFocusPresetById(String id);
  Future<List<FocusPreset>> listFocusPresets({
    bool includeArchived = false,
    bool includeDeleted = false,
  });
  Future<void> deleteFocusPresetPermanently(String id);

  Future<void> recordFocusCorrection(FocusCorrectionRecord correction);
  Future<List<FocusCorrectionRecord>> listFocusCorrections({String? sessionId});
}

/// Persistence contract for reusable routine templates, ordered steps, and recoverable runs.
abstract interface class RoutineRepository {
  Future<void> saveRoutineTemplate(RoutineTemplate template);
  Future<RoutineTemplate?> findRoutineTemplateById(String id);
  Future<List<RoutineTemplate>> listRoutineTemplates({
    bool includeArchived = false,
    bool includeDeleted = false,
  });
  Future<void> deleteRoutineTemplatePermanently(String id);

  Future<void> saveRoutineRun(RoutineRun run);
  Future<RoutineRun?> findRoutineRunById(String id);
  Future<List<RoutineRun>> listActiveRoutineRuns();
  Future<List<RoutineRun>> listAllRoutineRuns({
    bool includeArchived = false,
    bool includeDeleted = false,
  });
  Future<void> deleteRoutineRunPermanently(String id);
}

/// Persistence contract for independent notes, folders, collections, revisions,
/// internal backlinks, journal entries, attachments, and FTS5 search.
abstract interface class NoteJournalRepository {
  Future<void> saveNote(Note note);
  Future<Note?> findNoteById(String id);
  Future<List<Note>> listNotes({
    bool includeArchived = false,
    bool includeDeleted = false,
  });
  Future<void> deleteNotePermanently(String id);

  Future<List<String>> searchNoteIds(
    String query, {
    int limit = 20,
    int offset = 0,
  });
  Future<void> rebuildSearchIndex();

  Future<void> saveFolder(NoteFolder folder);
  Future<List<NoteFolder>> listFolders({
    bool includeArchived = false,
    bool includeDeleted = false,
  });
  Future<void> deleteFolderPermanently(String id);

  Future<void> saveCollection(NoteCollection collection);
  Future<List<NoteCollection>> listCollections({
    bool includeArchived = false,
    bool includeDeleted = false,
  });
  Future<void> deleteCollectionPermanently(String id);

  Future<void> setTagsForNote({
    required String noteId,
    required List<String> tagIds,
    required DateTime nowUtc,
  });
  Future<List<Tag>> listTagsForNote(String noteId);
  Future<Map<String, List<String>>> listAllNoteTagIds();

  Future<void> saveNoteRevision(NoteRevision revision);
  Future<List<NoteRevision>> listRevisionsForNote(String noteId);
  Future<void> trimRevisionsForNote(String noteId, {int keepLatest = 50});

  Future<void> replaceInternalLinksForNote({
    required String sourceNoteId,
    required List<NoteInternalLink> links,
  });
  Future<List<NoteInternalLink>> listOutgoingInternalLinks(String sourceNoteId);
  Future<List<NoteInternalLink>> listBacklinksForNote(String targetNoteId);
  Future<List<NoteInternalLink>> listAllInternalLinks();

  Future<void> linkNote(NoteLink link);
  Future<void> removeNoteLink(String linkId);
  Future<List<NoteLink>> listLinksForNote(String noteId);
  Future<List<NoteLink>> listAllNoteLinks();

  Future<void> saveJournalEntry(JournalEntry entry);
  Future<JournalEntry?> findJournalById(String id);
  Future<List<JournalEntry>> listLegacyJournalEntries({
    bool includeArchived = false,
    bool includeDeleted = false,
  });

  Future<void> saveAttachmentMetadata(AttachmentMetadata attachment);
  Future<List<AttachmentMetadata>> listAttachmentsForNote(String noteId);
  Future<List<AttachmentMetadata>> listAllAttachments();
  Future<void> deleteAttachmentMetadata(String attachmentId);
}

/// Read-only inspection contract for local change journal & audit logs.
abstract interface class SystemIntegrityRepository {
  Future<List<ChangeJournalEntry>> listChangeJournal();
  Future<List<AuditEvent>> listAuditEvents();
}

/// Persistence contract for standalone calendar events, reminders, history, and preferences.
abstract interface class CalendarReminderRepository {
  Future<void> saveCalendarEvent(CalendarEventEntry event);
  Future<CalendarEventEntry?> findCalendarEventById(String id);
  Future<List<CalendarEventEntry>> listCalendarEvents({
    bool includeArchived = false,
    bool includeDeleted = false,
  });
  Future<void> deleteCalendarEventPermanently(String id);

  Future<void> saveReminder(ReminderRecord reminder);
  Future<ReminderRecord?> findReminderById(String id);
  Future<List<ReminderRecord>> listReminders({
    bool includeArchived = false,
    bool includeDeleted = false,
  });
  Future<void> deleteReminderPermanently(String id);

  Future<void> appendReminderHistory(ReminderHistoryRecord record);
  Future<List<ReminderHistoryRecord>> listReminderHistory({String? reminderId});

  Future<ReminderPreferenceConfig> loadPreferences();
  Future<void> savePreferences(ReminderPreferenceConfig preferences);
}
