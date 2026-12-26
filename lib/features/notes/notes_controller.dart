import 'dart:async';
import 'dart:typed_data';

import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/application/services/notes_journal_service.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/automation.dart';
import 'package:activity_learning_tracker/domain/entities/calendar_reminder.dart';
import 'package:activity_learning_tracker/domain/entities/focus.dart';
import 'package:activity_learning_tracker/domain/entities/goal.dart';
import 'package:activity_learning_tracker/domain/entities/learning.dart';
import 'package:activity_learning_tracker/domain/entities/note.dart';
import 'package:activity_learning_tracker/domain/entities/project_task.dart';
import 'package:activity_learning_tracker/domain/entities/routine.dart';
import 'package:activity_learning_tracker/domain/entities/taxonomy.dart';
import 'package:activity_learning_tracker/domain/services/note_rich_content_codec.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_activity_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_calendar_reminder_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_focus_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_goal_project_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_learning_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_note_journal_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_routine_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum NotesWorkspaceTab {
  notes('Notes'),
  journal('Daily Journal'),
  templates('Templates'),
  trash('Trash');

  const NotesWorkspaceTab(this.label);
  final String label;
}

enum NotesAutosavePhase {
  clean('Ready'),
  dirty('Editing...'),
  saving('Saving...'),
  saved('Saved Locally'),
  failed('Save Failed'),
  conflict('Version Conflict');

  const NotesAutosavePhase(this.label);
  final String label;
}

enum NotesEditorMode {
  edit('Edit'),
  split('Split'),
  preview('Reader');

  const NotesEditorMode(this.label);
  final String label;
}

final class NotesWorkspaceState {
  const NotesWorkspaceState({
    required this.journalDate,
    this.isLoading = false,
    this.activeTab = NotesWorkspaceTab.notes,
    this.editorMode = NotesEditorMode.split,
    this.autosavePhase = NotesAutosavePhase.clean,
    this.autosaveError,
    this.notes = const [],
    this.allActiveNotes = const [],
    this.selectedNoteId,
    this.pendingDraftNoteId,
    this.pendingDraftTitle,
    this.pendingDraftBody,
    this.selectedFolderId,
    this.unfiledOnly = false,
    this.selectedCollectionId,
    this.selectedTagId,
    this.pinnedOnly = false,
    this.includeArchived = false,
    this.searchQuery = '',
    this.sortOrder = NoteSortOrder.updatedDesc,
    this.filterFromDate,
    this.filterToDate,
    this.linkedTargetFilterId,
    this.selectedBulkIds = const {},
    this.folders = const [],
    this.collections = const [],
    this.tags = const [],
    this.selectedNoteTags = const [],
    this.revisions = const [],
    this.attachments = const [],
    this.storageUsage,
    this.backlinks = const [],
    this.outgoingLinks = const [],
    this.tagRelatedNotes = const [],
    this.entityLinks = const [],
    this.activities = const [],
    this.learningItems = const [],
    this.goals = const [],
    this.projects = const [],
    this.tasks = const [],
    this.focusSessions = const [],
    this.routines = const [],
    this.calendarEvents = const [],
    this.infoBanner,
    this.errorMessage,
  });

  final bool isLoading;
  final NotesWorkspaceTab activeTab;
  final NotesEditorMode editorMode;
  final NotesAutosavePhase autosavePhase;
  final String? autosaveError;
  final List<Note> notes;
  final List<Note> allActiveNotes;
  final String? selectedNoteId;
  final String? pendingDraftNoteId;
  final String? pendingDraftTitle;
  final String? pendingDraftBody;
  final String? selectedFolderId;
  final bool unfiledOnly;
  final String? selectedCollectionId;
  final String? selectedTagId;
  final bool pinnedOnly;
  final bool includeArchived;
  final String searchQuery;
  final NoteSortOrder sortOrder;
  final LocalDate journalDate;
  final LocalDate? filterFromDate;
  final LocalDate? filterToDate;
  final String? linkedTargetFilterId;
  final Set<String> selectedBulkIds;
  final List<NoteFolder> folders;
  final List<NoteCollection> collections;
  final List<Tag> tags;
  final List<Tag> selectedNoteTags;
  final List<NoteRevision> revisions;
  final List<AttachmentMetadata> attachments;
  final AttachmentUsageSummary? storageUsage;
  final List<Note> backlinks;
  final List<Note> outgoingLinks;
  final List<Note> tagRelatedNotes;
  final List<NoteLink> entityLinks;
  final List<ActivityDefinition> activities;
  final List<LearningItem> learningItems;
  final List<Goal> goals;
  final List<Project> projects;
  final List<TaskItem> tasks;
  final List<FocusSession> focusSessions;
  final List<RoutineTemplate> routines;
  final List<CalendarEventEntry> calendarEvents;
  final String? infoBanner;
  final String? errorMessage;

  Note? get selectedNote {
    final id = selectedNoteId;
    if (id == null) return null;
    for (final n in notes) {
      if (n.id == id) return n;
    }
    for (final n in allActiveNotes) {
      if (n.id == id) return n;
    }
    return null;
  }

  /// Counts journal entries per ISO day for calendar highlighting.
  Map<LocalDate, int> get journalCountsByDate {
    final counts = <LocalDate, int>{};
    for (final n in allActiveNotes) {
      if (!n.isJournalEntry || n.journalDate == null) continue;
      counts[n.journalDate!] = (counts[n.journalDate!] ?? 0) + 1;
    }
    return counts;
  }

  /// Notes shown when viewing the Daily Journal selected date (or date range/search).
  List<Note> get journalEntriesForSelectedView {
    if (activeTab != NotesWorkspaceTab.journal) return const [];
    if (searchQuery.trim().isNotEmpty ||
        filterFromDate != null ||
        filterToDate != null) {
      return notes;
    }
    return notes
        .where((n) => n.isJournalEntry && n.journalDate == journalDate)
        .toList();
  }

  NotesWorkspaceState copyWith({
    bool? isLoading,
    NotesWorkspaceTab? activeTab,
    NotesEditorMode? editorMode,
    NotesAutosavePhase? autosavePhase,
    String? autosaveError,
    bool clearAutosaveError = false,
    List<Note>? notes,
    List<Note>? allActiveNotes,
    String? selectedNoteId,
    bool clearSelectedNote = false,
    String? pendingDraftNoteId,
    String? pendingDraftTitle,
    String? pendingDraftBody,
    bool clearPendingDraft = false,
    String? selectedFolderId,
    bool clearSelectedFolder = false,
    bool? unfiledOnly,
    String? selectedCollectionId,
    bool clearSelectedCollection = false,
    String? selectedTagId,
    bool clearSelectedTag = false,
    bool? pinnedOnly,
    bool? includeArchived,
    String? searchQuery,
    NoteSortOrder? sortOrder,
    LocalDate? journalDate,
    LocalDate? filterFromDate,
    bool clearFilterFromDate = false,
    LocalDate? filterToDate,
    bool clearFilterToDate = false,
    String? linkedTargetFilterId,
    bool clearLinkedTargetFilter = false,
    Set<String>? selectedBulkIds,
    List<NoteFolder>? folders,
    List<NoteCollection>? collections,
    List<Tag>? tags,
    List<Tag>? selectedNoteTags,
    List<NoteRevision>? revisions,
    List<AttachmentMetadata>? attachments,
    AttachmentUsageSummary? storageUsage,
    List<Note>? backlinks,
    List<Note>? outgoingLinks,
    List<Note>? tagRelatedNotes,
    List<NoteLink>? entityLinks,
    List<ActivityDefinition>? activities,
    List<LearningItem>? learningItems,
    List<Goal>? goals,
    List<Project>? projects,
    List<TaskItem>? tasks,
    List<FocusSession>? focusSessions,
    List<RoutineTemplate>? routines,
    List<CalendarEventEntry>? calendarEvents,
    String? infoBanner,
    bool clearInfoBanner = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return NotesWorkspaceState(
      isLoading: isLoading ?? this.isLoading,
      activeTab: activeTab ?? this.activeTab,
      editorMode: editorMode ?? this.editorMode,
      autosavePhase: autosavePhase ?? this.autosavePhase,
      autosaveError: clearAutosaveError
          ? null
          : (autosaveError ?? this.autosaveError),
      notes: notes ?? this.notes,
      allActiveNotes: allActiveNotes ?? this.allActiveNotes,
      selectedNoteId: clearSelectedNote
          ? null
          : (selectedNoteId ?? this.selectedNoteId),
      pendingDraftNoteId: clearPendingDraft
          ? null
          : (pendingDraftNoteId ?? this.pendingDraftNoteId),
      pendingDraftTitle: clearPendingDraft
          ? null
          : (pendingDraftTitle ?? this.pendingDraftTitle),
      pendingDraftBody: clearPendingDraft
          ? null
          : (pendingDraftBody ?? this.pendingDraftBody),
      selectedFolderId: clearSelectedFolder
          ? null
          : (selectedFolderId ?? this.selectedFolderId),
      unfiledOnly: unfiledOnly ?? this.unfiledOnly,
      selectedCollectionId: clearSelectedCollection
          ? null
          : (selectedCollectionId ?? this.selectedCollectionId),
      selectedTagId: clearSelectedTag
          ? null
          : (selectedTagId ?? this.selectedTagId),
      pinnedOnly: pinnedOnly ?? this.pinnedOnly,
      includeArchived: includeArchived ?? this.includeArchived,
      searchQuery: searchQuery ?? this.searchQuery,
      sortOrder: sortOrder ?? this.sortOrder,
      journalDate: journalDate ?? this.journalDate,
      filterFromDate: clearFilterFromDate
          ? null
          : (filterFromDate ?? this.filterFromDate),
      filterToDate: clearFilterToDate
          ? null
          : (filterToDate ?? this.filterToDate),
      linkedTargetFilterId: clearLinkedTargetFilter
          ? null
          : (linkedTargetFilterId ?? this.linkedTargetFilterId),
      selectedBulkIds: selectedBulkIds ?? this.selectedBulkIds,
      folders: folders ?? this.folders,
      collections: collections ?? this.collections,
      tags: tags ?? this.tags,
      selectedNoteTags: selectedNoteTags ?? this.selectedNoteTags,
      revisions: revisions ?? this.revisions,
      attachments: attachments ?? this.attachments,
      storageUsage: storageUsage ?? this.storageUsage,
      backlinks: backlinks ?? this.backlinks,
      outgoingLinks: outgoingLinks ?? this.outgoingLinks,
      tagRelatedNotes: tagRelatedNotes ?? this.tagRelatedNotes,
      entityLinks: entityLinks ?? this.entityLinks,
      activities: activities ?? this.activities,
      learningItems: learningItems ?? this.learningItems,
      goals: goals ?? this.goals,
      projects: projects ?? this.projects,
      tasks: tasks ?? this.tasks,
      focusSessions: focusSessions ?? this.focusSessions,
      routines: routines ?? this.routines,
      calendarEvents: calendarEvents ?? this.calendarEvents,
      infoBanner: clearInfoBanner ? null : (infoBanner ?? this.infoBanner),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final class NotesController extends Notifier<NotesWorkspaceState> {
  static const UuidV4Generator _ids = UuidV4Generator();
  Timer? _autosaveTimer;
  int _saveGeneration = 0;

  @override
  NotesWorkspaceState build() {
    ref.onDispose(() {
      _autosaveTimer?.cancel();
      _autosaveTimer = null;
    });
    final storageKey = ref.watch(
      storageBootstrapProvider.select((s) => (s.phase, s.database)),
    );
    final now = DateTime.now();
    final today = LocalDate(now.year, now.month, now.day);
    final initial = NotesWorkspaceState(
      journalDate: today,
      isLoading:
          storageKey.$1 == StorageInitPhase.ready && storageKey.$2 != null,
    );
    if (storageKey.$1 == StorageInitPhase.ready && storageKey.$2 != null) {
      Future.microtask(reload);
    }
    return initial;
  }

  ({
    NotesJournalService service,
    DriftNoteJournalRepository notesRepo,
    DriftActivityRepository actRepo,
    DriftLearningRepository learnRepo,
    DriftGoalProjectRepository planRepo,
    DriftFocusRepository focusRepo,
    DriftRoutineRepository routineRepo,
    DriftCalendarReminderRepository calRepo,
  })?
  _wired() {
    final db = ref.read(storageBootstrapProvider).database;
    if (db == null) return null;
    return (
      service: createNotesJournalService(
        db,
        attachmentStorage: ref.read(attachmentStorageOverrideProvider),
      ),
      notesRepo: DriftNoteJournalRepository(db, _ids),
      actRepo: DriftActivityRepository(db, _ids),
      learnRepo: DriftLearningRepository(db, _ids),
      planRepo: DriftGoalProjectRepository(db, _ids),
      focusRepo: DriftFocusRepository(db, _ids),
      routineRepo: DriftRoutineRepository(db, _ids),
      calRepo: DriftCalendarReminderRepository(db, _ids),
    );
  }

  NoteQueryCriteria _buildCriteria() {
    final kind = switch (state.activeTab) {
      NotesWorkspaceTab.notes => NoteKindFilter.notesOnly,
      NotesWorkspaceTab.journal => NoteKindFilter.journalOnly,
      NotesWorkspaceTab.templates => NoteKindFilter.templatesOnly,
      NotesWorkspaceTab.trash => NoteKindFilter.all,
    };
    return NoteQueryCriteria(
      searchQuery: state.searchQuery,
      kindFilter: kind,
      folderId: state.activeTab == NotesWorkspaceTab.notes
          ? state.selectedFolderId
          : null,
      unfiledOnly:
          state.activeTab == NotesWorkspaceTab.notes && state.unfiledOnly,
      collectionId: state.activeTab == NotesWorkspaceTab.notes
          ? state.selectedCollectionId
          : null,
      tagId: state.selectedTagId,
      pinnedOnly: state.pinnedOnly,
      includeArchived: state.includeArchived,
      includeDeleted: state.activeTab == NotesWorkspaceTab.trash,
      linkedTargetId: state.linkedTargetFilterId,
      fromDate: state.filterFromDate,
      toDate: state.filterToDate,
      sortOrder: state.sortOrder,
    );
  }

  Future<void> reload({String? selectNoteId}) async {
    final wired = _wired();
    if (wired == null) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final criteria = _buildCriteria();
      final filteredNotes = await wired.service.searchAndFilterNotes(criteria);
      final allActive = await wired.notesRepo.listNotes(
        includeArchived: true,
        includeDeleted: false,
      );
      final folders = await wired.notesRepo.listFolders(
        includeArchived: state.includeArchived,
        includeDeleted: false,
      );
      final collections = await wired.notesRepo.listCollections(
        includeArchived: state.includeArchived,
        includeDeleted: false,
      );
      final tags = await wired.actRepo.listTags();
      final storageUsage = await wired.service.computeStorageUsageSummary();

      final activities = await wired.actRepo.listActivities(
        includeArchived: true,
      );
      final learning = await wired.learnRepo.listLearningItems(
        includeArchived: true,
      );
      final goals = await wired.planRepo.listGoals(includeArchived: true);
      final projects = await wired.planRepo.listProjects(includeArchived: true);
      final tasks = await wired.planRepo.listTasks(includeArchived: true);
      final focusSessions = await wired.focusRepo.listAllFocusSessions(
        includeArchived: true,
      );
      final routines = await wired.routineRepo.listRoutineTemplates(
        includeArchived: true,
      );
      final calendarEvents = await wired.calRepo.listCalendarEvents(
        includeArchived: true,
      );

      final visibleFiltered = state.activeTab == NotesWorkspaceTab.trash
          ? filteredNotes
                .where((n) => n.lifecycle.deletedAtUtc != null)
                .toList()
          : filteredNotes;

      String? targetSelection = selectNoteId ?? state.selectedNoteId;
      if (targetSelection != null &&
          !visibleFiltered.any((n) => n.id == targetSelection)) {
        if (state.activeTab == NotesWorkspaceTab.journal) {
          final dayEntries = visibleFiltered
              .where(
                (n) => n.isJournalEntry && n.journalDate == state.journalDate,
              )
              .toList();
          targetSelection = dayEntries.firstOrNull?.id;
        } else {
          targetSelection = visibleFiltered.firstOrNull?.id;
        }
      }
      targetSelection ??= state.activeTab == NotesWorkspaceTab.journal
          ? visibleFiltered
                .where(
                  (n) => n.isJournalEntry && n.journalDate == state.journalDate,
                )
                .firstOrNull
                ?.id
          : visibleFiltered.firstOrNull?.id;

      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        notes: visibleFiltered,
        allActiveNotes: allActive,
        selectedNoteId: targetSelection,
        clearSelectedNote: targetSelection == null,
        folders: folders,
        collections: collections,
        tags: tags,
        storageUsage: storageUsage,
        activities: activities,
        learningItems: learning,
        goals: goals,
        projects: projects,
        tasks: tasks,
        focusSessions: focusSessions,
        routines: routines,
        calendarEvents: calendarEvents,
      );
      if (targetSelection != null) {
        await _loadDetailsForNote(wired, targetSelection);
      } else {
        state = state.copyWith(
          selectedNoteTags: const [],
          revisions: const [],
          attachments: const [],
          backlinks: const [],
          outgoingLinks: const [],
          tagRelatedNotes: const [],
          entityLinks: const [],
        );
      }
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Unable to load Notes & Journal: $e',
      );
    }
  }

  Future<void> _loadDetailsForNote(
    ({
      NotesJournalService service,
      DriftNoteJournalRepository notesRepo,
      DriftActivityRepository actRepo,
      DriftLearningRepository learnRepo,
      DriftGoalProjectRepository planRepo,
      DriftFocusRepository focusRepo,
      DriftRoutineRepository routineRepo,
      DriftCalendarReminderRepository calRepo,
    })
    wired,
    String noteId,
  ) async {
    final noteTags = await wired.notesRepo.listTagsForNote(noteId);
    final revisions = await wired.notesRepo.listRevisionsForNote(noteId);
    final attachments = await wired.service.verifyAttachmentsForNote(noteId);
    final connections = await wired.service.discoverConnections(noteId);
    final entityLinks = await wired.notesRepo.listLinksForNote(noteId);
    if (!ref.mounted) return;
    state = state.copyWith(
      selectedNoteTags: noteTags,
      revisions: revisions,
      attachments: attachments,
      backlinks: connections.backlinks,
      outgoingLinks: connections.outgoing,
      tagRelatedNotes: connections.tagRelated,
      entityLinks: entityLinks,
    );
  }

  void setEditorMode(NotesEditorMode mode) {
    state = state.copyWith(editorMode: mode);
  }

  Future<void> setTab(NotesWorkspaceTab tab) async {
    await flushPendingAutosaveIfDirty();
    state = state.copyWith(
      activeTab: tab,
      selectedBulkIds: const {},
      clearInfoBanner: true,
    );
    await reload();
  }

  Future<void> selectNote(String? noteId) async {
    if (noteId == state.selectedNoteId) return;
    await flushPendingAutosaveIfDirty();
    state = state.copyWith(
      selectedNoteId: noteId,
      clearSelectedNote: noteId == null,
      autosavePhase: NotesAutosavePhase.clean,
      clearAutosaveError: true,
      clearPendingDraft: true,
    );
    final wired = _wired();
    if (wired != null && noteId != null) {
      await _loadDetailsForNote(wired, noteId);
    }
  }

  Future<void> setSearchQuery(String query) async {
    state = state.copyWith(searchQuery: query);
    await reload();
  }

  Future<void> setFolderFilter({
    String? folderId,
    bool unfiledOnly = false,
  }) async {
    state = state.copyWith(
      selectedFolderId: folderId,
      clearSelectedFolder: folderId == null,
      unfiledOnly: unfiledOnly,
    );
    await reload();
  }

  Future<void> setCollectionFilter(String? collectionId) async {
    state = state.copyWith(
      selectedCollectionId: collectionId,
      clearSelectedCollection: collectionId == null,
    );
    await reload();
  }

  Future<void> setTagFilter(String? tagId) async {
    state = state.copyWith(
      selectedTagId: tagId,
      clearSelectedTag: tagId == null,
    );
    await reload();
  }

  Future<void> setPinnedOnly(bool value) async {
    state = state.copyWith(pinnedOnly: value);
    await reload();
  }

  Future<void> setIncludeArchived(bool value) async {
    state = state.copyWith(includeArchived: value);
    await reload();
  }

  Future<void> setSortOrder(NoteSortOrder order) async {
    state = state.copyWith(sortOrder: order);
    await reload();
  }

  Future<void> setLinkedTargetFilter(String? targetId) async {
    state = state.copyWith(
      linkedTargetFilterId: targetId,
      clearLinkedTargetFilter: targetId == null,
    );
    await reload();
  }

  Future<void> setJournalDate(LocalDate date) async {
    await flushPendingAutosaveIfDirty();
    state = state.copyWith(journalDate: date);
    await reload();
  }

  Future<void> setJournalDateRange({LocalDate? from, LocalDate? to}) async {
    state = state.copyWith(
      filterFromDate: from,
      clearFilterFromDate: from == null,
      filterToDate: to,
      clearFilterToDate: to == null,
    );
    await reload();
  }

  void clearFilters() {
    state = state.copyWith(
      searchQuery: '',
      clearSelectedFolder: true,
      unfiledOnly: false,
      clearSelectedCollection: true,
      clearSelectedTag: true,
      pinnedOnly: false,
      includeArchived: false,
      clearFilterFromDate: true,
      clearFilterToDate: true,
      clearLinkedTargetFilter: true,
      sortOrder: NoteSortOrder.updatedDesc,
    );
    unawaited(reload());
  }

  /// Creates a quick note immediately without requiring a folder, tag, or template.
  Future<Note?> createQuickNote({
    String title = 'Untitled Note',
    String body = '',
    bool isJournalEntry = false,
    LocalDate? journalDate,
    String? moodTag,
    bool isTemplate = false,
    bool isDraft = false,
  }) async {
    final wired = _wired();
    if (wired == null) return null;
    await flushPendingAutosaveIfDirty();
    try {
      final nowUtc = DateTime.now().toUtc();
      final effectiveDate = isJournalEntry
          ? (journalDate ?? state.journalDate)
          : null;
      final created = await wired.service.saveNoteWithHistory(
        title: title,
        body: body,
        nowUtc: nowUtc,
        folderId: isJournalEntry ? null : state.selectedFolderId,
        collectionId: isJournalEntry ? null : state.selectedCollectionId,
        isDraft: isDraft,
        isTemplate: isTemplate,
        isJournalEntry: isJournalEntry,
        journalDate: effectiveDate,
        moodTag: moodTag,
        forceRevision: true,
        revisionSummary: isJournalEntry
            ? 'Created journal entry'
            : 'Created note',
      );
      await dispatchAutomationTrigger(
        ref,
        triggerType: AutomationTriggerType.noteCreated,
        triggerEventId: created.id,
        eventContext: <String, dynamic>{
          'entityType': 'note',
          'entityId': created.id,
          'status': 'created',
        },
      );
      await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
      if (!ref.mounted) return null;
      final targetTab = isTemplate
          ? NotesWorkspaceTab.templates
          : (isJournalEntry
                ? NotesWorkspaceTab.journal
                : NotesWorkspaceTab.notes);
      state = state.copyWith(
        activeTab: targetTab,
        journalDate: effectiveDate ?? state.journalDate,
        autosavePhase: NotesAutosavePhase.saved,
        clearAutosaveError: true,
        clearPendingDraft: true,
        infoBanner: isJournalEntry
            ? 'Created journal entry for ${effectiveDate!.toIsoDate()}.'
            : 'Created note "${created.title}".',
      );
      await reload(selectNoteId: created.id);
      return created;
    } catch (e) {
      if (!ref.mounted) return null;
      state = state.copyWith(errorMessage: e.toString());
      return null;
    }
  }

  /// Creates a note contextually linked to an existing module record.
  Future<Note?> createNoteLinkedToEntity({
    required NoteLinkTargetKind kind,
    required String targetId,
    required String targetLabel,
  }) async {
    final wired = _wired();
    if (wired == null) return null;
    final created = await createQuickNote(
      title: 'Notes: $targetLabel',
      body: '## Context\nLinked to **$targetLabel**\n\n',
    );
    if (created != null) {
      await addEntityLink(noteId: created.id, kind: kind, targetId: targetId);
    }
    return created;
  }

  /// Schedules a debounced autosave (800ms) while preserving unsaved draft buffers.
  void scheduleAutosave({
    required Note note,
    required String draftTitle,
    required String draftBody,
  }) {
    _autosaveTimer?.cancel();
    final effectiveTitle = draftTitle.trim().isEmpty
        ? note.title
        : draftTitle.trim();
    state = state.copyWith(
      autosavePhase: NotesAutosavePhase.dirty,
      clearAutosaveError: true,
      pendingDraftNoteId: note.id,
      pendingDraftTitle: effectiveTitle,
      pendingDraftBody: draftBody,
    );
    final gen = ++_saveGeneration;
    _autosaveTimer = Timer(const Duration(milliseconds: 800), () {
      if (!ref.mounted || gen != _saveGeneration) return;
      unawaited(
        saveEditedNote(
          note: note,
          title: effectiveTitle,
          body: draftBody,
          forceRevision: false,
          revisionSummary: 'Autosaved changes',
        ),
      );
    });
  }

  Future<void> flushPendingAutosaveIfDirty() async {
    _autosaveTimer?.cancel();
    _autosaveTimer = null;
    final draftId = state.pendingDraftNoteId;
    final draftTitle = state.pendingDraftTitle;
    final draftBody = state.pendingDraftBody;
    if (state.autosavePhase != NotesAutosavePhase.dirty ||
        draftId == null ||
        draftTitle == null ||
        draftBody == null) {
      return;
    }
    final note = state.selectedNote;
    if (note == null || note.id != draftId) return;
    await saveEditedNote(
      note: note,
      title: draftTitle,
      body: draftBody,
      forceRevision: false,
      revisionSummary: 'Flushed pending edits',
    );
  }

  Future<bool> saveEditedNote({
    required Note note,
    required String title,
    required String body,
    String? folderId,
    bool updateFolder = false,
    String? collectionId,
    bool updateCollection = false,
    bool? isPinned,
    bool? isDraft,
    bool? isTemplate,
    String? moodTag,
    bool clearMood = false,
    NoteContentFormat? contentFormat,
    bool forceRevision = true,
    String revisionSummary = 'Saved note',
    bool ignoreVersionConflict = false,
  }) async {
    final wired = _wired();
    if (wired == null) return false;
    _autosaveTimer?.cancel();
    _autosaveTimer = null;
    state = state.copyWith(
      autosavePhase: NotesAutosavePhase.saving,
      clearAutosaveError: true,
    );
    try {
      final freshStored = await wired.notesRepo.findNoteById(note.id);
      if (freshStored != null &&
          !ignoreVersionConflict &&
          freshStored.lifecycle.version != note.lifecycle.version) {
        state = state.copyWith(
          autosavePhase: NotesAutosavePhase.conflict,
          autosaveError:
              'Stored version ${freshStored.lifecycle.version} differs from editing version ${note.lifecycle.version}.',
          pendingDraftNoteId: note.id,
          pendingDraftTitle: title,
          pendingDraftBody: body,
        );
        return false;
      }

      final base = freshStored ?? note;
      final effectiveFolderId = updateFolder ? folderId : base.folderId;
      final effectiveCollectionId = updateCollection
          ? collectionId
          : base.collectionId;
      final updated = await wired.service.saveNoteWithHistory(
        title: title.trim().isEmpty ? base.title : title.trim(),
        body: body,
        nowUtc: DateTime.now().toUtc(),
        existing: base,
        folderId: effectiveFolderId,
        collectionId: effectiveCollectionId,
        isPinned: isPinned ?? base.isPinned,
        isDraft: isDraft ?? base.isDraft,
        isTemplate: isTemplate ?? base.isTemplate,
        isJournalEntry: base.isJournalEntry,
        journalDate: base.journalDate,
        moodTag: clearMood ? null : (moodTag ?? base.moodTag),
        contentFormat: contentFormat ?? base.contentFormat,
        forceRevision: forceRevision,
        revisionSummary: revisionSummary,
      );
      await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
      if (!ref.mounted) return true;
      state = state.copyWith(
        autosavePhase: NotesAutosavePhase.saved,
        clearAutosaveError: true,
        clearPendingDraft: true,
      );
      await reload(selectNoteId: updated.id);
      return true;
    } catch (e) {
      if (!ref.mounted) return false;
      state = state.copyWith(
        autosavePhase: NotesAutosavePhase.failed,
        autosaveError: e.toString(),
        pendingDraftNoteId: note.id,
        pendingDraftTitle: title,
        pendingDraftBody: body,
      );
      return false;
    }
  }

  Future<void> resolveConflictOverwrite() async {
    final note = state.selectedNote;
    final title = state.pendingDraftTitle;
    final body = state.pendingDraftBody;
    if (note == null || title == null || body == null) return;
    await saveEditedNote(
      note: note,
      title: title,
      body: body,
      forceRevision: true,
      revisionSummary: 'Conflict resolved (kept draft)',
      ignoreVersionConflict: true,
    );
  }

  Future<void> resolveConflictReload() async {
    state = state.copyWith(
      autosavePhase: NotesAutosavePhase.clean,
      clearAutosaveError: true,
      clearPendingDraft: true,
    );
    await reload();
  }

  Future<void> toggleChecklistLine(Note note, int lineIndex) async {
    final nextBody = NoteRichContentCodec.toggleChecklistAtLine(
      note.body,
      lineIndex,
    );
    if (nextBody == note.body) return;
    await saveEditedNote(
      note: note,
      title: note.title,
      body: nextBody,
      forceRevision: false,
      revisionSummary: 'Toggled checklist item',
    );
  }

  Future<void> restoreRevision({
    required String noteId,
    required String revisionId,
  }) async {
    final wired = _wired();
    if (wired == null) return;
    try {
      await wired.service.restoreRevision(
        noteId: noteId,
        revisionId: revisionId,
        nowUtc: DateTime.now().toUtc(),
      );
      await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
      if (!ref.mounted) return;
      state = state.copyWith(
        autosavePhase: NotesAutosavePhase.saved,
        clearPendingDraft: true,
        infoBanner:
            'Restored version snapshot (previous state preserved in history).',
      );
      await reload(selectNoteId: noteId);
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(errorMessage: e.toString());
    }
  }

  Future<void> duplicateSelectedNote(
    Note note, {
    bool asTemplate = false,
    bool instantiateFromTemplate = false,
  }) async {
    final wired = _wired();
    if (wired == null) return;
    try {
      final copy = await wired.service.duplicateNote(
        noteId: note.id,
        nowUtc: DateTime.now().toUtc(),
        asTemplate: asTemplate,
        instantiateFromTemplate: instantiateFromTemplate,
      );
      await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
      if (!ref.mounted) return;
      final nextTab = copy.isTemplate
          ? NotesWorkspaceTab.templates
          : (copy.isJournalEntry
                ? NotesWorkspaceTab.journal
                : NotesWorkspaceTab.notes);
      state = state.copyWith(
        activeTab: nextTab,
        infoBanner: 'Created "${copy.title}".',
      );
      await reload(selectNoteId: copy.id);
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(errorMessage: e.toString());
    }
  }

  Future<void> setArchiveState(Note note, bool archive) async {
    final wired = _wired();
    if (wired == null) return;
    try {
      await wired.service.setArchiveState(
        noteId: note.id,
        archive: archive,
        nowUtc: DateTime.now().toUtc(),
      );
      await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
      if (!ref.mounted) return;
      state = state.copyWith(
        infoBanner: archive
            ? 'Archived "${note.title}".'
            : 'Restored "${note.title}" from archive.',
      );
      await reload();
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(errorMessage: e.toString());
    }
  }

  Future<void> moveToTrash(Note note) async {
    final wired = _wired();
    if (wired == null) return;
    try {
      await wired.service.softDeleteNote(note.id, DateTime.now().toUtc());
      await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
      if (!ref.mounted) return;
      state = state.copyWith(
        clearPendingDraft: true,
        infoBanner: 'Moved "${note.title}" to Trash (recoverable).',
      );
      await reload();
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(errorMessage: e.toString());
    }
  }

  Future<void> restoreFromTrash(Note note) async {
    final wired = _wired();
    if (wired == null) return;
    try {
      await wired.service.restoreDeletedNote(note.id, DateTime.now().toUtc());
      await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
      if (!ref.mounted) return;
      state = state.copyWith(
        activeTab: note.isJournalEntry
            ? NotesWorkspaceTab.journal
            : NotesWorkspaceTab.notes,
        infoBanner: 'Restored "${note.title}" from Trash.',
      );
      await reload(selectNoteId: note.id);
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(errorMessage: e.toString());
    }
  }

  Future<void> purgePermanently(Note note) async {
    final wired = _wired();
    if (wired == null) return;
    try {
      await wired.service.purgeNotePermanently(note.id);
      await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
      if (!ref.mounted) return;
      state = state.copyWith(
        infoBanner: 'Permanently deleted "${note.title}".',
      );
      await reload();
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(errorMessage: e.toString());
    }
  }

  void toggleBulkSelection(String noteId) {
    final next = Set<String>.of(state.selectedBulkIds);
    if (!next.add(noteId)) {
      next.remove(noteId);
    }
    state = state.copyWith(selectedBulkIds: next);
  }

  void clearBulkSelection() {
    state = state.copyWith(selectedBulkIds: const {});
  }

  Future<void> bulkArchiveSelected() async {
    final wired = _wired();
    if (wired == null || state.selectedBulkIds.isEmpty) return;
    final nowUtc = DateTime.now().toUtc();
    for (final id in state.selectedBulkIds) {
      await wired.service.setArchiveState(
        noteId: id,
        archive: true,
        nowUtc: nowUtc,
      );
    }
    final count = state.selectedBulkIds.length;
    await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
    if (!ref.mounted) return;
    state = state.copyWith(
      selectedBulkIds: const {},
      infoBanner: 'Archived $count selected notes.',
    );
    await reload();
  }

  Future<void> bulkMoveToFolder(String? folderId) async {
    final wired = _wired();
    if (wired == null || state.selectedBulkIds.isEmpty) return;
    final nowUtc = DateTime.now().toUtc();
    for (final id in state.selectedBulkIds) {
      final n = await wired.notesRepo.findNoteById(id);
      if (n == null) continue;
      await wired.service.saveNoteWithHistory(
        title: n.title,
        body: n.body,
        nowUtc: nowUtc,
        existing: n,
        folderId: folderId,
        collectionId: n.collectionId,
        isPinned: n.isPinned,
        isDraft: n.isDraft,
        isTemplate: n.isTemplate,
        isJournalEntry: n.isJournalEntry,
        journalDate: n.journalDate,
        moodTag: n.moodTag,
        contentFormat: n.contentFormat,
        forceRevision: false,
      );
    }
    final count = state.selectedBulkIds.length;
    await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
    if (!ref.mounted) return;
    state = state.copyWith(
      selectedBulkIds: const {},
      infoBanner: 'Moved $count notes.',
    );
    await reload();
  }

  Future<bool> saveFolder({
    required String name,
    NoteFolder? existing,
    String? parentFolderId,
  }) async {
    final wired = _wired();
    if (wired == null) return false;
    try {
      await wired.service.saveFolder(
        name: name,
        nowUtc: DateTime.now().toUtc(),
        existing: existing,
        parentFolderId: parentFolderId,
      );
      if (!ref.mounted) return true;
      state = state.copyWith(infoBanner: 'Saved folder "$name".');
      await reload();
      return true;
    } catch (e) {
      if (!ref.mounted) return false;
      state = state.copyWith(errorMessage: e.toString());
      return false;
    }
  }

  Future<void> deleteFolder(String folderId) async {
    final wired = _wired();
    if (wired == null) return;
    try {
      await wired.notesRepo.deleteFolderPermanently(folderId);
      if (!ref.mounted) return;
      state = state.copyWith(
        clearSelectedFolder: state.selectedFolderId == folderId,
        infoBanner: 'Deleted folder (notes preserved as unfiled).',
      );
      await reload();
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(errorMessage: e.toString());
    }
  }

  Future<bool> saveCollection({
    required String name,
    String description = '',
    NoteCollection? existing,
  }) async {
    final wired = _wired();
    if (wired == null) return false;
    try {
      await wired.service.saveCollection(
        name: name,
        description: description,
        nowUtc: DateTime.now().toUtc(),
        existing: existing,
      );
      if (!ref.mounted) return true;
      state = state.copyWith(infoBanner: 'Saved collection "$name".');
      await reload();
      return true;
    } catch (e) {
      if (!ref.mounted) return false;
      state = state.copyWith(errorMessage: e.toString());
      return false;
    }
  }

  Future<void> deleteCollection(String collectionId) async {
    final wired = _wired();
    if (wired == null) return;
    try {
      await wired.notesRepo.deleteCollectionPermanently(collectionId);
      if (!ref.mounted) return;
      state = state.copyWith(
        clearSelectedCollection: state.selectedCollectionId == collectionId,
        infoBanner: 'Deleted collection (notes preserved).',
      );
      await reload();
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(errorMessage: e.toString());
    }
  }

  Future<Tag?> createOrSelectTagForNote({
    required String noteId,
    required String tagName,
  }) async {
    final wired = _wired();
    if (wired == null) return null;
    final clean = tagName.trim();
    if (clean.isEmpty) return null;
    final existing = state.tags
        .where((t) => t.name.toLowerCase() == clean.toLowerCase())
        .firstOrNull;
    final nowUtc = DateTime.now().toUtc();
    final tag =
        existing ?? Tag(id: _ids.nextId(), name: clean, createdAtUtc: nowUtc);
    if (existing == null) {
      await wired.actRepo.saveTag(tag);
    }
    final nextIds = {
      ...state.selectedNoteTags.map((t) => t.id),
      tag.id,
    }.toList();
    await wired.notesRepo.setTagsForNote(
      noteId: noteId,
      tagIds: nextIds,
      nowUtc: nowUtc,
    );
    await reload(selectNoteId: noteId);
    return tag;
  }

  Future<void> setTagsForNote({
    required String noteId,
    required List<String> tagIds,
  }) async {
    final wired = _wired();
    if (wired == null) return;
    await wired.notesRepo.setTagsForNote(
      noteId: noteId,
      tagIds: tagIds,
      nowUtc: DateTime.now().toUtc(),
    );
    await reload(selectNoteId: noteId);
  }

  Future<void> addEntityLink({
    required String noteId,
    required NoteLinkTargetKind kind,
    required String targetId,
  }) async {
    final wired = _wired();
    if (wired == null) return;
    await wired.notesRepo.linkNote(
      NoteLink(
        id: _ids.nextId(),
        noteId: noteId,
        targetKind: kind,
        targetId: targetId,
        createdAtUtc: DateTime.now().toUtc(),
      ),
    );
    await reload(selectNoteId: noteId);
  }

  Future<void> removeEntityLink(String linkId, String noteId) async {
    final wired = _wired();
    if (wired == null) return;
    await wired.notesRepo.removeNoteLink(linkId);
    await reload(selectNoteId: noteId);
  }

  Future<AttachmentMetadata?> attachBytesToNote({
    required String noteId,
    required String rawFileName,
    required String mimeType,
    required List<int> bytes,
  }) async {
    final wired = _wired();
    if (wired == null) return null;
    try {
      final created = await wired.service.attachBytesToNote(
        noteId: noteId,
        rawFileName: rawFileName,
        mimeType: mimeType,
        bytes: bytes,
        nowUtc: DateTime.now().toUtc(),
      );
      await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
      if (!ref.mounted) return created;
      state = state.copyWith(
        infoBanner:
            created.storageStatus == AttachmentStorageStatus.storedLocally
            ? 'Attached "${created.fileName}" locally.'
            : 'Saved attachment metadata for "${created.fileName}" (${created.storageStatus.label}).',
      );
      await reload(selectNoteId: noteId);
      return created;
    } catch (e) {
      if (!ref.mounted) return null;
      state = state.copyWith(errorMessage: e.toString());
      return null;
    }
  }

  Future<List<int>?> readAttachmentBytesVerified(
    AttachmentMetadata attachment,
  ) async {
    final wired = _wired();
    if (wired == null) return null;
    return wired.service.readAttachmentBytesVerified(attachment);
  }

  Future<void> removeAttachment(AttachmentMetadata attachment) async {
    final wired = _wired();
    if (wired == null) return;
    await wired.service.removeAttachment(attachment);
    await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
    if (!ref.mounted) return;
    state = state.copyWith(
      infoBanner: 'Removed attachment "${attachment.fileName}".',
    );
    await reload(selectNoteId: attachment.noteId);
  }

  Future<String> exportNotesPayload({
    required List<String> noteIds,
    required NoteExportFormat format,
  }) async {
    final wired = _wired();
    if (wired == null) return '';
    return wired.service.exportNotes(noteIds: noteIds, format: format);
  }

  Future<Uint8List> exportNotesPdfBytes({required List<String> noteIds}) async {
    final wired = _wired();
    if (wired == null) return Uint8List(0);
    return wired.service.exportNotesPdfBytes(noteIds: noteIds);
  }

  Future<NoteImportPreview?> previewImportPayload(String rawPayload) async {
    final wired = _wired();
    if (wired == null) return null;
    return wired.service.previewImport(
      rawPayload: rawPayload,
      nowUtc: DateTime.now().toUtc(),
    );
  }

  Future<int?> commitImportCandidates({
    required List<NoteImportCandidate> candidates,
    required NoteImportDuplicatePolicy duplicatePolicy,
    String? targetFolderId,
    String? targetCollectionId,
  }) async {
    final wired = _wired();
    if (wired == null) return null;
    final importedCount = await wired.service.commitImport(
      candidates: candidates,
      duplicatePolicy: duplicatePolicy,
      nowUtc: DateTime.now().toUtc(),
      targetFolderId: targetFolderId,
      targetCollectionId: targetCollectionId,
    );
    await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
    if (!ref.mounted) return importedCount;
    final skippedCount = candidates.length - importedCount;
    state = state.copyWith(
      infoBanner: 'Imported $importedCount notes (skipped $skippedCount).',
    );
    await reload();
    return importedCount;
  }

  /// Resolves an external link's display title, availability status, and route.
  ({String label, String statusNote, String route, bool isBrokenOrArchived})
  describeEntityLink(NoteLink link) {
    switch (link.targetKind) {
      case NoteLinkTargetKind.activity:
        final item = state.activities
            .where((a) => a.id == link.targetId)
            .firstOrNull;
        if (item == null) {
          return (
            label: 'Activity (${link.targetId})',
            statusNote: 'Original item deleted or unavailable',
            route: '/activities',
            isBrokenOrArchived: true,
          );
        }
        return (
          label: item.title,
          statusNote: item.lifecycle.archivedAtUtc != null
              ? 'Activity (Archived)'
              : 'Activity',
          route: '/activities',
          isBrokenOrArchived: item.lifecycle.archivedAtUtc != null,
        );
      case NoteLinkTargetKind.learningItem:
        final item = state.learningItems
            .where((l) => l.id == link.targetId)
            .firstOrNull;
        if (item == null) {
          return (
            label: 'Learning Item (${link.targetId})',
            statusNote: 'Original item deleted or unavailable',
            route: '/learning',
            isBrokenOrArchived: true,
          );
        }
        return (
          label: item.title,
          statusNote: item.lifecycle.archivedAtUtc != null
              ? 'Learning Item (Archived)'
              : 'Learning Item',
          route: '/learning',
          isBrokenOrArchived: item.lifecycle.archivedAtUtc != null,
        );
      case NoteLinkTargetKind.goal:
        final item = state.goals
            .where((g) => g.id == link.targetId)
            .firstOrNull;
        if (item == null) {
          return (
            label: 'Goal (${link.targetId})',
            statusNote: 'Original item deleted or unavailable',
            route: '/goals',
            isBrokenOrArchived: true,
          );
        }
        return (
          label: item.title,
          statusNote: item.lifecycle.archivedAtUtc != null
              ? 'Goal (Archived)'
              : 'Goal',
          route: '/goals',
          isBrokenOrArchived: item.lifecycle.archivedAtUtc != null,
        );
      case NoteLinkTargetKind.project:
        final item = state.projects
            .where((p) => p.id == link.targetId)
            .firstOrNull;
        if (item == null) {
          return (
            label: 'Project (${link.targetId})',
            statusNote: 'Original item deleted or unavailable',
            route: '/projects',
            isBrokenOrArchived: true,
          );
        }
        return (
          label: item.title,
          statusNote: item.lifecycle.archivedAtUtc != null
              ? 'Project (Archived)'
              : 'Project',
          route: '/projects',
          isBrokenOrArchived: item.lifecycle.archivedAtUtc != null,
        );
      case NoteLinkTargetKind.task:
        final item = state.tasks
            .where((t) => t.id == link.targetId)
            .firstOrNull;
        if (item == null) {
          return (
            label: 'Task (${link.targetId})',
            statusNote: 'Original item deleted or unavailable',
            route: '/projects',
            isBrokenOrArchived: true,
          );
        }
        return (
          label: item.title,
          statusNote: item.lifecycle.archivedAtUtc != null
              ? 'Task (Archived)'
              : 'Task (${item.status.name})',
          route: '/projects',
          isBrokenOrArchived: item.lifecycle.archivedAtUtc != null,
        );
      case NoteLinkTargetKind.focusSession:
        final item = state.focusSessions
            .where((s) => s.id == link.targetId)
            .firstOrNull;
        if (item == null) {
          return (
            label: 'Focus Session (${link.targetId})',
            statusNote: 'Original item deleted or unavailable',
            route: '/focus',
            isBrokenOrArchived: true,
          );
        }
        return (
          label: item.title,
          statusNote: item.lifecycle.archivedAtUtc != null
              ? 'Focus Session (Archived)'
              : 'Focus Session (${item.verifiedActiveDuration.inMinutes} min)',
          route: '/focus',
          isBrokenOrArchived: item.lifecycle.archivedAtUtc != null,
        );
      case NoteLinkTargetKind.routine:
        final item = state.routines
            .where((r) => r.id == link.targetId)
            .firstOrNull;
        if (item == null) {
          return (
            label: 'Routine (${link.targetId})',
            statusNote: 'Original item deleted or unavailable',
            route: '/focus',
            isBrokenOrArchived: true,
          );
        }
        return (
          label: item.title,
          statusNote: item.lifecycle.archivedAtUtc != null
              ? 'Routine (Archived)'
              : 'Routine',
          route: '/focus',
          isBrokenOrArchived: item.lifecycle.archivedAtUtc != null,
        );
      case NoteLinkTargetKind.calendarEvent:
        final item = state.calendarEvents
            .where((e) => e.id == link.targetId)
            .firstOrNull;
        if (item == null) {
          return (
            label: 'Calendar Event (${link.targetId})',
            statusNote: 'Original item deleted or unavailable',
            route: '/calendar',
            isBrokenOrArchived: true,
          );
        }
        return (
          label: item.title,
          statusNote: item.lifecycle.archivedAtUtc != null
              ? 'Calendar Event (Archived)'
              : 'Calendar Event (${item.startDate.toIsoDate()})',
          route: '/calendar',
          isBrokenOrArchived: item.lifecycle.archivedAtUtc != null,
        );
    }
  }
}

final notesControllerProvider =
    NotifierProvider<NotesController, NotesWorkspaceState>(NotesController.new);
