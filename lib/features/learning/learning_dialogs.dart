import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/domain/entities/learning.dart';
import 'package:activity_learning_tracker/features/learning/learning_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Dialog to create an optional [LearningSpace].
Future<void> showCreateLearningSpaceDialog({required BuildContext context}) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _CreateLearningSpaceDialog(),
  );
}

class _CreateLearningSpaceDialog extends ConsumerStatefulWidget {
  const _CreateLearningSpaceDialog();

  @override
  ConsumerState<_CreateLearningSpaceDialog> createState() =>
      _CreateLearningSpaceDialogState();
}

class _CreateLearningSpaceDialogState
    extends ConsumerState<_CreateLearningSpaceDialog> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('New Learning Space'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppTextInput(
              label: 'Space Title *',
              controller: _titleCtrl,
              hintText: 'e.g. Computer Science',
              errorText: _error,
            ),
            const SizedBox(height: AppSpacing.sm),
            AppTextInput(
              label: 'Description',
              controller: _descCtrl,
              hintText: 'Optional goal or focus scope',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving
              ? null
              : () async {
                  if (_titleCtrl.text.trim().isEmpty) {
                    setState(() => _error = 'Space title is required.');
                    return;
                  }
                  setState(() {
                    _saving = true;
                    _error = null;
                  });
                  final res = await ref
                      .read(learningControllerProvider.notifier)
                      .createSpace(
                        title: _titleCtrl.text,
                        description: _descCtrl.text.trim(),
                      );
                  if (!context.mounted) return;
                  if (res == null) {
                    setState(() {
                      _saving = false;
                      _error =
                          ref.read(learningControllerProvider).errorMessage ??
                          'Failed to save learning space.';
                    });
                    return;
                  }
                  Navigator.of(context).pop();
                },
          child: Text(_saving ? 'Saving...' : 'Create Space'),
        ),
      ],
    );
  }
}

/// Dialog for creating or editing flexible learning items (standalone or nested).
Future<void> showLearningItemDialog({
  required BuildContext context,
  LearningItem? existing,
  String? defaultParentItemId,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _LearningItemDialog(
      existing: existing,
      defaultParentItemId: defaultParentItemId,
    ),
  );
}

class _LearningItemDialog extends ConsumerStatefulWidget {
  const _LearningItemDialog({this.existing, this.defaultParentItemId});

  final LearningItem? existing;
  final String? defaultParentItemId;

  @override
  ConsumerState<_LearningItemDialog> createState() =>
      _LearningItemDialogState();
}

class _LearningItemDialogState extends ConsumerState<_LearningItemDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _summaryCtrl;
  late final TextEditingController _customTypeCtrl;
  late final TextEditingController _minutesCtrl;

  late LearningItemKind _kind;
  late bool _isOrdered;
  late bool _isTemplate;
  String? _spaceId;
  String? _parentItemId;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _descCtrl = TextEditingController(text: e?.description ?? '');
    _summaryCtrl = TextEditingController(text: e?.summaryNotes ?? '');
    _customTypeCtrl = TextEditingController(text: e?.customTypeLabel ?? '');
    _minutesCtrl = TextEditingController(
      text: e?.estimatedMinutes?.toString() ?? '',
    );
    _kind = e?.kind ?? LearningItemKind.lesson;
    _isOrdered = e?.isOrdered ?? true;
    _isTemplate = e?.isTemplate ?? false;
    _spaceId = e?.spaceId;
    _parentItemId = widget.defaultParentItemId;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _summaryCtrl.dispose();
    _customTypeCtrl.dispose();
    _minutesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(learningControllerProvider);
    final isEditing = widget.existing != null;
    final parentCandidates = state.items
        .where(
          (i) =>
              i.lifecycle.deletedAtUtc == null && i.id != widget.existing?.id,
        )
        .toList();

    return AlertDialog(
      title: Text(isEditing ? 'Edit Learning Item' : 'New Learning Item'),
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 540,
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        child: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_error != null) ...[
                  Semantics(
                    container: true,
                    liveRegion: true,
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                AppTextInput(
                  label: 'Title *',
                  controller: _titleCtrl,
                  hintText: 'e.g. Graph Traversal & Cycle Detection',
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<LearningItemKind>(
                  isExpanded: true,
                  initialValue: _kind,
                  decoration: const InputDecoration(labelText: 'Item Type'),
                  items: [
                    for (final k in LearningItemKind.values)
                      DropdownMenuItem(value: k, child: Text(k.name)),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _kind = v);
                  },
                ),
                if (_kind == LearningItemKind.custom) ...[
                  const SizedBox(height: AppSpacing.sm),
                  AppTextInput(
                    label: 'Custom Type Label *',
                    controller: _customTypeCtrl,
                    hintText: 'e.g. Workshop, Seminar, Case Study',
                  ),
                ],
                const SizedBox(height: AppSpacing.sm),
                if (state.spaces.isNotEmpty) ...[
                  DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: _spaceId,
                    decoration: const InputDecoration(
                      labelText: 'Learning Space (optional)',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Standalone (No Space)'),
                      ),
                      for (final s in state.spaces)
                        DropdownMenuItem<String?>(
                          value: s.id,
                          child: Text(s.title),
                        ),
                    ],
                    onChanged: (v) => setState(() => _spaceId = v),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                if (!isEditing && parentCandidates.isNotEmpty) ...[
                  DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: _parentItemId,
                    decoration: const InputDecoration(
                      labelText: 'Attach Under Path/Course (optional)',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Top-level / Standalone'),
                      ),
                      for (final p in parentCandidates)
                        DropdownMenuItem<String?>(
                          value: p.id,
                          child: Text('${p.title} (${p.displayTypeLabel})'),
                        ),
                    ],
                    onChanged: (v) => setState(() => _parentItemId = v),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                AppTextInput(
                  label: 'Description',
                  controller: _descCtrl,
                  hintText: 'Objectives, syllabus scope, or context',
                ),
                const SizedBox(height: AppSpacing.sm),
                AppTextInput(
                  label: 'Personal Summary & Explanation',
                  controller: _summaryCtrl,
                  hintText: 'Key takeaways in your own words',
                ),
                const SizedBox(height: AppSpacing.sm),
                AppTextInput(
                  label: 'Estimated Duration (minutes, optional)',
                  controller: _minutesCtrl,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Ordered sequence'),
                  subtitle: const Text(
                    'Disable for unordered topic collections or parallel tracks.',
                  ),
                  value: _isOrdered,
                  onChanged: (v) => setState(() => _isOrdered = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Save as reusable learning template'),
                  value: _isTemplate,
                  onChanged: (v) => setState(() => _isTemplate = v),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? 'Saving...' : 'Save Item'),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    if (_titleCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Title is required.');
      return;
    }
    if (_kind == LearningItemKind.custom &&
        _customTypeCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Custom type label is required.');
      return;
    }
    int? estMinutes;
    final rawMin = _minutesCtrl.text.trim();
    if (rawMin.isNotEmpty) {
      estMinutes = int.tryParse(rawMin);
      if (estMinutes == null || estMinutes < 0) {
        setState(
          () => _error = 'Estimated minutes must be a non-negative integer.',
        );
        return;
      }
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final saved = await ref
        .read(learningControllerProvider.notifier)
        .saveItem(
          existing: widget.existing,
          title: _titleCtrl.text,
          kind: _kind,
          customTypeLabel: _customTypeCtrl.text.trim(),
          spaceId: _spaceId,
          description: _descCtrl.text.trim(),
          summaryNotes: _summaryCtrl.text.trim(),
          estimatedMinutes: estMinutes,
          isOrdered: _isOrdered,
          isTemplate: _isTemplate,
          parentItemId: _parentItemId,
        );
    if (!mounted) return;
    if (saved == null) {
      setState(() {
        _saving = false;
        _error =
            ref.read(learningControllerProvider).errorMessage ??
            'Failed to save learning item.';
      });
      return;
    }
    Navigator.of(context).pop();
  }
}

/// Dialog to add a cycle-checked relationship (contains, prerequisite, alternative, related).
Future<void> showLearningRelationshipDialog({
  required BuildContext context,
  required LearningItem sourceItem,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _LearningRelationshipDialog(sourceItem: sourceItem),
  );
}

class _LearningRelationshipDialog extends ConsumerStatefulWidget {
  const _LearningRelationshipDialog({required this.sourceItem});

  final LearningItem sourceItem;

  @override
  ConsumerState<_LearningRelationshipDialog> createState() =>
      _LearningRelationshipDialogState();
}

class _LearningRelationshipDialogState
    extends ConsumerState<_LearningRelationshipDialog> {
  LearningRelationshipKind _kind = LearningRelationshipKind.contains;
  String? _targetId;
  String? _error;
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(learningControllerProvider);
    final candidates = state.items
        .where(
          (i) =>
              i.id != widget.sourceItem.id && i.lifecycle.deletedAtUtc == null,
        )
        .toList();
    _targetId ??= candidates.firstOrNull?.id;

    return AlertDialog(
      scrollable: true,
      title: Text('Link Item to "${widget.sourceItem.title}"'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_error != null) ...[
              Semantics(
                container: true,
                liveRegion: true,
                child: Text(
                  _error!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            DropdownButtonFormField<LearningRelationshipKind>(
              isExpanded: true,
              initialValue: _kind,
              decoration: const InputDecoration(labelText: 'Relationship Kind'),
              items: [
                for (final k in LearningRelationshipKind.values)
                  DropdownMenuItem(value: k, child: Text(_kindLabel(k))),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _kind = v);
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            if (candidates.isEmpty)
              const Text('Create another learning item first to link it.')
            else
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _targetId,
                decoration: const InputDecoration(labelText: 'Target Item'),
                items: [
                  for (final c in candidates)
                    DropdownMenuItem(
                      value: c.id,
                      child: Text('${c.title} (${c.displayTypeLabel})'),
                    ),
                ],
                onChanged: (v) => setState(() => _targetId = v),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving || _targetId == null
              ? null
              : () async {
                  setState(() {
                    _saving = true;
                    _error = null;
                  });
                  final ok = await ref
                      .read(learningControllerProvider.notifier)
                      .addRelationship(
                        sourceItemId: widget.sourceItem.id,
                        targetItemId: _targetId!,
                        kind: _kind,
                      );
                  if (!context.mounted) return;
                  if (!ok) {
                    setState(() {
                      _saving = false;
                      _error =
                          ref.read(learningControllerProvider).errorMessage ??
                          'Cannot add relationship.';
                    });
                    return;
                  }
                  Navigator.of(context).pop();
                },
          child: const Text('Add Link'),
        ),
      ],
    );
  }

  String _kindLabel(LearningRelationshipKind kind) => switch (kind) {
    LearningRelationshipKind.contains => 'Contains (child module/lesson)',
    LearningRelationshipKind.prerequisite => 'Requires Prerequisite',
    LearningRelationshipKind.alternative => 'Alternative / Parallel Route',
    LearningRelationshipKind.related => 'Related Topic',
  };
}

/// Dialog for manual study/revision logging or audited correction of an existing session.
Future<void> showLearningSessionDialog({
  required BuildContext context,
  required LearningItem item,
  LearningSession? correctingSession,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _LearningSessionDialog(
      item: item,
      correctingSession: correctingSession,
    ),
  );
}

class _LearningSessionDialog extends ConsumerStatefulWidget {
  const _LearningSessionDialog({required this.item, this.correctingSession});

  final LearningItem item;
  final LearningSession? correctingSession;

  @override
  ConsumerState<_LearningSessionDialog> createState() =>
      _LearningSessionDialogState();
}

class _LearningSessionDialogState
    extends ConsumerState<_LearningSessionDialog> {
  late final TextEditingController _minutesCtrl;
  late final TextEditingController _notesCtrl;
  late final TextEditingController _reasonCtrl;
  late bool _isRevision;
  String? _minutesError;
  String? _reasonError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.correctingSession;
    _minutesCtrl = TextEditingController(
      text: existing == null ? '30' : existing.duration.inMinutes.toString(),
    );
    _notesCtrl = TextEditingController(text: existing?.notesSnapshot ?? '');
    _reasonCtrl = TextEditingController();
    _isRevision = existing?.isRevision ?? false;
  }

  @override
  void dispose() {
    _minutesCtrl.dispose();
    _notesCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isCorrecting = widget.correctingSession != null;
    return AlertDialog(
      scrollable: true,
      title: Text(
        isCorrecting
            ? 'Correct Session — ${widget.item.title}'
            : 'Log Manual Session — ${widget.item.title}',
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Note: Study and revision time never automatically claims mastery.',
            ),
            const SizedBox(height: AppSpacing.sm),
            AppTextInput(
              label: 'Duration (minutes) *',
              controller: _minutesCtrl,
              errorText: _minutesError,
            ),
            const SizedBox(height: AppSpacing.sm),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Revision / Review Session'),
              value: _isRevision,
              onChanged: (v) => setState(() => _isRevision = v),
            ),
            AppTextInput(label: 'Session Notes', controller: _notesCtrl),
            if (isCorrecting) ...[
              const SizedBox(height: AppSpacing.sm),
              AppTextInput(
                label: 'Correction Reason (required for audit) *',
                controller: _reasonCtrl,
                hintText: 'e.g. Forgot to pause during break',
                errorText: _reasonError,
              ),
            ],
            Semantics(
              container: true,
              liveRegion: true,
              label: '${_minutesError ?? ''} ${_reasonError ?? ''}'.trim(),
              child: const SizedBox.shrink(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(isCorrecting ? 'Save Correction' : 'Log Session'),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    final mins = int.tryParse(_minutesCtrl.text.trim());
    final isCorrecting = widget.correctingSession != null;
    final minsErr = (mins == null || mins < 0)
        ? 'Duration must be a non-negative integer.'
        : null;
    final reasonErr = (isCorrecting && _reasonCtrl.text.trim().isEmpty)
        ? 'Correction reason is required.'
        : null;
    if (mins == null || minsErr != null || reasonErr != null) {
      setState(() {
        _minutesError = minsErr;
        _reasonError = reasonErr;
      });
      return;
    }
    setState(() {
      _saving = true;
      _minutesError = null;
      _reasonError = null;
    });
    final notifier = ref.read(learningControllerProvider.notifier);
    if (isCorrecting) {
      await notifier.correctSession(
        sessionId: widget.correctingSession!.id,
        correctedMinutes: mins,
        reason: _reasonCtrl.text.trim(),
        isRevision: _isRevision,
        notes: _notesCtrl.text.trim(),
      );
    } else {
      await notifier.logManualSession(
        itemId: widget.item.id,
        durationMinutes: mins,
        isRevision: _isRevision,
        notes: _notesCtrl.text.trim(),
      );
    }
    if (mounted) Navigator.of(context).pop();
  }
}

/// Dialog to record an explicit assessment or skill demonstration.
Future<void> showLearningAssessmentDialog({
  required BuildContext context,
  required LearningItem item,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _LearningAssessmentDialog(item: item),
  );
}

class _LearningAssessmentDialog extends ConsumerStatefulWidget {
  const _LearningAssessmentDialog({required this.item});

  final LearningItem item;

  @override
  ConsumerState<_LearningAssessmentDialog> createState() =>
      _LearningAssessmentDialogState();
}

class _LearningAssessmentDialogState
    extends ConsumerState<_LearningAssessmentDialog> {
  final _titleCtrl = TextEditingController();
  final _scoreCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  bool _passed = true;
  String? _titleError;
  String? _scoreError;
  bool _saving = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _scoreCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text('Record Assessment — ${widget.item.title}'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppTextInput(
              label: 'Assessment / Check Title *',
              controller: _titleCtrl,
              hintText: 'e.g. Chapter 3 Quiz or Live Coding Demo',
              errorText: _titleError,
            ),
            const SizedBox(height: AppSpacing.sm),
            AppTextInput(
              label: 'Score % (0..100, optional)',
              controller: _scoreCtrl,
              errorText: _scoreError,
            ),
            Semantics(
              container: true,
              liveRegion: true,
              label: '${_titleError ?? ''} ${_scoreError ?? ''}'.trim(),
              child: const SizedBox.shrink(),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Verified Passed (adds mastery evidence)'),
              value: _passed,
              onChanged: (v) => setState(() => _passed = v),
            ),
            AppTextInput(label: 'Evidence Notes', controller: _notesCtrl),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: const Text('Save Assessment'),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    final titleErr = _titleCtrl.text.trim().isEmpty
        ? 'Assessment title is required.'
        : null;
    double? score;
    String? scoreErr;
    final rawScore = _scoreCtrl.text.trim();
    if (rawScore.isNotEmpty) {
      score = double.tryParse(rawScore);
      if (score == null || score < 0 || score > 100) {
        scoreErr = 'Score must be between 0 and 100.';
      }
    }
    if (titleErr != null || scoreErr != null) {
      setState(() {
        _titleError = titleErr;
        _scoreError = scoreErr;
      });
      return;
    }
    setState(() {
      _saving = true;
      _titleError = null;
      _scoreError = null;
    });
    await ref
        .read(learningControllerProvider.notifier)
        .recordAssessment(
          itemId: widget.item.id,
          title: _titleCtrl.text.trim(),
          passed: _passed,
          scorePercent: score,
          evidenceNotes: _notesCtrl.text.trim(),
        );
    if (mounted) Navigator.of(context).pop();
  }
}

/// Dialog to attach a validated resource URL or local path/note to a learning item.
Future<void> showLearningResourceDialog({
  required BuildContext context,
  required LearningItem item,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _LearningResourceDialog(item: item),
  );
}

class _LearningResourceDialog extends ConsumerStatefulWidget {
  const _LearningResourceDialog({required this.item});

  final LearningItem item;

  @override
  ConsumerState<_LearningResourceDialog> createState() =>
      _LearningResourceDialogState();
}

class _LearningResourceDialogState
    extends ConsumerState<_LearningResourceDialog> {
  final _titleCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  LearningResourceType _type = LearningResourceType.link;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _locationCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text('Add Resource — ${widget.item.title}'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_error != null) ...[
              Semantics(
                container: true,
                liveRegion: true,
                child: Text(
                  _error!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            AppTextInput(
              label: 'Resource Title *',
              controller: _titleCtrl,
              hintText: 'e.g. Official Dart Concurrency Guide',
            ),
            const SizedBox(height: AppSpacing.sm),
            DropdownButtonFormField<LearningResourceType>(
              isExpanded: true,
              initialValue: _type,
              decoration: const InputDecoration(labelText: 'Resource Type'),
              items: [
                for (final t in LearningResourceType.values)
                  DropdownMenuItem(value: t, child: Text(t.name)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _type = v);
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            AppTextInput(
              label: 'URL or Local Reference *',
              controller: _locationCtrl,
              hintText:
                  _type == LearningResourceType.link ||
                      _type == LearningResourceType.video
                  ? 'https://example.org/lesson'
                  : 'e.g. Chapter 4 / notes-ref',
            ),
            const SizedBox(height: AppSpacing.sm),
            AppTextInput(label: 'Notes', controller: _notesCtrl),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: const Text('Add Resource'),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      // Validate domain rules synchronously before closing so user input is preserved on error.
      LearningResource(
        id: '00000000-0000-4000-8000-000000000001',
        learningItemId: widget.item.id,
        title: _titleCtrl.text,
        resourceType: _type,
        urlOrPath: _locationCtrl.text,
        createdAtUtc: DateTime.now().toUtc(),
      );
      await ref
          .read(learningControllerProvider.notifier)
          .addResource(
            itemId: widget.item.id,
            title: _titleCtrl.text,
            resourceType: _type,
            urlOrPath: _locationCtrl.text,
            notes: _notesCtrl.text.trim(),
          );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString();
      });
    }
  }
}
