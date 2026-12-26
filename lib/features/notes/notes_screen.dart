import 'dart:async';

import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/app/states/universal_state_widgets.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/note.dart';
import 'package:activity_learning_tracker/domain/services/note_rich_content_codec.dart';
import 'package:activity_learning_tracker/features/notes/notes_controller.dart';
import 'package:activity_learning_tracker/features/notes/notes_dialogs.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Complete Phase 09 Notes & Daily Journal workspace.
class NotesScreen extends ConsumerStatefulWidget {
  const NotesScreen({super.key});

  @override
  ConsumerState<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends ConsumerState<NotesScreen> {
  final _searchCtrl = TextEditingController();
  final _titleCtrl = TextEditingController();
  final _bodyCtrl = TextEditingController();
  final _bodyFocus = FocusNode();
  final _moodCtrl = TextEditingController();

  String? _loadedNoteId;
  int? _loadedVersion;
  final List<String> _undoStack = <String>[];
  final List<String> _redoStack = <String>[];
  bool _suppressTextSync = false;

  static const List<String> _gentlePrompts = [
    'What did I learn or notice today?',
    'What moved forward steadily, and what still needs patience?',
    'What is one helpful thing to remember tomorrow?',
  ];

  @override
  void dispose() {
    _searchCtrl.dispose();
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    _bodyFocus.dispose();
    _moodCtrl.dispose();
    super.dispose();
  }

  void _syncControllersForNote(Note? note, NotesWorkspaceState state) {
    if (note == null) {
      if (_loadedNoteId != null) {
        _loadedNoteId = null;
        _loadedVersion = null;
        _undoStack.clear();
        _redoStack.clear();
        _titleCtrl.clear();
        _bodyCtrl.clear();
        _moodCtrl.clear();
      }
      return;
    }

    final preserveLocalDraft =
        state.pendingDraftNoteId == note.id &&
        (state.autosavePhase == NotesAutosavePhase.dirty ||
            state.autosavePhase == NotesAutosavePhase.failed ||
            state.autosavePhase == NotesAutosavePhase.conflict);
    if (preserveLocalDraft) return;

    final noteChanged = _loadedNoteId != note.id;
    final versionChanged = _loadedVersion != note.lifecycle.version;
    if (noteChanged || versionChanged) {
      _suppressTextSync = true;
      _loadedNoteId = note.id;
      _loadedVersion = note.lifecycle.version;
      _titleCtrl.text = note.title;
      _bodyCtrl.text = note.body;
      _moodCtrl.text = note.moodTag ?? '';
      if (noteChanged) {
        _undoStack
          ..clear()
          ..add(note.body);
        _redoStack.clear();
      }
      _suppressTextSync = false;
    }
  }

  void _recordBodyDraft(Note note, String nextBody) {
    if (_suppressTextSync) return;
    if (_undoStack.isEmpty || _undoStack.last != nextBody) {
      _undoStack.add(nextBody);
      if (_undoStack.length > 40) {
        _undoStack.removeAt(0);
      }
      _redoStack.clear();
    }
    ref
        .read(notesControllerProvider.notifier)
        .scheduleAutosave(
          note: note,
          draftTitle: _titleCtrl.text,
          draftBody: nextBody,
        );
    setState(() {});
  }

  void _wrapSelection(Note note, String prefix, String suffix) {
    final text = _bodyCtrl.text;
    final sel = _bodyCtrl.selection;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final selected = text.substring(start, end);
    final inserted = '$prefix${selected.isEmpty ? "text" : selected}$suffix';
    final next = text.replaceRange(start, end, inserted);
    _bodyCtrl.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + inserted.length),
    );
    _recordBodyDraft(note, next);
  }

  void _insertLinePrefix(Note note, String prefix) {
    final text = _bodyCtrl.text;
    final sel = _bodyCtrl.selection;
    final cursor = sel.isValid ? sel.start : text.length;
    final lineStart = text.lastIndexOf('\n', cursor > 0 ? cursor - 1 : 0) + 1;
    final next = text.replaceRange(lineStart, lineStart, prefix);
    _bodyCtrl.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: cursor + prefix.length),
    );
    _recordBodyDraft(note, next);
  }

  void _insertSnippet(Note note, String snippet) {
    final text = _bodyCtrl.text;
    final sel = _bodyCtrl.selection;
    final cursor = sel.isValid ? sel.start : text.length;
    final next = text.replaceRange(cursor, cursor, snippet);
    _bodyCtrl.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: cursor + snippet.length),
    );
    _recordBodyDraft(note, next);
  }

  void _performUndo(Note note) {
    if (_undoStack.length < 2) return;
    final current = _undoStack.removeLast();
    _redoStack.add(current);
    final prev = _undoStack.last;
    _suppressTextSync = true;
    _bodyCtrl.value = TextEditingValue(
      text: prev,
      selection: TextSelection.collapsed(offset: prev.length),
    );
    _suppressTextSync = false;
    ref
        .read(notesControllerProvider.notifier)
        .scheduleAutosave(
          note: note,
          draftTitle: _titleCtrl.text,
          draftBody: prev,
        );
    setState(() {});
  }

  void _performRedo(Note note) {
    if (_redoStack.isEmpty) return;
    final next = _redoStack.removeLast();
    _undoStack.add(next);
    _suppressTextSync = true;
    _bodyCtrl.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    _suppressTextSync = false;
    ref
        .read(notesControllerProvider.notifier)
        .scheduleAutosave(
          note: note,
          draftTitle: _titleCtrl.text,
          draftBody: next,
        );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final storage = ref.watch(storageBootstrapProvider);
    final density = ref.watch(themeSettingsProvider).density;
    final state = ref.watch(notesControllerProvider);
    final notifier = ref.read(notesControllerProvider.notifier);
    final pad = AppSpacing.scaled(AppSpacing.md, density);

    if (storage.phase != StorageInitPhase.ready || storage.database == null) {
      return AppEmptyStateView(
        title: 'Local database not connected',
        description: 'Notes & Daily Journal require local persistence for full-text search, version snapshots, and offline drafts.',
        icon: Icons.note_alt_outlined,
        actionLabel: 'Retry Storage',
        onAction: () =>
            ref.read(storageBootstrapProvider.notifier).initialize(),
      );
    }

    final selectedNote = state.selectedNote;
    _syncControllersForNote(selectedNote, state);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 980;
        return ListView(
          padding: EdgeInsets.all(pad),
          children: [
            AppSectionHeader(
              title: 'Notes & Journal',
              subtitle: 'Local-first notes, daily reflections, version history, backlinks, and FTS5 knowledge base',
              trailing: Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  AppPrimaryButton(
                    label: 'Quick Note',
                    icon: Icons.add,
                    onPressed: () => notifier.createQuickNote(),
                  ),
                  AppSecondaryButton(
                    label: 'Journal Entry',
                    icon: Icons.book_outlined,
                    onPressed: () => notifier.createQuickNote(
                      title: 'Journal — ${state.journalDate.toIsoDate()}',
                      isJournalEntry: true,
                      journalDate: state.journalDate,
                    ),
                  ),
                  AppSecondaryButton(
                    label: 'New Template',
                    icon: Icons.copy_all_outlined,
                    onPressed: () => notifier.createQuickNote(
                      title: 'Untitled Template',
                      body: '## Overview\n\n- [ ] Step 1\n',
                      isTemplate: true,
                    ),
                  ),
                  AppSecondaryButton(
                    label: 'Export / Import',
                    icon: Icons.import_export,
                    onPressed: () {
                      final exportIds = state.selectedBulkIds.isNotEmpty
                          ? state.selectedBulkIds.toList()
                          : state.notes.map((n) => n.id).toList();
                      showNoteExportImportDialog(
                        context: context,
                        defaultExportIds: exportIds,
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            if (state.infoBanner != null) ...[
              AppAdvisoryBanner(
                title: 'Notes',
                message: state.infoBanner!,
                tone: AppSemanticTone.info,
                icon: Icons.info_outline,
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            if (state.errorMessage != null) ...[
              AppAdvisoryBanner(
                title: 'Error',
                message: state.errorMessage!,
                tone: AppSemanticTone.error,
                icon: Icons.error_outline,
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            _buildWorkspaceBar(context, state, notifier),
            const SizedBox(height: AppSpacing.md),
            if (state.activeTab == NotesWorkspaceTab.journal) ...[
              _buildJournalHeaderAndCalendar(context, state, notifier),
              const SizedBox(height: AppSpacing.md),
            ],
            if (state.selectedBulkIds.isNotEmpty) ...[
              _buildBulkActionBar(context, state, notifier),
              const SizedBox(height: AppSpacing.sm),
            ],
            if (isWide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 340,
                    child: _buildNotesListPane(context, state, notifier),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: _buildEditorAndConnectionsPane(
                      context,
                      state,
                      notifier,
                      selectedNote,
                    ),
                  ),
                ],
              )
            else ...[
              _buildNotesListPane(context, state, notifier),
              const SizedBox(height: AppSpacing.md),
              _buildEditorAndConnectionsPane(
                context,
                state,
                notifier,
                selectedNote,
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildWorkspaceBar(
    BuildContext context,
    NotesWorkspaceState state,
    NotesController notifier,
  ) {
    final visibleNotes = state.activeTab == NotesWorkspaceTab.journal
        ? state.journalEntriesForSelectedView
        : state.notes;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              SegmentedButton<NotesWorkspaceTab>(
                segments: [
                  for (final tab in NotesWorkspaceTab.values)
                    ButtonSegment(value: tab, label: Text(tab.label)),
                ],
                selected: {state.activeTab},
                onSelectionChanged: (s) => notifier.setTab(s.first),
              ),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  AppSecondaryButton(
                    label: 'New Folder',
                    icon: Icons.create_new_folder_outlined,
                    onPressed: () => showNoteFolderDialog(context: context),
                  ),
                  AppSecondaryButton(
                    label: 'New Collection',
                    icon: Icons.collections_bookmark_outlined,
                    onPressed: () => showNoteCollectionDialog(context: context),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 260,
                child: TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    labelText: 'Search notes (FTS5)',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchCtrl.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchCtrl.clear();
                              notifier.setSearchQuery('');
                            },
                          ),
                  ),
                  onSubmitted: notifier.setSearchQuery,
                  onChanged: (v) => unawaited(notifier.setSearchQuery(v)),
                ),
              ),
              if (state.activeTab == NotesWorkspaceTab.notes) ...[
                SizedBox(
                  width: 200,
                  child: DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: state.unfiledOnly
                        ? '__unfiled__'
                        : (state.folders.any(
                                (f) => f.id == state.selectedFolderId,
                              )
                              ? state.selectedFolderId
                              : null),
                    decoration: const InputDecoration(labelText: 'Folder'),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('All Folders'),
                      ),
                      const DropdownMenuItem<String?>(
                        value: '__unfiled__',
                        child: Text('Unfiled Notes'),
                      ),
                      for (final f in state.folders)
                        DropdownMenuItem<String?>(
                          value: f.id,
                          child: Text(_folderDisplayPath(f, state.folders)),
                        ),
                    ],
                    onChanged: (val) {
                      if (val == '__unfiled__') {
                        notifier.setFolderFilter(
                          folderId: null,
                          unfiledOnly: true,
                        );
                      } else {
                        notifier.setFolderFilter(
                          folderId: val,
                          unfiledOnly: false,
                        );
                      }
                    },
                  ),
                ),
                SizedBox(
                  width: 190,
                  child: DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue:
                        state.collections.any(
                          (c) => c.id == state.selectedCollectionId,
                        )
                        ? state.selectedCollectionId
                        : null,
                    decoration: const InputDecoration(labelText: 'Collection'),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('All Collections'),
                      ),
                      for (final c in state.collections)
                        DropdownMenuItem<String?>(
                          value: c.id,
                          child: Text(c.name),
                        ),
                    ],
                    onChanged: notifier.setCollectionFilter,
                  ),
                ),
              ],
              SizedBox(
                width: 170,
                child: DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue:
                      state.tags.any((t) => t.id == state.selectedTagId)
                      ? state.selectedTagId
                      : null,
                  decoration: const InputDecoration(labelText: 'Tag'),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('All Tags'),
                    ),
                    for (final t in state.tags)
                      DropdownMenuItem<String?>(
                        value: t.id,
                        child: Text(t.name),
                      ),
                  ],
                  onChanged: notifier.setTagFilter,
                ),
              ),
              SizedBox(
                width: 170,
                child: DropdownButtonFormField<NoteSortOrder>(
                  isExpanded: true,
                  initialValue: state.sortOrder,
                  decoration: const InputDecoration(labelText: 'Sort'),
                  items: [
                    for (final s in NoteSortOrder.values)
                      DropdownMenuItem(value: s, child: Text(s.label)),
                  ],
                  onChanged: (v) {
                    if (v != null) notifier.setSortOrder(v);
                  },
                ),
              ),
              FilterChip(
                label: const Text('Pinned only'),
                selected: state.pinnedOnly,
                onSelected: notifier.setPinnedOnly,
              ),
              FilterChip(
                label: const Text('Include archived'),
                selected: state.includeArchived,
                onSelected: notifier.setIncludeArchived,
              ),
              if (state.searchQuery.isNotEmpty ||
                  state.selectedFolderId != null ||
                  state.unfiledOnly ||
                  state.selectedCollectionId != null ||
                  state.selectedTagId != null ||
                  state.pinnedOnly ||
                  state.includeArchived ||
                  state.filterFromDate != null ||
                  state.filterToDate != null)
                TextButton(
                  onPressed: () {
                    _searchCtrl.clear();
                    notifier.clearFilters();
                  },
                  child: const Text('Reset Filters'),
                ),
            ],
          ),
          if (state.folders.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Folders:',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                for (final f in state.folders)
                  ActionChip(
                    avatar: const Icon(Icons.folder_outlined, size: 16),
                    label: Text(_folderDisplayPath(f, state.folders)),
                    onPressed: () =>
                        showNoteFolderDialog(context: context, existing: f),
                  ),
              ],
            ),
          ],
          if (state.collections.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Collections:',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                for (final c in state.collections)
                  ActionChip(
                    avatar: const Icon(
                      Icons.collections_bookmark_outlined,
                      size: 16,
                    ),
                    label: Text(c.name),
                    onPressed: () =>
                        showNoteCollectionDialog(context: context, existing: c),
                  ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${visibleNotes.length} item(s) in current view'
            '${state.storageUsage == null ? "" : " • ${state.storageUsage!.totalCount} attachment(s) (${state.storageUsage!.totalBytes} bytes)"}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  String _folderDisplayPath(NoteFolder f, List<NoteFolder> all) {
    final byId = {for (final x in all) x.id: x};
    final parts = <String>[f.name];
    String? cur = f.parentFolderId;
    final seen = <String>{f.id};
    while (cur != null && seen.add(cur)) {
      final parent = byId[cur];
      if (parent == null) break;
      parts.insert(0, parent.name);
      cur = parent.parentFolderId;
    }
    return parts.join(' / ');
  }

  Widget _buildBulkActionBar(
    BuildContext context,
    NotesWorkspaceState state,
    NotesController notifier,
  ) {
    return AppCard(
      child: Wrap(
        spacing: AppSpacing.xs,
        runSpacing: AppSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          AppStatusBadge(
            label: '${state.selectedBulkIds.length} selected',
            tone: AppSemanticTone.info,
          ),
          AppSecondaryButton(
            label: 'Archive Selected',
            icon: Icons.archive_outlined,
            onPressed: notifier.bulkArchiveSelected,
          ),
          AppSecondaryButton(
            label: 'Move to Unfiled',
            icon: Icons.drive_file_move_outlined,
            onPressed: () => notifier.bulkMoveToFolder(null),
          ),
          for (final f in state.folders.take(3))
            AppSecondaryButton(
              label: 'Move -> ${f.name}',
              onPressed: () => notifier.bulkMoveToFolder(f.id),
            ),
          TextButton(
            onPressed: notifier.clearBulkSelection,
            child: const Text('Clear Selection'),
          ),
        ],
      ),
    );
  }

  Widget _buildJournalHeaderAndCalendar(
    BuildContext context,
    NotesWorkspaceState state,
    NotesController notifier,
  ) {
    final selectedDate = state.journalDate;
    final daysInMonth = daysInCalendarMonth(
      selectedDate.year,
      selectedDate.month,
    );
    final counts = state.journalCountsByDate;
    final today = LocalDate(
      DateTime.now().year,
      DateTime.now().month,
      DateTime.now().day,
    );

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Daily Journal — ${selectedDate.toIsoDate()}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    'Private local reflections. Multiple entries per day allowed; no streaks or mandatory prompts.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  AppSecondaryButton(
                    label: 'Prev Day',
                    icon: Icons.chevron_left,
                    onPressed: () =>
                        notifier.setJournalDate(selectedDate.addDays(-1)),
                  ),
                  AppSecondaryButton(
                    label: 'Today',
                    onPressed: () => notifier.setJournalDate(today),
                  ),
                  AppSecondaryButton(
                    label: 'Next Day',
                    icon: Icons.chevron_right,
                    onPressed: () =>
                        notifier.setJournalDate(selectedDate.addDays(1)),
                  ),
                  AppPrimaryButton(
                    label: 'New Entry on ${selectedDate.toIsoDate()}',
                    icon: Icons.add,
                    onPressed: () => notifier.createQuickNote(
                      title: 'Journal — ${selectedDate.toIsoDate()}',
                      isJournalEntry: true,
                      journalDate: selectedDate,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (int d = 1; d <= daysInMonth; d++)
                Builder(
                  builder: (context) {
                    final day = LocalDate(
                      selectedDate.year,
                      selectedDate.month,
                      d,
                    );
                    final count = counts[day] ?? 0;
                    final isSelected = day == selectedDate;
                    return FilterChip(
                      selected: isSelected,
                      label: Text(
                        count > 0 ? '$d ($count)' : '$d',
                        semanticsLabel:
                            '${day.toIsoDate()}, $count journal entries',
                      ),
                      onSelected: (_) => notifier.setJournalDate(day),
                    );
                  },
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Optional prompts:',
                style: Theme.of(context).textTheme.labelMedium,
              ),
              for (final p in _gentlePrompts)
                ActionChip(
                  label: Text(p),
                  onPressed: () {
                    final cur = state.selectedNote;
                    if (cur != null && cur.isJournalEntry) {
                      _insertSnippet(cur, '\n### $p\n\n');
                    } else {
                      notifier.createQuickNote(
                        title: 'Journal — ${selectedDate.toIsoDate()}',
                        body: '### $p\n\n',
                        isJournalEntry: true,
                        journalDate: selectedDate,
                      );
                    }
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildNotesListPane(
    BuildContext context,
    NotesWorkspaceState state,
    NotesController notifier,
  ) {
    final visibleNotes = state.activeTab == NotesWorkspaceTab.journal
        ? state.journalEntriesForSelectedView
        : state.notes;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${state.activeTab.label} (${visibleNotes.length})',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          if (state.isLoading && visibleNotes.isEmpty)
            const AppLoadingView(message: 'Loading notes...')
          else if (visibleNotes.isEmpty)
            AppEmptyStateView(
              title: state.activeTab == NotesWorkspaceTab.trash
                  ? 'Trash is empty'
                  : (state.activeTab == NotesWorkspaceTab.journal
                        ? 'No journal entries for ${state.journalDate.toIsoDate()}'
                        : 'No matching notes'),
              description: state.activeTab == NotesWorkspaceTab.trash
                  ? 'Deleted notes appear here for safe recovery before permanent removal.'
                  : 'Create a quick note or adjust search/filters.',
              icon: Icons.note_alt_outlined,
              actionLabel: state.activeTab == NotesWorkspaceTab.trash
                  ? null
                  : (state.activeTab == NotesWorkspaceTab.journal
                        ? 'Write Entry'
                        : 'Create Note'),
              onAction: state.activeTab == NotesWorkspaceTab.trash
                  ? null
                  : () => notifier.createQuickNote(
                      title: state.activeTab == NotesWorkspaceTab.journal
                          ? 'Journal — ${state.journalDate.toIsoDate()}'
                          : 'Untitled Note',
                      isJournalEntry:
                          state.activeTab == NotesWorkspaceTab.journal,
                      journalDate: state.activeTab == NotesWorkspaceTab.journal
                          ? state.journalDate
                          : null,
                      isTemplate:
                          state.activeTab == NotesWorkspaceTab.templates,
                    ),
            )
          else
            Column(
              children: [
                for (final note in visibleNotes)
                  _buildNoteListItem(context, state, notifier, note),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildNoteListItem(
    BuildContext context,
    NotesWorkspaceState state,
    NotesController notifier,
    Note note,
  ) {
    final isSelected = state.selectedNoteId == note.id;
    final excerpt = NoteRichContentCodec.extractExcerpt(
      note.body,
      query: state.searchQuery,
    );
    final stats = NoteRichContentCodec.computeStats(note.body);
    final isTrash = note.lifecycle.deletedAtUtc != null;

    return Card(
      color: isSelected
          ? Theme.of(context).colorScheme.primaryContainer.withAlpha(70)
          : null,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadii.cardRadius,
        side: BorderSide(
          color: isSelected
              ? Theme.of(context).colorScheme.primary
              : Colors.transparent,
          width: isSelected ? 2 : 0,
        ),
      ),
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: () => notifier.selectNote(note.id),
        borderRadius: BorderRadius.circular(AppRadii.sm),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (!isTrash)
                    Semantics(
                      label: 'Select note ${note.title}',
                      child: Checkbox(
                        value: state.selectedBulkIds.contains(note.id),
                        onChanged: (_) => notifier.toggleBulkSelection(note.id),
                      ),
                    ),
                  Expanded(
                    child: Text(
                      note.title,
                      style: Theme.of(context).textTheme.titleSmall,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (note.isPinned)
                    const Tooltip(
                      message: 'Pinned',
                      child: Icon(Icons.push_pin, size: 16),
                    ),
                ],
              ),
              if (excerpt.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  excerpt,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (note.isJournalEntry && note.journalDate != null)
                    AppStatusBadge(
                      label: note.journalDate!.toIsoDate(),
                      tone: AppSemanticTone.info,
                      icon: Icons.event_note_outlined,
                    ),
                  if (note.isDraft)
                    const AppStatusBadge(
                      label: 'Draft',
                      tone: AppSemanticTone.warning,
                    ),
                  if (note.isTemplate)
                    const AppStatusBadge(
                      label: 'Template',
                      tone: AppSemanticTone.neutral,
                    ),
                  if (note.lifecycle.archivedAtUtc != null)
                    const AppStatusBadge(
                      label: 'Archived',
                      tone: AppSemanticTone.neutral,
                    ),
                  Text(
                    '${stats.wordCount}w'
                    '${stats.totalChecklistItems > 0 ? " • ${stats.completedChecklistItems}/${stats.totalChecklistItems} checks" : ""}',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  if (!isTrash) ...[
                    IconButton(
                      tooltip: note.isPinned
                          ? 'Unpin ${note.title}'
                          : 'Pin ${note.title}',
                      icon: Icon(
                        note.isPinned
                            ? Icons.push_pin
                            : Icons.push_pin_outlined,
                        size: 18,
                      ),
                      onPressed: () => notifier.saveEditedNote(
                        note: note,
                        title: note.title,
                        body: note.body,
                        isPinned: !note.isPinned,
                        forceRevision: false,
                      ),
                    ),
                    IconButton(
                      tooltip: note.isTemplate
                          ? 'Use Template: ${note.title}'
                          : 'Duplicate ${note.title}',
                      icon: const Icon(Icons.copy_outlined, size: 18),
                      onPressed: () => notifier.duplicateSelectedNote(
                        note,
                        instantiateFromTemplate: note.isTemplate,
                      ),
                    ),
                    IconButton(
                      tooltip: note.lifecycle.archivedAtUtc != null
                          ? 'Unarchive ${note.title}'
                          : 'Archive ${note.title}',
                      icon: Icon(
                        note.lifecycle.archivedAtUtc != null
                            ? Icons.unarchive_outlined
                            : Icons.archive_outlined,
                        size: 18,
                      ),
                      onPressed: () => notifier.setArchiveState(
                        note,
                        note.lifecycle.archivedAtUtc == null,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Move ${note.title} to Trash',
                      icon: const Icon(Icons.delete_outline, size: 18),
                      onPressed: () => notifier.moveToTrash(note),
                    ),
                  ] else ...[
                    AppSecondaryButton(
                      label: 'Restore',
                      semanticLabel: 'Restore ${note.title}',
                      icon: Icons.restore_from_trash,
                      onPressed: () => notifier.restoreFromTrash(note),
                    ),
                    AppSecondaryButton(
                      label: 'Delete Forever',
                      icon: Icons.delete_forever,
                      onPressed: () async {
                        final ok = await showAppConfirmDialog(
                          context: context,
                          title: 'Permanently Delete Note',
                          message:
                              'Permanently erase "${note.title}", all its revision snapshots, and its attachments? This cannot be undone.',
                          confirmLabel: 'Delete Forever',
                        );
                        if (ok) await notifier.purgePermanently(note);
                      },
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEditorAndConnectionsPane(
    BuildContext context,
    NotesWorkspaceState state,
    NotesController notifier,
    Note? note,
  ) {
    if (note == null) {
      return AppCard(
        child: AppEmptyStateView(
          title: 'Select or create a note',
          description: 'Choose an item from the list or click Quick Note / Journal Entry to start writing with debounced local autosave.',
          icon: Icons.edit_note_outlined,
          actionLabel: 'Quick Note',
          onAction: () => notifier.createQuickNote(),
        ),
      );
    }

    final isTrash = note.lifecycle.deletedAtUtc != null;
    final stats = NoteRichContentCodec.computeStats(_bodyCtrl.text);

    void saveShortcut() {
      notifier.saveEditedNote(
        note: note,
        title: _titleCtrl.text,
        body: _bodyCtrl.text,
        forceRevision: true,
        revisionSummary: 'Saved with shortcut',
      );
    }

    void wrapIfBodyFocused(String left, String right) {
      if (_bodyFocus.hasFocus) {
        _wrapSelection(note, left, right);
      }
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true):
            saveShortcut,
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true):
            saveShortcut,
        const SingleActivator(LogicalKeyboardKey.keyB, control: true): () =>
            wrapIfBodyFocused('**', '**'),
        const SingleActivator(LogicalKeyboardKey.keyB, meta: true): () =>
            wrapIfBodyFocused('**', '**'),
        const SingleActivator(LogicalKeyboardKey.keyI, control: true): () =>
            wrapIfBodyFocused('*', '*'),
        const SingleActivator(LogicalKeyboardKey.keyI, meta: true): () =>
            wrapIfBodyFocused('*', '*'),
      },
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: [
                _buildAutosaveBadge(context, state, notifier, note),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    SegmentedButton<NotesEditorMode>(
                      segments: [
                        for (final m in NotesEditorMode.values)
                          ButtonSegment(value: m, label: Text(m.label)),
                      ],
                      selected: {state.editorMode},
                      onSelectionChanged: (s) =>
                          notifier.setEditorMode(s.first),
                    ),
                    AppSecondaryButton(
                      label: 'History (${state.revisions.length})',
                      icon: Icons.history,
                      onPressed: () => showNoteVersionHistoryDialog(
                        context: context,
                        note: note,
                      ),
                    ),
                    AppSecondaryButton(
                      label: 'Attachments (${state.attachments.length})',
                      icon: Icons.attach_file,
                      onPressed: () => showNoteAttachmentDialog(
                        context: context,
                        note: note,
                      ),
                    ),
                    AppSecondaryButton(
                      label: 'Save Snapshot',
                      icon: Icons.save_outlined,
                      onPressed: isTrash
                          ? null
                          : () => notifier.saveEditedNote(
                              note: note,
                              title: _titleCtrl.text,
                              body: _bodyCtrl.text,
                              moodTag: note.isJournalEntry
                                  ? (_moodCtrl.text.trim().isEmpty
                                        ? null
                                        : _moodCtrl.text.trim())
                                  : null,
                              clearMood:
                                  note.isJournalEntry &&
                                  _moodCtrl.text.trim().isEmpty,
                              forceRevision: true,
                              revisionSummary: 'Manual snapshot',
                            ),
                    ),
                  ],
                ),
              ],
            ),
            if (isTrash) ...[
              const SizedBox(height: AppSpacing.sm),
              const AppAdvisoryBanner(
                title: 'Trashed Note',
                message:
                    'Restore this note before editing or link exploration.',
                tone: AppSemanticTone.warning,
                icon: Icons.restore_from_trash,
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _titleCtrl,
              enabled: !isTrash,
              style: Theme.of(context).textTheme.titleLarge,
              decoration: const InputDecoration(
                labelText: 'Note title',
                hintText: 'Enter note or journal title',
              ),
              onChanged: (val) => notifier.scheduleAutosave(
                note: note,
                draftTitle: val,
                draftBody: _bodyCtrl.text,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (!note.isJournalEntry) ...[
                  SizedBox(
                    width: 190,
                    child: DropdownButtonFormField<String?>(
                      isExpanded: true,
                      initialValue:
                          state.folders.any((f) => f.id == note.folderId)
                          ? note.folderId
                          : null,
                      decoration: const InputDecoration(labelText: 'Folder'),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Unfiled'),
                        ),
                        for (final f in state.folders)
                          DropdownMenuItem<String?>(
                            value: f.id,
                            child: Text(_folderDisplayPath(f, state.folders)),
                          ),
                      ],
                      onChanged: isTrash
                          ? null
                          : (val) => notifier.saveEditedNote(
                              note: note,
                              title: _titleCtrl.text,
                              body: _bodyCtrl.text,
                              folderId: val,
                              updateFolder: true,
                              forceRevision: false,
                            ),
                    ),
                  ),
                  SizedBox(
                    width: 190,
                    child: DropdownButtonFormField<String?>(
                      isExpanded: true,
                      initialValue:
                          state.collections.any(
                            (c) => c.id == note.collectionId,
                          )
                          ? note.collectionId
                          : null,
                      decoration: const InputDecoration(
                        labelText: 'Collection',
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('None'),
                        ),
                        for (final c in state.collections)
                          DropdownMenuItem<String?>(
                            value: c.id,
                            child: Text(c.name),
                          ),
                      ],
                      onChanged: isTrash
                          ? null
                          : (val) => notifier.saveEditedNote(
                              note: note,
                              title: _titleCtrl.text,
                              body: _bodyCtrl.text,
                              collectionId: val,
                              updateCollection: true,
                              forceRevision: false,
                            ),
                    ),
                  ),
                ],
                SizedBox(
                  width: 155,
                  child: DropdownButtonFormField<NoteContentFormat>(
                    isExpanded: true,
                    initialValue: note.contentFormat,
                    decoration: const InputDecoration(labelText: 'Format'),
                    items: [
                      for (final f in NoteContentFormat.values)
                        DropdownMenuItem(value: f, child: Text(f.label)),
                    ],
                    onChanged: isTrash
                        ? null
                        : (val) {
                            if (val == null) return;
                            notifier.saveEditedNote(
                              note: note,
                              title: _titleCtrl.text,
                              body: _bodyCtrl.text,
                              contentFormat: val,
                              forceRevision: false,
                            );
                          },
                  ),
                ),
                FilterChip(
                  label: const Text('Draft'),
                  selected: note.isDraft,
                  onSelected: isTrash
                      ? null
                      : (v) => notifier.saveEditedNote(
                          note: note,
                          title: _titleCtrl.text,
                          body: _bodyCtrl.text,
                          isDraft: v,
                          forceRevision: false,
                        ),
                ),
                if (note.isJournalEntry)
                  SizedBox(
                    width: 180,
                    child: TextField(
                      controller: _moodCtrl,
                      enabled: !isTrash,
                      decoration: const InputDecoration(
                        labelText: 'Mood / energy (optional)',
                        hintText: 'e.g. calm, curious',
                      ),
                      onSubmitted: (val) => notifier.saveEditedNote(
                        note: note,
                        title: _titleCtrl.text,
                        body: _bodyCtrl.text,
                        moodTag: val.trim().isEmpty ? null : val.trim(),
                        clearMood: val.trim().isEmpty,
                        forceRevision: false,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                AppSecondaryButton(
                  label: 'Tags (${state.selectedNoteTags.length})',
                  icon: Icons.label_outline,
                  onPressed: () => showNoteTagManagerDialog(
                    context: context,
                    noteId: note.id,
                  ),
                ),
                for (final t in state.selectedNoteTags)
                  Chip(
                    label: Text(t.name),
                    onDeleted: isTrash
                        ? null
                        : () {
                            final next = state.selectedNoteTags
                                .where((x) => x.id != t.id)
                                .map((x) => x.id)
                                .toList();
                            notifier.setTagsForNote(
                              noteId: note.id,
                              tagIds: next,
                            );
                          },
                  ),
                AppSecondaryButton(
                  label: 'Link Record / [[Note]]',
                  icon: Icons.link,
                  onPressed: isTrash
                      ? null
                      : () => showNoteLinkEntityDialog(
                          context: context,
                          noteId: note.id,
                          onInsertWikiLink: (wiki) =>
                              _insertSnippet(note, ' $wiki '),
                        ),
                ),
              ],
            ),
            if (!isTrash &&
                state.editorMode != NotesEditorMode.preview &&
                note.contentFormat == NoteContentFormat.markdown) ...[
              const SizedBox(height: AppSpacing.sm),
              _buildFormattingToolbar(context, note),
            ],
            const SizedBox(height: AppSpacing.sm),
            _buildEditorBodyArea(context, state, notifier, note, isTrash),
            const SizedBox(height: AppSpacing.xs),
            Text(
              '${stats.wordCount} words • ${stats.characterCount} characters'
              '${stats.totalChecklistItems > 0 ? " • Checklist ${stats.completedChecklistItems}/${stats.totalChecklistItems} completed" : ""}'
              ' • Revision v${note.lifecycle.version}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const Divider(),
            _buildConnectionsSection(context, state, notifier, note),
          ],
        ),
      ),
    );
  }

  Widget _buildAutosaveBadge(
    BuildContext context,
    NotesWorkspaceState state,
    NotesController notifier,
    Note note,
  ) {
    final (tone, icon) = switch (state.autosavePhase) {
      NotesAutosavePhase.clean => (
        AppSemanticTone.neutral,
        Icons.storage_outlined,
      ),
      NotesAutosavePhase.dirty => (
        AppSemanticTone.warning,
        Icons.edit_outlined,
      ),
      NotesAutosavePhase.saving => (AppSemanticTone.info, Icons.sync),
      NotesAutosavePhase.saved => (
        AppSemanticTone.success,
        Icons.check_circle_outline,
      ),
      NotesAutosavePhase.failed => (AppSemanticTone.error, Icons.error_outline),
      NotesAutosavePhase.conflict => (
        AppSemanticTone.error,
        Icons.warning_amber_rounded,
      ),
    };
    return Wrap(
      spacing: AppSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Semantics(
          container: true,
          liveRegion: true,
          child: AppStatusBadge(
            label: state.autosavePhase.label,
            tone: tone,
            icon: icon,
          ),
        ),
        if (state.autosavePhase == NotesAutosavePhase.failed)
          AppSecondaryButton(
            label: 'Retry Save',
            icon: Icons.refresh,
            onPressed: () => notifier.saveEditedNote(
              note: note,
              title: _titleCtrl.text,
              body: _bodyCtrl.text,
              forceRevision: false,
            ),
          ),
        if (state.autosavePhase == NotesAutosavePhase.conflict)
          AppPrimaryButton(
            label: 'Resolve Conflict',
            icon: Icons.merge_type,
            onPressed: () => showNoteConflictDialog(context: context),
          ),
      ],
    );
  }

  Widget _buildFormattingToolbar(BuildContext context, Note note) {
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        IconButton(
          tooltip: 'Heading 1',
          icon: const Icon(Icons.looks_one_outlined, size: 20),
          onPressed: () => _insertLinePrefix(note, '# '),
        ),
        IconButton(
          tooltip: 'Heading 2',
          icon: const Icon(Icons.looks_two_outlined, size: 20),
          onPressed: () => _insertLinePrefix(note, '## '),
        ),
        IconButton(
          tooltip: 'Bold (Ctrl+B)',
          icon: const Icon(Icons.format_bold, size: 20),
          onPressed: () => _wrapSelection(note, '**', '**'),
        ),
        IconButton(
          tooltip: 'Italic (Ctrl+I)',
          icon: const Icon(Icons.format_italic, size: 20),
          onPressed: () => _wrapSelection(note, '*', '*'),
        ),
        IconButton(
          tooltip: 'Strikethrough',
          icon: const Icon(Icons.format_strikethrough, size: 20),
          onPressed: () => _wrapSelection(note, '~~', '~~'),
        ),
        IconButton(
          tooltip: 'Bulleted List',
          icon: const Icon(Icons.format_list_bulleted, size: 20),
          onPressed: () => _insertLinePrefix(note, '- '),
        ),
        IconButton(
          tooltip: 'Numbered List',
          icon: const Icon(Icons.format_list_numbered, size: 20),
          onPressed: () => _insertLinePrefix(note, '1. '),
        ),
        IconButton(
          tooltip: 'Checklist Item',
          icon: const Icon(Icons.checklist, size: 20),
          onPressed: () => _insertLinePrefix(note, '- [ ] '),
        ),
        IconButton(
          tooltip: 'Blockquote',
          icon: const Icon(Icons.format_quote, size: 20),
          onPressed: () => _insertLinePrefix(note, '> '),
        ),
        IconButton(
          tooltip: 'Code Block',
          icon: const Icon(Icons.code, size: 20),
          onPressed: () => _wrapSelection(note, '```\n', '\n```'),
        ),
        IconButton(
          tooltip: 'Divider',
          icon: const Icon(Icons.horizontal_rule, size: 20),
          onPressed: () => _insertSnippet(note, '\n---\n'),
        ),
        IconButton(
          tooltip: 'Clear Basic Formatting',
          icon: const Icon(Icons.format_clear, size: 20),
          onPressed: () {
            final cleaned = NoteRichContentCodec.toPlainText(
              note.copyWith(body: _bodyCtrl.text),
            );
            _suppressTextSync = true;
            _bodyCtrl.text = cleaned;
            _suppressTextSync = false;
            _recordBodyDraft(note, cleaned);
          },
        ),
        IconButton(
          tooltip: 'Undo',
          icon: const Icon(Icons.undo, size: 20),
          onPressed: _undoStack.length >= 2 ? () => _performUndo(note) : null,
        ),
        IconButton(
          tooltip: 'Redo',
          icon: const Icon(Icons.redo, size: 20),
          onPressed: _redoStack.isNotEmpty ? () => _performRedo(note) : null,
        ),
      ],
    );
  }

  Widget _buildEditorBodyArea(
    BuildContext context,
    NotesWorkspaceState state,
    NotesController notifier,
    Note note,
    bool isTrash,
  ) {
    final editorField = TextField(
      controller: _bodyCtrl,
      focusNode: _bodyFocus,
      enabled: !isTrash,
      minLines: 10,
      maxLines: 18,
      decoration: InputDecoration(
        labelText: note.contentFormat == NoteContentFormat.plainText
            ? 'Plain text content'
            : 'Markdown content (supports [[noteId]] wiki-links & - [ ] checklists)',
        alignLabelWithHint: true,
      ),
      onChanged: (val) => _recordBodyDraft(note, val),
    );

    final previewPane = Container(
      padding: const EdgeInsets.all(12),
      constraints: const BoxConstraints(minHeight: 220),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.sm),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: _SafeRichNoteReader(
        body: _bodyCtrl.text,
        isPlainText: note.contentFormat == NoteContentFormat.plainText,
        allNotes: state.allActiveNotes,
        searchQuery: state.searchQuery,
        onToggleChecklistLine: isTrash
            ? null
            : (lineIdx) => notifier.toggleChecklistLine(note, lineIdx),
        onOpenInternalNote: (targetId) => notifier.selectNote(targetId),
      ),
    );

    switch (state.editorMode) {
      case NotesEditorMode.edit:
        return editorField;
      case NotesEditorMode.preview:
        return previewPane;
      case NotesEditorMode.split:
        return LayoutBuilder(
          builder: (context, c) {
            if (c.maxWidth < 700) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  editorField,
                  const SizedBox(height: AppSpacing.sm),
                  previewPane,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: editorField),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: previewPane),
              ],
            );
          },
        );
    }
  }

  Widget _buildConnectionsSection(
    BuildContext context,
    NotesWorkspaceState state,
    NotesController notifier,
    Note note,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Connections & Backlinks',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: AppSpacing.xs),
        if (state.backlinks.isEmpty &&
            state.outgoingLinks.isEmpty &&
            state.tagRelatedNotes.isEmpty &&
            state.entityLinks.isEmpty)
          const Text(
            'No backlinks, related notes, or linked records yet. Use "Link Record / [[Note]]" above to build your knowledge base.',
          ),
        if (state.backlinks.isNotEmpty) ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('Backlinks:'),
              for (final b in state.backlinks)
                ActionChip(
                  avatar: const Icon(Icons.subdirectory_arrow_left, size: 16),
                  label: Text(b.title),
                  onPressed: () => notifier.selectNote(b.id),
                ),
            ],
          ),
          const SizedBox(height: 6),
        ],
        if (state.tagRelatedNotes.isNotEmpty) ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('Related by tag:'),
              for (final r in state.tagRelatedNotes.take(6))
                ActionChip(
                  avatar: const Icon(Icons.label_outline, size: 16),
                  label: Text(r.title),
                  onPressed: () => notifier.selectNote(r.id),
                ),
            ],
          ),
          const SizedBox(height: 6),
        ],
        for (final link in state.entityLinks)
          Builder(
            builder: (context) {
              final desc = notifier.describeEntityLink(link);
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  desc.isBrokenOrArchived
                      ? Icons.link_off
                      : Icons.link_outlined,
                ),
                title: Text(desc.label),
                subtitle: Text(desc.statusNote),
                trailing: Wrap(
                  spacing: 4,
                  children: [
                    TextButton(
                      onPressed: () => context.go(desc.route),
                      child: const Text('Open'),
                    ),
                    IconButton(
                      tooltip: 'Unlink',
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () =>
                          notifier.removeEntityLink(link.id, note.id),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}

/// Renders sanitized Markdown & plain text safely without executing HTML/scripts.
class _SafeRichNoteReader extends StatelessWidget {
  const _SafeRichNoteReader({
    required this.body,
    required this.isPlainText,
    required this.allNotes,
    required this.searchQuery,
    required this.onToggleChecklistLine,
    required this.onOpenInternalNote,
  });

  final String body;
  final bool isPlainText;
  final List<Note> allNotes;
  final String searchQuery;
  final ValueChanged<int>? onToggleChecklistLine;
  final ValueChanged<String> onOpenInternalNote;

  @override
  Widget build(BuildContext context) {
    final safe = NoteRichContentCodec.sanitizeRichContentToSafeMarkdown(body);
    if (safe.trim().isEmpty) {
      return const Text('(Empty note)');
    }
    if (isPlainText) {
      return SelectableText(safe);
    }

    final noteById = {for (final n in allNotes) n.id: n};
    final lines = safe.split('\n');
    final widgets = <Widget>[];
    bool inCodeBlock = false;
    final codeBuf = <String>[];

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (line.trim().startsWith('```')) {
        if (inCodeBlock) {
          widgets.add(
            Container(
              width: double.infinity,
              margin: const EdgeInsets.symmetric(vertical: 4),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(AppRadii.sm),
              ),
              child: SelectableText(
                codeBuf.join('\n'),
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(fontFamily: 'monospace'),
              ),
            ),
          );
          codeBuf.clear();
          inCodeBlock = false;
        } else {
          inCodeBlock = true;
        }
        continue;
      }
      if (inCodeBlock) {
        codeBuf.add(line);
        continue;
      }
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        widgets.add(const SizedBox(height: 6));
        continue;
      }
      if (trimmed == '---' || trimmed == '***') {
        widgets.add(const Divider());
        continue;
      }
      if (trimmed.startsWith('### ')) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Semantics(
              header: true,
              child: Text(
                trimmed.substring(4),
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
          ),
        );
        continue;
      }
      if (trimmed.startsWith('## ')) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Semantics(
              header: true,
              child: Text(
                trimmed.substring(3),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
        );
        continue;
      }
      if (trimmed.startsWith('# ')) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Semantics(
              header: true,
              child: Text(
                trimmed.substring(2),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
          ),
        );
        continue;
      }
      if (trimmed.startsWith('- [ ] ') || trimmed.startsWith('- [x] ')) {
        final checked = trimmed.startsWith('- [x] ');
        final itemText = trimmed.substring(6);
        widgets.add(
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: checked,
            title: Text(
              itemText,
              style: checked
                  ? const TextStyle(decoration: TextDecoration.lineThrough)
                  : null,
            ),
            onChanged: onToggleChecklistLine == null
                ? null
                : (_) => onToggleChecklistLine!(i),
          ),
        );
        continue;
      }
      if (trimmed.startsWith('> ')) {
        widgets.add(
          Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.only(left: 10, top: 4, bottom: 4),
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(
                  color: Theme.of(context).colorScheme.primary,
                  width: 3,
                ),
              ),
            ),
            child: Text(trimmed.substring(2)),
          ),
        );
        continue;
      }

      // Check for internal [[noteId]] wiki links on this line.
      final wikiMatches = RegExp(r'\[\[([A-Za-z0-9\-_]{8,64})\]\]')
          .allMatches(trimmed)
          .toList();
      widgets.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _renderHighlightedLine(context, trimmed),
              if (wikiMatches.isNotEmpty)
                Wrap(
                  spacing: 6,
                  children: [
                    for (final m in wikiMatches)
                      Builder(
                        builder: (context) {
                          final targetId = m.group(1)!;
                          final targetNote = noteById[targetId];
                          return ActionChip(
                            avatar: Icon(
                              targetNote == null
                                  ? Icons.link_off
                                  : Icons.note_outlined,
                              size: 14,
                            ),
                            label: Text(
                              targetNote?.title ?? 'Broken link ($targetId)',
                            ),
                            onPressed: targetNote == null
                                ? null
                                : () => onOpenInternalNote(targetId),
                          );
                        },
                      ),
                  ],
                ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }

  Widget _renderHighlightedLine(BuildContext context, String text) {
    final q = searchQuery.trim().toLowerCase();
    if (q.isEmpty || !text.toLowerCase().contains(q)) {
      return SelectableText(text);
    }
    final lower = text.toLowerCase();
    final idx = lower.indexOf(q);
    final highlightColor = Theme.of(context).colorScheme.primaryContainer
        .withAlpha(160);
    return SelectableText.rich(
      TextSpan(
        children: [
          if (idx > 0) TextSpan(text: text.substring(0, idx)),
          TextSpan(
            text: text.substring(idx, idx + q.length),
            style: TextStyle(
              backgroundColor: highlightColor,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (idx + q.length < text.length)
            TextSpan(text: text.substring(idx + q.length)),
        ],
      ),
    );
  }
}
