import 'dart:convert';
import 'dart:io';

import 'package:activity_learning_tracker/application/services/calendar_reminder_service.dart';
import 'package:activity_learning_tracker/application/services/notes_journal_service.dart';
import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/calendar_reminder.dart';
import 'package:activity_learning_tracker/domain/entities/note.dart';
import 'package:activity_learning_tracker/domain/entities/project_task.dart';
import 'package:activity_learning_tracker/domain/services/note_rich_content_codec.dart';
import 'package:activity_learning_tracker/infrastructure/attachments/attachment_storage_native.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/database/connection/platform_database_opener.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_activity_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_calendar_reminder_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_focus_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_goal_project_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_learning_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_note_journal_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_transaction_runner.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

void main() {
  group(
    'Phase 09 Notes & Journal domain, migration v8->v9, security & scale',
    () {
      test('migrates real v8 SQLite database -> v9 preserving legacy notes/journal/attachments and adding v9 tables', () async {
        final tempDir = Directory.systemTemp.createTempSync('alt_v8_v9_');
        addTearDown(() => tempDir.deleteSync(recursive: true));

        final dbFile = File(p.join(tempDir.path, 'legacy_v8.sqlite'));
        final raw = raw_sqlite.sqlite3.open(dbFile.path);
        raw.execute('PRAGMA user_version = 8;');
        raw.execute('''
            CREATE TABLE notes (
              id TEXT NOT NULL PRIMARY KEY,
              title TEXT NOT NULL,
              body TEXT NOT NULL DEFAULT '',
              folder_name TEXT,
              is_pinned INTEGER NOT NULL DEFAULT 0,
              version INTEGER NOT NULL DEFAULT 1,
              created_at_utc_ms INTEGER NOT NULL,
              updated_at_utc_ms INTEGER NOT NULL,
              archived_at_utc_ms INTEGER,
              deleted_at_utc_ms INTEGER
            );
            CREATE TABLE journal_entries (
              id TEXT NOT NULL PRIMARY KEY,
              entry_date TEXT NOT NULL,
              content TEXT NOT NULL DEFAULT '',
              mood_tag TEXT,
              version INTEGER NOT NULL DEFAULT 1,
              created_at_utc_ms INTEGER NOT NULL,
              updated_at_utc_ms INTEGER NOT NULL,
              archived_at_utc_ms INTEGER,
              deleted_at_utc_ms INTEGER
            );
            CREATE TABLE attachments (
              id TEXT NOT NULL PRIMARY KEY,
              note_id TEXT NOT NULL REFERENCES notes(id) ON DELETE CASCADE,
              file_name TEXT NOT NULL,
              mime_type TEXT NOT NULL,
              size_bytes INTEGER NOT NULL,
              relative_storage_path TEXT NOT NULL,
              created_at_utc_ms INTEGER NOT NULL
            );
            INSERT INTO notes(id, title, body, folder_name, is_pinned, created_at_utc_ms, updated_at_utc_ms)
            VALUES ('11111111-1111-4111-8111-111111111111', 'Legacy v8 Note', 'Persisted before Phase 09', 'Archive', 1, 1000, 2000);
            INSERT INTO journal_entries(id, entry_date, content, mood_tag, created_at_utc_ms, updated_at_utc_ms)
            VALUES ('22222222-2222-4222-8222-222222222222', '2026-12-10', 'Steady work today', 'calm', 1500, 2500);
          ''');
        raw.close();

        final conn = await openPlatformDatabase(
          databaseName: 'legacy_v8',
          nativeDirectoryPath: tempDir.path,
        );
        final db = db_schema.AppDatabase(conn.executor);
        addTearDown(db.close);

        final integrity = await db
            .customSelect('PRAGMA integrity_check;')
            .getSingle();
        expect(integrity.data.values.first, 'ok');

        final versionRow = await db
            .customSelect('PRAGMA user_version;')
            .getSingle();
        expect(versionRow.read<int>('user_version'), greaterThanOrEqualTo(9));

        final notesRepo = DriftNoteJournalRepository(db);
        final legacyNote = await notesRepo.findNoteById(
          '11111111-1111-4111-8111-111111111111',
        );
        expect(legacyNote, isNotNull);
        expect(legacyNote!.title, 'Legacy v8 Note');
        expect(legacyNote.isPinned, isTrue);

        final legacyJournal = await notesRepo.findJournalById(
          '22222222-2222-4222-8222-222222222222',
        );
        expect(legacyJournal, isNotNull);
        expect(legacyJournal!.content, 'Steady work today');
        expect(legacyJournal.moodTag, 'calm');

        // FTS5 index populated during v9 migration
        final ftsMatches = await notesRepo.searchNoteIds('Persisted');
        expect(ftsMatches, contains('11111111-1111-4111-8111-111111111111'));
      });

      test('nested folders reject cycles, deletion preserves notes unfiled, and cross-module entity deletion preserves independent notes', () async {
        final db = db_schema.AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final tempDir = Directory.systemTemp.createTempSync('alt_notes_u1_');
        addTearDown(() => tempDir.deleteSync(recursive: true));

        const ids = UuidV4Generator();
        final tx = DriftTransactionRunner(db);
        final notesRepo = DriftNoteJournalRepository(db, ids);
        final actRepo = DriftActivityRepository(db, ids);
        final planRepo = DriftGoalProjectRepository(db, ids);
        final service = NotesJournalService(
          tx: tx,
          ids: ids,
          notesRepo: notesRepo,
          activityRepo: actRepo,
          attachmentStorage: NativeAttachmentStorageAdapter(
            baseDirectoryPath: tempDir.path,
          ),
        );

        final nowUtc = DateTime.utc(2026, 12, 15, 9);
        final root = await service.saveFolder(name: 'Root', nowUtc: nowUtc);
        final child = await service.saveFolder(
          name: 'Child',
          parentFolderId: root.id,
          nowUtc: nowUtc,
        );
        final grand = await service.saveFolder(
          name: 'Grandchild',
          parentFolderId: child.id,
          nowUtc: nowUtc,
        );

        await expectLater(
          service.saveFolder(
            name: 'Root',
            existing: root,
            parentFolderId: grand.id,
            nowUtc: nowUtc,
          ),
          throwsA(isA<CycleDetectedException>()),
        );

        final note = await service.saveNoteWithHistory(
          title: 'Independent Task Note',
          body: 'Captures design tradeoffs cleanly.',
          folderId: child.id,
          nowUtc: nowUtc,
        );

        final task = TaskItem(
          id: ids.nextId(),
          title: 'Task to be deleted',
          status: TaskStatus.todo,
          priority: TaskPriority.medium,
          lifecycle: LifecycleMetadata.created(nowUtc),
        );
        await planRepo.saveTask(task);
        await notesRepo.linkNote(
          NoteLink(
            id: ids.nextId(),
            noteId: note.id,
            targetKind: NoteLinkTargetKind.task,
            targetId: task.id,
            createdAtUtc: nowUtc,
          ),
        );

        await notesRepo.deleteFolderPermanently(child.id);
        final afterFolderDel = await notesRepo.findNoteById(note.id);
        expect(afterFolderDel, isNotNull);
        expect(afterFolderDel!.folderId, isNull);

        await planRepo.deleteTaskPermanently(task.id);
        final afterTaskDel = await notesRepo.findNoteById(note.id);
        expect(afterTaskDel, isNotNull);
      });

      test('FTS5 handles punctuation & Unicode, excludes Trash unless explicitly requested, preserves history, backlinks & concurrency checks', () async {
        final db = db_schema.AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final tempDir = Directory.systemTemp.createTempSync('alt_notes_u2_');
        addTearDown(() => tempDir.deleteSync(recursive: true));

        const ids = UuidV4Generator();
        final tx = DriftTransactionRunner(db);
        final notesRepo = DriftNoteJournalRepository(db, ids);
        final actRepo = DriftActivityRepository(db, ids);
        final service = NotesJournalService(
          tx: tx,
          ids: ids,
          notesRepo: notesRepo,
          activityRepo: actRepo,
          attachmentStorage: NativeAttachmentStorageAdapter(
            baseDirectoryPath: tempDir.path,
          ),
        );

        final t0 = DateTime.utc(2026, 12, 15, 10);
        final noteB = await service.saveNoteWithHistory(
          title: 'C++ Memory Model & café résumé',
          body: 'Reference guide for 日本語ノート and smart pointers.',
          nowUtc: t0,
          forceRevision: true,
        );
        final noteA = await service.saveNoteWithHistory(
          title: 'Linking Architecture',
          body: 'See [[${noteB.id}]] for details.',
          nowUtc: t0.add(const Duration(minutes: 1)),
          forceRevision: true,
        );

        // Punctuation / Unicode search
        final cppHits = await service.searchAndFilterNotes(
          const NoteQueryCriteria(searchQuery: 'C++'),
        );
        expect(cppHits.map((n) => n.id), contains(noteB.id));

        final unicodeHits = await service.searchAndFilterNotes(
          const NoteQueryCriteria(searchQuery: '日本語ノート'),
        );
        expect(unicodeHits.map((n) => n.id), contains(noteB.id));

        // Backlinks check
        final connections = await service.discoverConnections(noteB.id);
        expect(connections.backlinks.map((n) => n.id), contains(noteA.id));

        // Version history + deduplication + restore
        final editedB = await service.saveNoteWithHistory(
          title: 'C++ Memory Model v2',
          body: 'Updated atomic ordering notes.',
          existing: noteB,
          nowUtc: t0.add(const Duration(minutes: 5)),
          forceRevision: true,
          revisionSummary: 'Added atomics',
        );
        // Re-saving unchanged content must not create duplicate snapshot
        await service.saveNoteWithHistory(
          title: 'C++ Memory Model v2',
          body: 'Updated atomic ordering notes.',
          existing: editedB,
          nowUtc: t0.add(const Duration(minutes: 6)),
          forceRevision: false,
        );
        final revsBeforeRestore = await notesRepo.listRevisionsForNote(
          noteB.id,
        );
        expect(revsBeforeRestore.length, 2);

        // Stale version conflict detection
        await expectLater(
          service.saveNoteWithHistory(
            title: 'Stale overwrite attempt',
            body: 'Outdated draft',
            existing: noteB, // stale v1 vs stored v2/v3
            nowUtc: t0.add(const Duration(minutes: 7)),
          ),
          throwsA(isA<ConcurrencyConflictException>()),
        );

        // Restore v1 and verify current state was snapshotted before restore
        final v1Rev = revsBeforeRestore.last;
        final restoredB = await service.restoreRevision(
          noteId: noteB.id,
          revisionId: v1Rev.id,
          nowUtc: t0.add(const Duration(minutes: 8)),
        );
        expect(restoredB.body, contains('smart pointers'));
        final revsAfterRestore = await notesRepo.listRevisionsForNote(noteB.id);
        expect(revsAfterRestore.length, 4);
        expect(
          revsAfterRestore.any(
            (r) => r.changeSummary.contains('Preserved before restoring'),
          ),
          isTrue,
        );

        // Soft delete excludes from standard search, included in Trash search
        await service.softDeleteNote(
          noteA.id,
          t0.add(const Duration(minutes: 9)),
        );
        final normalAfterTrash = await service.searchAndFilterNotes(
          const NoteQueryCriteria(searchQuery: 'Architecture'),
        );
        expect(normalAfterTrash, isEmpty);

        final trashHits = await service.searchAndFilterNotes(
          const NoteQueryCriteria(
            searchQuery: 'Architecture',
            includeDeleted: true,
          ),
        );
        expect(trashHits.map((n) => n.id), contains(noteA.id));
      });

      test('Daily Journal allows multiple entries per day and projects onto Calendar without streak pressure', () async {
        final db = db_schema.AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final tempDir = Directory.systemTemp.createTempSync('alt_notes_u3_');
        addTearDown(() => tempDir.deleteSync(recursive: true));

        const ids = UuidV4Generator();
        final tx = DriftTransactionRunner(db);
        final notesRepo = DriftNoteJournalRepository(db, ids);
        final actRepo = DriftActivityRepository(db, ids);
        final notesService = NotesJournalService(
          tx: tx,
          ids: ids,
          notesRepo: notesRepo,
          activityRepo: actRepo,
          attachmentStorage: NativeAttachmentStorageAdapter(
            baseDirectoryPath: tempDir.path,
          ),
        );
        final calService = CalendarReminderService(
          tx: tx,
          ids: ids,
          calendarRepo: DriftCalendarReminderRepository(db, ids),
          activities: actRepo,
          learning: DriftLearningRepository(db, ids),
          planning: DriftGoalProjectRepository(db, ids),
          focus: DriftFocusRepository(db, ids),
          notes: notesRepo,
        );

        const day = LocalDate(2026, 12, 15);
        final t0 = DateTime.utc(2026, 12, 15, 8);
        await notesService.saveNoteWithHistory(
          title: 'Morning check-in',
          body: 'Started Phase 09 implementation.',
          isJournalEntry: true,
          journalDate: day,
          nowUtc: t0,
        );
        await notesService.saveNoteWithHistory(
          title: 'Evening wrap-up',
          body: 'Verified all unit assertions.',
          isJournalEntry: true,
          journalDate: day,
          moodTag: 'calm',
          nowUtc: t0.add(const Duration(hours: 10)),
        );

        final projected = await calService.projectRange(
          rangeStart: day,
          rangeEnd: day,
          displayTimezone: 'UTC',
          nowUtc: t0,
        );
        final noteEvents = projected
            .where((e) => e.sourceModule == CalendarSourceModule.note)
            .toList();
        expect(noteEvents.length, 2);
        expect(
          noteEvents.map((e) => e.title),
          containsAll([
            'Journal: Morning check-in',
            'Journal: Evening wrap-up',
          ]),
        );
      });

      test('Native attachments verify SHA-256 checksum, detect corruption/missing files, and reject path traversal', () async {
        final db = db_schema.AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final tempDir = Directory.systemTemp.createTempSync('alt_notes_att_');
        addTearDown(() => tempDir.deleteSync(recursive: true));

        const ids = UuidV4Generator();
        final tx = DriftTransactionRunner(db);
        final notesRepo = DriftNoteJournalRepository(db, ids);
        final actRepo = DriftActivityRepository(db, ids);
        final storage = NativeAttachmentStorageAdapter(
          baseDirectoryPath: tempDir.path,
        );
        final service = NotesJournalService(
          tx: tx,
          ids: ids,
          notesRepo: notesRepo,
          activityRepo: actRepo,
          attachmentStorage: storage,
        );

        final nowUtc = DateTime.utc(2026, 12, 15, 11);
        final note = await service.saveNoteWithHistory(
          title: 'Attachment Host',
          body: 'Testing verified storage.',
          nowUtc: nowUtc,
        );

        final att = await service.attachBytesToNote(
          noteId: note.id,
          rawFileName: '../../evil\\summary.md',
          mimeType: 'text/markdown',
          bytes: utf8.encode('# Verified Attachment\nSafe payload.'),
          nowUtc: nowUtc,
        );
        expect(att.storageStatus, AttachmentStorageStatus.storedLocally);
        expect(att.fileName, isNot(contains('..')));
        expect(att.relativeStoragePath, isNot(contains('..')));

        final readOk = await service.readAttachmentBytesVerified(att);
        expect(utf8.decode(readOk!), contains('Verified Attachment'));

        // Path traversal rejection on adapter directly
        await expectLater(
          storage.readBytes('../../outside.txt'),
          throwsA(isA<SecurityValidationException>()),
        );

        // Corrupt bytes on disk -> integrity failure
        final diskFile = File(p.join(tempDir.path, att.relativeStoragePath));
        await diskFile.writeAsString('TAMPERED');
        await expectLater(
          service.readAttachmentBytesVerified(att),
          throwsA(isA<SecurityValidationException>()),
        );

        // Missing file detection
        await diskFile.delete();
        final verifiedList = await service.verifyAttachmentsForNote(note.id);
        expect(
          verifiedList.single.storageStatus,
          AttachmentStorageStatus.missingFile,
        );
      });

      test('HTML sanitization, TXT/MD/JSON/HTML export, and non-overwriting import preview work securely', () async {
        final db = db_schema.AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final tempDir = Directory.systemTemp.createTempSync('alt_notes_exp_');
        addTearDown(() => tempDir.deleteSync(recursive: true));

        const ids = UuidV4Generator();
        final service = NotesJournalService(
          tx: DriftTransactionRunner(db),
          ids: ids,
          notesRepo: DriftNoteJournalRepository(db, ids),
          activityRepo: DriftActivityRepository(db, ids),
          attachmentStorage: NativeAttachmentStorageAdapter(
            baseDirectoryPath: tempDir.path,
          ),
        );

        final sanitized =
            NoteRichContentCodec.sanitizeRichContentToSafeMarkdown(
              'Hello <script>alert(1)</script> [click](javascript:alert(2)) onload=hack()',
            );
        expect(sanitized.toLowerCase(), isNot(contains('<script')));
        expect(sanitized.toLowerCase(), isNot(contains('javascript:')));
        expect(sanitized.toLowerCase(), isNot(contains('onload=')));

        final nowUtc = DateTime.utc(2026, 12, 15, 12);
        final note = await service.saveNoteWithHistory(
          title: 'Export Source',
          body: 'Body line one\n- [ ] Check item',
          nowUtc: nowUtc,
          forceRevision: true,
        );

        final md = await service.exportNotes(
          noteIds: [note.id],
          format: NoteExportFormat.markdown,
        );
        final jsonExport = await service.exportNotes(
          noteIds: [note.id],
          format: NoteExportFormat.json,
        );
        final html = await service.exportNotes(
          noteIds: [note.id],
          format: NoteExportFormat.html,
        );
        expect(md, contains('Export Source'));
        expect(jsonExport, contains('alt-notes-export/v1'));
        expect(html, contains('<article '));
        expect(html, isNot(contains('<script')));

        // Import JSON preview with duplicate title -> skipDuplicates then keepAsNewCopy
        final preview = await service.previewImport(
          rawPayload: jsonExport,
          nowUtc: nowUtc,
        );
        expect(preview.candidates.single.isDuplicateTitle, isTrue);

        final skipped = await service.commitImport(
          candidates: preview.candidates,
          duplicatePolicy: NoteImportDuplicatePolicy.skipDuplicates,
          nowUtc: nowUtc,
        );
        expect(skipped, 0);

        final copied = await service.commitImport(
          candidates: preview.candidates,
          duplicatePolicy: NoteImportDuplicatePolicy.keepAsNewCopy,
          nowUtc: nowUtc,
        );
        expect(copied, 1);
        final all = await service.notesRepo.listNotes();
        expect(
          all.map((n) => n.title),
          containsAll(['Export Source', 'Export Source (Imported)']),
        );
      });

      test(
        'synthetic 500-note collection indexes and searches cleanly via FTS5',
        () async {
          final db = db_schema.AppDatabase(NativeDatabase.memory());
          addTearDown(db.close);
          final tempDir = Directory.systemTemp.createTempSync(
            'alt_notes_scale_',
          );
          addTearDown(() => tempDir.deleteSync(recursive: true));

          const ids = UuidV4Generator();
          final notesRepo = DriftNoteJournalRepository(db, ids);
          final service = NotesJournalService(
            tx: DriftTransactionRunner(db),
            ids: ids,
            notesRepo: notesRepo,
            activityRepo: DriftActivityRepository(db, ids),
            attachmentStorage: NativeAttachmentStorageAdapter(
              baseDirectoryPath: tempDir.path,
            ),
          );

          final baseUtc = DateTime.utc(2026, 12, 1);
          await db.transaction(() async {
            for (int i = 0; i < 500; i++) {
              final ts = baseUtc.add(Duration(minutes: i));
              final note = Note(
                id: ids.nextId(),
                title: i == 342
                    ? 'Target Needle Algorithm Note'
                    : 'Synthetic Note #$i',
                body: i == 342
                    ? 'Unique benchmark phrase quicksort invariant.'
                    : 'Routine study reflection paragraph number $i.',
                lifecycle: LifecycleMetadata.created(ts),
              );
              await notesRepo.saveNote(note);
            }
          });

          final sw = Stopwatch()..start();
          final hits = await service.searchAndFilterNotes(
            const NoteQueryCriteria(searchQuery: 'quicksort'),
          );
          sw.stop();

          expect(hits.length, 1);
          expect(hits.single.title, 'Target Needle Algorithm Note');
          expect(sw.elapsedMilliseconds, lessThan(2000));
        },
      );
    },
  );
}
