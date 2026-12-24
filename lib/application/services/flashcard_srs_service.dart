import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/domain/entities/flashcard.dart';
import 'package:activity_learning_tracker/domain/entities/learning.dart';
import 'package:activity_learning_tracker/domain/repositories/repositories.dart';
import 'package:activity_learning_tracker/domain/services/csv_portability_codec.dart';
import 'package:activity_learning_tracker/domain/services/spaced_repetition_engine.dart';

enum FlashcardQueueFilter {
  due('Due Now'),
  missed('Missed'),
  difficult('Difficult'),
  known('Known'),
  learning('Learning & New'),
  suspended('Suspended'),
  allActive('All Active');

  const FlashcardQueueFilter(this.label);
  final String label;
}

/// Application service orchestrating offline Flashcard decks, deterministic SM-2
/// scheduling, review sessions, duplicate submission protection, and CSV export/import.
final class FlashcardSrsService {
  const FlashcardSrsService({
    required this.flashcards,
    required this.learning,
    required this.calendarRepo,
    required this.ids,
    this.engine = const SpacedRepetitionEngine(),
  });

  final FlashcardRepository flashcards;
  final LearningRepository learning;
  final CalendarReminderRepository calendarRepo;
  final IdGenerator ids;
  final SpacedRepetitionEngine engine;

  Future<FlashcardDeck> createDeck({
    required String title,
    required DateTime nowUtc,
    String description = '',
    String? learningItemId,
    String category = '',
    int targetRetentionPercent = 90,
    int? newCardsPerDayLimit,
  }) async {
    final cleanItem = learningItemId == null || learningItemId.trim().isEmpty
        ? null
        : learningItemId.trim();
    if (cleanItem != null) {
      final item = await learning.findLearningItemById(cleanItem);
      if (item == null || item.lifecycle.deletedAtUtc != null) {
        throw NotFoundException('LearningItem "$cleanItem" not found.');
      }
    }
    final deck = FlashcardDeck(
      id: ids.nextId(),
      title: title,
      description: description.trim(),
      learningItemId: cleanItem,
      category: category.trim(),
      targetRetentionPercent: targetRetentionPercent,
      newCardsPerDayLimit: newCardsPerDayLimit,
      lifecycle: LifecycleMetadata.created(nowUtc.toUtc()),
    );
    await flashcards.saveDeck(deck);
    return deck;
  }

  Future<FlashcardDeck> updateDeck({
    required FlashcardDeck existing,
    required DateTime nowUtc,
    String? title,
    String? description,
    String? learningItemId,
    bool clearLearningItemId = false,
    String? category,
    int? targetRetentionPercent,
    int? newCardsPerDayLimit,
    bool clearNewCardsPerDayLimit = false,
  }) async {
    final updated = existing.copyWith(
      title: title ?? existing.title,
      description: description ?? existing.description,
      learningItemId: clearLearningItemId
          ? null
          : (learningItemId ?? existing.learningItemId),
      clearLearningItemId: clearLearningItemId,
      category: category ?? existing.category,
      targetRetentionPercent: targetRetentionPercent,
      newCardsPerDayLimit: newCardsPerDayLimit,
      clearNewCardsPerDayLimit: clearNewCardsPerDayLimit,
      lifecycle: existing.lifecycle.touch(nowUtc.toUtc()),
    );
    await flashcards.saveDeck(updated);
    return updated;
  }

  Future<void> archiveOrTrashDeck({
    required String deckId,
    required DateTime nowUtc,
    bool moveToTrash = false,
    bool restore = false,
  }) async {
    final deck = await flashcards.findDeckById(deckId);
    if (deck == null) {
      throw NotFoundException('FlashcardDeck "$deckId" not found.');
    }
    final utc = nowUtc.toUtc();
    final nextLifecycle = restore
        ? deck.lifecycle.restore(utc)
        : (moveToTrash
              ? deck.lifecycle.softDelete(utc)
              : deck.lifecycle.archive(utc));
    await flashcards.saveDeck(deck.copyWith(lifecycle: nextLifecycle));
  }

  Future<void> purgeDeckPermanently(String deckId) =>
      flashcards.deleteDeckPermanently(deckId);

  Future<Flashcard> createCard({
    required String deckId,
    required String frontMarkdown,
    required String backMarkdown,
    required DateTime nowUtc,
    String hintText = '',
    List<String> tags = const <String>[],
    FlashcardCardKind cardKind = FlashcardCardKind.basic,
    String? learningItemId,
  }) async {
    final deck = await flashcards.findDeckById(deckId);
    if (deck == null || deck.lifecycle.deletedAtUtc != null) {
      throw NotFoundException('FlashcardDeck "$deckId" not found.');
    }
    final utc = nowUtc.toUtc();
    final card = Flashcard(
      id: ids.nextId(),
      deckId: deckId,
      learningItemId: learningItemId ?? deck.learningItemId,
      frontMarkdown: frontMarkdown,
      backMarkdown: backMarkdown,
      hintText: hintText.trim(),
      tags: tags,
      cardKind: cardKind,
      srsState: FlashcardSrsState(dueAtUtc: utc),
      lifecycle: LifecycleMetadata.created(utc),
    );
    await flashcards.saveCard(card);
    return card;
  }

  Future<Flashcard> updateCard({
    required Flashcard existing,
    required DateTime nowUtc,
    String? frontMarkdown,
    String? backMarkdown,
    String? hintText,
    List<String>? tags,
    FlashcardCardKind? cardKind,
    bool? isSuspended,
  }) async {
    final updated = existing.copyWith(
      frontMarkdown: frontMarkdown,
      backMarkdown: backMarkdown,
      hintText: hintText,
      tags: tags,
      cardKind: cardKind,
      srsState: isSuspended == null
          ? existing.srsState
          : existing.srsState.copyWith(isSuspended: isSuspended),
      lifecycle: existing.lifecycle.touch(nowUtc.toUtc()),
    );
    await flashcards.saveCard(updated);
    return updated;
  }

  Future<void> archiveOrTrashCard({
    required String cardId,
    required DateTime nowUtc,
    bool moveToTrash = false,
    bool restore = false,
  }) async {
    final card = await flashcards.findCardById(cardId);
    if (card == null) throw NotFoundException('Flashcard "$cardId" not found.');
    final utc = nowUtc.toUtc();
    final nextLifecycle = restore
        ? card.lifecycle.restore(utc)
        : (moveToTrash
              ? card.lifecycle.softDelete(utc)
              : card.lifecycle.archive(utc));
    await flashcards.saveCard(card.copyWith(lifecycle: nextLifecycle));
  }

  Future<void> purgeCardPermanently(String cardId) =>
      flashcards.deleteCardPermanently(cardId);

  Future<List<Flashcard>> filterCards({
    required FlashcardQueueFilter filter,
    required DateTime nowUtc,
    String? deckId,
    String searchQuery = '',
  }) async {
    final utc = nowUtc.toUtc();
    final q = searchQuery.trim().toLowerCase();
    final allCards = await flashcards.listCards(deckId: deckId);
    return allCards.where((c) {
      final s = c.srsState;
      final matchesFilter = switch (filter) {
        FlashcardQueueFilter.due => s.isDueAt(utc),
        FlashcardQueueFilter.missed =>
          !s.isSuspended &&
              s.difficultyStatus == FlashcardDifficultyStatus.missed,
        FlashcardQueueFilter.difficult =>
          !s.isSuspended &&
              (s.difficultyStatus == FlashcardDifficultyStatus.difficult ||
                  s.easeFactor <= 1.75),
        FlashcardQueueFilter.known =>
          !s.isSuspended &&
              s.difficultyStatus == FlashcardDifficultyStatus.known,
        FlashcardQueueFilter.learning =>
          !s.isSuspended &&
              (s.difficultyStatus == FlashcardDifficultyStatus.newCard ||
                  s.difficultyStatus == FlashcardDifficultyStatus.learning),
        FlashcardQueueFilter.suspended => s.isSuspended,
        FlashcardQueueFilter.allActive => true,
      };
      if (!matchesFilter) return false;
      if (q.isEmpty) return true;
      return c.frontMarkdown.toLowerCase().contains(q) ||
          c.backMarkdown.toLowerCase().contains(q) ||
          c.hintText.toLowerCase().contains(q) ||
          c.tags.any((t) => t.toLowerCase().contains(q));
    }).toList();
  }

  /// Records a single review atomically with duplicate idempotency protection.
  /// Revision study sessions track duration strictly separately and never grant
  /// course mastery automatically.
  Future<({Flashcard updatedCard, FlashcardReviewEvent reviewEvent})>
  submitReview({
    required String cardId,
    required FlashcardReviewRating rating,
    required DateTime nowUtc,
    String? sessionId,
    int? responseMillis,
    String? idempotencyKey,
  }) async {
    final card = await flashcards.findCardById(cardId);
    if (card == null || card.lifecycle.deletedAtUtc != null) {
      throw NotFoundException('Flashcard "$cardId" not found.');
    }
    if (idempotencyKey != null && idempotencyKey.trim().isNotEmpty) {
      final existingEvent = await flashcards.findReviewByIdempotencyKey(
        idempotencyKey.trim(),
      );
      if (existingEvent != null) {
        if (existingEvent.cardId != cardId) {
          throw ValidationException(
            'Idempotency key "${idempotencyKey.trim()}" is already bound to another flashcard.',
            field: 'idempotencyKey',
          );
        }
        return (updatedCard: card, reviewEvent: existingEvent);
      }
    }
    final prefs = await calendarRepo.loadPreferences();
    final scheduled = engine.scheduleNextReview(
      card: card,
      rating: rating,
      nowUtc: nowUtc.toUtc(),
      eventId: ids.nextId(),
      sessionId: sessionId,
      ianaTimezone: prefs.preferredTimezone,
      responseMillis: responseMillis,
      idempotencyKey: idempotencyKey?.trim(),
    );
    await flashcards.recordReviewInTx(
      updatedCard: scheduled.updatedCard,
      reviewEvent: scheduled.reviewEvent,
    );
    return scheduled;
  }

  Future<List<DeckSrsSummary>> listDeckSummaries(DateTime nowUtc) async {
    final decks = await flashcards.listDecks();
    final cards = await flashcards.listCards();
    return [
      for (final d in decks)
        engine.summarizeDeck(deckId: d.id, cards: cards, nowUtc: nowUtc),
    ];
  }

  /// Exports a deck's active cards into RFC 4180 formula-safe CSV.
  Future<String> exportDeckCsv(String deckId) async {
    final cards = await flashcards.listCards(deckId: deckId);
    final buffer = StringBuffer()
      ..writeln('front,back,hint,tags,difficulty,interval_days,ease_factor');
    for (final c in cards) {
      final row = <String>[
        c.frontMarkdown,
        c.backMarkdown,
        c.hintText,
        c.tags.join(';'),
        c.srsState.difficultyStatus.name,
        c.srsState.intervalDays.toString(),
        c.srsState.easeFactor.toStringAsFixed(2),
      ].map(CsvPortabilityCodec.escapeCell).join(',');
      buffer.writeln(row);
    }
    return buffer.toString();
  }

  /// Imports sanitized `front,back[,hint[,tags]]` CSV rows into an active deck
  /// without resetting existing cards unless new unique prompts are added.
  Future<int> importDeckCsv({
    required String deckId,
    required String csvText,
    required DateTime nowUtc,
  }) async {
    final deck = await flashcards.findDeckById(deckId);
    if (deck == null || deck.lifecycle.deletedAtUtc != null) {
      throw NotFoundException('FlashcardDeck "$deckId" not found.');
    }
    final rows = CsvPortabilityCodec.parseCsv(csvText);
    final existing = await flashcards.listCards(deckId: deckId);
    final seenFronts = {for (final c in existing) c.frontMarkdown.trim()};
    var imported = 0;
    for (var i = 0; i < rows.length; i++) {
      final cols = rows[i];
      if (cols.length < 2) continue;
      final front = cols[0].trim();
      final back = cols[1].trim();
      if (i == 0 &&
          front.toLowerCase() == 'front' &&
          back.toLowerCase() == 'back') {
        continue;
      }
      if (front.isEmpty || back.isEmpty || seenFronts.contains(front)) {
        continue;
      }
      final hint = cols.length > 2 ? cols[2].trim() : '';
      final tags = cols.length > 3
          ? cols[3]
                .split(';')
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty)
                .toList()
          : const <String>[];
      await createCard(
        deckId: deckId,
        frontMarkdown: front,
        backMarkdown: back,
        nowUtc: nowUtc,
        hintText: hint,
        tags: tags,
        learningItemId: deck.learningItemId,
      );
      seenFronts.add(front);
      imported++;
    }
    return imported;
  }

  Future<List<LearningItem>> listLinkableLearningItems() =>
      learning.listLearningItems();
}
