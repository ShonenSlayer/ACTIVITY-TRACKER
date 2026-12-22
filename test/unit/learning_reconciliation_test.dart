import 'dart:io';

import 'package:activity_learning_tracker/application/services/domain_services.dart';
import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/domain/entities/learning.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/database/connection/platform_database_opener.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_activity_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_goal_project_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_learning_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_transaction_runner.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

void main() {
  group('Phase 05 schema v5 & Learning Center domain', () {
    test('migrates full v4 database -> v5 preserving learning items and computing accumulated_seconds', () async {
      final tempDir = Directory.systemTemp.createTempSync('alt_v4_v5_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final dbFile = File(p.join(tempDir.path, 'legacy_v4.sqlite'));
      final raw = raw_sqlite.sqlite3.open(dbFile.path);
      raw.execute('PRAGMA user_version = 4;');
      raw.execute('''
          CREATE TABLE learning_spaces (
            id TEXT NOT NULL PRIMARY KEY,
            title TEXT NOT NULL,
            description TEXT NOT NULL DEFAULT '',
            version INTEGER NOT NULL DEFAULT 1,
            created_at_utc_ms INTEGER NOT NULL,
            updated_at_utc_ms INTEGER NOT NULL,
            archived_at_utc_ms INTEGER,
            deleted_at_utc_ms INTEGER
          );
          CREATE TABLE learning_items (
            id TEXT NOT NULL PRIMARY KEY,
            space_id TEXT REFERENCES learning_spaces(id) ON DELETE SET NULL,
            title TEXT NOT NULL,
            kind TEXT NOT NULL,
            status TEXT NOT NULL,
            mastery_evidence_count INTEGER NOT NULL DEFAULT 0,
            estimated_minutes INTEGER,
            version INTEGER NOT NULL DEFAULT 1,
            created_at_utc_ms INTEGER NOT NULL,
            updated_at_utc_ms INTEGER NOT NULL,
            archived_at_utc_ms INTEGER,
            deleted_at_utc_ms INTEGER
          );
          CREATE TABLE learning_relationships (
            id TEXT NOT NULL PRIMARY KEY,
            source_item_id TEXT NOT NULL REFERENCES learning_items(id) ON DELETE CASCADE,
            target_item_id TEXT NOT NULL REFERENCES learning_items(id) ON DELETE CASCADE,
            kind TEXT NOT NULL,
            created_at_utc_ms INTEGER NOT NULL
          );
          CREATE TABLE learning_sessions (
            id TEXT NOT NULL PRIMARY KEY,
            learning_item_id TEXT NOT NULL REFERENCES learning_items(id) ON DELETE CASCADE,
            started_at_utc_ms INTEGER NOT NULL,
            ended_at_utc_ms INTEGER NOT NULL,
            is_revision INTEGER NOT NULL DEFAULT 0,
            verified_assessment_passed INTEGER NOT NULL DEFAULT 0,
            notes_snapshot TEXT NOT NULL DEFAULT ''
          );
          CREATE TABLE change_journal_entries (
            id TEXT NOT NULL PRIMARY KEY,
            entity_type TEXT NOT NULL,
            entity_id TEXT NOT NULL,
            operation TEXT NOT NULL,
            entity_version INTEGER NOT NULL,
            changed_at_utc_ms INTEGER NOT NULL
          );
          CREATE TABLE audit_events (
            id TEXT NOT NULL PRIMARY KEY,
            event_type TEXT NOT NULL,
            entity_type TEXT NOT NULL,
            entity_id TEXT NOT NULL,
            summary TEXT NOT NULL,
            occurred_at_utc_ms INTEGER NOT NULL
          );
          INSERT INTO learning_spaces(id, title, description, created_at_utc_ms, updated_at_utc_ms)
          VALUES ('sp-1', 'Systems Engineering', 'Core CS space', 1000, 1000);
          INSERT INTO learning_items(id, space_id, title, kind, status, mastery_evidence_count, estimated_minutes, created_at_utc_ms, updated_at_utc_ms)
          VALUES ('li-1', 'sp-1', 'SQLite Internals', 'lesson', 'inProgress', 1, 60, 1000, 1000);
          INSERT INTO learning_sessions(id, learning_item_id, started_at_utc_ms, ended_at_utc_ms, is_revision, verified_assessment_passed, notes_snapshot)
          VALUES ('ls-1', 'li-1', 1000000, 2800000, 0, 1, 'Legacy 30m session');
        ''');
      raw.close();

      final conn = await openPlatformDatabase(
        databaseName: 'legacy_v4',
        nativeDirectoryPath: tempDir.path,
      );
      final db = db_schema.AppDatabase(conn.executor);
      addTearDown(db.close);

      final repo = DriftLearningRepository(db, const UuidV4Generator());
      final spaces = await repo.listLearningSpaces();
      expect(spaces.single.title, 'Systems Engineering');

      final loadedItem = await repo.findLearningItemById('li-1');
      expect(loadedItem, isNotNull);
      expect(loadedItem!.title, 'SQLite Internals');
      expect(loadedItem.masteryEvidenceCount, 1);
      expect(loadedItem.isOrdered, isTrue);
      expect(loadedItem.isTemplate, isFalse);

      final loadedSessions = await repo.listSessionsForItem('li-1');
      expect(loadedSessions.single.status, LearningSessionStatus.completed);
      expect(loadedSessions.single.accumulatedSeconds, 1800);
      expect(loadedSessions.single.duration, const Duration(minutes: 30));
    });

    test('supports flexible hierarchies, standalone items, custom types, cycle prevention, reordering, and templates', () async {
      final db = db_schema.AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      const ids = UuidV4Generator();
      final learningRepo = DriftLearningRepository(db, ids);
      final service = DomainFoundationService(
        tx: DriftTransactionRunner(db),
        ids: ids,
        activities: DriftActivityRepository(db, ids),
        learning: learningRepo,
        planning: DriftGoalProjectRepository(db),
      );

      final nowUtc = DateTime.utc(2026, 12, 14, 9, 0);
      final space = LearningSpace(
        id: ids.nextId(),
        title: 'Applied Mathematics',
        lifecycle: LifecycleMetadata.created(nowUtc),
      );
      await learningRepo.saveLearningSpace(space);

      final path = LearningItem(
        id: ids.nextId(),
        spaceId: space.id,
        title: 'Analysis Path',
        kind: LearningItemKind.learningPath,
        isOrdered: true,
        lifecycle: LifecycleMetadata.created(nowUtc),
      );
      final lessonA = LearningItem(
        id: ids.nextId(),
        spaceId: space.id,
        title: 'Limits & Continuity',
        kind: LearningItemKind.lesson,
        lifecycle: LifecycleMetadata.created(nowUtc),
      );
      final lessonB = LearningItem(
        id: ids.nextId(),
        spaceId: space.id,
        title: 'Riemann Integration',
        kind: LearningItemKind.lesson,
        lifecycle: LifecycleMetadata.created(nowUtc),
      );
      final standaloneWorkshop = LearningItem(
        id: ids.nextId(),
        spaceId: null,
        title: 'Proof Critique Workshop',
        kind: LearningItemKind.custom,
        customTypeLabel: 'Seminar',
        lifecycle: LifecycleMetadata.created(nowUtc),
      );
      for (final i in [path, lessonA, lessonB, standaloneWorkshop]) {
        await learningRepo.saveLearningItem(i);
      }
      expect(standaloneWorkshop.displayTypeLabel, 'Seminar');

      final relA = await service.addCycleSafeLearningRelationship(
        sourceItemId: path.id,
        targetItemId: lessonA.id,
        kind: LearningRelationshipKind.contains,
        sortOrder: 0,
        nowUtc: nowUtc,
      );
      final relB = await service.addCycleSafeLearningRelationship(
        sourceItemId: path.id,
        targetItemId: lessonB.id,
        kind: LearningRelationshipKind.contains,
        sortOrder: 1,
        nowUtc: nowUtc,
      );

      // Prerequisite: lessonB requires lessonA
      await service.addCycleSafeLearningRelationship(
        sourceItemId: lessonA.id,
        targetItemId: lessonB.id,
        kind: LearningRelationshipKind.prerequisite,
        nowUtc: nowUtc,
      );

      // Cycle prevention: lessonB -> lessonA prerequisite must fail
      await expectLater(
        () => service.addCycleSafeLearningRelationship(
          sourceItemId: lessonB.id,
          targetItemId: lessonA.id,
          kind: LearningRelationshipKind.prerequisite,
          nowUtc: nowUtc,
        ),
        throwsA(isA<CycleDetectedException>()),
      );
      // Contains cycle prevention: lessonA contains path must fail
      await expectLater(
        () => service.addCycleSafeLearningRelationship(
          sourceItemId: lessonA.id,
          targetItemId: path.id,
          kind: LearningRelationshipKind.contains,
          nowUtc: nowUtc,
        ),
        throwsA(isA<CycleDetectedException>()),
      );

      // Alternative routes are allowed cleanly without false cycle blocking
      await service.addCycleSafeLearningRelationship(
        sourceItemId: lessonA.id,
        targetItemId: standaloneWorkshop.id,
        kind: LearningRelationshipKind.alternative,
        nowUtc: nowUtc,
      );

      // Deterministic reordering
      await service.reorderLearningRelationships([relB.id, relA.id]);
      final relsAfterReorder = await learningRepo.listRelationships();
      final childrenOfPath =
          relsAfterReorder
              .where(
                (r) =>
                    r.sourceItemId == path.id &&
                    r.kind == LearningRelationshipKind.contains,
              )
              .toList()
            ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      expect(
        childrenOfPath.map((r) => r.targetItemId).toList(),
        equals([lessonB.id, lessonA.id]),
      );

      // Template instantiation clones root + child structure with fresh status
      final templatePath = LearningItem(
        id: ids.nextId(),
        title: 'Starter Course Template',
        kind: LearningItemKind.course,
        isTemplate: true,
        lifecycle: LifecycleMetadata.created(nowUtc),
      );
      final templateLesson = LearningItem(
        id: ids.nextId(),
        title: 'Week 1 Overview',
        kind: LearningItemKind.lesson,
        isTemplate: true,
        lifecycle: LifecycleMetadata.created(nowUtc),
      );
      await learningRepo.saveLearningItem(templatePath);
      await learningRepo.saveLearningItem(templateLesson);
      await service.addCycleSafeLearningRelationship(
        sourceItemId: templatePath.id,
        targetItemId: templateLesson.id,
        kind: LearningRelationshipKind.contains,
        nowUtc: nowUtc,
      );

      final cloned = await service.instantiateLearningFromTemplate(
        templateId: templatePath.id,
        titleOverride: 'Spring Real Course',
        targetSpaceId: space.id,
        nowUtc: nowUtc.add(const Duration(minutes: 5)),
      );
      expect(cloned.isTemplate, isFalse);
      expect(cloned.title, 'Spring Real Course');
      expect(cloned.spaceId, space.id);
      final clonedRels = (await learningRepo.listRelationships())
          .where((r) => r.sourceItemId == cloned.id)
          .toList();
      expect(clonedRels, hasLength(1));
    });

    test('enforces start/pause/resume/complete session recovery, duplicate lock, correction audit, and separates duration from mastery', () async {
      final db = db_schema.AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      const ids = UuidV4Generator();
      final learningRepo = DriftLearningRepository(db, ids);
      final service = DomainFoundationService(
        tx: DriftTransactionRunner(db),
        ids: ids,
        activities: DriftActivityRepository(db, ids),
        learning: learningRepo,
        planning: DriftGoalProjectRepository(db),
      );

      final t0 = DateTime.utc(2026, 12, 14, 10, 0);
      final lesson = LearningItem(
        id: ids.nextId(),
        title: 'Concurrency & Isolates',
        kind: LearningItemKind.lesson,
        lifecycle: LifecycleMetadata.created(t0),
      );
      await learningRepo.saveLearningItem(lesson);

      // Start study session
      final started = await service.startLearningSession(
        learningItemId: lesson.id,
        nowUtc: t0,
      );
      expect(started.status, LearningSessionStatus.active);

      // Duplicate open session must be rejected
      await expectLater(
        () => service.startLearningSession(
          learningItemId: lesson.id,
          nowUtc: t0.add(const Duration(minutes: 1)),
        ),
        throwsA(isA<InvalidStateTransitionException>()),
      );

      // Pause after 20 minutes
      final paused = await service.pauseLearningSession(
        sessionId: started.id,
        nowUtc: t0.add(const Duration(minutes: 20)),
      );
      expect(paused.status, LearningSessionStatus.paused);
      expect(paused.accumulatedSeconds, 1200);

      // Resume at t0 + 30m, complete at t0 + 45m => total 35m verified elapsed (excluding pause gap)
      await service.resumeLearningSession(
        sessionId: started.id,
        nowUtc: t0.add(const Duration(minutes: 30)),
      );
      final afterComplete = await service.completeLearningSession(
        sessionId: started.id,
        nowUtc: t0.add(const Duration(minutes: 45)),
      );
      expect(afterComplete.totalStudyDuration, const Duration(minutes: 35));
      expect(afterComplete.masteryEvidenceCount, 0);

      // Audited manual correction updates duration and writes audit log
      final corrected = await service.correctLearningSession(
        sessionId: started.id,
        correctedMinutes: 40,
        reason: 'Trimmed interruption & added 5m offline scratchpad review',
        nowUtc: t0.add(const Duration(minutes: 50)),
      );
      expect(corrected.duration, const Duration(minutes: 40));
      expect(corrected.correctionReason, isNotNull);

      // Revision session
      await service.logStudySession(
        session: LearningSession(
          id: ids.nextId(),
          learningItemId: lesson.id,
          startedAtUtc: t0.add(const Duration(hours: 2)),
          endedAtUtc: t0.add(const Duration(hours: 2, minutes: 15)),
          status: LearningSessionStatus.completed,
          accumulatedSeconds: 900,
          isRevision: true,
        ),
      );

      // Study & revision alone still yield 0 mastered items
      var recon = await service.computeLearningReconciliation();
      expect(recon.totalStudyDuration, const Duration(minutes: 40));
      expect(recon.totalRevisionDuration, const Duration(minutes: 15));
      expect(recon.masteredItemsCount, 0);

      // Record failed check -> still 0 mastery
      await service.recordLearningAssessment(
        assessment: LearningAssessmentRecord(
          id: ids.nextId(),
          learningItemId: lesson.id,
          title: 'Practice Attempt 1',
          passed: false,
          scorePercent: 55,
          assessedAtUtc: t0.add(const Duration(hours: 3)),
        ),
        nowUtc: t0.add(const Duration(hours: 3)),
      );
      recon = await service.computeLearningReconciliation();
      expect(recon.masteredItemsCount, 0);
      expect(recon.totalAssessmentsCount, 1);
      expect(recon.passedAssessmentsCount, 0);

      // Record passed assessment -> increments mastery evidence
      await service.recordLearningAssessment(
        assessment: LearningAssessmentRecord(
          id: ids.nextId(),
          learningItemId: lesson.id,
          title: 'Verified Isolate Lab',
          passed: true,
          scorePercent: 94,
          assessedAtUtc: t0.add(const Duration(hours: 4)),
        ),
        nowUtc: t0.add(const Duration(hours: 4)),
      );
      recon = await service.computeLearningReconciliation();
      expect(recon.masteredItemsCount, 1);
      expect(recon.passedAssessmentsCount, 1);

      // Resource validation rejects javascript URLs and path traversal
      expect(
        () => LearningResource(
          id: ids.nextId(),
          learningItemId: lesson.id,
          title: 'Bad JS URL',
          resourceType: LearningResourceType.link,
          urlOrPath: 'javascript:alert(1)',
          createdAtUtc: t0,
        ),
        throwsA(isA<ValidationException>()),
      );
      expect(
        () => LearningResource(
          id: ids.nextId(),
          learningItemId: lesson.id,
          title: 'Traversal',
          resourceType: LearningResourceType.attachment,
          urlOrPath: '../../etc/passwd',
          createdAtUtc: t0,
        ),
        throwsA(isA<ValidationException>()),
      );
      final validResource = LearningResource(
        id: ids.nextId(),
        learningItemId: lesson.id,
        title: 'Official Dart Isolates Docs',
        resourceType: LearningResourceType.link,
        urlOrPath: 'https://dart.dev/language/concurrency',
        createdAtUtc: t0,
      );
      await learningRepo.saveLearningResource(validResource);
      expect(await learningRepo.listResourcesForItem(lesson.id), hasLength(1));

      // Archive -> Restore -> Trash -> Permanent Purge
      await service.setLearningItemLifecycle(
        itemId: lesson.id,
        archived: true,
        nowUtc: t0.add(const Duration(hours: 5)),
      );
      expect((await service.computeLearningReconciliation()).archivedCount, 1);

      await service.setLearningItemLifecycle(
        itemId: lesson.id,
        archived: false,
        nowUtc: t0.add(const Duration(hours: 6)),
      );
      await service.setLearningItemLifecycle(
        itemId: lesson.id,
        trashed: true,
        nowUtc: t0.add(const Duration(hours: 7)),
      );
      expect((await service.computeLearningReconciliation()).trashedCount, 1);

      await learningRepo.deleteLearningItemPermanently(lesson.id);
      expect(await learningRepo.findLearningItemById(lesson.id), isNull);
    });
  });
}
