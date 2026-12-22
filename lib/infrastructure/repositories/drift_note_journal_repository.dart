import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/note.dart';
import 'package:activity_learning_tracker/domain/entities/system_records.dart';
import 'package:activity_learning_tracker/domain/entities/taxonomy.dart';
import 'package:activity_learning_tracker/domain/repositories/repositories.dart';
import 'package:activity_learning_tracker/domain/services/note_rich_content_codec.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/repositories/drift_helpers.dart';
import 'package:drift/drift.dart';

final class DriftNoteJournalRepository
    implements NoteJournalRepository, SystemIntegrityRepository {
  const DriftNoteJournalRepository(
    this.db, [
    this.ids = const UuidV4Generator(),
  ]);

  final db_schema.AppDatabase db;
  final IdGenerator ids;

  @override
  Future<void> saveNote(Note note) async {
    await db.transaction(() async {
      final existing = await (db.select(
        db.notes,
      )..where((t) => t.id.equals(note.id))).getSingleOrNull();
      DriftRepositoryHelpers.verifyOptimisticVersion(
        existingVersion: existing?.version,
        incomingVersion: note.lifecycle.version,
        entityLabel: 'Note(${note.id})',
      );

      await db
          .into(db.notes)
          .insertOnConflictUpdate(
            db_schema.NotesCompanion.insert(
              id: note.id,
              title: note.title,
              body: note.body,
              folderName: Value(note.folderName),
              folderId: Value(note.folderId),
              collectionId: Value(note.collectionId),
              isPinned: Value(note.isPinned),
              isDraft: Value(note.isDraft),
              isTemplate: Value(note.isTemplate),
              isJournalEntry: Value(note.isJournalEntry),
              journalDate: Value(note.journalDate?.toIsoDate()),
              moodTag: Value(note.moodTag),
              contentFormat: Value(note.contentFormat.name),
              lastAccessedAtUtcMs: Value(
                note.lastAccessedAtUtc?.millisecondsSinceEpoch,
              ),
              version: Value(note.lifecycle.version),
              createdAtUtcMs:
                  note.lifecycle.createdAtUtc.millisecondsSinceEpoch,
              updatedAtUtcMs:
                  note.lifecycle.updatedAtUtc.millisecondsSinceEpoch,
              archivedAtUtcMs: Value(
                note.lifecycle.archivedAtUtc?.millisecondsSinceEpoch,
              ),
              deletedAtUtcMs: Value(
                note.lifecycle.deletedAtUtc?.millisecondsSinceEpoch,
              ),
            ),
          );

      await db.customStatement('DELETE FROM notes_fts WHERE note_id = ?;', [
        note.id,
      ]);
      if (note.lifecycle.deletedAtUtc == null) {
        await db.customStatement(
          'INSERT INTO notes_fts(note_id, title, body) VALUES (?, ?, ?);',
          [note.id, note.title, note.body],
        );
      }
    });
  }

  @override
  Future<Note?> findNoteById(String id) async {
    final r = await (db.select(
      db.notes,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return r == null ? null : _mapNote(r);
  }

  @override
  Future<List<Note>> listNotes({
    bool includeArchived = false,
    bool includeDeleted = false,
  }) async {
    final q = db.select(db.notes);
    if (!includeDeleted) {
      q.where((t) => t.deletedAtUtcMs.isNull());
    }
    if (!includeArchived) {
      q.where((t) => t.archivedAtUtcMs.isNull());
    }
    q.orderBy([
      (t) => OrderingTerm.desc(t.isPinned),
      (t) => OrderingTerm.desc(t.updatedAtUtcMs),
    ]);
    final rows = await q.get();
    return rows.map(_mapNote).toList();
  }

  @override
  Future<void> deleteNotePermanently(String id) async {
    await db.transaction(() async {
      await db.customStatement('DELETE FROM notes_fts WHERE note_id = ?;', [
        id,
      ]);
      await (db.delete(db.notes)..where((t) => t.id.equals(id))).go();
      await DriftRepositoryHelpers.appendAuditEvent(
        db: db,
        ids: ids,
        eventType: 'note.purged',
        entityType: 'Note',
        entityId: id,
        summary: 'Permanently purged Note $id',
        occurredAtUtc: DateTime.now().toUtc(),
      );
    });
  }

  @override
  Future<List<String>> searchNoteIds(
    String query, {
    int limit = 20,
    int offset = 0,
  }) async {
    final safeFts = NoteRichContentCodec.buildSafeFtsQuery(query);
    if (safeFts.isEmpty) return const [];
    final rows = await db
        .customSelect(
          'SELECT note_id FROM notes_fts WHERE notes_fts MATCH ? LIMIT ? OFFSET ?;',
          variables: [
            Variable.withString(safeFts),
            Variable.withInt(limit),
            Variable.withInt(offset),
          ],
          readsFrom: {db.notes},
        )
        .get();
    return rows.map((r) => r.read<String>('note_id')).toList();
  }

  @override
  Future<void> rebuildSearchIndex() => db.rebuildNotesFts();

  @override
  Future<void> saveFolder(NoteFolder folder) async {
    await db.transaction(() async {
      final existing = await (db.select(
        db.noteFolders,
      )..where((t) => t.id.equals(folder.id))).getSingleOrNull();
      DriftRepositoryHelpers.verifyOptimisticVersion(
        existingVersion: existing?.version,
        incomingVersion: folder.lifecycle.version,
        entityLabel: 'NoteFolder(${folder.id})',
      );
      await db
          .into(db.noteFolders)
          .insertOnConflictUpdate(
            db_schema.NoteFoldersCompanion.insert(
              id: folder.id,
              parentFolderId: Value(folder.parentFolderId),
              name: folder.name,
              sortOrder: Value(folder.sortOrder),
              version: Value(folder.lifecycle.version),
              createdAtUtcMs:
                  folder.lifecycle.createdAtUtc.millisecondsSinceEpoch,
              updatedAtUtcMs:
                  folder.lifecycle.updatedAtUtc.millisecondsSinceEpoch,
              archivedAtUtcMs: Value(
                folder.lifecycle.archivedAtUtc?.millisecondsSinceEpoch,
              ),
              deletedAtUtcMs: Value(
                folder.lifecycle.deletedAtUtc?.millisecondsSinceEpoch,
              ),
            ),
          );
    });
  }

  @override
  Future<List<NoteFolder>> listFolders({
    bool includeArchived = false,
    bool includeDeleted = false,
  }) async {
    final q = db.select(db.noteFolders);
    if (!includeDeleted) q.where((t) => t.deletedAtUtcMs.isNull());
    if (!includeArchived) q.where((t) => t.archivedAtUtcMs.isNull());
    q.orderBy([
      (t) => OrderingTerm(expression: t.sortOrder),
      (t) => OrderingTerm(expression: t.name),
    ]);
    final rows = await q.get();
    return rows
        .map(
          (r) => NoteFolder(
            id: r.id,
            parentFolderId: r.parentFolderId,
            name: r.name,
            sortOrder: r.sortOrder,
            lifecycle: DriftRepositoryHelpers.lifecycleFromColumns(
              createdAtUtcMs: r.createdAtUtcMs,
              updatedAtUtcMs: r.updatedAtUtcMs,
              archivedAtUtcMs: r.archivedAtUtcMs,
              deletedAtUtcMs: r.deletedAtUtcMs,
              version: r.version,
            ),
          ),
        )
        .toList();
  }

  @override
  Future<void> deleteFolderPermanently(String id) async {
    await db.transaction(() async {
      await (db.delete(db.noteFolders)..where((t) => t.id.equals(id))).go();
    });
  }

  @override
  Future<void> saveCollection(NoteCollection collection) async {
    await db.transaction(() async {
      final existing = await (db.select(
        db.noteCollections,
      )..where((t) => t.id.equals(collection.id))).getSingleOrNull();
      DriftRepositoryHelpers.verifyOptimisticVersion(
        existingVersion: existing?.version,
        incomingVersion: collection.lifecycle.version,
        entityLabel: 'NoteCollection(${collection.id})',
      );
      await db
          .into(db.noteCollections)
          .insertOnConflictUpdate(
            db_schema.NoteCollectionsCompanion.insert(
              id: collection.id,
              name: collection.name,
              description: Value(collection.description),
              sortOrder: Value(collection.sortOrder),
              version: Value(collection.lifecycle.version),
              createdAtUtcMs:
                  collection.lifecycle.createdAtUtc.millisecondsSinceEpoch,
              updatedAtUtcMs:
                  collection.lifecycle.updatedAtUtc.millisecondsSinceEpoch,
              archivedAtUtcMs: Value(
                collection.lifecycle.archivedAtUtc?.millisecondsSinceEpoch,
              ),
              deletedAtUtcMs: Value(
                collection.lifecycle.deletedAtUtc?.millisecondsSinceEpoch,
              ),
            ),
          );
    });
  }

  @override
  Future<List<NoteCollection>> listCollections({
    bool includeArchived = false,
    bool includeDeleted = false,
  }) async {
    final q = db.select(db.noteCollections);
    if (!includeDeleted) q.where((t) => t.deletedAtUtcMs.isNull());
    if (!includeArchived) q.where((t) => t.archivedAtUtcMs.isNull());
    q.orderBy([
      (t) => OrderingTerm(expression: t.sortOrder),
      (t) => OrderingTerm(expression: t.name),
    ]);
    final rows = await q.get();
    return rows
        .map(
          (r) => NoteCollection(
            id: r.id,
            name: r.name,
            description: r.description,
            sortOrder: r.sortOrder,
            lifecycle: DriftRepositoryHelpers.lifecycleFromColumns(
              createdAtUtcMs: r.createdAtUtcMs,
              updatedAtUtcMs: r.updatedAtUtcMs,
              archivedAtUtcMs: r.archivedAtUtcMs,
              deletedAtUtcMs: r.deletedAtUtcMs,
              version: r.version,
            ),
          ),
        )
        .toList();
  }

  @override
  Future<void> deleteCollectionPermanently(String id) async {
    await db.transaction(() async {
      await (db.delete(db.noteCollections)..where((t) => t.id.equals(id))).go();
    });
  }

  @override
  Future<void> setTagsForNote({
    required String noteId,
    required List<String> tagIds,
    required DateTime nowUtc,
  }) async {
    await db.transaction(() async {
      await (db.delete(
        db.noteTags,
      )..where((t) => t.noteId.equals(noteId))).go();
      for (final tagId in tagIds.toSet()) {
        await db
            .into(db.noteTags)
            .insert(
              db_schema.NoteTagsCompanion.insert(
                noteId: noteId,
                tagId: tagId,
                createdAtUtcMs: nowUtc.toUtc().millisecondsSinceEpoch,
              ),
            );
      }
    });
  }

  @override
  Future<List<Tag>> listTagsForNote(String noteId) async {
    final rows = await (db.select(db.tags).join([
      innerJoin(db.noteTags, db.noteTags.tagId.equalsExp(db.tags.id)),
    ])..where(db.noteTags.noteId.equals(noteId))).get();
    return rows.map((row) {
      final t = row.readTable(db.tags);
      return Tag(
        id: t.id,
        name: t.name,
        createdAtUtc: DateTime.fromMillisecondsSinceEpoch(
          t.createdAtUtcMs,
          isUtc: true,
        ),
      );
    }).toList();
  }

  @override
  Future<void> saveNoteRevision(NoteRevision revision) async {
    await db
        .into(db.noteRevisions)
        .insertOnConflictUpdate(
          db_schema.NoteRevisionsCompanion.insert(
            id: revision.id,
            noteId: revision.noteId,
            noteVersion: revision.noteVersion,
            titleSnapshot: revision.titleSnapshot,
            bodySnapshot: revision.bodySnapshot,
            changeSummary: revision.changeSummary,
            createdAtUtcMs: revision.createdAtUtc.millisecondsSinceEpoch,
          ),
        );
  }

  @override
  Future<List<NoteRevision>> listRevisionsForNote(String noteId) async {
    final rows =
        await (db.select(db.noteRevisions)
              ..where((t) => t.noteId.equals(noteId))
              ..orderBy([
                (t) => OrderingTerm.desc(t.createdAtUtcMs),
                (t) => OrderingTerm.desc(t.noteVersion),
              ]))
            .get();
    return rows
        .map(
          (r) => NoteRevision(
            id: r.id,
            noteId: r.noteId,
            noteVersion: r.noteVersion,
            titleSnapshot: r.titleSnapshot,
            bodySnapshot: r.bodySnapshot,
            changeSummary: r.changeSummary,
            createdAtUtc: DateTime.fromMillisecondsSinceEpoch(
              r.createdAtUtcMs,
              isUtc: true,
            ),
          ),
        )
        .toList();
  }

  @override
  Future<void> trimRevisionsForNote(
    String noteId, {
    int keepLatest = 50,
  }) async {
    final revs = await listRevisionsForNote(noteId);
    if (revs.length <= keepLatest) return;
    final dropIds = revs.skip(keepLatest).map((r) => r.id).toList();
    await (db.delete(db.noteRevisions)..where((t) => t.id.isIn(dropIds))).go();
  }

  @override
  Future<void> replaceInternalLinksForNote({
    required String sourceNoteId,
    required List<NoteInternalLink> links,
  }) async {
    await db.transaction(() async {
      await (db.delete(
        db.noteInternalLinks,
      )..where((t) => t.sourceNoteId.equals(sourceNoteId))).go();
      for (final l in links) {
        await db
            .into(db.noteInternalLinks)
            .insert(
              db_schema.NoteInternalLinksCompanion.insert(
                id: l.id,
                sourceNoteId: l.sourceNoteId,
                targetNoteId: l.targetNoteId,
                createdAtUtcMs: l.createdAtUtc.millisecondsSinceEpoch,
              ),
            );
      }
    });
  }

  @override
  Future<List<NoteInternalLink>> listOutgoingInternalLinks(
    String sourceNoteId,
  ) async {
    final rows = await (db.select(
      db.noteInternalLinks,
    )..where((t) => t.sourceNoteId.equals(sourceNoteId))).get();
    return rows.map(_mapInternalLink).toList();
  }

  @override
  Future<List<NoteInternalLink>> listBacklinksForNote(
    String targetNoteId,
  ) async {
    final rows = await (db.select(
      db.noteInternalLinks,
    )..where((t) => t.targetNoteId.equals(targetNoteId))).get();
    return rows.map(_mapInternalLink).toList();
  }

  NoteInternalLink _mapInternalLink(db_schema.NoteInternalLink r) {
    return NoteInternalLink(
      id: r.id,
      sourceNoteId: r.sourceNoteId,
      targetNoteId: r.targetNoteId,
      createdAtUtc: DateTime.fromMillisecondsSinceEpoch(
        r.createdAtUtcMs,
        isUtc: true,
      ),
    );
  }

  @override
  Future<void> linkNote(NoteLink link) {
    return db
        .into(db.noteLinks)
        .insert(
          db_schema.NoteLinksCompanion.insert(
            id: link.id,
            noteId: link.noteId,
            targetKind: link.targetKind.name,
            activityId: Value(
              link.targetKind == NoteLinkTargetKind.activity
                  ? link.targetId
                  : null,
            ),
            learningItemId: Value(
              link.targetKind == NoteLinkTargetKind.learningItem
                  ? link.targetId
                  : null,
            ),
            goalId: Value(
              link.targetKind == NoteLinkTargetKind.goal ? link.targetId : null,
            ),
            projectId: Value(
              link.targetKind == NoteLinkTargetKind.project
                  ? link.targetId
                  : null,
            ),
            taskId: Value(
              link.targetKind == NoteLinkTargetKind.task ? link.targetId : null,
            ),
            focusSessionId: Value(
              link.targetKind == NoteLinkTargetKind.focusSession
                  ? link.targetId
                  : null,
            ),
            routineTemplateId: Value(
              link.targetKind == NoteLinkTargetKind.routine
                  ? link.targetId
                  : null,
            ),
            calendarEventId: Value(
              link.targetKind == NoteLinkTargetKind.calendarEvent
                  ? link.targetId
                  : null,
            ),
            createdAtUtcMs: link.createdAtUtc.millisecondsSinceEpoch,
          ),
        );
  }

  @override
  Future<void> removeNoteLink(String linkId) {
    return (db.delete(db.noteLinks)..where((t) => t.id.equals(linkId))).go();
  }

  @override
  Future<List<NoteLink>> listLinksForNote(String noteId) async {
    final rows = await (db.select(
      db.noteLinks,
    )..where((t) => t.noteId.equals(noteId))).get();
    return rows.map(_mapNoteLink).toList();
  }

  @override
  Future<List<NoteLink>> listAllNoteLinks() async {
    final rows = await db.select(db.noteLinks).get();
    return rows.map(_mapNoteLink).toList();
  }

  NoteLink _mapNoteLink(db_schema.NoteLink r) {
    final kind = NoteLinkTargetKind.values.byName(r.targetKind);
    final targetId = switch (kind) {
      NoteLinkTargetKind.activity => r.activityId!,
      NoteLinkTargetKind.learningItem => r.learningItemId!,
      NoteLinkTargetKind.goal => r.goalId!,
      NoteLinkTargetKind.project => r.projectId!,
      NoteLinkTargetKind.task => r.taskId!,
      NoteLinkTargetKind.focusSession => r.focusSessionId!,
      NoteLinkTargetKind.routine => r.routineTemplateId!,
      NoteLinkTargetKind.calendarEvent => r.calendarEventId!,
    };
    return NoteLink(
      id: r.id,
      noteId: r.noteId,
      targetKind: kind,
      targetId: targetId,
      createdAtUtc: DateTime.fromMillisecondsSinceEpoch(
        r.createdAtUtcMs,
        isUtc: true,
      ),
    );
  }

  @override
  Future<void> saveJournalEntry(JournalEntry entry) {
    return db
        .into(db.journalEntries)
        .insertOnConflictUpdate(
          db_schema.JournalEntriesCompanion.insert(
            id: entry.id,
            entryDate: entry.entryDate.toIsoDate(),
            content: entry.content,
            moodTag: Value(entry.moodTag),
            version: Value(entry.lifecycle.version),
            createdAtUtcMs: entry.lifecycle.createdAtUtc.millisecondsSinceEpoch,
            updatedAtUtcMs: entry.lifecycle.updatedAtUtc.millisecondsSinceEpoch,
            archivedAtUtcMs: Value(
              entry.lifecycle.archivedAtUtc?.millisecondsSinceEpoch,
            ),
            deletedAtUtcMs: Value(
              entry.lifecycle.deletedAtUtc?.millisecondsSinceEpoch,
            ),
          ),
        );
  }

  @override
  Future<JournalEntry?> findJournalById(String id) async {
    final r = await (db.select(
      db.journalEntries,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (r == null) return null;
    return JournalEntry(
      id: r.id,
      entryDate: LocalDate.parse(r.entryDate),
      content: r.content,
      moodTag: r.moodTag,
      lifecycle: DriftRepositoryHelpers.lifecycleFromColumns(
        createdAtUtcMs: r.createdAtUtcMs,
        updatedAtUtcMs: r.updatedAtUtcMs,
        archivedAtUtcMs: r.archivedAtUtcMs,
        deletedAtUtcMs: r.deletedAtUtcMs,
        version: r.version,
      ),
    );
  }

  @override
  Future<List<JournalEntry>> listLegacyJournalEntries({
    bool includeArchived = false,
    bool includeDeleted = false,
  }) async {
    final q = db.select(db.journalEntries);
    if (!includeDeleted) q.where((t) => t.deletedAtUtcMs.isNull());
    if (!includeArchived) q.where((t) => t.archivedAtUtcMs.isNull());
    q.orderBy([(t) => OrderingTerm.desc(t.entryDate)]);
    final rows = await q.get();
    return rows
        .map(
          (r) => JournalEntry(
            id: r.id,
            entryDate: LocalDate.parse(r.entryDate),
            content: r.content,
            moodTag: r.moodTag,
            lifecycle: DriftRepositoryHelpers.lifecycleFromColumns(
              createdAtUtcMs: r.createdAtUtcMs,
              updatedAtUtcMs: r.updatedAtUtcMs,
              archivedAtUtcMs: r.archivedAtUtcMs,
              deletedAtUtcMs: r.deletedAtUtcMs,
              version: r.version,
            ),
          ),
        )
        .toList();
  }

  @override
  Future<void> saveAttachmentMetadata(AttachmentMetadata attachment) {
    return db
        .into(db.attachments)
        .insertOnConflictUpdate(
          db_schema.AttachmentsCompanion.insert(
            id: attachment.id,
            noteId: Value(attachment.noteId),
            fileName: attachment.fileName,
            mimeType: attachment.mimeType,
            sizeBytes: attachment.sizeBytes,
            sha256Hex: attachment.sha256Hex,
            relativeStoragePath: attachment.relativeStoragePath,
            storageStatus: Value(attachment.storageStatus.name),
            createdAtUtcMs: attachment.createdAtUtc.millisecondsSinceEpoch,
          ),
        );
  }

  @override
  Future<List<AttachmentMetadata>> listAttachmentsForNote(String noteId) async {
    final rows = await (db.select(
      db.attachments,
    )..where((t) => t.noteId.equals(noteId))).get();
    return rows.map(_mapAttachment).toList();
  }

  @override
  Future<List<AttachmentMetadata>> listAllAttachments() async {
    final rows = await db.select(db.attachments).get();
    return rows.map(_mapAttachment).toList();
  }

  @override
  Future<void> deleteAttachmentMetadata(String attachmentId) {
    return (db.delete(
      db.attachments,
    )..where((t) => t.id.equals(attachmentId))).go();
  }

  AttachmentMetadata _mapAttachment(db_schema.Attachment r) {
    return AttachmentMetadata(
      id: r.id,
      noteId: r.noteId,
      fileName: r.fileName,
      mimeType: r.mimeType,
      sizeBytes: r.sizeBytes,
      sha256Hex: r.sha256Hex,
      relativeStoragePath: r.relativeStoragePath,
      storageStatus: AttachmentStorageStatus.values.byName(r.storageStatus),
      createdAtUtc: DateTime.fromMillisecondsSinceEpoch(
        r.createdAtUtcMs,
        isUtc: true,
      ),
    );
  }

  Note _mapNote(db_schema.Note r) {
    return Note(
      id: r.id,
      title: r.title,
      body: r.body,
      folderName: r.folderName,
      folderId: r.folderId,
      collectionId: r.collectionId,
      isPinned: r.isPinned,
      isDraft: r.isDraft,
      isTemplate: r.isTemplate,
      isJournalEntry: r.isJournalEntry,
      journalDate: r.journalDate == null
          ? null
          : LocalDate.parse(r.journalDate!),
      moodTag: r.moodTag,
      contentFormat: NoteContentFormat.values.byName(r.contentFormat),
      lastAccessedAtUtc: r.lastAccessedAtUtcMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              r.lastAccessedAtUtcMs!,
              isUtc: true,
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

  @override
  Future<List<ChangeJournalEntry>> listChangeJournal() async {
    final rows = await (db.select(
      db.changeJournalEntries,
    )..orderBy([(t) => OrderingTerm(expression: t.changedAtUtcMs)])).get();
    return rows
        .map(
          (r) => ChangeJournalEntry(
            id: r.id,
            entityType: r.entityType,
            entityId: r.entityId,
            operation: ChangeOperation.values.byName(r.operation),
            entityVersion: r.entityVersion,
            changedAtUtc: DateTime.fromMillisecondsSinceEpoch(
              r.changedAtUtcMs,
              isUtc: true,
            ),
          ),
        )
        .toList();
  }

  @override
  Future<List<AuditEvent>> listAuditEvents() async {
    final rows = await (db.select(
      db.auditEvents,
    )..orderBy([(t) => OrderingTerm(expression: t.occurredAtUtcMs)])).get();
    return rows
        .map(
          (r) => AuditEvent(
            id: r.id,
            eventType: r.eventType,
            entityType: r.entityType,
            entityId: r.entityId,
            summary: r.summary,
            occurredAtUtc: DateTime.fromMillisecondsSinceEpoch(
              r.occurredAtUtcMs,
              isUtc: true,
            ),
          ),
        )
        .toList();
  }

  @override
  Future<Map<String, List<String>>> listAllNoteTagIds() async {
    final rows = await db.select(db.noteTags).get();
    final map = <String, List<String>>{};
    for (final r in rows) {
      map.putIfAbsent(r.noteId, () => <String>[]).add(r.tagId);
    }
    return map;
  }

  @override
  Future<List<NoteInternalLink>> listAllInternalLinks() async {
    final rows = await db.select(db.noteInternalLinks).get();
    return rows
        .map(
          (r) => NoteInternalLink(
            id: r.id,
            sourceNoteId: r.sourceNoteId,
            targetNoteId: r.targetNoteId,
            createdAtUtc: DateTime.fromMillisecondsSinceEpoch(
              r.createdAtUtcMs,
              isUtc: true,
            ),
          ),
        )
        .toList();
  }
}
