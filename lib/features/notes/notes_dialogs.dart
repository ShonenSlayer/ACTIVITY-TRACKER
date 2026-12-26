import 'dart:convert';

import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/application/services/notes_journal_service.dart';
import 'package:activity_learning_tracker/core/security/sensitive_data_redactor.dart';
import 'package:activity_learning_tracker/domain/entities/note.dart';
import 'package:activity_learning_tracker/domain/services/note_rich_content_codec.dart';
import 'package:activity_learning_tracker/features/notes/notes_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Dialog creating or editing a [NoteFolder] with optional parent folder nesting.
Future<void> showNoteFolderDialog({
  required BuildContext context,
  NoteFolder? existing,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _NoteFolderDialog(existing: existing),
  );
}

class _NoteFolderDialog extends ConsumerStatefulWidget {
  const _NoteFolderDialog({this.existing});

  final NoteFolder? existing;

  @override
  ConsumerState<_NoteFolderDialog> createState() => _NoteFolderDialogState();
}

class _NoteFolderDialogState extends ConsumerState<_NoteFolderDialog> {
  late final TextEditingController _nameCtrl;
  String? _parentFolderId;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.existing?.name ?? '');
    _parentFolderId = widget.existing?.parentFolderId;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(notesControllerProvider);
    final notifier = ref.read(notesControllerProvider.notifier);
    final folders = state.folders
        .where((f) => f.id != widget.existing?.id)
        .toList();

    return AlertDialog(
      scrollable: true,
      title: Text(widget.existing == null ? 'New Folder' : 'Edit Folder'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextInput(
            label: 'Folder name',
            controller: _nameCtrl,
            hintText: 'e.g. Architecture Notes',
          ),
          const SizedBox(height: AppSpacing.sm),
          DropdownButtonFormField<String?>(
            isExpanded: true,
            initialValue: folders.any((f) => f.id == _parentFolderId)
                ? _parentFolderId
                : null,
            decoration: const InputDecoration(
              labelText: 'Parent folder (optional)',
            ),
            items: [
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('Top-level folder'),
              ),
              for (final f in folders)
                DropdownMenuItem<String?>(value: f.id, child: Text(f.name)),
            ],
            onChanged: (val) => setState(() => _parentFolderId = val),
          ),
          Semantics(
            container: true,
            liveRegion: true,
            child: _error == null
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
          ),
        ],
      ),
      actions: [
        if (widget.existing != null)
          TextButton(
            onPressed: _saving
                ? null
                : () async {
                    final ok = await showAppConfirmDialog(
                      context: context,
                      title: 'Delete Folder',
                      message:
                          'Delete folder "${widget.existing!.name}"? Notes inside will become unfiled and remain safe.',
                      confirmLabel: 'Delete Folder',
                    );
                    if (!ok || !context.mounted) return;
                    await notifier.deleteFolder(widget.existing!.id);
                    if (context.mounted) Navigator.of(context).pop();
                  },
            child: const Text('Delete'),
          ),
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving
              ? null
              : () async {
                  final name = _nameCtrl.text.trim();
                  if (name.isEmpty) {
                    setState(() => _error = 'Folder name is required.');
                    return;
                  }
                  setState(() {
                    _saving = true;
                    _error = null;
                  });
                  final ok = await notifier.saveFolder(
                    name: name,
                    existing: widget.existing,
                    parentFolderId: _parentFolderId,
                  );
                  if (!context.mounted) return;
                  if (ok) {
                    Navigator.of(context).pop();
                  } else {
                    setState(() {
                      _saving = false;
                      _error =
                          ref.read(notesControllerProvider).errorMessage ??
                          'Could not save folder.';
                    });
                  }
                },
          child: const Text('Save Folder'),
        ),
      ],
    );
  }
}

/// Dialog creating or editing a [NoteCollection].
Future<void> showNoteCollectionDialog({
  required BuildContext context,
  NoteCollection? existing,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _NoteCollectionDialog(existing: existing),
  );
}

class _NoteCollectionDialog extends ConsumerStatefulWidget {
  const _NoteCollectionDialog({this.existing});

  final NoteCollection? existing;

  @override
  ConsumerState<_NoteCollectionDialog> createState() =>
      _NoteCollectionDialogState();
}

class _NoteCollectionDialogState extends ConsumerState<_NoteCollectionDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.existing?.name ?? '');
    _descCtrl = TextEditingController(text: widget.existing?.description ?? '');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notifier = ref.read(notesControllerProvider.notifier);

    return AlertDialog(
      scrollable: true,
      title: Text(
        widget.existing == null ? 'New Collection' : 'Edit Collection',
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextInput(
            label: 'Collection / notebook name',
            controller: _nameCtrl,
            hintText: 'e.g. Exam Study Notebook',
          ),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            controller: _descCtrl,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Description (optional)',
            ),
          ),
          Semantics(
            container: true,
            liveRegion: true,
            child: _error == null
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
          ),
        ],
      ),
      actions: [
        if (widget.existing != null)
          TextButton(
            onPressed: _saving
                ? null
                : () async {
                    await notifier.deleteCollection(widget.existing!.id);
                    if (context.mounted) Navigator.of(context).pop();
                  },
            child: const Text('Delete'),
          ),
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving
              ? null
              : () async {
                  final name = _nameCtrl.text.trim();
                  if (name.isEmpty) {
                    setState(() => _error = 'Collection name is required.');
                    return;
                  }
                  setState(() {
                    _saving = true;
                    _error = null;
                  });
                  final ok = await notifier.saveCollection(
                    name: name,
                    description: _descCtrl.text.trim(),
                    existing: widget.existing,
                  );
                  if (!context.mounted) return;
                  if (ok) {
                    Navigator.of(context).pop();
                  } else {
                    setState(() {
                      _saving = false;
                      _error =
                          ref.read(notesControllerProvider).errorMessage ??
                          'Could not save collection.';
                    });
                  }
                },
          child: const Text('Save Collection'),
        ),
      ],
    );
  }
}

/// Dialog creating or toggling tags on a note.
Future<void> showNoteTagManagerDialog({
  required BuildContext context,
  required String noteId,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _NoteTagManagerDialog(noteId: noteId),
  );
}

class _NoteTagManagerDialog extends ConsumerStatefulWidget {
  const _NoteTagManagerDialog({required this.noteId});

  final String noteId;

  @override
  ConsumerState<_NoteTagManagerDialog> createState() =>
      _NoteTagManagerDialogState();
}

class _NoteTagManagerDialogState extends ConsumerState<_NoteTagManagerDialog> {
  final _newTagCtrl = TextEditingController();
  String? _tagError;

  @override
  void dispose() {
    _newTagCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(notesControllerProvider);
    final notifier = ref.read(notesControllerProvider.notifier);
    final selectedIds = state.selectedNoteTags.map((t) => t.id).toSet();

    return AlertDialog(
      scrollable: true,
      title: const Text('Manage Note Tags'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: AppTextInput(
                  label: 'New tag name',
                  controller: _newTagCtrl,
                  hintText: 'e.g. reflection, kotlin, sql',
                  errorText: _tagError,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              FilledButton(
                onPressed: () async {
                  final raw = _newTagCtrl.text.trim();
                  if (raw.isEmpty) {
                    setState(() => _tagError = 'Enter a tag name.');
                    return;
                  }
                  setState(() => _tagError = null);
                  await notifier.createOrSelectTagForNote(
                    noteId: widget.noteId,
                    tagName: raw,
                  );
                  _newTagCtrl.clear();
                },
                child: const Text('Add'),
              ),
            ],
          ),
          Semantics(
            container: true,
            liveRegion: true,
            label: _tagError ?? '',
            child: const SizedBox.shrink(),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (state.tags.isEmpty)
            const Text('No tags created yet.')
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in state.tags)
                  FilterChip(
                    label: Text(t.name),
                    selected: selectedIds.contains(t.id),
                    onSelected: (checked) async {
                      final next = Set<String>.of(selectedIds);
                      if (checked) {
                        next.add(t.id);
                      } else {
                        next.remove(t.id);
                      }
                      await notifier.setTagsForNote(
                        noteId: widget.noteId,
                        tagIds: next.toList(),
                      );
                    },
                  ),
              ],
            ),
        ],
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

/// Dialog linking a note to an existing Activity, Learning Item, Goal, Project,
/// Task, Focus Session, Routine, Calendar Event, OR inserting an internal `[[noteId]]` link.
Future<void> showNoteLinkEntityDialog({
  required BuildContext context,
  required String noteId,
  ValueChanged<String>? onInsertWikiLink,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _NoteLinkEntityDialog(
      noteId: noteId,
      onInsertWikiLink: onInsertWikiLink,
    ),
  );
}

class _NoteLinkEntityDialog extends ConsumerStatefulWidget {
  const _NoteLinkEntityDialog({required this.noteId, this.onInsertWikiLink});

  final String noteId;
  final ValueChanged<String>? onInsertWikiLink;

  @override
  ConsumerState<_NoteLinkEntityDialog> createState() =>
      _NoteLinkEntityDialogState();
}

class _NoteLinkEntityDialogState extends ConsumerState<_NoteLinkEntityDialog> {
  String _mode = 'entity'; // entity | wiki
  NoteLinkTargetKind _kind = NoteLinkTargetKind.task;
  String? _targetId;
  String? _targetNoteId;

  List<({String id, String label})> _optionsForKind(
    NotesWorkspaceState state,
    NoteLinkTargetKind kind,
  ) {
    return switch (kind) {
      NoteLinkTargetKind.activity => [
        for (final a in state.activities) (id: a.id, label: a.title),
      ],
      NoteLinkTargetKind.learningItem => [
        for (final l in state.learningItems) (id: l.id, label: l.title),
      ],
      NoteLinkTargetKind.goal => [
        for (final g in state.goals) (id: g.id, label: g.title),
      ],
      NoteLinkTargetKind.project => [
        for (final p in state.projects) (id: p.id, label: p.title),
      ],
      NoteLinkTargetKind.task => [
        for (final t in state.tasks) (id: t.id, label: t.title),
      ],
      NoteLinkTargetKind.focusSession => [
        for (final f in state.focusSessions) (id: f.id, label: f.title),
      ],
      NoteLinkTargetKind.routine => [
        for (final r in state.routines) (id: r.id, label: r.title),
      ],
      NoteLinkTargetKind.calendarEvent => [
        for (final c in state.calendarEvents) (id: c.id, label: c.title),
      ],
    };
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(notesControllerProvider);
    final notifier = ref.read(notesControllerProvider.notifier);
    final options = _optionsForKind(state, _kind);
    final validTarget = options.any((o) => o.id == _targetId)
        ? _targetId
        : options.firstOrNull?.id;
    final otherNotes = state.allActiveNotes
        .where((n) => n.id != widget.noteId)
        .toList();
    final validWikiTarget = otherNotes.any((n) => n.id == _targetNoteId)
        ? _targetNoteId
        : otherNotes.firstOrNull?.id;

    return AlertDialog(
      scrollable: true,
      title: const Text('Link Note to Record or Note'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'entity', label: Text('Module Record')),
              ButtonSegment(value: 'wiki', label: Text('Internal [[Note]]')),
            ],
            selected: {_mode},
            onSelectionChanged: (s) => setState(() => _mode = s.first),
          ),
          const SizedBox(height: AppSpacing.md),
          if (_mode == 'entity') ...[
            DropdownButtonFormField<NoteLinkTargetKind>(
              isExpanded: true,
              initialValue: _kind,
              decoration: const InputDecoration(labelText: 'Module type'),
              items: [
                for (final k in NoteLinkTargetKind.values)
                  DropdownMenuItem(value: k, child: Text(k.name)),
              ],
              onChanged: (val) {
                if (val == null) return;
                setState(() {
                  _kind = val;
                  _targetId = null;
                });
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            if (options.isEmpty)
              Text('No ${_kind.name} records available yet.')
            else
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: validTarget,
                decoration: const InputDecoration(labelText: 'Target record'),
                items: [
                  for (final o in options)
                    DropdownMenuItem(value: o.id, child: Text(o.label)),
                ],
                onChanged: (val) => setState(() => _targetId = val),
              ),
          ] else ...[
            if (otherNotes.isEmpty)
              const Text('Create another note first to link between notes.')
            else
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: validWikiTarget,
                decoration: const InputDecoration(labelText: 'Target note'),
                items: [
                  for (final n in otherNotes)
                    DropdownMenuItem(value: n.id, child: Text(n.title)),
                ],
                onChanged: (val) => setState(() => _targetNoteId = val),
              ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed:
              (_mode == 'entity' && validTarget == null) ||
                  (_mode == 'wiki' && validWikiTarget == null)
              ? null
              : () async {
                  if (_mode == 'entity') {
                    await notifier.addEntityLink(
                      noteId: widget.noteId,
                      kind: _kind,
                      targetId: validTarget!,
                    );
                  } else {
                    widget.onInsertWikiLink?.call('[[${validWikiTarget!}]]');
                  }
                  if (context.mounted) Navigator.of(context).pop();
                },
          child: Text(_mode == 'entity' ? 'Link Record' : 'Insert [[Link]]'),
        ),
      ],
    );
  }
}

/// Dialog inspecting [NoteRevision] snapshots and allowing explicit restoration.
Future<void> showNoteVersionHistoryDialog({
  required BuildContext context,
  required Note note,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _NoteVersionHistoryDialog(note: note),
  );
}

class _NoteVersionHistoryDialog extends ConsumerStatefulWidget {
  const _NoteVersionHistoryDialog({required this.note});

  final Note note;

  @override
  ConsumerState<_NoteVersionHistoryDialog> createState() =>
      _NoteVersionHistoryDialogState();
}

class _NoteVersionHistoryDialogState
    extends ConsumerState<_NoteVersionHistoryDialog> {
  String? _selectedRevId;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(notesControllerProvider);
    final notifier = ref.read(notesControllerProvider.notifier);
    final revs = state.revisions;
    final selectedRev =
        revs.where((r) => r.id == _selectedRevId).firstOrNull ??
        revs.firstOrNull;

    return AlertDialog(
      scrollable: true,
      title: Text('Version History — ${widget.note.title}'),
      content: SizedBox(
        width: 560,
        child: revs.isEmpty
            ? const Text('No revision snapshots saved for this note yet.')
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Restoring an earlier revision preserves your current text as a new snapshot first.',
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  for (final r in revs.take(20))
                    ListTile(
                      selected: selectedRev?.id == r.id,
                      dense: true,
                      title: Text(
                        'v${r.noteVersion}: ${r.titleSnapshot} (${r.changeSummary})',
                      ),
                      subtitle: Text(
                        'Saved ${r.createdAtUtc.toLocal().toIso8601String().substring(0, 19).replaceFirst('T', ' ')}',
                      ),
                      onTap: () => setState(() => _selectedRevId = r.id),
                    ),
                  if (selectedRev != null) ...[
                    const Divider(),
                    Text(
                      'Preview (v${selectedRev.noteVersion})',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadii.sm),
                        border: Border.all(
                          color: Theme.of(context).dividerColor,
                        ),
                      ),
                      child: SelectableText(
                        selectedRev.bodySnapshot.isEmpty
                            ? '(Empty body)'
                            : selectedRev.bodySnapshot,
                      ),
                    ),
                  ],
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
        if (selectedRev != null)
          FilledButton.icon(
            icon: const Icon(Icons.restore),
            onPressed: () async {
              await notifier.restoreRevision(
                noteId: widget.note.id,
                revisionId: selectedRev.id,
              );
              if (context.mounted) Navigator.of(context).pop();
            },
            label: Text('Restore v${selectedRev.noteVersion}'),
          ),
      ],
    );
  }
}

/// Dialog creating or inspecting verified note attachments and storage usage.
Future<void> showNoteAttachmentDialog({
  required BuildContext context,
  required Note note,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _NoteAttachmentDialog(note: note),
  );
}

class _NoteAttachmentDialog extends ConsumerStatefulWidget {
  const _NoteAttachmentDialog({required this.note});

  final Note note;

  @override
  ConsumerState<_NoteAttachmentDialog> createState() =>
      _NoteAttachmentDialogState();
}

class _NoteAttachmentDialogState extends ConsumerState<_NoteAttachmentDialog> {
  final _fileNameCtrl = TextEditingController(text: 'study-snippet.md');
  final _contentCtrl = TextEditingController();
  String _mimeType = 'text/markdown';
  String? _inspectedPreview;
  String? _error;
  bool _pickingFile = false;

  @override
  void dispose() {
    _fileNameCtrl.dispose();
    _contentCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(notesControllerProvider);
    final notifier = ref.read(notesControllerProvider.notifier);
    final usage = state.storageUsage;

    return AlertDialog(
      scrollable: true,
      title: Text('Attachments — ${widget.note.title}'),
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (usage != null)
              Text(
                'Storage mode: ${usage.supportsLocalDiskFiles ? "Local disk (sandboxed app directory, SHA-256 verified)" : "Browser Web metadata-only (file bytes not persisted to disk)"} • Total: ${usage.totalCount} files (${usage.totalBytes} bytes) • Missing: ${usage.missingCount}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                AppPrimaryButton(
                  label: _pickingFile
                      ? 'Selecting File...'
                      : 'Choose File from Device...',
                  icon: Icons.upload_file_outlined,
                  onPressed: _pickingFile
                      ? null
                      : () async {
                          setState(() {
                            _pickingFile = true;
                            _error = null;
                          });
                          try {
                            final picker = ref.read(filePickerAdapterProvider);
                            final picked = await picker.pickAttachmentFiles();
                            if (!mounted || picked.isEmpty) return;
                            for (final file in picked) {
                              final res = await notifier.attachBytesToNote(
                                noteId: widget.note.id,
                                rawFileName: file.fileName,
                                mimeType: file.mimeType,
                                bytes: file.bytes,
                              );
                              if (res == null && mounted) {
                                setState(
                                  () => _error =
                                      ref
                                          .read(notesControllerProvider)
                                          .errorMessage ??
                                      'Failed to attach ${file.fileName}.',
                                );
                                break;
                              }
                            }
                          } catch (e) {
                            if (mounted) {
                              setState(
                                () => _error =
                                    SensitiveDataRedactor.redactError(e),
                              );
                            }
                          } finally {
                            if (mounted) {
                              setState(() => _pickingFile = false);
                            }
                          }
                        },
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            const Divider(),
            Text(
              'Or Add Plain-Text / Markdown Snippet',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: AppSpacing.xs),
            AppTextInput(
              label: 'File name (safe basename)',
              controller: _fileNameCtrl,
              hintText: 'summary.md or reference.txt',
            ),
            const SizedBox(height: AppSpacing.sm),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _mimeType,
              decoration: const InputDecoration(labelText: 'MIME type'),
              items: const [
                DropdownMenuItem(
                  value: 'text/markdown',
                  child: Text('text/markdown'),
                ),
                DropdownMenuItem(
                  value: 'text/plain',
                  child: Text('text/plain'),
                ),
                DropdownMenuItem(
                  value: 'application/json',
                  child: Text('application/json'),
                ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _mimeType = v);
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _contentCtrl,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Attachment text / payload',
                hintText: 'Paste document notes, JSON, or reference snippet...',
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            AppPrimaryButton(
              label: 'Attach Locally',
              icon: Icons.attach_file,
              onPressed: () async {
                final name = _fileNameCtrl.text.trim();
                final body = _contentCtrl.text;
                if (name.isEmpty) {
                  setState(() => _error = 'File name is required.');
                  return;
                }
                if (body.isEmpty) {
                  setState(() => _error = 'Enter attachment payload content.');
                  return;
                }
                setState(() => _error = null);
                final res = await notifier.attachBytesToNote(
                  noteId: widget.note.id,
                  rawFileName: name,
                  mimeType: _mimeType,
                  bytes: utf8.encode(body),
                );
                if (res != null && mounted) {
                  _contentCtrl.clear();
                } else if (mounted) {
                  setState(
                    () => _error =
                        ref.read(notesControllerProvider).errorMessage ??
                        'Attachment failed.',
                  );
                }
              },
            ),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Semantics(
                container: true,
                liveRegion: true,
                label: 'Error: $_error',
                child: MergeSemantics(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.error_outline,
                        color: Theme.of(context).colorScheme.error,
                        size: 18,
                      ),
                      const SizedBox(width: AppSpacing.xxs),
                      Expanded(
                        child: Text(
                          'Error: $_error',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const Divider(),
            if (state.attachments.isEmpty)
              const Text('No attachments linked to this note.')
            else
              for (final a in state.attachments) ...[
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            a.storageStatus ==
                                    AttachmentStorageStatus.missingFile
                                ? Icons.broken_image_outlined
                                : Icons.insert_drive_file_outlined,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${a.fileName} (${a.sizeBytes} bytes)',
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                                Text(
                                  '${a.mimeType} • ${a.storageStatus.label}\n'
                                  'SHA-256: ${a.sha256Hex.substring(0, 12)}...',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: [
                          if (a.storageStatus ==
                              AttachmentStorageStatus.storedLocally) ...[
                            IconButton(
                              tooltip: 'Verify & Preview ${a.fileName}',
                              icon: const Icon(Icons.visibility_outlined),
                              onPressed: () async {
                                try {
                                  final bytes = await notifier
                                      .readAttachmentBytesVerified(a);
                                  if (!mounted) return;
                                  final preview = bytes == null
                                      ? 'No local bytes available.'
                                      : (a.mimeType.startsWith('text/') ||
                                                a.mimeType == 'application/json'
                                            ? utf8.decode(
                                                bytes,
                                                allowMalformed: true,
                                              )
                                            : 'Verified ${a.mimeType} (${bytes.length} bytes, SHA-256: ${a.sha256Hex}).');
                                  setState(() {
                                    _inspectedPreview = preview;
                                  });
                                } catch (e) {
                                  if (!mounted) return;
                                  setState(
                                    () => _error =
                                        SensitiveDataRedactor.redactError(e),
                                  );
                                }
                              },
                            ),
                            IconButton(
                              tooltip: 'Save Copy of ${a.fileName}',
                              icon: const Icon(Icons.download_outlined),
                              onPressed: () async {
                                try {
                                  final bytes = await notifier
                                      .readAttachmentBytesVerified(a);
                                  if (bytes == null) {
                                    if (mounted) {
                                      setState(
                                        () => _error =
                                            'No local bytes available to save.',
                                      );
                                    }
                                    return;
                                  }
                                  final saved = await ref
                                      .read(filePickerAdapterProvider)
                                      .saveExportFile(
                                        fileName: a.fileName,
                                        bytes: Uint8List.fromList(bytes),
                                        mimeType: a.mimeType,
                                        dialogTitle: 'Save Attachment Copy',
                                      );
                                  if (!mounted) return;
                                  if (!saved) {
                                    setState(
                                      () => _error = 'Save copy cancelled or unsupported on this runtime.',
                                    );
                                  }
                                } catch (e) {
                                  if (mounted) {
                                    setState(
                                      () => _error =
                                          SensitiveDataRedactor.redactError(e),
                                    );
                                  }
                                }
                              },
                            ),
                          ],
                          IconButton(
                            tooltip: 'Remove ${a.fileName}',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => notifier.removeAttachment(a),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
              ],
            if (_inspectedPreview != null) ...[
              const Divider(),
              Semantics(
                container: true,
                liveRegion: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Verified Attachment Content',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 6),
                    SelectableText(_inspectedPreview!),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

/// Unified Export & Security-Validated Import Preview dialog.
Future<void> showNoteExportImportDialog({
  required BuildContext context,
  required List<String> defaultExportIds,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _NoteExportImportDialog(defaultExportIds: defaultExportIds),
  );
}

class _NoteExportImportDialog extends ConsumerStatefulWidget {
  const _NoteExportImportDialog({required this.defaultExportIds});

  final List<String> defaultExportIds;

  @override
  ConsumerState<_NoteExportImportDialog> createState() =>
      _NoteExportImportDialogState();
}

class _NoteExportImportDialogState
    extends ConsumerState<_NoteExportImportDialog> {
  String _tab = 'export'; // export | import
  NoteExportFormat _format = NoteExportFormat.markdown;
  String _exportedPayload = '';
  final _importCtrl = TextEditingController();
  NoteImportPreview? _preview;
  NoteImportDuplicatePolicy _duplicatePolicy =
      NoteImportDuplicatePolicy.skipDuplicates;
  String? _targetFolderId;
  String? _targetCollectionId;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    Future.microtask(_runExport);
  }

  @override
  void dispose() {
    _importCtrl.dispose();
    super.dispose();
  }

  Future<void> _runExport() async {
    final notifier = ref.read(notesControllerProvider.notifier);
    final state = ref.read(notesControllerProvider);
    final ids = widget.defaultExportIds.isNotEmpty
        ? widget.defaultExportIds
        : state.notes.map((n) => n.id).toList();
    final payload = await notifier.exportNotesPayload(
      noteIds: ids,
      format: _format,
    );
    if (!mounted) return;
    setState(() {
      _exportedPayload = payload;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(notesControllerProvider);
    final notifier = ref.read(notesControllerProvider.notifier);

    return AlertDialog(
      scrollable: true,
      title: const Text('Export & Import Notes'),
      content: SizedBox(
        width: 600,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'export', label: Text('Export')),
                ButtonSegment(value: 'import', label: Text('Import Preview')),
              ],
              selected: {_tab},
              onSelectionChanged: (s) => setState(() => _tab = s.first),
            ),
            const SizedBox(height: AppSpacing.md),
            if (_tab == 'export') ...[
              DropdownButtonFormField<NoteExportFormat>(
                isExpanded: true,
                initialValue: _format,
                decoration: const InputDecoration(labelText: 'Export format'),
                items: const [
                  DropdownMenuItem(
                    value: NoteExportFormat.markdown,
                    child: Text('Markdown (.md with YAML frontmatter)'),
                  ),
                  DropdownMenuItem(
                    value: NoteExportFormat.json,
                    child: Text(
                      'Structured JSON (alt-notes-export/v1 — preserves history, tags & attachments)',
                    ),
                  ),
                  DropdownMenuItem(
                    value: NoteExportFormat.plainText,
                    child: Text('Plain Text (.txt — content only)'),
                  ),
                  DropdownMenuItem(
                    value: NoteExportFormat.html,
                    child: Text('Sanitized HTML (.html — reader output)'),
                  ),
                  DropdownMenuItem(
                    value: NoteExportFormat.pdf,
                    child: Text('PDF Document (.pdf — offline printable)'),
                  ),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  setState(() => _format = v);
                  _runExport();
                },
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                _format == NoteExportFormat.json
                    ? 'Structured JSON preserves full metadata, tags, folder/collection names, attachment references, and version history.'
                    : _format == NoteExportFormat.pdf
                    ? 'PDF Document (.pdf) renders a multi-page offline %PDF-1.4 file with titles, journal dates, tags, and sanitized body text.'
                    : 'Plain Text, Markdown, and Sanitized HTML omit binary attachments and full revision history; use Structured JSON for complete fidelity.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.all(10),
                constraints: const BoxConstraints(maxHeight: 260),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadii.sm),
                  border: Border.all(color: Theme.of(context).dividerColor),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    _exportedPayload.isEmpty
                        ? '(No notes selected to export)'
                        : _exportedPayload,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  if (_format != NoteExportFormat.pdf)
                    AppSecondaryButton(
                      label: 'Copy Export to Clipboard',
                      icon: Icons.copy_outlined,
                      onPressed: _exportedPayload.isEmpty
                          ? null
                          : () async {
                              await Clipboard.setData(
                                ClipboardData(text: _exportedPayload),
                              );
                              if (mounted) {
                                setState(
                                  () => _statusMessage =
                                      'Copied exported payload to clipboard.',
                                );
                              }
                            },
                    ),
                  AppPrimaryButton(
                    label: _format == NoteExportFormat.pdf
                        ? 'Save PDF File (.pdf)'
                        : 'Save Export File',
                    icon: Icons.save_alt_outlined,
                    onPressed: _exportedPayload.isEmpty
                        ? null
                        : () async {
                            final picker = ref.read(filePickerAdapterProvider);
                            final ids = widget.defaultExportIds.isNotEmpty
                                ? widget.defaultExportIds
                                : state.notes.map((n) => n.id).toList();
                            final (ext, mime, bytes) = switch (_format) {
                              NoteExportFormat.markdown => (
                                'md',
                                'text/markdown',
                                Uint8List.fromList(
                                  utf8.encode(_exportedPayload),
                                ),
                              ),
                              NoteExportFormat.json => (
                                'json',
                                'application/json',
                                Uint8List.fromList(
                                  utf8.encode(_exportedPayload),
                                ),
                              ),
                              NoteExportFormat.plainText => (
                                'txt',
                                'text/plain',
                                Uint8List.fromList(
                                  utf8.encode(_exportedPayload),
                                ),
                              ),
                              NoteExportFormat.html => (
                                'html',
                                'text/html',
                                Uint8List.fromList(
                                  utf8.encode(_exportedPayload),
                                ),
                              ),
                              NoteExportFormat.pdf => (
                                'pdf',
                                'application/pdf',
                                await notifier.exportNotesPdfBytes(
                                  noteIds: ids,
                                ),
                              ),
                            };
                            final ok = await picker.saveExportFile(
                              fileName: 'alt_notes_export.$ext',
                              bytes: bytes,
                              mimeType: mime,
                              dialogTitle: 'Save Notes Export',
                            );
                            if (mounted) {
                              setState(
                                () => _statusMessage = ok
                                    ? 'Saved alt_notes_export.$ext (${bytes.length} bytes).'
                                    : 'Export save cancelled.',
                              );
                            }
                          },
                  ),
                ],
              ),
            ] else ...[
              TextField(
                controller: _importCtrl,
                maxLines: 6,
                decoration: const InputDecoration(
                  labelText: 'Paste JSON (alt-notes-export/v1), Markdown, or Plain Text',
                  hintText:
                      'Paste notes payload here to preview before importing...',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  AppPrimaryButton(
                    label: 'Preview & Validate Import',
                    icon: Icons.fact_check_outlined,
                    onPressed: () async {
                      try {
                        final preview = await notifier.previewImportPayload(
                          _importCtrl.text,
                        );
                        if (!mounted) return;
                        setState(() {
                          _preview = preview;
                          _statusMessage = null;
                        });
                      } catch (e) {
                        if (!mounted) return;
                        setState(() => _statusMessage = e.toString());
                      }
                    },
                  ),
                ],
              ),
              if (_preview != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Detected ${_preview!.candidates.length} candidate(s)',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                for (final err in _preview!.errors)
                  Text(
                    'Error: $err',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                for (final warn in _preview!.warnings) Text('Notice: $warn'),
                for (final c in _preview!.candidates)
                  ListTile(
                    dense: true,
                    title: Text(c.note.title),
                    subtitle: Text(
                      '${c.isDuplicateTitle ? "Duplicate title detected" : "New title"} • ${c.tagNames.isEmpty ? "No tags" : c.tagNames.join(", ")}',
                    ),
                  ),
                const SizedBox(height: AppSpacing.xs),
                DropdownButtonFormField<NoteImportDuplicatePolicy>(
                  isExpanded: true,
                  initialValue: _duplicatePolicy,
                  decoration: const InputDecoration(
                    labelText: 'Duplicate title policy (never overwrites)',
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: NoteImportDuplicatePolicy.skipDuplicates,
                      child: Text('Skip duplicate titles'),
                    ),
                    DropdownMenuItem(
                      value: NoteImportDuplicatePolicy.keepAsNewCopy,
                      child: Text('Keep as new copy (suffixed "(Imported)")'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _duplicatePolicy = v);
                  },
                ),
                const SizedBox(height: AppSpacing.xs),
                DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue:
                      state.folders.any((f) => f.id == _targetFolderId)
                      ? _targetFolderId
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Target folder mapping (optional)',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Keep unfiled'),
                    ),
                    for (final f in state.folders)
                      DropdownMenuItem<String?>(
                        value: f.id,
                        child: Text(f.name),
                      ),
                  ],
                  onChanged: (v) => setState(() => _targetFolderId = v),
                ),
                const SizedBox(height: AppSpacing.xs),
                DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue:
                      state.collections.any((c) => c.id == _targetCollectionId)
                      ? _targetCollectionId
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Target collection mapping (optional)',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('No collection'),
                    ),
                    for (final c in state.collections)
                      DropdownMenuItem<String?>(
                        value: c.id,
                        child: Text(c.name),
                      ),
                  ],
                  onChanged: (v) => setState(() => _targetCollectionId = v),
                ),
                const SizedBox(height: AppSpacing.sm),
                FilledButton.icon(
                  icon: const Icon(Icons.download_done),
                  onPressed: _preview!.hasErrors || _preview!.candidates.isEmpty
                      ? null
                      : () async {
                          final imported = await notifier
                              .commitImportCandidates(
                                candidates: _preview!.candidates,
                                duplicatePolicy: _duplicatePolicy,
                                targetFolderId: _targetFolderId,
                                targetCollectionId: _targetCollectionId,
                              );
                          if (!mounted || imported == null) return;
                          final skipped =
                              _preview!.candidates.length - imported;
                          setState(() {
                            _statusMessage =
                                'Imported $imported notes (skipped $skipped).';
                          });
                        },
                  label: const Text('Commit Import'),
                ),
              ],
            ],
            Semantics(
              container: true,
              liveRegion: true,
              child: _statusMessage == null
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.sm),
                      child: Text(
                        _statusMessage!,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
            ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

/// Dialog allowing explicit user choice when optimistic concurrency detects a newer stored version.
Future<void> showNoteConflictDialog({required BuildContext context}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => Consumer(
      builder: (context, ref, _) {
        final state = ref.watch(notesControllerProvider);
        final notifier = ref.read(notesControllerProvider.notifier);
        return AlertDialog(
          scrollable: true,
          title: const Text('Note Version Conflict'),
          content: Text(
            state.autosaveError ?? 'Another edit updated this note while you were editing. Your unsaved draft is preserved. Choose how to resolve safely.',
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await notifier.resolveConflictReload();
                if (dialogContext.mounted) Navigator.of(dialogContext).pop();
              },
              child: const Text('Reload Stored Version'),
            ),
            FilledButton(
              onPressed: () async {
                await notifier.resolveConflictOverwrite();
                if (dialogContext.mounted) Navigator.of(dialogContext).pop();
              },
              child: const Text('Keep My Draft (Save Over)'),
            ),
          ],
        );
      },
    ),
  );
}
