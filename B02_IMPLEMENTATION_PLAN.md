# Batch B02 Implementation Plan — Learning Center Pro (SRS Flashcards, Skills Matrix) & Positive Achievements

**Date:** 2026-12-23  
**Requirements Covered:** `REQ-LRN-05` (`NOT_IMPLEMENTED`), `REQ-LRN-06` (`PARTIALLY_IMPLEMENTED`), `REQ-ACH-01` (`NOT_IMPLEMENTED`)  
**Recommended Sequencing Gate:** Resolve Phase 26D `[HIGH]` snapshot findings (`SEC-B01-01` & `SEC-B01-02`) **before** starting `B02` feature commits so all encrypted workspaces stay protected during `v13 -> v14` migration tests and backups.  
**Design Non-Negotiables (from `MASTER_SPECIFICATION.md`):**
1. Study duration and card review count are **never** treated as proof of skill mastery (`masteryEvidenceCount` + explicit rubric/assessment criteria only).
2. SM-2 spaced repetition math must remain **100% deterministic, transparent, and user-inspectable** (show exact ease factor, interval, repetition count, and formula basis — never claim "AI scheduling").
3. Positive achievements must be **non-manipulative**: zero streak-shaming, zero loss-aversion penalties, zero dark-pattern popups, and a one-click **Disable Achievements** user preference that hides gamification chrome without deleting history.

---

## 1. Domain Model Architecture (`lib/domain/` — 100% Pure Dart)

### 1.1 Flashcards & Transparent SM-2 (`lib/domain/entities/flashcard.dart`, `lib/domain/services/spaced_repetition_engine.dart`)
- **`FlashcardDeck`:** `id` (UUID), `title`, `description`, `learningItemId?` (optional FK linking deck to a course, lesson, topic, skill, or standalone deck), `targetRetentionPercent` (optional display target, default `90`), `newCardsPerDayLimit` (optional calm pacing preference, nullable = unlimited), `lifecycle` (`LifecycleMetadata` — optimistic version, archive/trash/restore).
- **`Flashcard`:** `id`, `deckId` (FK), `learningItemId?` (optional card-level link to specific topic/lesson), `frontMarkdown`, `backMarkdown`, `hintText`, `tags` (`List<String>`), `cardKind` (`basic`, `clozeHint`, `promptExercise`), `srsState` (pure immutable value object):
  - `repetitionCount` (`int`, starts `0`)
  - `easeFactor` (`double`, starts `2.5`, hard floor `1.30`)
  - `intervalDays` (`int`, starts `0`)
  - `dueAtUtc` (`DateTime`)
  - `lastReviewedAtUtc?` (`DateTime?`)
  - `totalReviews`, `lapsesCount`, `knownStreak`, `difficultyStatus` (`newCard`, `learning`, `known`, `difficult` / `missed`)
  - `isSuspended` (`bool`), `lifecycle` (`LifecycleMetadata`).
- **`FlashcardReviewRating` (SM-2 Grade Mapping):**
  - Expose clear, plain-language 4-button UX mapped onto classic SM-2 quality scores `q ∈ {1, 3, 4, 5}`:
    - `Again` (`q = 1`, lapsed/missed — resets `repetitionCount = 0`, `intervalDays = 1`, decreases ease `EF'`, flags as `missed`/`difficult`).
    - `Hard` (`q = 3` — passes repetition with constrained interval growth and mild ease adjustment `-0.14`, keeps card visible if EF <= 1.7 as `difficult`).
    - `Good` (`q = 4` — standard SM-2 progression: rep `0 -> 1` = `1d`, rep `1 -> 2` = `6d`, rep `n >= 2` = `round(prev * EF)`, `EF' ≈ EF + 0.0` wait: classic SM-2 `EF' = max(1.3, EF + (0.1 - (5 - q) * (0.08 + (5 - q) * 0.02)))`!).
    - `Easy` (`q = 5` — `EF' = max(1.3, EF + 0.10)`, optional `1.3x` easy multiplier clearly shown in breakdown).
- **`FlashcardReviewEvent` (Immutable Audit History):**
  - `id`, `cardId`, `deckId`, `sessionId?` (optional link to active `LearningSession(isRevision: true)`), `reviewedAtUtc`, `rating`, `qualityScore`, `previousIntervalDays`, `newIntervalDays`, `previousEaseFactor`, `newEaseFactor`, `responseMillis?`, `algorithmExplanation` (exact human-readable calculation string, e.g. `"SM-2 (q=4 Good): interval 6d -> 15d, EF 2.50 -> 2.50"`).
- **`SpacedRepetitionEngine` Pure-Dart Service:**
  - Stateless deterministic `scheduleNextReview(Flashcard card, FlashcardReviewRating rating, DateTime nowUtc, {String? ianaTimezone})`: computes next `srsState` + `FlashcardReviewEvent` + exact formula explanation (`dueAtUtc` normalized cleanly without DST drift via `LocalDate` / IANA TZ helpers already in `lib/core/time/local_date.dart`).
  - Does **NOT** increment `LearningItem.masteryEvidenceCount` automatically from flashcards alone unless the user runs a formal `LearningAssessmentRecord` / rubric evaluation (preserving `REQ-LRN-03`).

### 1.2 Skills Competency Matrix & Rubric Assessments (`lib/domain/entities/learning.dart` + `skill_competency.dart`)
- **`SkillCompetencyLevel` enum:** `unassessed(0)`, `novice(1)`, `developing(2)`, `proficient(3)`, `advanced(4)`, `mastered(5)`.
- **`SkillCompetencyProfile`:** Attached to `LearningItem(kind: LearningItemKind.skill)` (or any item tracking a competency), storing `itemId`, `targetLevel`, `currentVerifiedLevel`, `verificationBasis` (`"Computed from passed rubric assessments only — excludes raw study hours"`), `lastAssessedAtUtc?`, `updatedAtUtc`.
- **`RubricCriterion` & `RubricAssessmentScore`:**
  - `RubricCriterion`: `id`, `learningItemId`, `title`, `description`, `weight` (default `1`), `passingThresholdPercent` (`>= 0..100`), `sortOrder`.
  - Extend `LearningAssessmentRecord` (backward-compatible optional fields) with `rubricScoresJson` / typed list of criterion outcomes + `verifiedSkillLevelAwarded?` so rubric-scored assessments compute transparent weighted percentages, explain *why* a level was earned, and update `masteryEvidenceCount` & `SkillCompetencyProfile.currentVerifiedLevel` inside a single DB transaction.

### 1.3 Positive Non-Manipulative Achievements (`lib/domain/entities/achievement.dart`)
- **`AchievementDefinition` (Static Built-in Verified Catalog):**
  - Evidence-backed positive milestones across verifiable user data (examples — NO daily streak pressure, NO missed-day loss):
    - `first_verified_skill` (`"Verified Skill Milestone"`: pass 1 rubric/assessment record)
    - `deep_learning_explorer` (`"Learning Explorer"`: log 5 completed study/revision sessions across distinct items)
    - `srs_steady_reviewer` (`"Spaced Recall Builder"`: complete 25 spaced repetition card reviews across at least 3 sessions)
    - `goal_milestone_shipper` (`"Milestone Reacher"`: complete 3 goal milestones)
    - `project_finisher` (`"Builder & Finisher"`: complete 5 tasks with recorded effort or history)
    - `reflective_journaler` (`"Reflective Writer"`: write 5 journal entries or structured notes)
    - `backup_steward` (`"Data Guardian"`: create and verify 1 full `.altbak` / `.altbak.enc` backup)
- **`AchievementUnlockEvent` & `AchievementPreferences`:**
  - `achievementsEnabled` (`bool`, default `true`, persisted cleanly in DB — toggling `false` hides banners/badges/awards UI cleanly without wiping earned unlock records!).
  - `AchievementUnlockEvent`: `id`, `achievementKey`, `unlockedAtUtc`, `evidenceSummary` (exact verifiable proof string, e.g., `"Based on 3 verified passed assessments"`), `acknowledgedAtUtc?`.

---

## 2. Database Schema `v14` & Migration Strategy (`app_database.dart`)

Add **6 normalized Drift tables** bumping `schemaVersion` from `13` to `14` (`66` relational tables + `notes_fts`), following `alt-drift-migration-safe`:
1. `flashcard_decks` (PK `id`, nullable FK `learning_item_id -> learning_items.id ON DELETE SET NULL`, lifecycle columns, `version`)
2. `flashcards` (PK `id`, FK `deck_id -> flashcard_decks.id ON DELETE CASCADE`, nullable FK `learning_item_id -> learning_items.id ON DELETE SET NULL`, SRS fields `repetition_count`, `ease_factor`, `interval_days`, `due_at_utc_ms`, `last_reviewed_at_utc_ms`, `total_reviews`, `lapses_count`, `known_streak`, `difficulty_status`, `is_suspended`, lifecycle + `version`)
3. `flashcard_review_events` (PK `id`, FK `card_id -> flashcards.id ON DELETE CASCADE`, FK `deck_id -> flashcard_decks.id ON DELETE CASCADE`, nullable FK `session_id -> learning_sessions.id ON DELETE SET NULL`, `reviewed_at_utc_ms`, `rating`, `quality_score`, `previous_interval_days`, `new_interval_days`, `previous_ease_factor`, `new_ease_factor`, `algorithm_explanation`)
4. `skill_rubric_criteria` (PK `id`, FK `learning_item_id -> learning_items.id ON DELETE CASCADE`, `title`, `description`, `weight`, `passing_threshold_percent`, `target_level`, `sort_order`, `created_at_utc_ms`, `updated_at_utc_ms`)
5. `achievement_preferences` (PK `id`, `achievements_enabled` `bool default true`, `show_celebration_banners` `bool default true`, `updated_at_utc_ms`)
6. `achievement_unlock_events` (PK `id`, `achievement_key` `UNIQUE`, `unlocked_at_utc_ms`, `evidence_summary`, `acknowledged_at_utc_ms`)
- Plus optional columns on `learning_assessments`: `rubric_scores_json TEXT NOT NULL DEFAULT '[]'` and `awarded_skill_level TEXT NULL`.
- **Indexes:** `(deck_id, due_at_utc_ms)`, `(deck_id, difficulty_status)`, `(card_id, reviewed_at_utc_ms)`, `(learning_item_id, sort_order)`.
- **Idempotent `from < 14` Migration:** Use `_tableExists` / `_addColumnIfMissing` guards cleanly, regenerate `app_database.g.dart` via `dart run build_runner build --delete-conflicting-outputs`, and add `v1 -> v14` & `v13 -> v14` migration tests to `release_readiness_test.dart` and `b02_*` tests.

---

## 3. Repositories, Application Services, Analytics & Backup Integration

- **Repositories:** Extend `LearningRepository` / `DriftLearningRepository` (or extract cohesive `DriftFlashcardRepository` + `DriftAchievementRepository` keeping file sizes `< 600` lines!) with transaction-wrapped saves + `DriftRepositoryHelpers.appendChangeJournal`.
- **Application Services (`lib/application/services/`):**
  - `FlashcardSrsService`: Create/edit decks & cards, bulk-link cards to lessons, launch offline review queue (`Due`, `Missed / Difficult`, `Known`, `All Active`), record review + optional linked `LearningSession(isRevision: true)`, compute deck retention metrics (`knownCount`, `missedCount`, `difficultCount`, `dueNowCount`).
  - `SkillCompetencyService`: Evaluate rubric scores -> derive verified `SkillCompetencyLevel` -> record `LearningAssessmentRecord` & update `masteryEvidenceCount` atomically.
  - `AchievementEvaluationService`: Deterministic evaluation triggered lazily after verified assessment/milestone/backup/review saves (only when `achievementsEnabled == true`); emits non-intrusive inline unlock notice (`"Unlocked: ..."`). Never awards points for empty timer runs.
- **Analytics (`analytics_engine.dart` & `analytics_screen.dart`):** Add `LearningSrsMetrics` (due cards count, total reviews, known/missed/difficult distribution, rubric-verified skill levels) and wire existing `AchievementUnlockEvent` count honestly alongside `targetAchievementsCount`.
- **Backup & Restore (`backup_bundle_codec.dart` & `drift_backup_repository.dart`):**
  - Register `flashcard_decks`, `flashcards`, `flashcard_review_events`, `skill_rubric_criteria` under `BackupModuleCategory.learning`; `achievement_preferences` under `BackupModuleCategory.preferences`; `achievement_unlock_events` under `BackupModuleCategory.auditHistory` or `learning` (in topological FK order after `learning_items` & `learning_sessions`).
- **Global Search & Reminders (`global_search_service.dart`, `notification_policy_engine.dart`):**
  - Index active `FlashcardDeck` titles in Universal Search and support optional opt-in `"Due flashcards review"` reminder trigger respecting quiet hours & notification preferences (never mandatory).

---

## 4. UI / UX & Accessibility Design (`lib/features/learning/`, `lib/features/settings/`, `lib/features/dashboard/`)

- **Learning Center Sub-Views (Modular widgets — avoid bloating `learning_screen.dart`):**
  1. `Learning Items & Paths` (existing view preserved cleanly)
  2. `Flashcards & SRS` (`lib/features/learning/flashcards_view.dart`):
     - Deck list showing `Due Now`, `Missed`, `Difficult`, `Known`, and linked Learning Item chips.
     - Accessible Review Player (`Show Answer` / `Rate Again / Hard / Good / Easy` with keyboard shortcuts `Space` reveal, `1`/`2`/`3`/`4` rate, explicit live-region announcement of next due interval & SM-2 formula drawer `"Why 6 days?"` — never black-box!).
     - Filter chips: `All`, `Due`, `Missed`, `Difficult`, `Known`, `Suspended`.
  3. `Skills Competency Matrix` (`lib/features/learning/skills_matrix_view.dart`):
     - Structured grid/cards for skill items showing verified rubric level vs target level, rubric checklist, study hours shown separately (`"Study time logged != proof of mastery"` banner retained), and `"Run Rubric Assessment"` action.
- **Achievements (`lib/features/dashboard/` & `lib/features/settings/settings_shell_screen.dart`):**
  - Settings toggle: `"Enable Positive Achievements (Non-Manipulative Milestones)"` + celebration banner toggle.
  - Optional calm `Achievements` section/drawer showing earned & in-progress verifiable milestones when enabled; completely hidden when toggled off (with existing earned history preserved safely on disk).
- **Accessibility (WCAG 2.2 AA Focus):**
  - Every `48x48` minimum tap target, semantic heading levels (`headingLevel: 2`), `InputDecoration.errorText` form validation, high-contrast badge contrast, `2.0x` text scaling overflow safety, and keyboard shortcut parity in `Flashcards` review mode verified via `flutter_a11y_agent` + `meetsGuideline`.

---

## 5. Verification & Independent Review Plan for B02

1. **Unit Tests (`test/unit/b02_srs_skills_achievements_test.dart`):**
   - SM-2 math exact vectors (`q=1` reset, `q=3` hard, `q=4` `1d -> 6d -> round(6*EF)`, `q=5` easy, `EF >= 1.30` floor, DST boundary `LocalDate` scheduling, `algorithmExplanation` non-empty transparency).
   - Mastery independence negative test: 1,000 SRS reviews or study hours keep `SkillCompetencyLevel == unassessed` until rubric assessment passes.
   - Achievements opt-out test: disabling `achievementsEnabled` blocks new notifications/UI cards while preserving earned records; verifiable evidence assertions (zero streak-punishment mechanics).
   - Full backup/restore (`alt-backup/v1` & `.altbak.enc`) round-trip covering all 6 new `v14` tables + schema `v1 -> v14` & `v13 -> v14` upgrades.
2. **Widget & Accessibility Tests (`test/widget/b02_learning_pro_workflow_test.dart`):**
   - Create linked deck & cards -> review due card -> verify missed/known/difficult filters & review history -> verify SM-2 formula disclosure -> run rubric assessment -> toggle Achievements off/on -> verify `meetsGuideline` (`textContrastGuideline`, `androidTapTargetGuideline`, `iOSTapTargetGuideline`, `labeledTapTargetGuideline`) at `2.0x` text scale & High Contrast.
3. **Full Release Gate & Independent Audits:**
   - `dart format --output=none --set-exit-if-changed lib test`, `flutter analyze --fatal-infos --fatal-warnings lib test`, full `flutter test --no-pub -r compact`, Web & Windows builds, headless Chrome live flow, Windows launch smoke, `flutter_a11y_agent` audit, and `independent-reviewer` `VERDICT: APPROVED`.
