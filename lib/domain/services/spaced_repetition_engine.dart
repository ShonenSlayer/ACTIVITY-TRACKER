import 'dart:math' as math;

import 'package:activity_learning_tracker/domain/entities/flashcard.dart';
import 'package:timezone/timezone.dart' as tz;

/// Summary of scheduling state across cards in a [FlashcardDeck].
final class DeckSrsSummary {
  const DeckSrsSummary({
    required this.deckId,
    required this.totalActiveCount,
    required this.dueNowCount,
    required this.newCount,
    required this.learningCount,
    required this.knownCount,
    required this.difficultCount,
    required this.missedCount,
    required this.suspendedCount,
    required this.totalReviewsCount,
    required this.totalLapsesCount,
    this.reviewPassRatePercent,
  });

  final String deckId;
  final int totalActiveCount;
  final int dueNowCount;
  final int newCount;
  final int learningCount;
  final int knownCount;
  final int difficultCount;
  final int missedCount;
  final int suspendedCount;
  final int totalReviewsCount;
  final int totalLapsesCount;

  /// Purely reflects recall pass ratio across card reviews; never implies course/skill mastery.
  final double? reviewPassRatePercent;
}

/// Deterministic, transparent SM-2 (`sm2-v1`) spaced-repetition calculator.
///
/// Every transition records exact quality score (`q ∈ {1, 3, 4, 5}`), ease-factor
/// delta, repetition count, interval days, timezone-aware calendar due date, and
/// human-readable mathematical explanation without hidden "AI" heuristics.
final class SpacedRepetitionEngine {
  const SpacedRepetitionEngine();

  static const String algorithmVersion = 'sm2-v1';

  ({Flashcard updatedCard, FlashcardReviewEvent reviewEvent})
  scheduleNextReview({
    required Flashcard card,
    required FlashcardReviewRating rating,
    required DateTime nowUtc,
    required String eventId,
    String? sessionId,
    String? ianaTimezone,
    int? responseMillis,
    String? idempotencyKey,
  }) {
    final utcNow = nowUtc.toUtc();
    final oldState = card.srsState;
    final oldRep = oldState.repetitionCount < 0 ? 0 : oldState.repetitionCount;
    final oldEf = oldState.easeFactor.isFinite
        ? oldState.easeFactor.clamp(1.30, 4.00)
        : 2.5;
    final oldInterval = oldState.intervalDays < 0 ? 0 : oldState.intervalDays;
    final q = rating.qualityScore;

    // Classic SM-2 ease update rounded cleanly to 3 decimals and floored at 1.30.
    final rawDelta = 0.1 - (5 - q) * (0.08 + (5 - q) * 0.02);
    final rawEf = oldEf + rawDelta;
    final newEf = math.max(
      1.30,
      math.min(4.00, (rawEf * 1000).round() / 1000.0),
    );

    final int newRep;
    final int newInterval;
    final int newLapses;
    final int newKnownStreak;
    final FlashcardDifficultyStatus newDifficulty;

    switch (rating) {
      case FlashcardReviewRating.again:
        newRep = 0;
        newInterval = 1;
        newLapses = oldState.lapsesCount + 1;
        newKnownStreak = 0;
        newDifficulty = FlashcardDifficultyStatus.missed;
      case FlashcardReviewRating.hard:
        newRep = oldRep == 0 ? 1 : (oldRep == 1 ? 2 : oldRep + 1);
        if (oldRep == 0) {
          newInterval = 1;
        } else if (oldRep == 1) {
          newInterval = 4;
        } else {
          newInterval = math.max(1, (oldInterval * 1.2).round());
        }
        newLapses = oldState.lapsesCount;
        newKnownStreak = oldState.knownStreak;
        newDifficulty = newEf <= 1.70
            ? FlashcardDifficultyStatus.difficult
            : FlashcardDifficultyStatus.learning;
      case FlashcardReviewRating.good:
        if (oldRep == 0) {
          newRep = 1;
          newInterval = 1;
        } else if (oldRep == 1) {
          newRep = 2;
          newInterval = 6;
        } else {
          newRep = oldRep + 1;
          newInterval = math.max(1, (oldInterval * newEf).round());
        }
        newLapses = oldState.lapsesCount;
        newKnownStreak = oldState.knownStreak + 1;
        newDifficulty = (newRep >= 2 && newEf >= 2.00)
            ? FlashcardDifficultyStatus.known
            : FlashcardDifficultyStatus.learning;
      case FlashcardReviewRating.easy:
        if (oldRep == 0) {
          newRep = 1;
          newInterval = 4;
        } else if (oldRep == 1) {
          newRep = 2;
          newInterval = 8;
        } else {
          newRep = oldRep + 1;
          newInterval = math.max(1, (oldInterval * newEf * 1.3).round());
        }
        newLapses = oldState.lapsesCount;
        newKnownStreak = oldState.knownStreak + 1;
        newDifficulty = FlashcardDifficultyStatus.known;
    }

    final dueResolution = _computeCalendarDueUtc(
      reviewedAtUtc: utcNow,
      intervalDays: newInterval,
      ianaTimezone: ianaTimezone,
    );

    final explanation =
        'SM-2 ($algorithmVersion, q=$q ${rating.label}): '
        'rep $oldRep->$newRep, '
        'interval ${oldInterval}d->${newInterval}d, '
        'EF ${oldEf.toStringAsFixed(2)}->${newEf.toStringAsFixed(2)}, '
        'due ${dueResolution.localDateLabel} (${dueResolution.tzLabel})';

    final nextState = oldState.copyWith(
      repetitionCount: newRep,
      easeFactor: newEf,
      intervalDays: newInterval,
      dueAtUtc: dueResolution.dueAtUtc,
      lastReviewedAtUtc: utcNow,
      totalReviews: oldState.totalReviews + 1,
      lapsesCount: newLapses,
      knownStreak: newKnownStreak,
      difficultyStatus: newDifficulty,
    );

    final updatedCard = card.copyWith(
      srsState: nextState,
      lifecycle: card.lifecycle.touch(utcNow),
    );
    final reviewEvent = FlashcardReviewEvent(
      id: eventId,
      cardId: card.id,
      deckId: card.deckId,
      sessionId: sessionId,
      reviewedAtUtc: utcNow,
      rating: rating,
      previousIntervalDays: oldInterval,
      newIntervalDays: newInterval,
      previousEaseFactor: oldEf,
      newEaseFactor: newEf,
      responseMillis: responseMillis,
      algorithmVersion: algorithmVersion,
      algorithmExplanation: explanation,
      idempotencyKey: idempotencyKey,
    );

    return (updatedCard: updatedCard, reviewEvent: reviewEvent);
  }

  /// Computes deck-level progress safely without confusing time with mastery.
  DeckSrsSummary summarizeDeck({
    required String deckId,
    required List<Flashcard> cards,
    required DateTime nowUtc,
  }) {
    final utcNow = nowUtc.toUtc();
    var totalActive = 0;
    var dueNow = 0;
    var newCount = 0;
    var learning = 0;
    var known = 0;
    var difficult = 0;
    var missed = 0;
    var suspended = 0;
    var totalReviews = 0;
    var totalLapses = 0;

    for (final c in cards) {
      if (c.deckId != deckId) continue;
      if (c.lifecycle.deletedAtUtc != null ||
          c.lifecycle.archivedAtUtc != null) {
        continue;
      }
      totalActive++;
      totalReviews += c.srsState.totalReviews;
      totalLapses += c.srsState.lapsesCount;
      if (c.srsState.isSuspended) {
        suspended++;
      } else {
        if (c.srsState.isDueAt(utcNow)) dueNow++;
        switch (c.srsState.difficultyStatus) {
          case FlashcardDifficultyStatus.newCard:
            newCount++;
          case FlashcardDifficultyStatus.learning:
            learning++;
          case FlashcardDifficultyStatus.known:
            known++;
          case FlashcardDifficultyStatus.difficult:
            difficult++;
          case FlashcardDifficultyStatus.missed:
            missed++;
        }
      }
    }

    final passRate = totalReviews == 0
        ? null
        : ((totalReviews - totalLapses) / totalReviews) * 100.0;

    return DeckSrsSummary(
      deckId: deckId,
      totalActiveCount: totalActive,
      dueNowCount: dueNow,
      newCount: newCount,
      learningCount: learning,
      knownCount: known,
      difficultCount: difficult,
      missedCount: missed,
      suspendedCount: suspended,
      totalReviewsCount: totalReviews,
      totalLapsesCount: totalLapses,
      reviewPassRatePercent: passRate,
    );
  }

  /// Adds calendar days cleanly across DST and clock transitions.
  ({DateTime dueAtUtc, String localDateLabel, String tzLabel})
  _computeCalendarDueUtc({
    required DateTime reviewedAtUtc,
    required int intervalDays,
    String? ianaTimezone,
  }) {
    final safeTz = ianaTimezone?.trim();
    if (safeTz != null && safeTz.isNotEmpty) {
      try {
        final location = tz.getLocation(safeTz);
        final localNow = tz.TZDateTime.from(reviewedAtUtc, location);
        final dueLocal = tz.TZDateTime(
          location,
          localNow.year,
          localNow.month,
          localNow.day + intervalDays,
          localNow.hour,
          localNow.minute,
          localNow.second,
        );
        final dateStr =
            '${dueLocal.year.toString().padLeft(4, '0')}-'
            '${dueLocal.month.toString().padLeft(2, '0')}-'
            '${dueLocal.day.toString().padLeft(2, '0')}';
        return (
          dueAtUtc: dueLocal.toUtc(),
          localDateLabel: dateStr,
          tzLabel: safeTz,
        );
      } catch (_) {
        // Invalid/unloaded timezone database falls back deterministically to UTC.
      }
    }
    final dueUtc = DateTime.utc(
      reviewedAtUtc.year,
      reviewedAtUtc.month,
      reviewedAtUtc.day + intervalDays,
      reviewedAtUtc.hour,
      reviewedAtUtc.minute,
      reviewedAtUtc.second,
    );
    final dateStr =
        '${dueUtc.year.toString().padLeft(4, '0')}-'
        '${dueUtc.month.toString().padLeft(2, '0')}-'
        '${dueUtc.day.toString().padLeft(2, '0')}';
    return (dueAtUtc: dueUtc, localDateLabel: dateStr, tzLabel: 'UTC');
  }
}
