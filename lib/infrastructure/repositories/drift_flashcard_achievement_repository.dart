import 'dart:convert';

import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/domain/entities/achievement.dart';
import 'package:activity_learning_tracker/domain/entities/flashcard.dart';
import 'package:activity_learning_tracker/domain/entities/system_records.dart';
import 'package:activity_learning_tracker/domain/repositories/repositories.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/repositories/drift_helpers.dart';
import 'package:drift/drift.dart';

/// Drift persistence adapter for [FlashcardDeck], [Flashcard], and
/// immutable [FlashcardReviewEvent] records.
final class DriftFlashcardRepository implements FlashcardRepository {
  const DriftFlashcardRepository(this.db, this.ids);

  final db_schema.AppDatabase db;
  final IdGenerator ids;

  @override
  Future<void> saveDeck(FlashcardDeck deck) async {
    await db.transaction(() async {
      final existing = await (db.select(
        db.flashcardDecks,
      )..where((t) => t.id.equals(deck.id))).getSingleOrNull();
      DriftRepositoryHelpers.verifyOptimisticVersion(
        existingVersion: existing?.version,
        incomingVersion: deck.lifecycle.version,
        entityLabel: 'FlashcardDeck(${deck.id})',
        requireVersionBump: true,
      );
      await db
          .into(db.flashcardDecks)
          .insertOnConflictUpdate(
            db_schema.FlashcardDecksCompanion.insert(
              id: deck.id,
              title: deck.title,
              description: Value(deck.description),
              learningItemId: Value(deck.learningItemId),
              category: Value(deck.category),
              targetRetentionPercent: Value(deck.targetRetentionPercent),
              newCardsPerDayLimit: Value(deck.newCardsPerDayLimit),
              version: Value(deck.lifecycle.version),
              createdAtUtcMs:
                  deck.lifecycle.createdAtUtc.millisecondsSinceEpoch,
              updatedAtUtcMs:
                  deck.lifecycle.updatedAtUtc.millisecondsSinceEpoch,
              archivedAtUtcMs: Value(
                deck.lifecycle.archivedAtUtc?.millisecondsSinceEpoch,
              ),
              deletedAtUtcMs: Value(
                deck.lifecycle.deletedAtUtc?.millisecondsSinceEpoch,
              ),
            ),
          );
      await DriftRepositoryHelpers.appendChangeJournal(
        db: db,
        ids: ids,
        entityType: 'flashcard_deck',
        entityId: deck.id,
        operation: existing == null
            ? ChangeOperation.insert
            : (deck.lifecycle.deletedAtUtc != null
                  ? ChangeOperation.softDelete
                  : (deck.lifecycle.archivedAtUtc != null
                        ? ChangeOperation.archive
                        : ChangeOperation.update)),
        entityVersion: deck.lifecycle.version,
        changedAtUtc: deck.lifecycle.updatedAtUtc,
      );
    });
  }

  @override
  Future<FlashcardDeck?> findDeckById(String id) async {
    final row = await (db.select(
      db.flashcardDecks,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _mapDeck(row);
  }

  @override
  Future<List<FlashcardDeck>> listDecks({
    bool includeArchived = false,
    bool includeDeleted = false,
  }) async {
    final q = db.select(db.flashcardDecks);
    if (!includeDeleted) q.where((t) => t.deletedAtUtcMs.isNull());
    if (!includeArchived) q.where((t) => t.archivedAtUtcMs.isNull());
    q.orderBy([(t) => OrderingTerm(expression: t.title)]);
    final rows = await q.get();
    return rows.map(_mapDeck).toList();
  }

  @override
  Future<void> deleteDeckPermanently(String deckId) async {
    await db.transaction(() async {
      await (db.delete(
        db.flashcardDecks,
      )..where((t) => t.id.equals(deckId))).go();
      await DriftRepositoryHelpers.appendAuditEvent(
        db: db,
        ids: ids,
        eventType: 'permanent_purge',
        entityType: 'flashcard_deck',
        entityId: deckId,
        summary: 'Permanently purged flashcard deck',
        occurredAtUtc: DateTime.now().toUtc(),
      );
    });
  }

  @override
  Future<void> saveCard(Flashcard card) async {
    await db.transaction(() async {
      final existing = await (db.select(
        db.flashcards,
      )..where((t) => t.id.equals(card.id))).getSingleOrNull();
      DriftRepositoryHelpers.verifyOptimisticVersion(
        existingVersion: existing?.version,
        incomingVersion: card.lifecycle.version,
        entityLabel: 'Flashcard(${card.id})',
        requireVersionBump: true,
      );
      await _upsertCardRow(card);
      await DriftRepositoryHelpers.appendChangeJournal(
        db: db,
        ids: ids,
        entityType: 'flashcard',
        entityId: card.id,
        operation: existing == null
            ? ChangeOperation.insert
            : (card.lifecycle.deletedAtUtc != null
                  ? ChangeOperation.softDelete
                  : (card.lifecycle.archivedAtUtc != null
                        ? ChangeOperation.archive
                        : ChangeOperation.update)),
        entityVersion: card.lifecycle.version,
        changedAtUtc: card.lifecycle.updatedAtUtc,
      );
    });
  }

  @override
  Future<Flashcard?> findCardById(String id) async {
    final row = await (db.select(
      db.flashcards,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _mapCard(row);
  }

  @override
  Future<List<Flashcard>> listCards({
    String? deckId,
    bool includeArchived = false,
    bool includeDeleted = false,
  }) async {
    final q = db.select(db.flashcards);
    if (deckId != null) q.where((t) => t.deckId.equals(deckId));
    if (!includeDeleted) q.where((t) => t.deletedAtUtcMs.isNull());
    if (!includeArchived) q.where((t) => t.archivedAtUtcMs.isNull());
    q.orderBy([(t) => OrderingTerm(expression: t.dueAtUtcMs)]);
    final rows = await q.get();
    return rows.map(_mapCard).toList();
  }

  @override
  Future<void> deleteCardPermanently(String cardId) async {
    await db.transaction(() async {
      await (db.delete(db.flashcards)..where((t) => t.id.equals(cardId))).go();
      await DriftRepositoryHelpers.appendAuditEvent(
        db: db,
        ids: ids,
        eventType: 'permanent_purge',
        entityType: 'flashcard',
        entityId: cardId,
        summary: 'Permanently purged flashcard',
        occurredAtUtc: DateTime.now().toUtc(),
      );
    });
  }

  @override
  Future<FlashcardReviewEvent?> findReviewByIdempotencyKey(
    String idempotencyKey,
  ) async {
    final row = await (db.select(
      db.flashcardReviewEvents,
    )..where((t) => t.idempotencyKey.equals(idempotencyKey))).getSingleOrNull();
    return row == null ? null : _mapReview(row);
  }

  @override
  Future<void> recordReviewInTx({
    required Flashcard updatedCard,
    required FlashcardReviewEvent reviewEvent,
  }) async {
    await db.transaction(() async {
      if (reviewEvent.idempotencyKey != null) {
        final dup = await findReviewByIdempotencyKey(
          reviewEvent.idempotencyKey!,
        );
        if (dup != null) return;
      }
      final existing = await (db.select(
        db.flashcards,
      )..where((t) => t.id.equals(updatedCard.id))).getSingleOrNull();
      DriftRepositoryHelpers.verifyOptimisticVersion(
        existingVersion: existing?.version,
        incomingVersion: updatedCard.lifecycle.version,
        entityLabel: 'Flashcard(${updatedCard.id})',
        requireVersionBump: true,
      );
      await _upsertCardRow(updatedCard);
      await db
          .into(db.flashcardReviewEvents)
          .insert(
            db_schema.FlashcardReviewEventsCompanion.insert(
              id: reviewEvent.id,
              cardId: reviewEvent.cardId,
              deckId: reviewEvent.deckId,
              sessionId: Value(reviewEvent.sessionId),
              reviewedAtUtcMs: reviewEvent.reviewedAtUtc.millisecondsSinceEpoch,
              rating: reviewEvent.rating.name,
              qualityScore: reviewEvent.qualityScore,
              previousIntervalDays: reviewEvent.previousIntervalDays,
              newIntervalDays: reviewEvent.newIntervalDays,
              previousEaseFactor: reviewEvent.previousEaseFactor,
              newEaseFactor: reviewEvent.newEaseFactor,
              responseMillis: Value(reviewEvent.responseMillis),
              algorithmVersion: Value(reviewEvent.algorithmVersion),
              algorithmExplanation: reviewEvent.algorithmExplanation,
              idempotencyKey: Value(reviewEvent.idempotencyKey),
            ),
          );
      await DriftRepositoryHelpers.appendChangeJournal(
        db: db,
        ids: ids,
        entityType: 'flashcard',
        entityId: updatedCard.id,
        operation: ChangeOperation.update,
        entityVersion: updatedCard.lifecycle.version,
        changedAtUtc: updatedCard.lifecycle.updatedAtUtc,
      );
    });
  }

  @override
  Future<List<FlashcardReviewEvent>> listReviewEvents({
    String? deckId,
    String? cardId,
    int limit = 200,
  }) async {
    final q = db.select(db.flashcardReviewEvents);
    if (deckId != null) q.where((t) => t.deckId.equals(deckId));
    if (cardId != null) q.where((t) => t.cardId.equals(cardId));
    q
      ..orderBy([(t) => OrderingTerm.desc(t.reviewedAtUtcMs)])
      ..limit(limit);
    final rows = await q.get();
    return rows.map(_mapReview).toList();
  }

  Future<void> _upsertCardRow(Flashcard card) {
    final s = card.srsState;
    return db
        .into(db.flashcards)
        .insertOnConflictUpdate(
          db_schema.FlashcardsCompanion.insert(
            id: card.id,
            deckId: card.deckId,
            learningItemId: Value(card.learningItemId),
            frontMarkdown: card.frontMarkdown,
            backMarkdown: card.backMarkdown,
            hintText: Value(card.hintText),
            tagsJson: Value(jsonEncode(card.tags)),
            cardKind: Value(card.cardKind.name),
            repetitionCount: Value(s.repetitionCount),
            easeFactor: Value(s.easeFactor),
            intervalDays: Value(s.intervalDays),
            dueAtUtcMs: s.dueAtUtc.millisecondsSinceEpoch,
            lastReviewedAtUtcMs: Value(
              s.lastReviewedAtUtc?.millisecondsSinceEpoch,
            ),
            totalReviews: Value(s.totalReviews),
            lapsesCount: Value(s.lapsesCount),
            knownStreak: Value(s.knownStreak),
            difficultyStatus: Value(s.difficultyStatus.name),
            isSuspended: Value(s.isSuspended),
            version: Value(card.lifecycle.version),
            createdAtUtcMs: card.lifecycle.createdAtUtc.millisecondsSinceEpoch,
            updatedAtUtcMs: card.lifecycle.updatedAtUtc.millisecondsSinceEpoch,
            archivedAtUtcMs: Value(
              card.lifecycle.archivedAtUtc?.millisecondsSinceEpoch,
            ),
            deletedAtUtcMs: Value(
              card.lifecycle.deletedAtUtc?.millisecondsSinceEpoch,
            ),
          ),
        );
  }

  FlashcardDeck _mapDeck(db_schema.FlashcardDeck r) {
    return FlashcardDeck(
      id: r.id,
      title: r.title,
      description: r.description,
      learningItemId: r.learningItemId,
      category: r.category,
      targetRetentionPercent: r.targetRetentionPercent,
      newCardsPerDayLimit: r.newCardsPerDayLimit,
      lifecycle: DriftRepositoryHelpers.lifecycleFromColumns(
        createdAtUtcMs: r.createdAtUtcMs,
        updatedAtUtcMs: r.updatedAtUtcMs,
        archivedAtUtcMs: r.archivedAtUtcMs,
        deletedAtUtcMs: r.deletedAtUtcMs,
        version: r.version,
      ),
    );
  }

  Flashcard _mapCard(db_schema.Flashcard r) {
    final tags = <String>[];
    try {
      final decoded = jsonDecode(r.tagsJson);
      if (decoded is List) {
        for (final t in decoded) {
          final str = t.toString().trim();
          if (str.isNotEmpty) tags.add(str);
        }
      }
    } catch (_) {}
    final kind = FlashcardCardKind.values.firstWhere(
      (k) => k.name == r.cardKind,
      orElse: () => FlashcardCardKind.basic,
    );
    final diff = FlashcardDifficultyStatus.values.firstWhere(
      (d) => d.name == r.difficultyStatus,
      orElse: () => FlashcardDifficultyStatus.newCard,
    );
    return Flashcard(
      id: r.id,
      deckId: r.deckId,
      learningItemId: r.learningItemId,
      frontMarkdown: r.frontMarkdown,
      backMarkdown: r.backMarkdown,
      hintText: r.hintText,
      tags: tags,
      cardKind: kind,
      srsState: FlashcardSrsState(
        repetitionCount: r.repetitionCount,
        easeFactor: r.easeFactor,
        intervalDays: r.intervalDays,
        dueAtUtc: DateTime.fromMillisecondsSinceEpoch(
          r.dueAtUtcMs,
          isUtc: true,
        ),
        lastReviewedAtUtc: r.lastReviewedAtUtcMs == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(
                r.lastReviewedAtUtcMs!,
                isUtc: true,
              ),
        totalReviews: r.totalReviews,
        lapsesCount: r.lapsesCount,
        knownStreak: r.knownStreak,
        difficultyStatus: diff,
        isSuspended: r.isSuspended,
      ),
      lifecycle: DriftRepositoryHelpers.lifecycleFromColumns(
        createdAtUtcMs: r.createdAtUtcMs,
        updatedAtUtcMs: r.updatedAtUtcMs,
        archivedAtUtcMs: r.archivedAtUtcMs,
        deletedAtUtcMs: r.deletedAtUtcMs,
        version: r.version,
      ),
    );
  }

  FlashcardReviewEvent _mapReview(db_schema.FlashcardReviewEvent r) {
    final rating = FlashcardReviewRating.values.firstWhere(
      (v) => v.name == r.rating,
      orElse: () => FlashcardReviewRating.good,
    );
    return FlashcardReviewEvent(
      id: r.id,
      cardId: r.cardId,
      deckId: r.deckId,
      sessionId: r.sessionId,
      reviewedAtUtc: DateTime.fromMillisecondsSinceEpoch(
        r.reviewedAtUtcMs,
        isUtc: true,
      ),
      rating: rating,
      previousIntervalDays: r.previousIntervalDays,
      newIntervalDays: r.newIntervalDays,
      previousEaseFactor: r.previousEaseFactor,
      newEaseFactor: r.newEaseFactor,
      responseMillis: r.responseMillis,
      algorithmVersion: r.algorithmVersion,
      algorithmExplanation: r.algorithmExplanation,
      idempotencyKey: r.idempotencyKey,
    );
  }
}

/// Drift persistence adapter for positive non-manipulative achievement preferences
/// and immutable unlock audit records.
final class DriftAchievementRepository implements AchievementRepository {
  const DriftAchievementRepository(this.db);

  final db_schema.AppDatabase db;

  @override
  Future<AchievementPreferences> loadPreferences() async {
    final row = await (db.select(
      db.achievementPreferences,
    )..where((t) => t.id.equals('default'))).getSingleOrNull();
    if (row == null) {
      return AchievementPreferences.defaults(DateTime.now().toUtc());
    }
    return AchievementPreferences(
      achievementsEnabled: row.achievementsEnabled,
      showCelebrationBanners: row.showCelebrationBanners,
      updatedAtUtc: DateTime.fromMillisecondsSinceEpoch(
        row.updatedAtUtcMs,
        isUtc: true,
      ),
    );
  }

  @override
  Future<void> savePreferences(AchievementPreferences preferences) async {
    await db
        .into(db.achievementPreferences)
        .insertOnConflictUpdate(
          db_schema.AchievementPreferencesCompanion.insert(
            id: 'default',
            achievementsEnabled: Value(preferences.achievementsEnabled),
            showCelebrationBanners: Value(preferences.showCelebrationBanners),
            updatedAtUtcMs: preferences.updatedAtUtc.millisecondsSinceEpoch,
          ),
        );
  }

  @override
  Future<List<AchievementUnlockEvent>> listUnlockEvents() async {
    final rows = await (db.select(
      db.achievementUnlockEvents,
    )..orderBy([(t) => OrderingTerm.desc(t.unlockedAtUtcMs)])).get();
    return rows
        .map(
          (r) => AchievementUnlockEvent(
            id: r.id,
            achievementKey: r.achievementKey,
            unlockedAtUtc: DateTime.fromMillisecondsSinceEpoch(
              r.unlockedAtUtcMs,
              isUtc: true,
            ),
            evidenceSummary: r.evidenceSummary,
            acknowledgedAtUtc: r.acknowledgedAtUtcMs == null
                ? null
                : DateTime.fromMillisecondsSinceEpoch(
                    r.acknowledgedAtUtcMs!,
                    isUtc: true,
                  ),
          ),
        )
        .toList();
  }

  @override
  Future<bool> recordUnlockIfAbsent(AchievementUnlockEvent event) async {
    return db.transaction(() async {
      final existing =
          await (db.select(db.achievementUnlockEvents)
                ..where((t) => t.achievementKey.equals(event.achievementKey)))
              .getSingleOrNull();
      if (existing != null) return false;
      await db
          .into(db.achievementUnlockEvents)
          .insert(
            db_schema.AchievementUnlockEventsCompanion.insert(
              id: event.id,
              achievementKey: event.achievementKey,
              unlockedAtUtcMs: event.unlockedAtUtc.millisecondsSinceEpoch,
              evidenceSummary: event.evidenceSummary,
              acknowledgedAtUtcMs: Value(
                event.acknowledgedAtUtc?.millisecondsSinceEpoch,
              ),
            ),
          );
      return true;
    });
  }

  @override
  Future<void> acknowledgeUnlock(
    String unlockId,
    DateTime acknowledgedAtUtc,
  ) async {
    await (db.update(
      db.achievementUnlockEvents,
    )..where((t) => t.id.equals(unlockId))).write(
      db_schema.AchievementUnlockEventsCompanion(
        acknowledgedAtUtcMs: Value(acknowledgedAtUtc.millisecondsSinceEpoch),
      ),
    );
  }
}
