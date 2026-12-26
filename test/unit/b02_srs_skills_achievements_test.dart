@TestOn('vm')
library;

import 'dart:io';

import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/application/services/flashcard_srs_service.dart';
import 'package:activity_learning_tracker/application/services/global_search_service.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/flashcard.dart';
import 'package:activity_learning_tracker/domain/entities/learning.dart';
import 'package:activity_learning_tracker/domain/entities/project_task.dart';
import 'package:activity_learning_tracker/domain/entities/skill_competency.dart';
import 'package:activity_learning_tracker/domain/services/analytics_engine.dart';
import 'package:activity_learning_tracker/domain/services/backup_bundle_codec.dart';
import 'package:activity_learning_tracker/domain/services/spaced_repetition_engine.dart';
import 'package:activity_learning_tracker/infrastructure/attachments/attachment_storage_native.dart';
import 'package:activity_learning_tracker/infrastructure/backup/backup_file_native.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/database/connection/db_connection_native.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_goal_project_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_learning_repository.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;
import 'package:timezone/data/latest.dart' as tz_data;

void main() {
  tz_data.initializeTimeZones();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  const ids = UuidV4Generator();

  group('B02.1 Flashcards & Deterministic SM-2 (REQ-LRN-05)', () {
    test('SM-2 algorithm schedules Again/Hard/Good/Easy deterministically, enforces EF floor 1.30, and tracks DST due dates', () {
      const engine = SpacedRepetitionEngine();
      final baseTime = DateTime.utc(
        2026,
        3,
        7,
        15,
        0,
      ); // Day before US DST jump
      final deckId = ids.nextId();
      var card = Flashcard(
        id: ids.nextId(),
        deckId: deckId,
        frontMarkdown: 'What is Dijkstra relaxation?',
        backMarkdown: 'if (dist[u] + w < dist[v]) dist[v] = dist[u] + w;',
        srsState: FlashcardSrsState(dueAtUtc: baseTime),
        lifecycle: LifecycleMetadata.created(baseTime),
      );

      // Review 1: Good (q=4) -> rep 1, interval 1 day
      final r1 = engine.scheduleNextReview(
        card: card,
        rating: FlashcardReviewRating.good,
        nowUtc: baseTime,
        eventId: ids.nextId(),
        ianaTimezone: 'America/New_York',
      );
      expect(r1.updatedCard.srsState.repetitionCount, 1);
      expect(r1.updatedCard.srsState.intervalDays, 1);
      expect(
        r1.updatedCard.srsState.difficultyStatus,
        FlashcardDifficultyStatus.learning,
      );
      expect(r1.reviewEvent.algorithmVersion, 'sm2-v1');
      expect(r1.reviewEvent.algorithmExplanation, contains('interval 0d->1d'));
      expect(
        r1.reviewEvent.algorithmExplanation,
        contains('due 2026-03-08 (America/New_York)'),
      );
      card = r1.updatedCard;

      // Review 2: Good -> rep 2, interval 6 days
      final t2 = baseTime.add(const Duration(days: 1));
      final r2 = engine.scheduleNextReview(
        card: card,
        rating: FlashcardReviewRating.good,
        nowUtc: t2,
        eventId: ids.nextId(),
        ianaTimezone: 'America/New_York',
      );
      expect(r2.updatedCard.srsState.repetitionCount, 2);
      expect(r2.updatedCard.srsState.intervalDays, 6);
      expect(
        r2.updatedCard.srsState.difficultyStatus,
        FlashcardDifficultyStatus.known,
      );
      card = r2.updatedCard;

      // Review 3: Easy -> interval * EF * 1.3 (>= 6d), repetitions 3
      final t3 = t2.add(const Duration(days: 6));
      final r3 = engine.scheduleNextReview(
        card: card,
        rating: FlashcardReviewRating.easy,
        nowUtc: t3,
        eventId: ids.nextId(),
      );
      expect(r3.updatedCard.srsState.repetitionCount, 3);
      expect(r3.updatedCard.srsState.intervalDays, greaterThan(6));
      expect(
        r3.updatedCard.srsState.easeFactor,
        greaterThan(card.srsState.easeFactor),
      );
      card = r3.updatedCard;

      // Repeated Again (q=1) drops EF down to floor 1.30 (never below 1.30) and marks missed
      var currentTime = t3.add(const Duration(days: 1));
      for (var i = 0; i < 6; i++) {
        final lapse = engine.scheduleNextReview(
          card: card,
          rating: FlashcardReviewRating.again,
          nowUtc: currentTime,
          eventId: ids.nextId(),
        );
        card = lapse.updatedCard;
        currentTime = currentTime.add(const Duration(hours: 2));
      }
      expect(card.srsState.easeFactor, closeTo(1.30, 0.0001));
      expect(card.srsState.repetitionCount, 0);
      expect(card.srsState.intervalDays, 1);
      expect(card.srsState.lapsesCount, 6);
      expect(card.srsState.difficultyStatus, FlashcardDifficultyStatus.missed);

      // Hard (q=3) preserves/increments interval calmly without collapsing to 0
      final hardRes = engine.scheduleNextReview(
        card: card,
        rating: FlashcardReviewRating.hard,
        nowUtc: currentTime,
        eventId: ids.nextId(),
      );
      expect(hardRes.updatedCard.srsState.repetitionCount, 1);
      expect(hardRes.updatedCard.srsState.intervalDays, 1);
    });

    test('FlashcardSrsService persists idempotent reviews, queue filters, sanitized corrupt SRS state, and OWASP formula-safe CSV round-trip', () async {
      final db = db_schema.AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final srs = createFlashcardSrsService(db);
      final now = DateTime.utc(2026, 6, 1, 9, 0);

      final deck = await srs.createDeck(
        title: 'Distributed Systems Deck',
        category: 'CS',
        nowUtc: now,
      );
      final c1 = await srs.createCard(
        deckId: deck.id,
        frontMarkdown: '=HYPERLINK("https://evil.invalid","Click") Raft Term',
        backMarkdown: '+Leader election epoch',
        hintText: '@monotonic',
        tags: ['raft', 'consensus'],
        nowUtc: now,
      );
      final c2 = await srs.createCard(
        deckId: deck.id,
        frontMarkdown: 'Linearizability vs Sequential Consistency',
        backMarkdown: 'Real-time ordering constraint',
        nowUtc: now,
      );

      // Duplicate submission with identical idempotency key does NOT apply review twice
      final rev1 = await srs.submitReview(
        cardId: c1.id,
        rating: FlashcardReviewRating.good,
        nowUtc: now,
        idempotencyKey: 'review-op-1',
      );
      final rev1Dup = await srs.submitReview(
        cardId: c1.id,
        rating: FlashcardReviewRating.good,
        nowUtc: now.add(const Duration(seconds: 2)),
        idempotencyKey: 'review-op-1',
      );
      expect(rev1Dup.reviewEvent.id, rev1.reviewEvent.id);
      final fetchedC1 = await srs.flashcards.findCardById(c1.id);
      expect(fetchedC1!.srsState.totalReviews, 1);

      // Missed / Again on c2
      await srs.submitReview(
        cardId: c2.id,
        rating: FlashcardReviewRating.again,
        nowUtc: now,
      );
      final missed = await srs.filterCards(
        deckId: deck.id,
        filter: FlashcardQueueFilter.missed,
        nowUtc: now.add(const Duration(days: 2)),
      );
      expect(missed.map((c) => c.id), [c2.id]);

      // Formula-safe CSV export & import deduplication
      final csv = await srs.exportDeckCsv(deck.id);
      expect(csv, contains("'=HYPERLINK"));
      expect(csv, contains("'+Leader election epoch"));
      expect(csv, contains("'@monotonic"));

      final imported = await srs.importDeckCsv(
        deckId: deck.id,
        csvText: 'front,back,hint,tags\n"CAP Theorem","Partition forces C vs A choice","Brewer","distributed;cap"\n"Linearizability vs Sequential Consistency","dup","skip",""',
        nowUtc: now,
      );
      expect(imported, 1);

      // Corrupted database SRS state is safely clamped upon load without crashing
      await db.customStatement(
        'UPDATE flashcards SET ease_factor = 0.2, interval_days = -5, difficulty_status = ? WHERE id = ?;',
        ['corrupt_status', c2.id],
      );
      final sanitized = await srs.flashcards.findCardById(c2.id);
      expect(sanitized!.srsState.easeFactor, 1.30);
      expect(sanitized.srsState.intervalDays, 0);
      expect(
        sanitized.srsState.difficultyStatus,
        FlashcardDifficultyStatus.newCard,
      );
    });
  });

  group('B02.2 Skills Competency & Evidence Rubrics (REQ-LRN-06)', () {
    test('Logged study time and flashcard reviews NEVER promote competency without verified rubric assessments; preserves immutable history', () async {
      final db = db_schema.AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final learningRepo = DriftLearningRepository(db, ids);
      final skillSvc = createSkillCompetencyService(db);
      final srsSvc = createFlashcardSrsService(db);
      final t0 = DateTime.utc(2026, 6, 2, 10, 0);

      final skillItem = LearningItem(
        id: ids.nextId(),
        title: 'Systems Concurrency Mastery',
        kind: LearningItemKind.skill,
        lifecycle: LifecycleMetadata.created(t0),
      );
      await learningRepo.saveLearningItem(skillItem);

      // Log 1,000 minutes of study + flashcard reviews
      await learningRepo.recordLearningSession(
        LearningSession(
          id: ids.nextId(),
          learningItemId: skillItem.id,
          startedAtUtc: t0,
          endedAtUtc: t0.add(const Duration(minutes: 1000)),
          status: LearningSessionStatus.completed,
          accumulatedSeconds: 1000 * 60,
        ),
      );
      final deck = await srsSvc.createDeck(
        title: 'Concurrency Recall',
        learningItemId: skillItem.id,
        nowUtc: t0,
      );
      final card = await srsSvc.createCard(
        deckId: deck.id,
        frontMarkdown: 'Memory barrier purpose?',
        backMarkdown: 'Enforce happens-before visibility',
        nowUtc: t0,
      );
      await srsSvc.submitReview(
        cardId: card.id,
        rating: FlashcardReviewRating.easy,
        nowUtc: t0,
      );

      // CRITICAL NEGATIVE INVARIANT: 1,000 study minutes & card reviews still -> Unassessed
      final profileBeforeAssess = (await skillSvc.buildCompetencyMatrix())
          .singleWhere((p) => p.learningItemId == skillItem.id);
      expect(profileBeforeAssess.totalStudySeconds, 1000 * 60);
      expect(
        profileBeforeAssess.currentVerifiedLevel,
        SkillCompetencyLevel.unassessed,
      );

      // Add explicit weighted rubric criteria
      final cLock = await skillSvc.addRubricCriterion(
        learningItemId: skillItem.id,
        title: 'Deadlock-free mutex ordering',
        weight: 2,
        passingThresholdPercent: 75,
        targetLevel: SkillCompetencyLevel.advanced,
        nowUtc: t0,
      );
      final cBench = await skillSvc.addRubricCriterion(
        learningItemId: skillItem.id,
        title: 'Lock-free ring benchmark',
        weight: 1,
        passingThresholdPercent: 70,
        targetLevel: SkillCompetencyLevel.advanced,
        nowUtc: t0,
      );

      // Assessment 1 fails one threshold -> remains Unassessed
      await skillSvc.evaluateAndRecordRubricAssessment(
        learningItemId: skillItem.id,
        title: 'Attempt 1',
        scoreByCriterionId: {cLock.id: 90, cBench.id: 60},
        nowUtc: t0.add(const Duration(days: 1)),
      );
      final afterFail = (await skillSvc.buildCompetencyMatrix()).singleWhere(
        (p) => p.learningItemId == skillItem.id,
      );
      expect(afterFail.currentVerifiedLevel, SkillCompetencyLevel.unassessed);

      // Assessment 2 passes both thresholds at 92% weighted -> Advanced, Attempt 1 history preserved
      await skillSvc.evaluateAndRecordRubricAssessment(
        learningItemId: skillItem.id,
        title: 'Attempt 2 Verified',
        scoreByCriterionId: {cLock.id: 95, cBench.id: 86},
        evidenceByCriterionId: {
          cLock.id: 'loom-audit-pass.md',
          cBench.id: 'bench-12ns.csv',
        },
        nowUtc: t0.add(const Duration(days: 2)),
      );
      final afterPass = (await skillSvc.buildCompetencyMatrix()).singleWhere(
        (p) => p.learningItemId == skillItem.id,
      );
      expect(afterPass.currentVerifiedLevel, SkillCompetencyLevel.advanced);
      expect(afterPass.assessmentCount, 2);
      expect(afterPass.passedAssessmentCount, 1);
    });
  });

  group('B02.3 Optional Achievements, Search, Analytics, Migration & Encrypted Backup (REQ-ACH-01)', () {
    test('Achievements unlock from real evidence without streaks/penalties, preserve history on opt-out, and populate GlobalSearch + Analytics', () async {
      final db = db_schema.AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final learningRepo = DriftLearningRepository(db, ids);
      final skillSvc = createSkillCompetencyService(db);
      final srsSvc = createFlashcardSrsService(db);
      final achSvc = createAchievementService(db);
      final now = DateTime.utc(2026, 6, 3, 12, 0);

      final item = LearningItem(
        id: ids.nextId(),
        title: 'Compiler Design Mastery',
        kind: LearningItemKind.skill,
        lifecycle: LifecycleMetadata.created(now),
      );
      await learningRepo.saveLearningItem(item);
      final crit = await skillSvc.addRubricCriterion(
        learningItemId: item.id,
        title: 'SSA Dominance Frontier',
        weight: 1,
        passingThresholdPercent: 75,
        targetLevel: SkillCompetencyLevel.proficient,
        nowUtc: now,
      );
      await skillSvc.evaluateAndRecordRubricAssessment(
        learningItemId: item.id,
        title: 'Compiler Lab',
        scoreByCriterionId: {crit.id: 88},
        nowUtc: now,
      );

      final deck = await srsSvc.createDeck(
        title: 'LLVM IR Idioms',
        learningItemId: item.id,
        nowUtc: now,
      );
      final card = await srsSvc.createCard(
        deckId: deck.id,
        frontMarkdown: 'What is a phi node?',
        backMarkdown: 'Selects value based on predecessor basic block',
        nowUtc: now,
      );
      await srsSvc.submitReview(
        cardId: card.id,
        rating: FlashcardReviewRating.good,
        nowUtc: now,
      );

      // Evaluate achievements -> should unlock first_verified_skill
      final snap1 = await achSvc.evaluateAndSync(nowUtc: now);
      expect(
        snap1.allUnlockEvents.map((e) => e.achievementKey),
        contains('first_verified_skill'),
      );

      // Global search hits flashcard deck & card text cleanly
      final searchSvc = createGlobalSearchService(db);
      final hits = await searchSvc.search(
        const GlobalSearchCriteria(query: 'phi node'),
      );
      expect(hits.items.map((h) => h.title), contains('LLVM IR Idioms'));

      // Analytics summary includes live B02 counts
      final analyticsSvc = createAnalyticsService(db);
      final snapshot = await analyticsSvc.computeReport(
        filter: const AnalyticsFilter(),
        today: const LocalDate(2026, 6, 3),
        nowUtc: now,
      );
      expect(snapshot.learning.srsTotalReviewsCount, 1);
      expect(snapshot.learning.verifiedSkillsCount, 1);
      expect(snapshot.learning.achievementsUnlockedCount, 1);

      // Disable achievements: stops new unlocks (e.g. completing 5 tasks) while preserving existing unlock event!
      await achSvc.setEnabled(enabled: false, nowUtc: now);
      final planning = DriftGoalProjectRepository(db, ids);
      for (var i = 0; i < 5; i++) {
        await planning.saveTask(
          TaskItem(
            id: ids.nextId(),
            title: 'Finish milestone task $i',
            status: TaskStatus.completed,
            priority: TaskPriority.medium,
            completedAtUtc: now,
            lifecycle: LifecycleMetadata.created(now),
          ),
        );
      }
      final snapDisabled = await achSvc.evaluateAndSync(
        nowUtc: now.add(const Duration(minutes: 5)),
      );
      expect(snapDisabled.preferences.achievementsEnabled, isFalse);
      expect(snapDisabled.newlyUnlocked, isEmpty);
      expect(
        snapDisabled.allUnlockEvents.map((e) => e.achievementKey),
        equals(['first_verified_skill']),
      );

      // Re-enable -> unlocks pending project_finisher while keeping older unlock
      await achSvc.setEnabled(
        enabled: true,
        nowUtc: now.add(const Duration(minutes: 6)),
      );
      final snapReEnabled = await achSvc.evaluateAndSync(
        nowUtc: now.add(const Duration(minutes: 7)),
      );
      expect(
        snapReEnabled.allUnlockEvents.map((e) => e.achievementKey),
        containsAll(['first_verified_skill', 'project_finisher']),
      );
    });

    test('v13 -> v14 schema migration preserves legacy learning assessments and builds B02 tables & indexes cleanly', () async {
      final tempDir = Directory.systemTemp.createTempSync('alt_mig_v14_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          try {
            tempDir.deleteSync(recursive: true);
          } catch (_) {}
        }
      });

      final dbFile = File(p.join(tempDir.path, 'legacy_v13.sqlite'));
      final rawDb = raw_sqlite.sqlite3.open(dbFile.path);
      rawDb.execute('''
          CREATE TABLE learning_items (
            id TEXT NOT NULL PRIMARY KEY,
            space_id TEXT,
            parent_item_id TEXT,
            kind TEXT NOT NULL,
            custom_kind_label TEXT,
            title TEXT NOT NULL,
            description TEXT NOT NULL DEFAULT '',
            notes TEXT NOT NULL DEFAULT '',
            status TEXT NOT NULL DEFAULT 'notStarted',
            is_standalone INTEGER NOT NULL DEFAULT 1,
            learning_path_mode TEXT,
            priority_order INTEGER NOT NULL DEFAULT 0,
            estimated_minutes INTEGER,
            total_study_seconds INTEGER NOT NULL DEFAULT 0,
            current_mastery_level TEXT NOT NULL DEFAULT 'none',
            started_at_utc_ms INTEGER,
            completed_at_utc_ms INTEGER,
            version INTEGER NOT NULL DEFAULT 1,
            created_at_utc_ms INTEGER NOT NULL,
            updated_at_utc_ms INTEGER NOT NULL,
            archived_at_utc_ms INTEGER,
            deleted_at_utc_ms INTEGER
          );
          CREATE TABLE learning_assessments (
            id TEXT NOT NULL PRIMARY KEY,
            learning_item_id TEXT NOT NULL REFERENCES learning_items(id) ON DELETE CASCADE,
            title TEXT NOT NULL,
            score_percent REAL,
            passed INTEGER NOT NULL,
            evidence_notes TEXT NOT NULL DEFAULT '',
            assessed_at_utc_ms INTEGER NOT NULL
          );
          INSERT INTO learning_items(id, kind, title, created_at_utc_ms, updated_at_utc_ms)
          VALUES ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'skill', 'Legacy Skill', 1000, 1000);
          INSERT INTO learning_assessments(id, learning_item_id, title, score_percent, passed, assessed_at_utc_ms)
          VALUES ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'aaaaaaaa-aaaa-4aaa-8bbb-bbbbbbbbbbbb', 'Legacy Pass', 85.0, 1, 2000);
          PRAGMA user_version = 13;
        ''');
      rawDb.close();

      // Fix FK in legacy row carefully before migration or test FK clean
      final fixRaw = raw_sqlite.sqlite3.open(dbFile.path);
      fixRaw.execute(
        "UPDATE learning_assessments SET learning_item_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';",
      );
      fixRaw.close();

      final migrated = db_schema.AppDatabase(NativeDatabase(dbFile));
      addTearDown(migrated.close);

      expect(migrated.schemaVersion, greaterThanOrEqualTo(15));
      final tables = await migrated
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type='table' AND name IN "
            "('flashcard_decks', 'flashcards', 'flashcard_review_events', 'skill_rubric_criteria', 'achievement_preferences', 'achievement_unlock_events');",
          )
          .get();
      expect(tables.length, 6);

      final integrity = await migrated
          .customSelect('PRAGMA integrity_check;')
          .getSingle();
      expect(integrity.data.values.first, 'ok');
      final fkCheck = await migrated
          .customSelect('PRAGMA foreign_key_check;')
          .get();
      expect(fkCheck, isEmpty);

      // Existing assessment readable cleanly via LearningRepository
      final assessments = await DriftLearningRepository(
        migrated,
        ids,
      ).listAllLearningAssessments();
      expect(assessments.single.title, 'Legacy Pass');
      expect(assessments.single.rubricScores, isEmpty);
    });

    test('Windows sqlite3mc encrypted DB + Encrypted Backup/Restore (.altbak.enc) preserves all 6 B02 tables & assessment rubrics end-to-end', () async {
      if (!Platform.isWindows) return;
      final tempDir = Directory.systemTemp.createTempSync('alt_b02_enc_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          try {
            tempDir.deleteSync(recursive: true);
          } catch (_) {}
        }
      });

      final c1 = ProviderContainer(
        overrides: [
          databaseOpenerProvider.overrideWithValue(openPlatformDatabase),
          nativeDirectoryOverrideProvider.overrideWithValue(tempDir.path),
        ],
      );
      addTearDown(c1.dispose);
      await c1.read(storageBootstrapProvider.notifier).initialize();
      final s1 = c1.read(storageBootstrapProvider);
      expect(s1.phase, StorageInitPhase.ready);
      expect(s1.securitySummary.encryptionActive, isTrue);
      final db = s1.database!;

      final learningRepo = DriftLearningRepository(db, ids);
      final skillSvc = createSkillCompetencyService(db);
      final srsSvc = createFlashcardSrsService(db);
      final achSvc = createAchievementService(db);
      final now = DateTime.utc(2026, 6, 4, 8, 0);

      final skill = LearningItem(
        id: ids.nextId(),
        title: 'Cryptography Practical',
        kind: LearningItemKind.skill,
        lifecycle: LifecycleMetadata.created(now),
      );
      await learningRepo.saveLearningItem(skill);
      final crit = await skillSvc.addRubricCriterion(
        learningItemId: skill.id,
        title: 'AEAD Nonce Uniqueness',
        weight: 2,
        passingThresholdPercent: 80,
        targetLevel: SkillCompetencyLevel.advanced,
        nowUtc: now,
      );
      await skillSvc.evaluateAndRecordRubricAssessment(
        learningItemId: skill.id,
        title: 'Crypto Audit',
        scoreByCriterionId: {crit.id: 92},
        nowUtc: now,
      );
      final deck = await srsSvc.createDeck(
        title: 'GCM & ChaCha Deck',
        learningItemId: skill.id,
        nowUtc: now,
      );
      final card = await srsSvc.createCard(
        deckId: deck.id,
        frontMarkdown: 'Why must AES-GCM nonces never repeat?',
        backMarkdown: 'Breaks GHASH key recovery & confidentiality',
        nowUtc: now,
      );
      await srsSvc.submitReview(
        cardId: card.id,
        rating: FlashcardReviewRating.easy,
        nowUtc: now,
      );
      await achSvc.evaluateAndSync(nowUtc: now);

      // Create encrypted full backup on real DPAPI-encrypted database
      final notif = c1.read(storageBootstrapProvider.notifier);
      final backupSvc = createBackupRecoveryService(
        db,
        analyticsService: notif.activeAnalyticsService,
        fileAdapter: NativeBackupFileAdapter(
          baseDirectoryPath: p.join(tempDir.path, 'backups'),
        ),
        attachmentStorage: NativeAttachmentStorageAdapter(
          baseDirectoryPath: p.join(tempDir.path, 'attachments'),
        ),
        isDatabaseEncrypted: s1.securitySummary.encryptionActive,
        databaseHexKey256Provider: notif.revealRecoveryHexKeyIfUnlocked,
      );
      final created = await backupSvc.createBackup(
        kind: BackupKind.full,
        encrypt: true,
        passphrase: 'correct-horse-b02-passphrase!',
      );
      expect(created.serializedPayload, isNot(contains('GCM & ChaCha Deck')));

      // Wipe active rows & restore from encrypted backup
      await db.delete(db.achievementUnlockEvents).go();
      await db.delete(db.flashcardReviewEvents).go();
      await db.delete(db.flashcards).go();
      await db.delete(db.flashcardDecks).go();
      await db.delete(db.skillRubricCriteria).go();
      await db.delete(db.learningAssessments).go();
      await db.delete(db.learningItems).go();

      final restored = await backupSvc.executeRestore(
        rawPayload: created.serializedPayload,
        mode: BackupRestoreMode.replaceAll,
        passphrase: 'correct-horse-b02-passphrase!',
      );
      expect(restored.safetyBackupFileName, isNotNull);

      // Verify all 6 B02 entities + rubric JSON restored intact
      expect(
        (await srsSvc.flashcards.listDecks()).single.title,
        'GCM & ChaCha Deck',
      );
      expect((await srsSvc.flashcards.listCards()).length, 1);
      expect((await srsSvc.flashcards.listReviewEvents()).length, 1);
      expect(
        (await learningRepo.listRubricCriteriaForItem(skill.id)).single.title,
        'AEAD Nonce Uniqueness',
      );
      final restoredAssess =
          (await learningRepo.listAllLearningAssessments()).single;
      expect(restoredAssess.awardedSkillLevel, SkillCompetencyLevel.advanced);
      expect(restoredAssess.rubricScores.length, 1);
      expect(
        (await achSvc.achievements.listUnlockEvents()).map(
          (e) => e.achievementKey,
        ),
        contains('first_verified_skill'),
      );

      await db.close();
    });
  });
}
