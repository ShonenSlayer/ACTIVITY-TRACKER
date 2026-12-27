import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/application/services/achievement_service.dart';
import 'package:activity_learning_tracker/application/services/flashcard_srs_service.dart';
import 'package:activity_learning_tracker/application/services/skill_competency_service.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/security/sensitive_data_redactor.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/calendar_reminder.dart';
import 'package:activity_learning_tracker/domain/entities/flashcard.dart';
import 'package:activity_learning_tracker/domain/entities/learning.dart';
import 'package:activity_learning_tracker/domain/entities/skill_competency.dart';
import 'package:activity_learning_tracker/domain/services/spaced_repetition_engine.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_flashcard_achievement_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_learning_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum LearningWorkspaceMode {
  itemsAndPaths('Items & Paths'),
  flashcardsAndSrs('Flashcards & SRS'),
  skillsAndRubrics('Skills & Rubrics');

  const LearningWorkspaceMode(this.label);
  final String label;
}

final class LearningProState {
  const LearningProState({
    this.isLoading = false,
    this.errorMessage,
    this.statusAnnouncement,
    this.decks = const <FlashcardDeck>[],
    this.archivedOrTrashedDecks = const <FlashcardDeck>[],
    this.deckSummaries = const <String, DeckSrsSummary>{},
    this.selectedDeckId,
    this.queueFilter = FlashcardQueueFilter.due,
    this.cardSearchQuery = '',
    this.cards = const <Flashcard>[],
    this.recentReviews = const <FlashcardReviewEvent>[],
    this.lastReviewExplanation,
    this.activeReviewIndex = 0,
    this.answerRevealed = false,
    this.showHint = false,
    this.activeRevisionSessionId,
    this.linkableItems = const <LearningItem>[],
    this.skillProfiles = const <SkillCompetencyProfile>[],
    this.rubricCriteriaByItem = const <String, List<RubricCriterion>>{},
    this.assessmentsByItem = const <String, List<LearningAssessmentRecord>>{},
  });

  final bool isLoading;
  final String? errorMessage;
  final String? statusAnnouncement;
  final List<FlashcardDeck> decks;
  final List<FlashcardDeck> archivedOrTrashedDecks;
  final Map<String, DeckSrsSummary> deckSummaries;
  final String? selectedDeckId;
  final FlashcardQueueFilter queueFilter;
  final String cardSearchQuery;
  final List<Flashcard> cards;
  final List<FlashcardReviewEvent> recentReviews;
  final String? lastReviewExplanation;
  final int activeReviewIndex;
  final bool answerRevealed;
  final bool showHint;
  final String? activeRevisionSessionId;
  final List<LearningItem> linkableItems;
  final List<SkillCompetencyProfile> skillProfiles;
  final Map<String, List<RubricCriterion>> rubricCriteriaByItem;
  final Map<String, List<LearningAssessmentRecord>> assessmentsByItem;

  Flashcard? get currentReviewCard {
    if (cards.isEmpty) return null;
    final idx = activeReviewIndex.clamp(0, cards.length - 1);
    return cards[idx];
  }

  LearningProState copyWith({
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
    String? statusAnnouncement,
    bool clearStatus = false,
    List<FlashcardDeck>? decks,
    List<FlashcardDeck>? archivedOrTrashedDecks,
    Map<String, DeckSrsSummary>? deckSummaries,
    String? selectedDeckId,
    bool clearSelectedDeck = false,
    FlashcardQueueFilter? queueFilter,
    String? cardSearchQuery,
    List<Flashcard>? cards,
    List<FlashcardReviewEvent>? recentReviews,
    String? lastReviewExplanation,
    bool clearExplanation = false,
    int? activeReviewIndex,
    bool? answerRevealed,
    bool? showHint,
    String? activeRevisionSessionId,
    bool clearActiveSession = false,
    List<LearningItem>? linkableItems,
    List<SkillCompetencyProfile>? skillProfiles,
    Map<String, List<RubricCriterion>>? rubricCriteriaByItem,
    Map<String, List<LearningAssessmentRecord>>? assessmentsByItem,
  }) {
    return LearningProState(
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      statusAnnouncement: clearStatus
          ? null
          : (statusAnnouncement ?? this.statusAnnouncement),
      decks: decks ?? this.decks,
      archivedOrTrashedDecks:
          archivedOrTrashedDecks ?? this.archivedOrTrashedDecks,
      deckSummaries: deckSummaries ?? this.deckSummaries,
      selectedDeckId: clearSelectedDeck
          ? null
          : (selectedDeckId ?? this.selectedDeckId),
      queueFilter: queueFilter ?? this.queueFilter,
      cardSearchQuery: cardSearchQuery ?? this.cardSearchQuery,
      cards: cards ?? this.cards,
      recentReviews: recentReviews ?? this.recentReviews,
      lastReviewExplanation: clearExplanation
          ? null
          : (lastReviewExplanation ?? this.lastReviewExplanation),
      activeReviewIndex: activeReviewIndex ?? this.activeReviewIndex,
      answerRevealed: answerRevealed ?? this.answerRevealed,
      showHint: showHint ?? this.showHint,
      activeRevisionSessionId: clearActiveSession
          ? null
          : (activeRevisionSessionId ?? this.activeRevisionSessionId),
      linkableItems: linkableItems ?? this.linkableItems,
      skillProfiles: skillProfiles ?? this.skillProfiles,
      rubricCriteriaByItem: rubricCriteriaByItem ?? this.rubricCriteriaByItem,
      assessmentsByItem: assessmentsByItem ?? this.assessmentsByItem,
    );
  }
}

/// Coordinates Flashcards/SM-2 (`REQ-LRN-05`) and Skills/Rubrics (`REQ-LRN-06`).
final class LearningProController extends Notifier<LearningProState> {
  @override
  LearningProState build() {
    final storageKey = ref.watch(
      storageBootstrapProvider.select((s) => (s.phase, s.database)),
    );
    if (storageKey.$1 == StorageInitPhase.ready && storageKey.$2 != null) {
      Future.microtask(reload);
      return const LearningProState(isLoading: true);
    }
    return const LearningProState();
  }

  ({
    DriftFlashcardRepository flashRepo,
    DriftLearningRepository learnRepo,
    FlashcardSrsService srs,
    SkillCompetencyService skills,
    AchievementService achievements,
  })?
  _wired() {
    final db = ref.read(storageBootstrapProvider).database;
    if (db == null) return null;
    const ids = UuidV4GeneratorAdapter.shared;
    return (
      flashRepo: DriftFlashcardRepository(db, ids),
      learnRepo: DriftLearningRepository(db, ids),
      srs: createFlashcardSrsService(db),
      skills: createSkillCompetencyService(db),
      achievements: createAchievementService(db),
    );
  }

  Future<void> reload({String? announcement}) async {
    final w = _wired();
    if (w == null) return;
    final nowUtc = DateTime.now().toUtc();
    try {
      final allDecks = await w.flashRepo.listDecks(
        includeArchived: true,
        includeDeleted: true,
      );
      final activeDecks = allDecks
          .where(
            (d) =>
                d.lifecycle.deletedAtUtc == null &&
                d.lifecycle.archivedAtUtc == null,
          )
          .toList();
      final otherDecks = allDecks
          .where(
            (d) =>
                d.lifecycle.deletedAtUtc != null ||
                d.lifecycle.archivedAtUtc != null,
          )
          .toList();
      final summariesList = await w.srs.listDeckSummaries(nowUtc);
      final summaryMap = {for (final s in summariesList) s.deckId: s};

      var selectedDeckId = state.selectedDeckId;
      if (selectedDeckId != null &&
          !activeDecks.any((d) => d.id == selectedDeckId)) {
        selectedDeckId = null;
      }

      final cards = await w.srs.filterCards(
        deckId: selectedDeckId,
        filter: state.queueFilter,
        nowUtc: nowUtc,
        searchQuery: state.cardSearchQuery,
      );
      final reviews = await w.flashRepo.listReviewEvents(
        deckId: selectedDeckId,
        limit: 50,
      );
      final linkables = await w.srs.listLinkableLearningItems();
      final skillProfiles = await w.skills.buildCompetencyMatrix();
      final criteria = await w.learnRepo.listAllRubricCriteria();
      final allAssess = await w.learnRepo.listAllLearningAssessments();

      final criteriaMap = <String, List<RubricCriterion>>{};
      for (final c in criteria) {
        criteriaMap.putIfAbsent(c.learningItemId, () => []).add(c);
      }
      final assessMap = <String, List<LearningAssessmentRecord>>{};
      for (final a in allAssess) {
        assessMap.putIfAbsent(a.learningItemId, () => []).add(a);
      }

      state = state.copyWith(
        isLoading: false,
        decks: activeDecks,
        archivedOrTrashedDecks: otherDecks,
        deckSummaries: summaryMap,
        selectedDeckId: selectedDeckId,
        clearSelectedDeck: selectedDeckId == null,
        cards: cards,
        recentReviews: reviews,
        activeReviewIndex: cards.isEmpty
            ? 0
            : state.activeReviewIndex.clamp(0, cards.length - 1),
        answerRevealed: false,
        showHint: false,
        linkableItems: linkables,
        skillProfiles: skillProfiles,
        rubricCriteriaByItem: criteriaMap,
        assessmentsByItem: assessMap,
        statusAnnouncement: announcement ?? state.statusAnnouncement,
        clearError: true,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: SensitiveDataRedactor.redactError(e),
      );
    }
  }

  Future<void> selectDeck(String? deckId) async {
    state = state.copyWith(
      selectedDeckId: deckId,
      clearSelectedDeck: deckId == null,
      activeReviewIndex: 0,
      answerRevealed: false,
      showHint: false,
      clearExplanation: true,
    );
    await reload();
  }

  Future<void> setQueueFilter(FlashcardQueueFilter filter) async {
    state = state.copyWith(
      queueFilter: filter,
      activeReviewIndex: 0,
      answerRevealed: false,
      showHint: false,
    );
    await reload();
  }

  Future<void> setSearchQuery(String query) async {
    state = state.copyWith(
      cardSearchQuery: query,
      activeReviewIndex: 0,
      answerRevealed: false,
      showHint: false,
    );
    await reload();
  }

  void revealAnswer() => state = state.copyWith(answerRevealed: true);
  void toggleHint() => state = state.copyWith(showHint: !state.showHint);

  void stepCard(int delta) {
    if (state.cards.isEmpty) return;
    final next = (state.activeReviewIndex + delta).clamp(
      0,
      state.cards.length - 1,
    );
    state = state.copyWith(
      activeReviewIndex: next,
      answerRevealed: false,
      showHint: false,
    );
  }

  Future<FlashcardDeck?> createDeck({
    required String title,
    String description = '',
    String? learningItemId,
    String category = '',
    int targetRetentionPercent = 90,
  }) async {
    final w = _wired();
    if (w == null) return null;
    try {
      final created = await w.srs.createDeck(
        title: title,
        nowUtc: DateTime.now().toUtc(),
        description: description,
        learningItemId: learningItemId,
        category: category,
        targetRetentionPercent: targetRetentionPercent,
      );
      await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
      state = state.copyWith(selectedDeckId: created.id);
      await reload(announcement: 'Created deck "${created.title}".');
      return created;
    } catch (e) {
      state = state.copyWith(
        errorMessage: SensitiveDataRedactor.redactError(e),
      );
      return null;
    }
  }

  Future<Flashcard?> createCard({
    required String deckId,
    required String frontMarkdown,
    required String backMarkdown,
    String hintText = '',
    List<String> tags = const <String>[],
    FlashcardCardKind cardKind = FlashcardCardKind.basic,
  }) async {
    final w = _wired();
    if (w == null) return null;
    try {
      final created = await w.srs.createCard(
        deckId: deckId,
        frontMarkdown: frontMarkdown,
        backMarkdown: backMarkdown,
        nowUtc: DateTime.now().toUtc(),
        hintText: hintText,
        tags: tags,
        cardKind: cardKind,
      );
      await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
      await reload(announcement: 'Added flashcard to deck.');
      return created;
    } catch (e) {
      state = state.copyWith(
        errorMessage: SensitiveDataRedactor.redactError(e),
      );
      return null;
    }
  }

  Future<bool> updateCard({
    required Flashcard existing,
    String? frontMarkdown,
    String? backMarkdown,
    String? hintText,
    List<String>? tags,
    bool? isSuspended,
  }) async {
    final w = _wired();
    if (w == null) return false;
    try {
      await w.srs.updateCard(
        existing: existing,
        nowUtc: DateTime.now().toUtc(),
        frontMarkdown: frontMarkdown,
        backMarkdown: backMarkdown,
        hintText: hintText,
        tags: tags,
        isSuspended: isSuspended,
      );
      await reload(announcement: 'Updated flashcard.');
      return true;
    } catch (e) {
      state = state.copyWith(
        errorMessage: SensitiveDataRedactor.redactError(e),
      );
      return false;
    }
  }

  Future<void> archiveOrTrashDeck(
    String deckId, {
    bool moveToTrash = false,
    bool restore = false,
  }) async {
    final w = _wired();
    if (w == null) return;
    try {
      await w.srs.archiveOrTrashDeck(
        deckId: deckId,
        nowUtc: DateTime.now().toUtc(),
        moveToTrash: moveToTrash,
        restore: restore,
      );
      await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
      await reload(
        announcement: restore
            ? 'Restored flashcard deck.'
            : (moveToTrash ? 'Moved deck to trash.' : 'Archived deck.'),
      );
    } catch (e) {
      state = state.copyWith(
        errorMessage: SensitiveDataRedactor.redactError(e),
      );
    }
  }

  Future<void> purgeDeckPermanently(String deckId) async {
    final w = _wired();
    if (w == null) return;
    try {
      await w.srs.purgeDeckPermanently(deckId);
      await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
      await reload(announcement: 'Permanently purged deck.');
    } catch (e) {
      state = state.copyWith(
        errorMessage: SensitiveDataRedactor.redactError(e),
      );
    }
  }

  Future<void> purgeCardPermanently(String cardId) async {
    final w = _wired();
    if (w == null) return;
    try {
      await w.srs.purgeCardPermanently(cardId);
      await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
      await reload(announcement: 'Removed flashcard permanently.');
    } catch (e) {
      state = state.copyWith(
        errorMessage: SensitiveDataRedactor.redactError(e),
      );
    }
  }

  Future<void> submitCardReview({
    required Flashcard card,
    required FlashcardReviewRating rating,
    String? idempotencyKey,
  }) async {
    final w = _wired();
    if (w == null) return;
    final nowUtc = DateTime.now().toUtc();
    try {
      final res = await w.srs.submitReview(
        cardId: card.id,
        rating: rating,
        nowUtc: nowUtc,
        sessionId: state.activeRevisionSessionId,
        idempotencyKey:
            idempotencyKey ?? '${card.id}_${card.srsState.totalReviews}',
      );
      await w.achievements.evaluateAndSync(nowUtc: nowUtc);
      await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
      state = state.copyWith(
        lastReviewExplanation: res.reviewEvent.algorithmExplanation,
        answerRevealed: false,
        showHint: false,
      );
      await reload(
        announcement:
            'Rated ${rating.label}. ${res.reviewEvent.algorithmExplanation}',
      );
    } catch (e) {
      state = state.copyWith(
        errorMessage: SensitiveDataRedactor.redactError(e),
      );
    }
  }

  Future<int?> importCsv({
    required String deckId,
    required String csvText,
  }) async {
    final w = _wired();
    if (w == null) return null;
    try {
      final count = await w.srs.importDeckCsv(
        deckId: deckId,
        csvText: csvText,
        nowUtc: DateTime.now().toUtc(),
      );
      await reload(announcement: 'Imported $count flashcard(s).');
      return count;
    } catch (e) {
      state = state.copyWith(
        errorMessage: SensitiveDataRedactor.redactError(e),
      );
      return null;
    }
  }

  Future<String?> exportCsv(String deckId) async {
    final w = _wired();
    if (w == null) return null;
    try {
      return await w.srs.exportDeckCsv(deckId);
    } catch (e) {
      state = state.copyWith(
        errorMessage: SensitiveDataRedactor.redactError(e),
      );
      return null;
    }
  }

  Future<bool> scheduleDueReviewReminder({
    required FlashcardDeck deck,
    required DateTime remindAtUtc,
  }) async {
    final db = ref.read(storageBootstrapProvider).database;
    if (db == null) return false;
    try {
      final cal = createCalendarReminderService(
        db,
        platformAdapter: ref.read(notificationAdapterProvider),
      );
      final prefs = await cal.calendarRepo.loadPreferences();
      final nowUtc = DateTime.now().toUtc();
      String? calendarEventId;
      if (deck.learningItemId == null) {
        final localDate = LocalDate(
          remindAtUtc.toLocal().year,
          remindAtUtc.toLocal().month,
          remindAtUtc.toLocal().day,
        );
        final localTime = LocalWallTime(
          remindAtUtc.toLocal().hour,
          remindAtUtc.toLocal().minute,
        );
        final event = CalendarEventEntry(
          id: UuidV4GeneratorAdapter.shared.nextId(),
          title: 'Review flashcards: ${deck.title}',
          description: 'Scheduled calm SM-2 recall session.',
          startDate: localDate,
          endDate: localDate,
          isAllDay: false,
          startWallTime: localTime,
          endWallTime: LocalWallTime(
            (localTime.hour + (localTime.minute + 15) ~/ 60) % 24,
            (localTime.minute + 15) % 60,
          ),
          ianaTimezone: prefs.preferredTimezone,
          timeSemantics: CalendarTimeSemantics.reminder,
          lifecycle: LifecycleMetadata.created(nowUtc),
        );
        await cal.calendarRepo.saveCalendarEvent(event);
        calendarEventId = event.id;
      }
      final res = await cal.scheduleReminder(
        title: 'Review due flashcards: ${deck.title}',
        category: ReminderCategory.learning,
        triggerType: ReminderTriggerType.exactDateTime,
        targetEventUtc: remindAtUtc.toUtc(),
        exactScheduledUtc: remindAtUtc.toUtc(),
        nowUtc: nowUtc,
        learningItemId: deck.learningItemId,
        calendarEventId: calendarEventId,
      );
      if (res.reminder == null) {
        state = state.copyWith(errorMessage: res.decision.reason);
        return false;
      }
      await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
      state = state.copyWith(
        statusAnnouncement: 'Scheduled reminder for "${deck.title}".',
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        errorMessage: SensitiveDataRedactor.redactError(e),
      );
      return false;
    }
  }

  Future<bool> addRubricCriterion({
    required String learningItemId,
    required String title,
    String description = '',
    int weight = 1,
    double passingThresholdPercent = 70.0,
    SkillCompetencyLevel targetLevel = SkillCompetencyLevel.proficient,
  }) async {
    final w = _wired();
    if (w == null) return false;
    try {
      await w.skills.addRubricCriterion(
        learningItemId: learningItemId,
        title: title,
        nowUtc: DateTime.now().toUtc(),
        description: description,
        weight: weight,
        passingThresholdPercent: passingThresholdPercent,
        targetLevel: targetLevel,
      );
      await reload(announcement: 'Added rubric criterion "$title".');
      return true;
    } catch (e) {
      state = state.copyWith(
        errorMessage: SensitiveDataRedactor.redactError(e),
      );
      return false;
    }
  }

  Future<void> deleteRubricCriterion(String criterionId) async {
    final w = _wired();
    if (w == null) return;
    try {
      await w.skills.deleteRubricCriterion(criterionId);
      await reload(announcement: 'Deleted rubric criterion.');
    } catch (e) {
      state = state.copyWith(
        errorMessage: SensitiveDataRedactor.redactError(e),
      );
    }
  }

  Future<LearningAssessmentRecord?> evaluateRubricAssessment({
    required String learningItemId,
    required String title,
    required Map<String, double> scoreByCriterionId,
    Map<String, String> evidenceByCriterionId = const <String, String>{},
    String additionalEvidenceNotes = '',
  }) async {
    final w = _wired();
    if (w == null) return null;
    final nowUtc = DateTime.now().toUtc();
    try {
      final res = await w.skills.evaluateAndRecordRubricAssessment(
        learningItemId: learningItemId,
        title: title,
        scoreByCriterionId: scoreByCriterionId,
        nowUtc: nowUtc,
        evidenceByCriterionId: evidenceByCriterionId,
        additionalEvidenceNotes: additionalEvidenceNotes,
      );
      await w.achievements.evaluateAndSync(nowUtc: nowUtc);
      await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
      await reload(
        announcement:
            'Recorded rubric assessment "${res.title}" (${res.scorePercent?.toStringAsFixed(1)}%).',
      );
      return res;
    } catch (e) {
      state = state.copyWith(
        errorMessage: SensitiveDataRedactor.redactError(e),
      );
      return null;
    }
  }
}

final learningProControllerProvider =
    NotifierProvider<LearningProController, LearningProState>(
      LearningProController.new,
    );

/// Shared const helper delegating to [UuidV4Generator].
abstract final class UuidV4GeneratorAdapter {
  static const UuidV4Generator shared = UuidV4Generator();
}
