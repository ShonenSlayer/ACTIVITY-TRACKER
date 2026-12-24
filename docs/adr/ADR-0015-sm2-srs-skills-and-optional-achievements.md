# ADR-0015 — Deterministic SM-2 (`sm2-v1`) Flashcards, Evidence-Backed Skill Competencies, and Optional Positive Achievements

**Status:** Accepted (Phase 27 — Batch `B02`, 2026-12-24)  
**Supersedes / Finalizes:** Proposed `ADR-0015` in `UPDATED_PROJECT_DECISION_LEDGER.md`  
**Scope:** Requirements `REQ-LRN-05`, `REQ-LRN-06`, and `REQ-ACH-01`; Database Schema `v14`

---

## 1. Context

Batch `B02` required three learning and motivation subsystems integrated cleanly into the local-first `Activity & Learning Tracker` modular monolith without violating existing domain invariants:
1. Spaced-repetition flashcards (`REQ-LRN-05`) that remain 100% deterministic, inspectable, and free of black-box AI heuristics.
2. A structured Skills Competency Matrix (`REQ-LRN-06`) tied to explicit rubric criteria while preserving the strict rule that logged study time and flashcard review counts NEVER automatically prove subject mastery.
3. Optional, user-controllable Achievements (`REQ-ACH-01`) recognizing verifiable milestones without daily streak anxiety or missed-day penalties.

---

## 2. Decisions

1. **Transparent Deterministic SM-2 (`sm2-v1`):**
   - Quality ratings map explicitly as `Again = 1`, `Hard = 3`, `Good = 4`, `Easy = 5`.
   - Ease factor update follows canonical SM-2: `EF' = clamp(1.30, 4.00, EF + (0.1 - (5 - q) * (0.08 + (5 - q) * 0.02)))` rounded to 3 decimals.
   - Calendar due dates resolve across DST boundaries using IANA timezone calendars (`package:timezone`).
   - Every review writes an immutable `FlashcardReviewEvent` recording `algorithmVersion = 'sm2-v1'`, prior/next intervals, ease factor deltas, human-readable `algorithmExplanation`, and unique `idempotencyKey` protection against duplicate submission.

2. **Rubric-Backed Competency Separation:**
   - Added weighted `RubricCriterion` definitions (`skill_rubric_criteria`) and extended `learning_assessments` (`rubric_scores_json`, `awarded_skill_level`).
   - `SkillRubricEvaluator.deriveCurrentVerifiedLevel` computes verified competency (`unassessed` .. `mastered`) strictly from passed rubric/assessment records. Logging `1,000+` study minutes or `50+` flashcard reviews keeps a skill strictly `Unassessed` until an explicit assessment passes all criteria thresholds.
   - Historical assessments remain immutable append-only evidence records across reassessments.

3. **Non-Manipulative Optional Achievements:**
   - Defined 7 concrete verifiable milestones evaluated deterministically in `AchievementEvaluator` from passed assessments, flashcard reviews, learning sessions, completed milestones, completed tasks, notes/journals, and verified backups.
   - Zero daily streaks, countdown pressure, or negative penalties.
   - Disabling achievements (`achievement_preferences.achievements_enabled = false`) immediately hides dashboard achievement cards and halts new unlocks while preserving previously earned `achievement_unlock_events`.

4. **Schema `v14` & Cross-Module Integration:**
   - Added `flashcard_decks`, `flashcards`, `flashcard_review_events`, `skill_rubric_criteria`, `achievement_preferences`, and `achievement_unlock_events` (`66` relational Drift tables + `notes_fts`).
   - Integrated all 6 tables into `BackupBundleCodec` (`currentSupportedSchemaVersion = 14`), `DriftBackupRepository` (`achievement_unlock_events` keyed cleanly by `achievement_key` on merge restores), `GlobalSearchService`, and `AnalyticsEngine` (`LearningAnalyticsMetrics`).

---

## 3. Verification Summary

- Static analysis: `0` issues (`--fatal-infos --fatal-warnings`), formatting: `172` files (`0` changed).
- Automated suite: `105/105` passed (`b02_srs_skills_achievements_test.dart`, `b02_learning_pro_workflow_test.dart`, `v1 -> v14` & `v13 -> v14` migrations, encrypted DPAPI `.altbak.enc` round-trip, mastery-independence negative test, opt-out history preservation, and WCAG `2.0x` High Contrast checks).
- Independent reviews: `independent-reviewer` (`VERDICT: APPROVED`), `security-privacy-eng`, and `flutter_a11y_agent` findings resolved and re-verified.
