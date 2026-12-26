import 'dart:typed_data';

import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/core/validation/input_validators.dart';
import 'package:activity_learning_tracker/domain/entities/note.dart';
import 'package:activity_learning_tracker/domain/entities/taxonomy.dart';
import 'package:activity_learning_tracker/domain/repositories/repositories.dart';
import 'package:activity_learning_tracker/domain/services/note_rich_content_codec.dart';
import 'package:activity_learning_tracker/infrastructure/attachments/attachment_storage_adapter.dart';
import 'package:crypto/crypto.dart';

enum NoteExportFormat { plainText, markdown, json, html, pdf }

enum NoteKindFilter { all, notesOnly, journalOnly, templatesOnly }

final class NoteQueryCriteria {
  const NoteQueryCriteria({
    this.searchQuery = '',
    this.kindFilter = NoteKindFilter.all,
    this.folderId,
    this.unfiledOnly = false,
    this.collectionId,
    this.tagId,
    this.pinnedOnly = false,
    this.includeArchived = false,
    this.includeDeleted = false,
    this.linkedTargetId,
    this.fromDate,
    this.toDate,
    this.sortOrder = NoteSortOrder.updatedDesc,
  });

  final String searchQuery;
  final NoteKindFilter kindFilter;
  final String? folderId;
  final bool unfiledOnly;
  final String? collectionId;
  final String? tagId;
  final bool pinnedOnly;
  final bool includeArchived;
  final bool includeDeleted;
  final String? linkedTargetId;
  final LocalDate? fromDate;
  final LocalDate? toDate;
  final NoteSortOrder sortOrder;
}

final class AttachmentUsageSummary {
  const AttachmentUsageSummary({
    required this.totalCount,
    required this.totalBytes,
    required this.missingCount,
    required this.supportsLocalDiskFiles,
  });

  final int totalCount;
  final int totalBytes;
  final int missingCount;
  final bool supportsLocalDiskFiles;
}

final class NotesDashboardSummary {
  const NotesDashboardSummary({
    required this.totalNotesCount,
    required this.journalEntriesCount,
    required this.pinnedNotesCount,
    required this.draftNotesCount,
    required this.attachmentsCount,
    required this.attachmentBytesTotal,
    required this.pinnedNoteTitles,
    required this.recentJournalLines,
    required this.recentNoteLines,
  });

  final int totalNotesCount;
  final int journalEntriesCount;
  final int pinnedNotesCount;
  final int draftNotesCount;
  final int attachmentsCount;
  final int attachmentBytesTotal;
  final List<String> pinnedNoteTitles;
  final List<String> recentJournalLines;
  final List<String> recentNoteLines;
}

/// Transactional application service coordinating Notes, Daily Journal, Folders,
/// Collections, Tags, Revision History, Backlinks, FTS5 Search, Validated
/// Attachments, and Import/Export.
final class NotesJournalService {
  const NotesJournalService({
    required this.tx,
    required this.ids,
    required this.notesRepo,
    required this.activityRepo,
    required this.attachmentStorage,
  });

  final TransactionRunner tx;
  final IdGenerator ids;
  final NoteJournalRepository notesRepo;
  final ActivityRepository activityRepo;
  final AttachmentStorageAdapter attachmentStorage;

  Future<NoteFolder> saveFolder({
    required String name,
    required DateTime nowUtc,
    NoteFolder? existing,
    String? parentFolderId,
  }) {
    return tx.runInTransaction(() async {
      final utc = nowUtc.toUtc();
      if (parentFolderId != null) {
        final all = await notesRepo.listFolders(
          includeArchived: true,
          includeDeleted: true,
        );
        if (existing != null) {
          _assertNoFolderCycle(
            allFolders: all,
            folderId: existing.id,
            candidateParentId: parentFolderId,
          );
        }
      }
      final folder = existing == null
          ? NoteFolder(
              id: ids.nextId(),
              name: name,
              parentFolderId: parentFolderId,
              lifecycle: LifecycleMetadata.created(utc),
            )
          : existing.copyWith(
              name: name,
              parentFolderId: parentFolderId,
              clearParent: parentFolderId == null,
              lifecycle: existing.lifecycle.touch(utc),
            );
      await notesRepo.saveFolder(folder);
      return folder;
    });
  }

  void _assertNoFolderCycle({
    required List<NoteFolder> allFolders,
    required String folderId,
    required String candidateParentId,
  }) {
    if (folderId == candidateParentId) {
      throw const CycleDetectedException('A folder cannot be its own parent.');
    }
    final byId = {for (final f in allFolders) f.id: f};
    String? cursor = candidateParentId;
    final visited = <String>{};
    while (cursor != null) {
      if (cursor == folderId) {
        throw const CycleDetectedException(
          'Folder move would create a circular folder hierarchy.',
        );
      }
      if (!visited.add(cursor)) break;
      cursor = byId[cursor]?.parentFolderId;
    }
  }

  Future<NoteCollection> saveCollection({
    required String name,
    required DateTime nowUtc,
    String description = '',
    NoteCollection? existing,
  }) {
    return tx.runInTransaction(() async {
      final utc = nowUtc.toUtc();
      final col = existing == null
          ? NoteCollection(
              id: ids.nextId(),
              name: name,
              description: description,
              lifecycle: LifecycleMetadata.created(utc),
            )
          : existing.copyWith(
              name: name,
              description: description,
              lifecycle: existing.lifecycle.touch(utc),
            );
      await notesRepo.saveCollection(col);
      return col;
    });
  }

  Future<Note> saveNoteWithHistory({
    required String title,
    required String body,
    required DateTime nowUtc,
    Note? existing,
    String? folderId,
    String? collectionId,
    bool isPinned = false,
    bool isDraft = false,
    bool isTemplate = false,
    bool isJournalEntry = false,
    LocalDate? journalDate,
    String? moodTag,
    NoteContentFormat contentFormat = NoteContentFormat.markdown,
    List<String>? tagIds,
    bool forceRevision = false,
    String revisionSummary = 'Edited note',
  }) {
    return tx.runInTransaction(() async {
      final utc = nowUtc.toUtc();
      final safeTitle = NoteRichContentCodec.sanitizeRichContentToSafeMarkdown(
        title,
      ).trim();
      final safeBody = NoteRichContentCodec.sanitizeRichContentToSafeMarkdown(
        body,
      );

      final savedNote = existing == null
          ? Note(
              id: ids.nextId(),
              title: safeTitle,
              body: safeBody,
              folderId: folderId,
              collectionId: collectionId,
              isPinned: isPinned,
              isDraft: isDraft,
              isTemplate: isTemplate,
              isJournalEntry: isJournalEntry,
              journalDate: journalDate,
              moodTag: moodTag,
              contentFormat: contentFormat,
              lastAccessedAtUtc: utc,
              lifecycle: LifecycleMetadata.created(utc),
            )
          : existing.copyWith(
              title: safeTitle,
              body: safeBody,
              folderId: folderId,
              clearFolderId: folderId == null,
              collectionId: collectionId,
              clearCollectionId: collectionId == null,
              isPinned: isPinned,
              isDraft: isDraft,
              isTemplate: isTemplate,
              isJournalEntry: isJournalEntry,
              journalDate: journalDate,
              clearJournalDate: !isJournalEntry && journalDate == null,
              moodTag: moodTag,
              clearMoodTag: moodTag == null || moodTag.trim().isEmpty,
              contentFormat: contentFormat,
              lastAccessedAtUtc: utc,
              lifecycle: existing.lifecycle.touch(utc),
            );

      await notesRepo.saveNote(savedNote);

      if (tagIds != null) {
        await notesRepo.setTagsForNote(
          noteId: savedNote.id,
          tagIds: tagIds,
          nowUtc: utc,
        );
      }

      // Parse & update internal links [[targetId]] to valid existing non-deleted notes.
      final stats = NoteRichContentCodec.computeStats(safeBody);
      if (stats.referencedNoteIds.isNotEmpty) {
        final allNotes = await notesRepo.listNotes(includeArchived: true);
        final validIds = {for (final n in allNotes) n.id};
        final links = [
          for (final targetId in stats.referencedNoteIds)
            if (targetId != savedNote.id && validIds.contains(targetId))
              NoteInternalLink(
                id: ids.nextId(),
                sourceNoteId: savedNote.id,
                targetNoteId: targetId,
                createdAtUtc: utc,
              ),
        ];
        await notesRepo.replaceInternalLinksForNote(
          sourceNoteId: savedNote.id,
          links: links,
        );
      } else {
        await notesRepo.replaceInternalLinksForNote(
          sourceNoteId: savedNote.id,
          links: const [],
        );
      }

      // Meaningful revision snapshot (avoid duplicate revisions on unchanged content).
      final existingRevs = await notesRepo.listRevisionsForNote(savedNote.id);
      final latestRev = existingRevs.firstOrNull;
      final contentChanged =
          latestRev == null ||
          latestRev.titleSnapshot != savedNote.title ||
          latestRev.bodySnapshot != savedNote.body;
      if (contentChanged || forceRevision) {
        await notesRepo.saveNoteRevision(
          NoteRevision(
            id: ids.nextId(),
            noteId: savedNote.id,
            noteVersion: savedNote.lifecycle.version,
            titleSnapshot: savedNote.title,
            bodySnapshot: savedNote.body,
            changeSummary: existing == null ? 'Created' : revisionSummary,
            createdAtUtc: utc,
          ),
        );
        await notesRepo.trimRevisionsForNote(savedNote.id, keepLatest: 50);
      }

      return savedNote;
    });
  }

  /// Restores an earlier revision after preserving the current version as a safeguard snapshot.
  Future<Note> restoreRevision({
    required String noteId,
    required String revisionId,
    required DateTime nowUtc,
  }) {
    return tx.runInTransaction(() async {
      final current = await notesRepo.findNoteById(noteId);
      if (current == null || current.lifecycle.deletedAtUtc != null) {
        throw NotFoundException('Note "$noteId" not found.');
      }
      final revs = await notesRepo.listRevisionsForNote(noteId);
      final target = revs.where((r) => r.id == revisionId).firstOrNull;
      if (target == null) {
        throw NotFoundException('Revision "$revisionId" not found.');
      }
      final utc = nowUtc.toUtc();
      // Preserve current state before restoring.
      await notesRepo.saveNoteRevision(
        NoteRevision(
          id: ids.nextId(),
          noteId: current.id,
          noteVersion: current.lifecycle.version,
          titleSnapshot: current.title,
          bodySnapshot: current.body,
          changeSummary: 'Preserved before restoring v${target.noteVersion}',
          createdAtUtc: utc,
        ),
      );
      final restored = current.copyWith(
        title: target.titleSnapshot,
        body: target.bodySnapshot,
        lastAccessedAtUtc: utc,
        lifecycle: current.lifecycle.touch(utc),
      );
      await notesRepo.saveNote(restored);
      await notesRepo.saveNoteRevision(
        NoteRevision(
          id: ids.nextId(),
          noteId: restored.id,
          noteVersion: restored.lifecycle.version,
          titleSnapshot: restored.title,
          bodySnapshot: restored.body,
          changeSummary: 'Restored from v${target.noteVersion}',
          createdAtUtc: utc.add(const Duration(milliseconds: 1)),
        ),
      );
      return restored;
    });
  }

  Future<Note> duplicateNote({
    required String noteId,
    required DateTime nowUtc,
    bool asTemplate = false,
    bool instantiateFromTemplate = false,
  }) {
    return tx.runInTransaction(() async {
      final src = await notesRepo.findNoteById(noteId);
      if (src == null || src.lifecycle.deletedAtUtc != null) {
        throw NotFoundException('Note "$noteId" not found.');
      }
      final srcTags = await notesRepo.listTagsForNote(noteId);
      final utc = nowUtc.toUtc();
      final nextTitle = instantiateFromTemplate
          ? src.title.replaceAll(' (Template)', '')
          : '${src.title} (Copy)';
      return saveNoteWithHistory(
        title: nextTitle,
        body: src.body,
        nowUtc: utc,
        folderId: src.folderId,
        collectionId: src.collectionId,
        isTemplate: asTemplate,
        isJournalEntry: !asTemplate && src.isJournalEntry,
        journalDate: !asTemplate ? src.journalDate : null,
        moodTag: src.moodTag,
        contentFormat: src.contentFormat,
        tagIds: srcTags.map((t) => t.id).toList(),
        forceRevision: true,
        revisionSummary: instantiateFromTemplate
            ? 'Created from template'
            : 'Duplicated from "${src.title}"',
      );
    });
  }

  Future<void> setArchiveState({
    required String noteId,
    required bool archive,
    required DateTime nowUtc,
  }) {
    return tx.runInTransaction(() async {
      final n = await notesRepo.findNoteById(noteId);
      if (n == null) throw NotFoundException('Note "$noteId" not found.');
      final lc = archive
          ? n.lifecycle.archive(nowUtc)
          : n.lifecycle.restore(nowUtc);
      await notesRepo.saveNote(n.copyWith(lifecycle: lc));
    });
  }

  Future<void> softDeleteNote(String noteId, DateTime nowUtc) {
    return tx.runInTransaction(() async {
      final n = await notesRepo.findNoteById(noteId);
      if (n == null) return;
      await notesRepo.saveNote(
        n.copyWith(lifecycle: n.lifecycle.softDelete(nowUtc)),
      );
    });
  }

  Future<void> restoreDeletedNote(String noteId, DateTime nowUtc) {
    return tx.runInTransaction(() async {
      final n = await notesRepo.findNoteById(noteId);
      if (n == null) return;
      await notesRepo.saveNote(
        n.copyWith(lifecycle: n.lifecycle.restore(nowUtc)),
      );
    });
  }

  Future<void> purgeNotePermanently(String noteId) async {
    final atts = await notesRepo.listAttachmentsForNote(noteId);
    await notesRepo.deleteNotePermanently(noteId);
    for (final a in atts) {
      await attachmentStorage.deleteFile(a.relativeStoragePath);
    }
  }

  Future<List<Note>> searchAndFilterNotes(NoteQueryCriteria criteria) async {
    final all = await notesRepo.listNotes(
      includeArchived: criteria.includeArchived || criteria.includeDeleted,
      includeDeleted: criteria.includeDeleted,
    );

    Set<String>? ftsIds;
    final q = criteria.searchQuery.trim();
    if (q.isNotEmpty) {
      if (criteria.includeDeleted) {
        // Explicit trash search scans non-FTS deleted records cleanly without exposing them in normal FTS.
        final ql = q.toLowerCase();
        ftsIds = {
          for (final n in all)
            if (n.lifecycle.deletedAtUtc != null &&
                (n.title.toLowerCase().contains(ql) ||
                    n.body.toLowerCase().contains(ql)))
              n.id,
        };
      } else {
        ftsIds = (await notesRepo.searchNoteIds(q, limit: 250)).toSet();
      }
    }

    Set<String>? linkedNoteIds;
    if (criteria.linkedTargetId != null) {
      final links = await notesRepo.listAllNoteLinks();
      linkedNoteIds = {
        for (final l in links)
          if (l.targetId == criteria.linkedTargetId) l.noteId,
      };
    }

    final tagMatchCache = <String, bool>{};
    if (criteria.tagId != null) {
      for (final n in all) {
        final noteTags = await notesRepo.listTagsForNote(n.id);
        tagMatchCache[n.id] = noteTags.any((t) => t.id == criteria.tagId);
      }
    }

    final filtered = all.where((n) {
      if (criteria.includeDeleted) {
        if (n.lifecycle.deletedAtUtc == null) return false;
      } else if (n.lifecycle.deletedAtUtc != null) {
        return false;
      }
      if (ftsIds != null && !ftsIds.contains(n.id)) return false;
      if (linkedNoteIds != null && !linkedNoteIds.contains(n.id)) return false;
      if (criteria.tagId != null && !(tagMatchCache[n.id] ?? false)) {
        return false;
      }
      switch (criteria.kindFilter) {
        case NoteKindFilter.all:
          break;
        case NoteKindFilter.notesOnly:
          if (n.isJournalEntry || n.isTemplate) return false;
        case NoteKindFilter.journalOnly:
          if (!n.isJournalEntry) return false;
        case NoteKindFilter.templatesOnly:
          if (!n.isTemplate) return false;
      }
      if (criteria.unfiledOnly) {
        if (n.folderId != null || n.collectionId != null) return false;
      }
      if (criteria.folderId != null && n.folderId != criteria.folderId) {
        return false;
      }
      if (criteria.collectionId != null &&
          n.collectionId != criteria.collectionId) {
        return false;
      }
      if (criteria.pinnedOnly && !n.isPinned) return false;
      if (criteria.fromDate != null || criteria.toDate != null) {
        final anchor =
            n.journalDate ??
            LocalDate(
              n.lifecycle.updatedAtUtc.toLocal().year,
              n.lifecycle.updatedAtUtc.toLocal().month,
              n.lifecycle.updatedAtUtc.toLocal().day,
            );
        if (criteria.fromDate != null &&
            anchor.compareTo(criteria.fromDate!) < 0) {
          return false;
        }
        if (criteria.toDate != null && anchor.compareTo(criteria.toDate!) > 0) {
          return false;
        }
      }
      return true;
    }).toList();

    filtered.sort((a, b) {
      if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
      return switch (criteria.sortOrder) {
        NoteSortOrder.updatedDesc => b.lifecycle.updatedAtUtc.compareTo(
          a.lifecycle.updatedAtUtc,
        ),
        NoteSortOrder.updatedAsc => a.lifecycle.updatedAtUtc.compareTo(
          b.lifecycle.updatedAtUtc,
        ),
        NoteSortOrder.titleAsc => a.title.toLowerCase().compareTo(
          b.title.toLowerCase(),
        ),
        NoteSortOrder.createdDesc => b.lifecycle.createdAtUtc.compareTo(
          a.lifecycle.createdAtUtc,
        ),
      };
    });
    return filtered;
  }

  /// Discovers backlinks, outgoing links, and tag-related notes for [noteId].
  Future<({List<Note> backlinks, List<Note> outgoing, List<Note> tagRelated})>
  discoverConnections(String noteId) async {
    final all = await notesRepo.listNotes();
    final byId = {for (final n in all) n.id: n};
    final outgoingLinks = await notesRepo.listOutgoingInternalLinks(noteId);
    final backLinks = await notesRepo.listBacklinksForNote(noteId);
    final myTags = (await notesRepo.listTagsForNote(noteId))
        .map((t) => t.id)
        .toSet();

    final outgoing = [
      for (final l in outgoingLinks)
        if (byId.containsKey(l.targetNoteId)) byId[l.targetNoteId]!,
    ];
    final backlinks = [
      for (final l in backLinks)
        if (byId.containsKey(l.sourceNoteId)) byId[l.sourceNoteId]!,
    ];
    final tagRelated = <Note>[];
    if (myTags.isNotEmpty) {
      for (final other in all) {
        if (other.id == noteId) continue;
        final oTags = await notesRepo.listTagsForNote(other.id);
        if (oTags.any((t) => myTags.contains(t.id))) {
          tagRelated.add(other);
        }
      }
    }
    return (backlinks: backlinks, outgoing: outgoing, tagRelated: tagRelated);
  }

  /// Attaches bytes to [noteId] using filename sanitization, SHA-256 verification,
  /// traversal protection, and disk/metadata adapter.
  Future<AttachmentMetadata> attachBytesToNote({
    required String noteId,
    required String rawFileName,
    required String mimeType,
    required List<int> bytes,
    required DateTime nowUtc,
  }) async {
    final sanitizedName = rawFileName
        .replaceAll('\\', '_')
        .replaceAll('/', '_')
        .replaceAll('..', '_')
        .replaceAll('\u0000', '')
        .trim();
    if (sanitizedName.isEmpty) {
      throw const SecurityValidationException('Invalid attachment file name.');
    }
    InputValidators.validateAttachmentUpload(
      fileName: sanitizedName,
      bytes: bytes,
    );
    final attId = ids.nextId();
    final relPath = 'notes/$noteId/${attId}_$sanitizedName';
    final digest = sha256.convert(bytes).toString();
    final storedDisk = await attachmentStorage.storeBytes(
      relativeStoragePath: relPath,
      bytes: bytes,
    );
    final meta = AttachmentMetadata(
      id: attId,
      noteId: noteId,
      fileName: sanitizedName,
      mimeType: mimeType,
      sizeBytes: bytes.length,
      sha256Hex: digest,
      relativeStoragePath: relPath,
      storageStatus: storedDisk
          ? AttachmentStorageStatus.storedLocally
          : AttachmentStorageStatus.recordedMetadataOnly,
      createdAtUtc: nowUtc.toUtc(),
    );
    await notesRepo.saveAttachmentMetadata(meta);
    return meta;
  }

  /// Verifies presence of disk-backed attachments and updates missing status cleanly.
  Future<List<AttachmentMetadata>> verifyAttachmentsForNote(
    String noteId,
  ) async {
    final list = await notesRepo.listAttachmentsForNote(noteId);
    final result = <AttachmentMetadata>[];
    for (final att in list) {
      if (att.storageStatus == AttachmentStorageStatus.recordedMetadataOnly) {
        result.add(att);
        continue;
      }
      final exists = await attachmentStorage.fileExists(
        att.relativeStoragePath,
      );
      if (exists == false &&
          att.storageStatus != AttachmentStorageStatus.missingFile) {
        final updated = att.copyWith(
          storageStatus: AttachmentStorageStatus.missingFile,
        );
        await notesRepo.saveAttachmentMetadata(updated);
        result.add(updated);
      } else if (exists == true &&
          att.storageStatus == AttachmentStorageStatus.missingFile) {
        final updated = att.copyWith(
          storageStatus: AttachmentStorageStatus.storedLocally,
        );
        await notesRepo.saveAttachmentMetadata(updated);
        result.add(updated);
      } else {
        result.add(att);
      }
    }
    return result;
  }

  /// Reads verified attachment bytes and checks SHA-256 integrity before returning.
  Future<List<int>?> readAttachmentBytesVerified(
    AttachmentMetadata attachment,
  ) async {
    final bytes = await attachmentStorage.readBytes(
      attachment.relativeStoragePath,
    );
    if (bytes == null) return null;
    final actualSha = sha256.convert(bytes).toString();
    if (actualSha != attachment.sha256Hex) {
      throw const SecurityValidationException(
        'Attachment checksum mismatch — file may be corrupted or modified externally.',
      );
    }
    return bytes;
  }

  Future<void> removeAttachment(AttachmentMetadata attachment) async {
    await notesRepo.deleteAttachmentMetadata(attachment.id);
    await attachmentStorage.deleteFile(attachment.relativeStoragePath);
  }

  Future<AttachmentUsageSummary> computeStorageUsageSummary() async {
    final all = await notesRepo.listAllAttachments();
    var bytes = 0;
    var missing = 0;
    for (final a in all) {
      bytes += a.sizeBytes;
      if (attachmentStorage.supportsLocalDiskFiles &&
          a.storageStatus == AttachmentStorageStatus.storedLocally) {
        final exists = await attachmentStorage.fileExists(
          a.relativeStoragePath,
        );
        if (exists == false) missing++;
      } else if (a.storageStatus == AttachmentStorageStatus.missingFile) {
        missing++;
      }
    }
    return AttachmentUsageSummary(
      totalCount: all.length,
      totalBytes: bytes,
      missingCount: missing,
      supportsLocalDiskFiles: attachmentStorage.supportsLocalDiskFiles,
    );
  }

  Future<String> exportNotes({
    required List<String> noteIds,
    required NoteExportFormat format,
  }) async {
    final notes = <Note>[];
    for (final id in noteIds) {
      final n = await notesRepo.findNoteById(id);
      if (n != null && n.lifecycle.deletedAtUtc == null) {
        notes.add(n);
      }
    }
    if (format == NoteExportFormat.html) {
      return NoteRichContentCodec.toSanitizedHtml(notes);
    }
    final folders = {
      for (final f in await notesRepo.listFolders()) f.id: f.name,
    };
    final collections = {
      for (final c in await notesRepo.listCollections()) c.id: c.name,
    };
    final tagsMap = <String, List<String>>{};
    final revsMap = <String, List<NoteRevision>>{};
    final attsMap = <String, List<AttachmentMetadata>>{};
    for (final n in notes) {
      tagsMap[n.id] = (await notesRepo.listTagsForNote(n.id))
          .map((t) => t.name)
          .toList();
      revsMap[n.id] = await notesRepo.listRevisionsForNote(n.id);
      attsMap[n.id] = await notesRepo.listAttachmentsForNote(n.id);
    }
    switch (format) {
      case NoteExportFormat.plainText:
        return notes.map(NoteRichContentCodec.toPlainText).join('\n\n---\n\n');
      case NoteExportFormat.markdown:
        return [
          for (final n in notes)
            NoteRichContentCodec.toMarkdownWithFrontmatter(
              n,
              tagNames: tagsMap[n.id] ?? const [],
              folderName: folders[n.folderId] ?? n.folderName,
              collectionName: collections[n.collectionId],
            ),
        ].join('\n\n');
      case NoteExportFormat.json:
        return NoteRichContentCodec.toStructuredJson(
          notes: notes,
          tagsByNoteId: tagsMap,
          folderNamesById: folders,
          collectionNamesById: collections,
          revisionsByNoteId: revsMap,
          attachmentsByNoteId: attsMap,
        );
      case NoteExportFormat.html:
        return NoteRichContentCodec.toSanitizedHtml(notes);
      case NoteExportFormat.pdf:
        return 'PDF Document Ready (${notes.length} note(s)). Use Save PDF File to write a %PDF-1.4 document locally.';
    }
  }

  Future<Uint8List> exportNotesPdfBytes({required List<String> noteIds}) async {
    final notes = <Note>[];
    for (final id in noteIds) {
      final n = await notesRepo.findNoteById(id);
      if (n != null && n.lifecycle.deletedAtUtc == null) {
        notes.add(n);
      }
    }
    final folders = {
      for (final f in await notesRepo.listFolders()) f.id: f.name,
    };
    final tagsMap = <String, List<String>>{};
    for (final n in notes) {
      tagsMap[n.id] = (await notesRepo.listTagsForNote(n.id))
          .map((t) => t.name)
          .toList();
    }
    return NoteRichContentCodec.toPdfBytes(
      notes: notes,
      tagsByNoteId: tagsMap,
      folderNamesById: folders,
    );
  }

  Future<NoteImportPreview> previewImport({
    required String rawPayload,
    required DateTime nowUtc,
  }) async {
    final existing = await notesRepo.listNotes(includeArchived: true);
    final lowerTitles = {for (final n in existing) n.title.toLowerCase()};
    return NoteRichContentCodec.parseImportPreview(
      rawPayload: rawPayload,
      ids: ids,
      existingLowerTitles: lowerTitles,
      nowUtc: nowUtc,
    );
  }

  Future<int> commitImport({
    required List<NoteImportCandidate> candidates,
    required NoteImportDuplicatePolicy duplicatePolicy,
    required DateTime nowUtc,
    String? targetFolderId,
    String? targetCollectionId,
  }) {
    return tx.runInTransaction(() async {
      final utc = nowUtc.toUtc();
      final existingTags = await activityRepo.listTags();
      final tagIdByLower = {
        for (final t in existingTags) t.name.toLowerCase(): t.id,
      };
      var importedCount = 0;

      for (final c in candidates) {
        if (c.isDuplicateTitle &&
            duplicatePolicy == NoteImportDuplicatePolicy.skipDuplicates) {
          continue;
        }
        final noteTitle = c.isDuplicateTitle
            ? '${c.note.title} (Imported)'
            : c.note.title;
        final resolvedTagIds = <String>[];
        for (final tName in c.tagNames) {
          final key = tName.toLowerCase();
          var tagId = tagIdByLower[key];
          if (tagId == null) {
            tagId = ids.nextId();
            await activityRepo.saveTag(
              Tag(id: tagId, name: tName, createdAtUtc: utc),
            );
            tagIdByLower[key] = tagId;
          }
          resolvedTagIds.add(tagId);
        }
        await saveNoteWithHistory(
          title: noteTitle,
          body: c.note.body,
          nowUtc: utc,
          folderId: targetFolderId,
          collectionId: targetCollectionId,
          isPinned: c.note.isPinned,
          isDraft: c.note.isDraft,
          isTemplate: c.note.isTemplate,
          isJournalEntry: c.note.isJournalEntry,
          journalDate: c.note.journalDate,
          moodTag: c.note.moodTag,
          contentFormat: c.note.contentFormat,
          tagIds: resolvedTagIds,
          forceRevision: true,
          revisionSummary: 'Imported',
        );
        importedCount++;
      }
      return importedCount;
    });
  }

  Future<NotesDashboardSummary> computeDashboardSummary() async {
    final activeNotes = await notesRepo.listNotes();
    final usage = await computeStorageUsageSummary();
    final pinned = activeNotes
        .where((n) => n.isPinned)
        .map((n) => n.title)
        .take(4)
        .toList();
    final journals = activeNotes.where((n) => n.isJournalEntry).toList();
    final recentJournalLines = journals
        .take(3)
        .map(
          (j) =>
              'Journal ${j.journalDate?.toIsoDate() ?? ''}: ${j.title}${j.moodTag != null ? ' [${j.moodTag}]' : ''}',
        )
        .toList();
    final recentNoteLines = activeNotes
        .where((n) => !n.isJournalEntry)
        .take(4)
        .map((n) => 'Note: ${n.title}')
        .toList();

    return NotesDashboardSummary(
      totalNotesCount: activeNotes.where((n) => !n.isJournalEntry).length,
      journalEntriesCount: journals.length,
      pinnedNotesCount: activeNotes.where((n) => n.isPinned).length,
      draftNotesCount: activeNotes.where((n) => n.isDraft).length,
      attachmentsCount: usage.totalCount,
      attachmentBytesTotal: usage.totalBytes,
      pinnedNoteTitles: pinned,
      recentJournalLines: recentJournalLines,
      recentNoteLines: recentNoteLines,
    );
  }
}
