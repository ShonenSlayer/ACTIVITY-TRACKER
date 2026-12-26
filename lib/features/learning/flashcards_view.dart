import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/app/states/universal_state_widgets.dart';
import 'package:activity_learning_tracker/application/services/flashcard_srs_service.dart';
import 'package:activity_learning_tracker/domain/entities/flashcard.dart';
import 'package:activity_learning_tracker/domain/services/spaced_repetition_engine.dart';
import 'package:activity_learning_tracker/features/learning/flashcard_dialogs.dart';
import 'package:activity_learning_tracker/features/learning/learning_pro_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Responsive Flashcards & Transparent Deterministic SM-2 Review view (`REQ-LRN-05`).
class FlashcardsView extends ConsumerStatefulWidget {
  const FlashcardsView({super.key});

  @override
  ConsumerState<FlashcardsView> createState() => _FlashcardsViewState();
}

class _FlashcardsViewState extends ConsumerState<FlashcardsView> {
  final _searchCtrl = TextEditingController();
  bool _showFormulaAndHistory = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(learningProControllerProvider);
    final ctrl = ref.read(learningProControllerProvider.notifier);
    final density = ref.watch(themeSettingsProvider).density;
    final pad = AppSpacing.scaled(AppSpacing.md, density);

    if (state.isLoading && state.decks.isEmpty && state.cards.isEmpty) {
      return const AppLoadingView(message: 'Loading flashcard decks...');
    }

    final selectedDeck = state.selectedDeckId == null
        ? null
        : state.decks.where((d) => d.id == state.selectedDeckId).firstOrNull;
    final linkNames = {
      for (final item in state.linkableItems) item.id: item.title,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSectionHeader(
          title: 'Flashcards & Spaced Repetition (SM-2 v1)',
          headingLevel: 2,
          subtitle:
              'Transparent deterministic scheduling with auditable review history — '
              'flashcard review volume never claims subject mastery automatically.',
          trailing: Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              AppPrimaryButton(
                label: 'New Deck',
                icon: Icons.style_outlined,
                onPressed: () =>
                    showCreateDeckDialog(context, state.linkableItems),
              ),
              if (selectedDeck != null)
                AppSecondaryButton(
                  label: 'Add Flashcard',
                  icon: Icons.add_card_outlined,
                  semanticLabel: 'Add Flashcard: ${selectedDeck.title}',
                  onPressed: () => showFlashcardEditorDialog(
                    context,
                    deckId: selectedDeck.id,
                  ),
                ),
            ],
          ),
        ),
        if (state.errorMessage != null) ...[
          SizedBox(height: pad),
          AppAdvisoryBanner(
            title: 'Flashcard Action Failed',
            message: state.errorMessage!,
            tone: AppSemanticTone.error,
            icon: Icons.error_outline,
            actionLabel: 'Reload',
            onAction: ctrl.reload,
          ),
        ],
        const SizedBox(height: AppSpacing.xs),
        Semantics(
          container: true,
          liveRegion: true,
          child: state.statusAnnouncement == null
              ? const SizedBox.shrink()
              : AppCard(
                  density: density,
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline, size: 18),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(child: Text(state.statusAnnouncement!)),
                    ],
                  ),
                ),
        ),
        SizedBox(height: pad),
        AppCard(
          density: density,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                headingLevel: 3,
                child: Text(
                  'Decks (${state.decks.length} active)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              if (state.decks.isEmpty)
                const AppEmptyStateView(
                  title: 'No flashcard decks yet',
                  description: 'Create a deck to organize recall prompts offline and link them cleanly to lessons or skills.',
                  icon: Icons.style_outlined,
                )
              else
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    ChoiceChip(
                      label: const Text('All Decks'),
                      selected: state.selectedDeckId == null,
                      onSelected: (_) => ctrl.selectDeck(null),
                    ),
                    for (final deck in state.decks)
                      ChoiceChip(
                        label: Text(
                          '${deck.title} (${state.deckSummaries[deck.id]?.dueNowCount ?? 0} due)',
                        ),
                        selected: state.selectedDeckId == deck.id,
                        onSelected: (_) => ctrl.selectDeck(deck.id),
                      ),
                  ],
                ),
              if (selectedDeck != null) ...[
                const SizedBox(height: AppSpacing.sm),
                _DeckDetailSummaryBar(
                  deck: selectedDeck,
                  summary: state.deckSummaries[selectedDeck.id],
                  linkedTitle: selectedDeck.learningItemId == null
                      ? null
                      : linkNames[selectedDeck.learningItemId],
                  onExportImportCsv: () async {
                    final csv = await ctrl.exportCsv(selectedDeck.id);
                    if (!context.mounted) return;
                    await showFlashcardCsvDialog(
                      context,
                      deckId: selectedDeck.id,
                      deckTitle: selectedDeck.title,
                      initialExportCsv: csv,
                    );
                  },
                  onScheduleReminder: () {
                    final tomorrow = DateTime.now().toUtc().add(
                      const Duration(hours: 24),
                    );
                    ctrl.scheduleDueReviewReminder(
                      deck: selectedDeck,
                      remindAtUtc: tomorrow,
                    );
                  },
                  onArchive: () => ctrl.archiveOrTrashDeck(selectedDeck.id),
                  onTrash: () => ctrl.archiveOrTrashDeck(
                    selectedDeck.id,
                    moveToTrash: true,
                  ),
                ),
              ],
            ],
          ),
        ),
        SizedBox(height: pad),
        // Filter chips & search bar for cards
        AppCard(
          density: density,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final f in FlashcardQueueFilter.values)
                    ChoiceChip(
                      label: Text(f.label),
                      selected: state.queueFilter == f,
                      onSelected: (_) => ctrl.setQueueFilter(f),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              AppTextInput(
                label: 'Filter cards by prompt, answer, or tag',
                controller: _searchCtrl,
                hintText: 'Search flashcards...',
                onChanged: ctrl.setSearchQuery,
              ),
            ],
          ),
        ),
        SizedBox(height: pad),
        if (state.currentReviewCard == null)
          AppEmptyStateView(
            title: 'No flashcards match "${state.queueFilter.label}"',
            description: selectedDeck == null
                ? 'Select a deck above or switch filters to review missed, difficult, known, or all active cards.'
                : 'Add new flashcards to "${selectedDeck.title}" or review other card filters above.',
            icon: Icons.check_circle_outline,
            actionLabel: selectedDeck != null ? 'Add Card' : null,
            onAction: selectedDeck != null
                ? () => showFlashcardEditorDialog(
                    context,
                    deckId: selectedDeck.id,
                  )
                : null,
          )
        else
          _ReviewPlayerCard(
            card: state.currentReviewCard!,
            positionLabel:
                'Card ${state.activeReviewIndex + 1} of ${state.cards.length}',
            answerRevealed: state.answerRevealed,
            showHint: state.showHint,
            lastExplanation: state.lastReviewExplanation,
            density: density,
            onReveal: ctrl.revealAnswer,
            onToggleHint: ctrl.toggleHint,
            onRate: (r) => ctrl.submitCardReview(
              card: state.currentReviewCard!,
              rating: r,
            ),
            onPrev: state.activeReviewIndex > 0
                ? () => ctrl.stepCard(-1)
                : null,
            onNext: state.activeReviewIndex < state.cards.length - 1
                ? () => ctrl.stepCard(1)
                : null,
            onEdit: () => showFlashcardEditorDialog(
              context,
              deckId: state.currentReviewCard!.deckId,
              existing: state.currentReviewCard,
            ),
            onToggleSuspend: () => ctrl.updateCard(
              existing: state.currentReviewCard!,
              isSuspended: !state.currentReviewCard!.srsState.isSuspended,
            ),
            onDelete: () async {
              final ok = await showAppConfirmDialog(
                context: context,
                title: 'Delete flashcard permanently?',
                message:
                    'This removes the card and its review events permanently.',
                confirmLabel: 'Delete Permanently',
              );
              if (!ok) return;
              await ctrl.purgeCardPermanently(state.currentReviewCard!.id);
            },
          ),
        SizedBox(height: pad),
        AppCard(
          density: density,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Semantics(
                    header: true,
                    headingLevel: 3,
                    child: Text(
                      'SM-2 Formula & Audit History (${state.recentReviews.length})',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  AppSecondaryButton(
                    label: _showFormulaAndHistory
                        ? 'Hide Audit'
                        : 'Inspect Audit',
                    onPressed: () => setState(
                      () => _showFormulaAndHistory = !_showFormulaAndHistory,
                    ),
                  ),
                ],
              ),
              if (_showFormulaAndHistory) ...[
                const SizedBox(height: AppSpacing.xs),
                const Text(
                  'Deterministic SM-2 v1: EF\' = max(1.30, EF + (0.1 - (5-q)*(0.08 + (5-q)*0.02))). '
                  'Again (q=1) resets rep=0 to 1d; Hard (q=3) scales 1.2x; Good (q=4) uses 1d -> 6d -> interval*EF; '
                  'Easy (q=5) uses 4d -> 8d -> interval*EF*1.3.',
                ),
                const SizedBox(height: AppSpacing.sm),
                if (state.recentReviews.isEmpty)
                  const Text('No flashcard reviews recorded yet.')
                else
                  for (final ev in state.recentReviews.take(12)) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '• ${ev.reviewedAtUtc.toIso8601String().substring(0, 16)}Z — ${ev.algorithmExplanation}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
              ],
            ],
          ),
        ),
        if (state.archivedOrTrashedDecks.isNotEmpty) ...[
          SizedBox(height: pad),
          AppCard(
            density: density,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  headingLevel: 3,
                  child: Text(
                    'Archived / Trashed Decks (${state.archivedOrTrashedDecks.length})',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                for (final d in state.archivedOrTrashedDecks)
                  Wrap(
                    spacing: AppSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${d.title} (${d.lifecycle.deletedAtUtc != null ? "Trashed" : "Archived"})',
                      ),
                      AppSecondaryButton(
                        label: 'Restore',
                        semanticLabel: 'Restore deck ${d.title}',
                        onPressed: () =>
                            ctrl.archiveOrTrashDeck(d.id, restore: true),
                      ),
                      if (d.lifecycle.deletedAtUtc != null)
                        AppSecondaryButton(
                          label: 'Purge Forever',
                          semanticLabel: 'Purge Forever: ${d.title}',
                          onPressed: () async {
                            final ok = await showAppConfirmDialog(
                              context: context,
                              title: 'Purge deck "${d.title}" permanently?',
                              message: 'All cards and review history inside this deck will be deleted.',
                              confirmLabel: 'Purge Forever',
                            );
                            if (!ok) return;
                            await ctrl.purgeDeckPermanently(d.id);
                          },
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _DeckDetailSummaryBar extends StatelessWidget {
  const _DeckDetailSummaryBar({
    required this.deck,
    required this.summary,
    required this.linkedTitle,
    required this.onExportImportCsv,
    required this.onScheduleReminder,
    required this.onArchive,
    required this.onTrash,
  });

  final FlashcardDeck deck;
  final DeckSrsSummary? summary;
  final String? linkedTitle;
  final VoidCallback onExportImportCsv;
  final VoidCallback onScheduleReminder;
  final VoidCallback onArchive;
  final VoidCallback onTrash;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            if (linkedTitle != null)
              AppStatusBadge(
                label: 'Linked: $linkedTitle',
                tone: AppSemanticTone.info,
                icon: Icons.link,
              ),
            if (s != null) ...[
              AppStatusBadge(
                label: 'Due: ${s.dueNowCount}',
                tone: s.dueNowCount > 0
                    ? AppSemanticTone.warning
                    : AppSemanticTone.success,
                icon: Icons.schedule,
              ),
              AppStatusBadge(
                label: 'Known: ${s.knownCount}',
                tone: AppSemanticTone.success,
                icon: Icons.check_circle_outline,
              ),
              AppStatusBadge(
                label: 'Missed/Difficult: ${s.missedCount + s.difficultCount}',
                tone: (s.missedCount + s.difficultCount) > 0
                    ? AppSemanticTone.error
                    : AppSemanticTone.neutral,
                icon: Icons.flag_outlined,
              ),
              if (s.reviewPassRatePercent != null)
                AppStatusBadge(
                  label:
                      'Review Pass: ${s.reviewPassRatePercent!.toStringAsFixed(0)}%',
                  tone: AppSemanticTone.info,
                ),
            ],
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            AppSecondaryButton(
              label: 'CSV Import / Export',
              icon: Icons.import_export,
              onPressed: onExportImportCsv,
            ),
            AppSecondaryButton(
              label: 'Remind Tomorrow',
              icon: Icons.notifications_outlined,
              onPressed: onScheduleReminder,
            ),
            AppSecondaryButton(label: 'Archive Deck', onPressed: onArchive),
            AppSecondaryButton(label: 'Trash Deck', onPressed: onTrash),
          ],
        ),
      ],
    );
  }
}

class _ReviewPlayerCard extends StatefulWidget {
  const _ReviewPlayerCard({
    required this.card,
    required this.positionLabel,
    required this.answerRevealed,
    required this.showHint,
    required this.lastExplanation,
    required this.density,
    required this.onReveal,
    required this.onToggleHint,
    required this.onRate,
    required this.onPrev,
    required this.onNext,
    required this.onEdit,
    required this.onToggleSuspend,
    required this.onDelete,
  });

  final Flashcard card;
  final String positionLabel;
  final bool answerRevealed;
  final bool showHint;
  final String? lastExplanation;
  final AppDensityMode density;
  final VoidCallback onReveal;
  final VoidCallback onToggleHint;
  final ValueChanged<FlashcardReviewRating> onRate;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;
  final VoidCallback onEdit;
  final VoidCallback onToggleSuspend;
  final VoidCallback onDelete;

  @override
  State<_ReviewPlayerCard> createState() => _ReviewPlayerCardState();
}

class _ReviewPlayerCardState extends State<_ReviewPlayerCard> {
  final FocusScopeNode _cardScope = FocusScopeNode();
  final FocusNode _revealFocus = FocusNode();
  final FocusNode _firstRatingFocus = FocusNode();

  @override
  void dispose() {
    _revealFocus.dispose();
    _firstRatingFocus.dispose();
    _cardScope.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _ReviewPlayerCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.answerRevealed &&
        widget.answerRevealed &&
        _cardScope.hasFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _firstRatingFocus.requestFocus();
      });
    } else if ((oldWidget.card.id != widget.card.id ||
            (oldWidget.answerRevealed && !widget.answerRevealed)) &&
        _cardScope.hasFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _revealFocus.requestFocus();
      });
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (!widget.answerRevealed &&
        event.logicalKey == LogicalKeyboardKey.space) {
      final primary = FocusManager.instance.primaryFocus;
      if (primary == _revealFocus || primary == _cardScope) {
        widget.onReveal();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (widget.answerRevealed) {
      switch (event.logicalKey) {
        case LogicalKeyboardKey.digit1:
          widget.onRate(FlashcardReviewRating.again);
          return KeyEventResult.handled;
        case LogicalKeyboardKey.digit2:
          widget.onRate(FlashcardReviewRating.hard);
          return KeyEventResult.handled;
        case LogicalKeyboardKey.digit3:
          widget.onRate(FlashcardReviewRating.good);
          return KeyEventResult.handled;
        case LogicalKeyboardKey.digit4:
          widget.onRate(FlashcardReviewRating.easy);
          return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.card.srsState;
    return FocusScope(
      node: _cardScope,
      onKeyEvent: _handleKeyEvent,
      child: AppCard(
        density: widget.density,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  widget.positionLabel,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                AppStatusBadge(
                  label: s.isSuspended
                      ? 'Suspended'
                      : 'Status: ${s.difficultyStatus.name}',
                  tone: AppSemanticTone.info,
                ),
                AppStatusBadge(
                  label:
                      'Interval ${s.intervalDays}d • EF ${s.easeFactor.toStringAsFixed(2)} • Rep ${s.repetitionCount}',
                  tone: AppSemanticTone.neutral,
                ),
                AppSecondaryButton(label: 'Edit', onPressed: widget.onEdit),
                AppSecondaryButton(
                  label: s.isSuspended ? 'Resume' : 'Suspend',
                  onPressed: widget.onToggleSuspend,
                ),
                AppSecondaryButton(label: 'Delete', onPressed: widget.onDelete),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Semantics(
              header: true,
              headingLevel: 3,
              child: Text(
                widget.card.frontMarkdown,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            if (widget.card.hintText.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              if (widget.showHint)
                Text('Hint: ${widget.card.hintText}')
              else
                AppSecondaryButton(
                  label: 'Show Hint',
                  onPressed: widget.onToggleHint,
                ),
            ],
            const Divider(height: AppSpacing.lg),
            if (!widget.answerRevealed)
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  AppPrimaryButton(
                    focusNode: _revealFocus,
                    label: 'Show Answer',
                    icon: Icons.visibility_outlined,
                    onPressed: widget.onReveal,
                  ),
                  AppSecondaryButton(
                    label: 'Previous',
                    onPressed: widget.onPrev,
                  ),
                  AppSecondaryButton(label: 'Next', onPressed: widget.onNext),
                ],
              )
            else ...[
              Text(
                widget.card.backMarkdown,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  AppSecondaryButton(
                    focusNode: _firstRatingFocus,
                    label: 'Again (1)',
                    icon: Icons.replay,
                    onPressed: () => widget.onRate(FlashcardReviewRating.again),
                  ),
                  AppSecondaryButton(
                    label: 'Hard (2)',
                    icon: Icons.trending_flat,
                    onPressed: () => widget.onRate(FlashcardReviewRating.hard),
                  ),
                  AppPrimaryButton(
                    label: 'Good (3)',
                    icon: Icons.check,
                    onPressed: () => widget.onRate(FlashcardReviewRating.good),
                  ),
                  AppSecondaryButton(
                    label: 'Easy (4)',
                    icon: Icons.bolt_outlined,
                    onPressed: () => widget.onRate(FlashcardReviewRating.easy),
                  ),
                ],
              ),
            ],
            if (widget.lastExplanation != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Semantics(
                container: true,
                liveRegion: true,
                child: Text(
                  'Last schedule calculation: ${widget.lastExplanation}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
