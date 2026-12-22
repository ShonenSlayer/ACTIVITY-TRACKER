import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/core/validation/input_validators.dart';

enum NoteContentFormat { markdown, plainText }

enum AttachmentStorageStatus {
  recordedMetadataOnly,
  storedLocally,
  missingFile,
}

enum NoteLinkTargetKind {
  activity,
  learningItem,
  goal,
  project,
  task,
  focusSession,
  routine,
  calendarEvent,
}

enum NoteSortOrder { updatedDesc, updatedAsc, titleAsc, createdDesc }

extension NoteContentFormatLabels on NoteContentFormat {
  String get label => switch (this) {
    NoteContentFormat.markdown => 'Markdown',
    NoteContentFormat.plainText => 'Plain Text',
  };
}

extension AttachmentStorageStatusLabels on AttachmentStorageStatus {
  String get label => switch (this) {
    AttachmentStorageStatus.storedLocally => 'Available Locally',
    AttachmentStorageStatus.recordedMetadataOnly => 'Metadata Only',
    AttachmentStorageStatus.missingFile => 'Missing File',
  };
}

extension NoteSortOrderLabels on NoteSortOrder {
  String get label => switch (this) {
    NoteSortOrder.updatedDesc => 'Updated (Newest)',
    NoteSortOrder.updatedAsc => 'Updated (Oldest)',
    NoteSortOrder.titleAsc => 'Title (A–Z)',
    NoteSortOrder.createdDesc => 'Created (Newest)',
  };
}

/// Nested/hierarchical folder node for organizing [Note]s and journal entries.
final class NoteFolder {
  NoteFolder({
    required this.id,
    required String name,
    required this.lifecycle,
    this.parentFolderId,
    this.sortOrder = 0,
  }) : name = InputValidators.requireNonEmpty(name, field: 'noteFolder.name') {
    InputValidators.requireUuid(id, field: 'noteFolder.id');
    if (parentFolderId != null) {
      InputValidators.requireUuid(
        parentFolderId!,
        field: 'noteFolder.parentFolderId',
      );
    }
  }

  final String id;
  final String? parentFolderId;
  final String name;
  final int sortOrder;
  final LifecycleMetadata lifecycle;

  NoteFolder copyWith({
    String? name,
    String? parentFolderId,
    bool clearParent = false,
    int? sortOrder,
    LifecycleMetadata? lifecycle,
  }) {
    return NoteFolder(
      id: id,
      name: name ?? this.name,
      parentFolderId: clearParent
          ? null
          : (parentFolderId ?? this.parentFolderId),
      sortOrder: sortOrder ?? this.sortOrder,
      lifecycle: lifecycle ?? this.lifecycle,
    );
  }
}

/// Collection / notebook for cross-cutting note organization independent of folders.
final class NoteCollection {
  NoteCollection({
    required this.id,
    required String name,
    required this.lifecycle,
    this.description = '',
    this.sortOrder = 0,
  }) : name = InputValidators.requireNonEmpty(
         name,
         field: 'noteCollection.name',
       ) {
    InputValidators.requireUuid(id, field: 'noteCollection.id');
  }

  final String id;
  final String name;
  final String description;
  final int sortOrder;
  final LifecycleMetadata lifecycle;

  NoteCollection copyWith({
    String? name,
    String? description,
    int? sortOrder,
    LifecycleMetadata? lifecycle,
  }) {
    return NoteCollection(
      id: id,
      name: name ?? this.name,
      description: description ?? this.description,
      sortOrder: sortOrder ?? this.sortOrder,
      lifecycle: lifecycle ?? this.lifecycle,
    );
  }
}

/// Immutable version-history snapshot of a [Note].
final class NoteRevision {
  NoteRevision({
    required this.id,
    required this.noteId,
    required this.noteVersion,
    required String titleSnapshot,
    required this.bodySnapshot,
    required this.changeSummary,
    required this.createdAtUtc,
  }) : titleSnapshot = InputValidators.requireNonEmpty(
         titleSnapshot,
         field: 'noteRevision.titleSnapshot',
       ) {
    InputValidators.requireUuid(id, field: 'noteRevision.id');
    InputValidators.requireUuid(noteId, field: 'noteRevision.noteId');
  }

  final String id;
  final String noteId;
  final int noteVersion;
  final String titleSnapshot;
  final String bodySnapshot;
  final String changeSummary;
  final DateTime createdAtUtc;
}

/// Internal directional link from [sourceNoteId] to [targetNoteId] (enabling backlinks).
final class NoteInternalLink {
  NoteInternalLink({
    required this.id,
    required this.sourceNoteId,
    required this.targetNoteId,
    required this.createdAtUtc,
  }) {
    InputValidators.requireUuid(id, field: 'noteInternalLink.id');
    InputValidators.requireUuid(
      sourceNoteId,
      field: 'noteInternalLink.sourceNoteId',
    );
    InputValidators.requireUuid(
      targetNoteId,
      field: 'noteInternalLink.targetNoteId',
    );
  }

  final String id;
  final String sourceNoteId;
  final String targetNoteId;
  final DateTime createdAtUtc;
}

/// Independent note or unified journal record (never deleted when linked entities are deleted/archived).
final class Note {
  Note({
    required this.id,
    required String title,
    required this.body,
    required this.lifecycle,
    this.folderName,
    this.folderId,
    this.collectionId,
    this.isPinned = false,
    this.isDraft = false,
    this.isTemplate = false,
    this.isJournalEntry = false,
    this.journalDate,
    this.moodTag,
    this.contentFormat = NoteContentFormat.markdown,
    this.lastAccessedAtUtc,
  }) : title = InputValidators.requireNonEmpty(title, field: 'note.title') {
    InputValidators.requireUuid(id, field: 'note.id');
  }

  final String id;
  final String title;
  final String body;
  final String? folderName;
  final String? folderId;
  final String? collectionId;
  final bool isPinned;
  final bool isDraft;
  final bool isTemplate;
  final bool isJournalEntry;
  final LocalDate? journalDate;
  final String? moodTag;
  final NoteContentFormat contentFormat;
  final DateTime? lastAccessedAtUtc;
  final LifecycleMetadata lifecycle;

  Note copyWith({
    String? title,
    String? body,
    String? folderName,
    bool clearFolderName = false,
    String? folderId,
    bool clearFolderId = false,
    String? collectionId,
    bool clearCollectionId = false,
    bool? isPinned,
    bool? isDraft,
    bool? isTemplate,
    bool? isJournalEntry,
    LocalDate? journalDate,
    bool clearJournalDate = false,
    String? moodTag,
    bool clearMoodTag = false,
    NoteContentFormat? contentFormat,
    DateTime? lastAccessedAtUtc,
    LifecycleMetadata? lifecycle,
  }) {
    return Note(
      id: id,
      title: title ?? this.title,
      body: body ?? this.body,
      folderName: clearFolderName ? null : (folderName ?? this.folderName),
      folderId: clearFolderId ? null : (folderId ?? this.folderId),
      collectionId: clearCollectionId
          ? null
          : (collectionId ?? this.collectionId),
      isPinned: isPinned ?? this.isPinned,
      isDraft: isDraft ?? this.isDraft,
      isTemplate: isTemplate ?? this.isTemplate,
      isJournalEntry: isJournalEntry ?? this.isJournalEntry,
      journalDate: clearJournalDate ? null : (journalDate ?? this.journalDate),
      moodTag: clearMoodTag ? null : (moodTag ?? this.moodTag),
      contentFormat: contentFormat ?? this.contentFormat,
      lastAccessedAtUtc: lastAccessedAtUtc ?? this.lastAccessedAtUtc,
      lifecycle: lifecycle ?? this.lifecycle,
    );
  }
}

/// Legacy & interoperable daily reflection journal entry anchored to a calendar [LocalDate].
final class JournalEntry {
  JournalEntry({
    required this.id,
    required this.entryDate,
    required this.content,
    required this.lifecycle,
    this.moodTag,
  }) {
    InputValidators.requireUuid(id, field: 'journalEntry.id');
  }

  final String id;
  final LocalDate entryDate;
  final String content;
  final String? moodTag;
  final LifecycleMetadata lifecycle;
}

/// Validated file attachment metadata (no raw path traversal permitted).
final class AttachmentMetadata {
  AttachmentMetadata({
    required this.id,
    required this.fileName,
    required this.mimeType,
    required this.sizeBytes,
    required this.sha256Hex,
    required String relativeStoragePath,
    required this.createdAtUtc,
    this.noteId,
    this.storageStatus = AttachmentStorageStatus.recordedMetadataOnly,
  }) : relativeStoragePath = InputValidators.validateSafeRelativeStoragePath(
         relativeStoragePath,
       ) {
    InputValidators.requireUuid(id, field: 'attachment.id');
    InputValidators.validateAttachmentMetadata(
      fileName: fileName,
      mimeType: mimeType,
      sizeBytes: sizeBytes,
      sha256Hex: sha256Hex,
      relativeStoragePath: this.relativeStoragePath,
    );
  }

  final String id;
  final String? noteId;
  final String fileName;
  final String mimeType;
  final int sizeBytes;
  final String sha256Hex;
  final String relativeStoragePath;
  final AttachmentStorageStatus storageStatus;
  final DateTime createdAtUtc;

  AttachmentMetadata copyWith({
    AttachmentStorageStatus? storageStatus,
    String? noteId,
  }) {
    return AttachmentMetadata(
      id: id,
      noteId: noteId ?? this.noteId,
      fileName: fileName,
      mimeType: mimeType,
      sizeBytes: sizeBytes,
      sha256Hex: sha256Hex,
      relativeStoragePath: relativeStoragePath,
      storageStatus: storageStatus ?? this.storageStatus,
      createdAtUtc: createdAtUtc,
    );
  }
}

/// Typed association connecting a [Note] to one canonical target entity.
final class NoteLink {
  NoteLink({
    required this.id,
    required this.noteId,
    required this.targetKind,
    required this.targetId,
    required this.createdAtUtc,
  }) {
    InputValidators.requireUuid(id, field: 'noteLink.id');
    InputValidators.requireUuid(noteId, field: 'noteLink.noteId');
    InputValidators.requireUuid(targetId, field: 'noteLink.targetId');
  }

  final String id;
  final String noteId;
  final NoteLinkTargetKind targetKind;
  final String targetId;
  final DateTime createdAtUtc;
}
