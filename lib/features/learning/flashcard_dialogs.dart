import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/domain/entities/flashcard.dart';
import 'package:activity_learning_tracker/domain/entities/learning.dart';
import 'package:activity_learning_tracker/features/learning/learning_pro_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Dialog creating a [FlashcardDeck] optionally linked to a [LearningItem].
Future<void> showCreateDeckDialog(
  BuildContext context,
  List<LearningItem> linkables,
) {
  return showDialog<void>(
    context: context,
    builder: (_) => _CreateDeckDialog(linkables: linkables),
  );
}

class _CreateDeckDialog extends ConsumerStatefulWidget {
  const _CreateDeckDialog({required this.linkables});

  final List<LearningItem> linkables;

  @override
  ConsumerState<_CreateDeckDialog> createState() => _CreateDeckDialogState();
}

class _CreateDeckDialogState extends ConsumerState<_CreateDeckDialog> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _categoryCtrl = TextEditingController();
  String? _linkedItemId;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _categoryCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('New Flashcard Deck'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppTextInput(
              label: 'Deck Title *',
              controller: _titleCtrl,
              hintText: 'e.g. Calculus Derivatives',
              errorText: _error,
            ),
            const SizedBox(height: AppSpacing.sm),
            AppTextInput(
              label: 'Category',
              controller: _categoryCtrl,
              hintText: 'Optional subject or tag',
            ),
            const SizedBox(height: AppSpacing.sm),
            AppTextInput(
              label: 'Description',
              controller: _descCtrl,
              hintText: 'Optional deck scope',
            ),
            const SizedBox(height: AppSpacing.sm),
            DropdownButtonFormField<String?>(
              initialValue: _linkedItemId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Link to Learning Item (Optional)',
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Standalone Deck'),
                ),
                for (final item in widget.linkables)
                  DropdownMenuItem<String?>(
                    value: item.id,
                    child: Text(item.title, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: _saving
                  ? null
                  : (v) => setState(() => _linkedItemId = v),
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
                    setState(() => _error = 'Deck title is required.');
                    return;
                  }
                  setState(() {
                    _saving = true;
                    _error = null;
                  });
                  final created = await ref
                      .read(learningProControllerProvider.notifier)
                      .createDeck(
                        title: _titleCtrl.text,
                        description: _descCtrl.text,
                        category: _categoryCtrl.text,
                        learningItemId: _linkedItemId,
                      );
                  if (!context.mounted) return;
                  if (created == null) {
                    setState(() {
                      _saving = false;
                      _error =
                          ref
                              .read(learningProControllerProvider)
                              .errorMessage ??
                          'Could not create deck.';
                    });
                    return;
                  }
                  Navigator.of(context).pop();
                },
          child: Text(_saving ? 'Saving...' : 'Create Deck'),
        ),
      ],
    );
  }
}

/// Dialog creating or editing a [Flashcard].
Future<void> showFlashcardEditorDialog(
  BuildContext context, {
  required String deckId,
  Flashcard? existing,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _FlashcardEditorDialog(deckId: deckId, existing: existing),
  );
}

class _FlashcardEditorDialog extends ConsumerStatefulWidget {
  const _FlashcardEditorDialog({required this.deckId, this.existing});

  final String deckId;
  final Flashcard? existing;

  @override
  ConsumerState<_FlashcardEditorDialog> createState() =>
      _FlashcardEditorDialogState();
}

class _FlashcardEditorDialogState
    extends ConsumerState<_FlashcardEditorDialog> {
  late final TextEditingController _frontCtrl;
  late final TextEditingController _backCtrl;
  late final TextEditingController _hintCtrl;
  late final TextEditingController _tagsCtrl;
  late FlashcardCardKind _kind;
  String? _frontError;
  String? _backError;
  String? _saveError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _frontCtrl = TextEditingController(text: ex?.frontMarkdown ?? '');
    _backCtrl = TextEditingController(text: ex?.backMarkdown ?? '');
    _hintCtrl = TextEditingController(text: ex?.hintText ?? '');
    _tagsCtrl = TextEditingController(text: ex?.tags.join(', ') ?? '');
    _kind = ex?.cardKind ?? FlashcardCardKind.basic;
  }

  @override
  void dispose() {
    _frontCtrl.dispose();
    _backCtrl.dispose();
    _hintCtrl.dispose();
    _tagsCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return AlertDialog(
      scrollable: true,
      title: Text(isEdit ? 'Edit Flashcard' : 'Add Flashcard'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppTextInput(
              label: 'Front Prompt *',
              controller: _frontCtrl,
              maxLines: 3,
              hintText: 'Question or prompt',
              errorText: _frontError,
            ),
            const SizedBox(height: AppSpacing.sm),
            AppTextInput(
              label: 'Back Answer *',
              controller: _backCtrl,
              maxLines: 4,
              hintText: 'Verified explanation or recall answer',
              errorText: _backError,
            ),
            const SizedBox(height: AppSpacing.sm),
            AppTextInput(
              label: 'Hint (Optional)',
              controller: _hintCtrl,
              hintText: 'Optional nudge shown before reveal',
            ),
            const SizedBox(height: AppSpacing.sm),
            AppTextInput(
              label: 'Tags (comma-separated)',
              controller: _tagsCtrl,
              hintText: 'e.g. definitions, chapter-2',
            ),
            const SizedBox(height: AppSpacing.sm),
            DropdownButtonFormField<FlashcardCardKind>(
              initialValue: _kind,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Card Style',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                  value: FlashcardCardKind.basic,
                  child: Text('Standard Front / Back'),
                ),
                DropdownMenuItem(
                  value: FlashcardCardKind.clozeHint,
                  child: Text('Cloze / Recall Prompt'),
                ),
                DropdownMenuItem(
                  value: FlashcardCardKind.promptExercise,
                  child: Text('Applied Exercise Prompt'),
                ),
              ],
              onChanged: _saving
                  ? null
                  : (v) {
                      if (v != null) setState(() => _kind = v);
                    },
            ),
            if (_saveError != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Semantics(
                liveRegion: true,
                child: Text(
                  _saveError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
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
                  final fErr = _frontCtrl.text.trim().isEmpty
                      ? 'Front prompt is required.'
                      : null;
                  final bErr = _backCtrl.text.trim().isEmpty
                      ? 'Back answer is required.'
                      : null;
                  if (fErr != null || bErr != null) {
                    setState(() {
                      _frontError = fErr;
                      _backError = bErr;
                      _saveError = null;
                    });
                    return;
                  }
                  setState(() {
                    _saving = true;
                    _frontError = null;
                    _backError = null;
                    _saveError = null;
                  });
                  final tags = _tagsCtrl.text
                      .split(',')
                      .map((e) => e.trim())
                      .where((e) => e.isNotEmpty)
                      .toList();
                  final ctrl = ref.read(learningProControllerProvider.notifier);
                  var ok = false;
                  if (isEdit) {
                    ok = await ctrl.updateCard(
                      existing: widget.existing!,
                      frontMarkdown: _frontCtrl.text,
                      backMarkdown: _backCtrl.text,
                      hintText: _hintCtrl.text,
                      tags: tags,
                    );
                  } else {
                    ok =
                        await ctrl.createCard(
                          deckId: widget.deckId,
                          frontMarkdown: _frontCtrl.text,
                          backMarkdown: _backCtrl.text,
                          hintText: _hintCtrl.text,
                          tags: tags,
                          cardKind: _kind,
                        ) !=
                        null;
                  }
                  if (!context.mounted) return;
                  if (!ok) {
                    setState(() {
                      _saving = false;
                      _saveError =
                          ref
                              .read(learningProControllerProvider)
                              .errorMessage ??
                          'Could not save flashcard.';
                    });
                    return;
                  }
                  Navigator.of(context).pop();
                },
          child: Text(
            _saving ? 'Saving...' : (isEdit ? 'Save Card' : 'Add Card'),
          ),
        ),
      ],
    );
  }
}

/// Dialog importing sanitized `front,back[,hint[,tags]]` CSV cards into a deck.
Future<void> showFlashcardCsvDialog(
  BuildContext context, {
  required String deckId,
  required String deckTitle,
  String? initialExportCsv,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _FlashcardCsvDialog(
      deckId: deckId,
      deckTitle: deckTitle,
      initialExportCsv: initialExportCsv,
    ),
  );
}

class _FlashcardCsvDialog extends ConsumerStatefulWidget {
  const _FlashcardCsvDialog({
    required this.deckId,
    required this.deckTitle,
    this.initialExportCsv,
  });

  final String deckId;
  final String deckTitle;
  final String? initialExportCsv;

  @override
  ConsumerState<_FlashcardCsvDialog> createState() =>
      _FlashcardCsvDialogState();
}

class _FlashcardCsvDialogState extends ConsumerState<_FlashcardCsvDialog> {
  late final TextEditingController _csvCtrl;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _csvCtrl = TextEditingController(
      text:
          widget.initialExportCsv ??
          'front,back,hint,tags\n'
              '"What does SM-2 adjust?","Ease factor and next interval","Spaced repetition","srs;learning"',
    );
  }

  @override
  void dispose() {
    _csvCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text('CSV Cards: ${widget.deckTitle}'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Paste formula-safe RFC 4180 CSV (front,back,hint,tags) to import cards, '
              'or copy the exported rows above.',
            ),
            const SizedBox(height: AppSpacing.sm),
            AppTextInput(
              label: 'Deck CSV Content',
              controller: _csvCtrl,
              maxLines: 8,
              errorText: _error,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
        FilledButton(
          onPressed: _busy
              ? null
              : () async {
                  if (_csvCtrl.text.trim().isEmpty) {
                    setState(() => _error = 'CSV text is empty.');
                    return;
                  }
                  setState(() {
                    _busy = true;
                    _error = null;
                  });
                  final imported = await ref
                      .read(learningProControllerProvider.notifier)
                      .importCsv(deckId: widget.deckId, csvText: _csvCtrl.text);
                  if (!context.mounted) return;
                  if (imported == null) {
                    setState(() {
                      _busy = false;
                      _error =
                          ref
                              .read(learningProControllerProvider)
                              .errorMessage ??
                          'Import failed.';
                    });
                    return;
                  }
                  Navigator.of(context).pop();
                },
          child: Text(_busy ? 'Importing...' : 'Import New Cards'),
        ),
      ],
    );
  }
}
