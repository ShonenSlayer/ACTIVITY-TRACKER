import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/validation/input_validators.dart';

enum FlashcardCardKind { basic, clozeHint, promptExercise }

enum FlashcardDifficultyStatus { newCard, learning, known, difficult, missed }

enum FlashcardReviewRating {
  again(1, 'Again'),
  hard(3, 'Hard'),
  good(4, 'Good'),
  easy(5, 'Easy');

  const FlashcardReviewRating(this.qualityScore, this.label);

  final int qualityScore;
  final String label;
}

/// Optional organizational deck grouping flashcards, optionally linked to a
/// course, module, lesson, or skill [LearningItem].
final class FlashcardDeck {
  FlashcardDeck({
    required this.id,
    required String title,
    required this.lifecycle,
    this.description = '',
    this.learningItemId,
    this.category = '',
    int targetRetentionPercent = 90,
    this.newCardsPerDayLimit,
  }) : title = InputValidators.requireNonEmpty(
         title,
         field: 'flashcardDeck.title',
       ),
       targetRetentionPercent = targetRetentionPercent.clamp(1, 100) {
    InputValidators.requireUuid(id, field: 'flashcardDeck.id');
    if (learningItemId != null) {
      InputValidators.requireUuid(
        learningItemId!,
        field: 'flashcardDeck.learningItemId',
      );
    }
    if (newCardsPerDayLimit != null && newCardsPerDayLimit! < 1) {
      throw const ValidationException(
        'newCardsPerDayLimit must be at least 1.',
        field: 'flashcardDeck.newCardsPerDayLimit',
      );
    }
  }

  final String id;
  final String title;
  final String description;
  final String? learningItemId;
  final String category;
  final int targetRetentionPercent;
  final int? newCardsPerDayLimit;
  final LifecycleMetadata lifecycle;

  FlashcardDeck copyWith({
    String? title,
    String? description,
    String? learningItemId,
    bool clearLearningItemId = false,
    String? category,
    int? targetRetentionPercent,
    int? newCardsPerDayLimit,
    bool clearNewCardsPerDayLimit = false,
    LifecycleMetadata? lifecycle,
  }) {
    return FlashcardDeck(
      id: id,
      title: title ?? this.title,
      description: description ?? this.description,
      learningItemId: clearLearningItemId
          ? null
          : (learningItemId ?? this.learningItemId),
      category: category ?? this.category,
      targetRetentionPercent:
          targetRetentionPercent ?? this.targetRetentionPercent,
      newCardsPerDayLimit: clearNewCardsPerDayLimit
          ? null
          : (newCardsPerDayLimit ?? this.newCardsPerDayLimit),
      lifecycle: lifecycle ?? this.lifecycle,
    );
  }
}

/// Deterministic SM-2 scheduling state separated cleanly from historical review events.
final class FlashcardSrsState {
  FlashcardSrsState({
    required this.dueAtUtc,
    int repetitionCount = 0,
    double easeFactor = 2.5,
    int intervalDays = 0,
    this.lastReviewedAtUtc,
    int totalReviews = 0,
    int lapsesCount = 0,
    int knownStreak = 0,
    this.difficultyStatus = FlashcardDifficultyStatus.newCard,
    this.isSuspended = false,
  }) : repetitionCount = repetitionCount < 0 ? 0 : repetitionCount,
       easeFactor = _sanitizeEase(easeFactor),
       intervalDays = intervalDays < 0 ? 0 : intervalDays,
       totalReviews = totalReviews < 0 ? 0 : totalReviews,
       lapsesCount = lapsesCount < 0 ? 0 : lapsesCount,
       knownStreak = knownStreak < 0 ? 0 : knownStreak;

  static double _sanitizeEase(double raw) {
    if (!raw.isFinite) return 2.5;
    return raw.clamp(1.30, 4.00);
  }

  final int repetitionCount;
  final double easeFactor;
  final int intervalDays;
  final DateTime dueAtUtc;
  final DateTime? lastReviewedAtUtc;
  final int totalReviews;
  final int lapsesCount;
  final int knownStreak;
  final FlashcardDifficultyStatus difficultyStatus;
  final bool isSuspended;

  bool isDueAt(DateTime nowUtc) =>
      !isSuspended && !dueAtUtc.isAfter(nowUtc.toUtc());

  bool isMissedOrDifficult() =>
      difficultyStatus == FlashcardDifficultyStatus.missed ||
      difficultyStatus == FlashcardDifficultyStatus.difficult ||
      lapsesCount > 0 && knownStreak == 0;

  FlashcardSrsState copyWith({
    int? repetitionCount,
    double? easeFactor,
    int? intervalDays,
    DateTime? dueAtUtc,
    DateTime? lastReviewedAtUtc,
    bool clearLastReviewedAtUtc = false,
    int? totalReviews,
    int? lapsesCount,
    int? knownStreak,
    FlashcardDifficultyStatus? difficultyStatus,
    bool? isSuspended,
  }) {
    return FlashcardSrsState(
      repetitionCount: repetitionCount ?? this.repetitionCount,
      easeFactor: easeFactor ?? this.easeFactor,
      intervalDays: intervalDays ?? this.intervalDays,
      dueAtUtc: dueAtUtc ?? this.dueAtUtc,
      lastReviewedAtUtc: clearLastReviewedAtUtc
          ? null
          : (lastReviewedAtUtc ?? this.lastReviewedAtUtc),
      totalReviews: totalReviews ?? this.totalReviews,
      lapsesCount: lapsesCount ?? this.lapsesCount,
      knownStreak: knownStreak ?? this.knownStreak,
      difficultyStatus: difficultyStatus ?? this.difficultyStatus,
      isSuspended: isSuspended ?? this.isSuspended,
    );
  }
}

/// Canonical spaced-repetition flashcard entity.
final class Flashcard {
  Flashcard({
    required this.id,
    required this.deckId,
    required String frontMarkdown,
    required String backMarkdown,
    required this.srsState,
    required this.lifecycle,
    this.learningItemId,
    this.hintText = '',
    List<String> tags = const <String>[],
    this.cardKind = FlashcardCardKind.basic,
  }) : frontMarkdown = InputValidators.requireNonEmpty(
         frontMarkdown,
         field: 'flashcard.frontMarkdown',
       ),
       backMarkdown = InputValidators.requireNonEmpty(
         backMarkdown,
         field: 'flashcard.backMarkdown',
       ),
       tags = List.unmodifiable(
         tags.map((t) => t.trim()).where((t) => t.isNotEmpty),
       ) {
    InputValidators.requireUuid(id, field: 'flashcard.id');
    InputValidators.requireUuid(deckId, field: 'flashcard.deckId');
    if (learningItemId != null) {
      InputValidators.requireUuid(
        learningItemId!,
        field: 'flashcard.learningItemId',
      );
    }
  }

  final String id;
  final String deckId;
  final String? learningItemId;
  final String frontMarkdown;
  final String backMarkdown;
  final String hintText;
  final List<String> tags;
  final FlashcardCardKind cardKind;
  final FlashcardSrsState srsState;
  final LifecycleMetadata lifecycle;

  Flashcard copyWith({
    String? deckId,
    String? learningItemId,
    bool clearLearningItemId = false,
    String? frontMarkdown,
    String? backMarkdown,
    String? hintText,
    List<String>? tags,
    FlashcardCardKind? cardKind,
    FlashcardSrsState? srsState,
    LifecycleMetadata? lifecycle,
  }) {
    return Flashcard(
      id: id,
      deckId: deckId ?? this.deckId,
      learningItemId: clearLearningItemId
          ? null
          : (learningItemId ?? this.learningItemId),
      frontMarkdown: frontMarkdown ?? this.frontMarkdown,
      backMarkdown: backMarkdown ?? this.backMarkdown,
      hintText: hintText ?? this.hintText,
      tags: tags ?? this.tags,
      cardKind: cardKind ?? this.cardKind,
      srsState: srsState ?? this.srsState,
      lifecycle: lifecycle ?? this.lifecycle,
    );
  }
}

/// Immutable, auditable review event recording exact SM-2 transition math.
final class FlashcardReviewEvent {
  FlashcardReviewEvent({
    required this.id,
    required this.cardId,
    required this.deckId,
    required this.reviewedAtUtc,
    required this.rating,
    required this.previousIntervalDays,
    required this.newIntervalDays,
    required this.previousEaseFactor,
    required this.newEaseFactor,
    required this.algorithmExplanation,
    this.sessionId,
    this.responseMillis,
    this.algorithmVersion = 'sm2-v1',
    this.idempotencyKey,
  }) : qualityScore = rating.qualityScore {
    InputValidators.requireUuid(id, field: 'flashcardReview.id');
    InputValidators.requireUuid(cardId, field: 'flashcardReview.cardId');
    InputValidators.requireUuid(deckId, field: 'flashcardReview.deckId');
    if (sessionId != null) {
      InputValidators.requireUuid(
        sessionId!,
        field: 'flashcardReview.sessionId',
      );
    }
    if (responseMillis != null && responseMillis! < 0) {
      throw const ValidationException(
        'responseMillis cannot be negative.',
        field: 'flashcardReview.responseMillis',
      );
    }
  }

  final String id;
  final String cardId;
  final String deckId;
  final String? sessionId;
  final DateTime reviewedAtUtc;
  final FlashcardReviewRating rating;
  final int qualityScore;
  final int previousIntervalDays;
  final int newIntervalDays;
  final double previousEaseFactor;
  final double newEaseFactor;
  final int? responseMillis;
  final String algorithmVersion;
  final String algorithmExplanation;
  final String? idempotencyKey;
}
