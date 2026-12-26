import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/app/design_system/safe_link_launcher.dart';
import 'package:activity_learning_tracker/app/states/universal_state_widgets.dart';
import 'package:activity_learning_tracker/application/services/domain_services.dart';
import 'package:activity_learning_tracker/domain/entities/learning.dart';
import 'package:activity_learning_tracker/features/learning/flashcards_view.dart';
import 'package:activity_learning_tracker/features/learning/learning_controller.dart';
import 'package:activity_learning_tracker/features/learning/learning_dialogs.dart';
import 'package:activity_learning_tracker/features/learning/learning_pro_controller.dart';
import 'package:activity_learning_tracker/features/learning/skills_matrix_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Complete Phase 05 Learning Center supporting flexible spaces, paths,
/// cycle-free prerequisites, study/revision sessions, resources, and mastery evidence.
class LearningScreen extends ConsumerStatefulWidget {
  const LearningScreen({super.key});

  @override
  ConsumerState<LearningScreen> createState() => _LearningScreenState();
}

class _LearningScreenState extends ConsumerState<LearningScreen> {
  final _quickTitleCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();
  LearningItemKind _quickKind = LearningItemKind.lesson;
  LearningWorkspaceMode _workspaceMode = LearningWorkspaceMode.itemsAndPaths;
  String? _quickError;

  @override
  void dispose() {
    _quickTitleCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final storage = ref.watch(storageBootstrapProvider);
    final density = ref.watch(themeSettingsProvider).density;
    final state = ref.watch(learningControllerProvider);
    final notifier = ref.read(learningControllerProvider.notifier);
    final pad = AppSpacing.scaled(AppSpacing.md, density);

    if (storage.phase != StorageInitPhase.ready || storage.database == null) {
      return AppEmptyStateView(
        title: 'Local database not connected',
        description: 'Learning Center requires local storage to persist paths, sessions, resources, and assessments.',
        icon: Icons.menu_book_outlined,
        actionLabel: 'Retry Storage',
        onAction: () =>
            ref.read(storageBootstrapProvider.notifier).initialize(),
      );
    }

    if (state.isLoading && state.items.isEmpty) {
      return const AppLoadingView(message: 'Loading learning workspace...');
    }

    final visible = state.visibleItems;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppBreakpoints.maxContentWidth,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final sideBySide =
                _workspaceMode == LearningWorkspaceMode.itemsAndPaths &&
                constraints.maxWidth >= 1080 &&
                state.selectedDetail != null;

            if (_workspaceMode == LearningWorkspaceMode.itemsAndPaths &&
                state.selectedDetail != null &&
                !sideBySide) {
              return ListView(
                padding: EdgeInsets.all(pad),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: AppSecondaryButton(
                      label: 'Back to Learning',
                      icon: Icons.arrow_back,
                      onPressed: () => notifier.selectItem(null),
                    ),
                  ),
                  SizedBox(height: pad),
                  _LearningDetailPanel(
                    detail: state.selectedDetail!,
                    density: density,
                  ),
                ],
              );
            }

            final mainList = ListView(
              padding: EdgeInsets.all(pad),
              children: [
                AppSectionHeader(
                  title: 'Learning Center',
                  subtitle: 'Flexible standalone lessons, paths, courses, prerequisites, resources, study/revision sessions, and verifiable mastery.',
                  trailing:
                      _workspaceMode == LearningWorkspaceMode.itemsAndPaths
                      ? Wrap(
                          spacing: AppSpacing.xs,
                          runSpacing: AppSpacing.xs,
                          children: [
                            AppSecondaryButton(
                              label: 'New Space',
                              icon: Icons.folder_outlined,
                              onPressed: () => showCreateLearningSpaceDialog(
                                context: context,
                              ),
                            ),
                            AppPrimaryButton(
                              label: 'New Learning Item',
                              icon: Icons.add,
                              onPressed: () =>
                                  showLearningItemDialog(context: context),
                            ),
                          ],
                        )
                      : null,
                ),
                SizedBox(height: pad),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final mode in LearningWorkspaceMode.values)
                      ChoiceChip(
                        label: Text(mode.label),
                        selected: _workspaceMode == mode,
                        onSelected: (_) {
                          setState(() => _workspaceMode = mode);
                        },
                      ),
                  ],
                ),
                if (_workspaceMode ==
                    LearningWorkspaceMode.flashcardsAndSrs) ...[
                  SizedBox(height: pad),
                  const FlashcardsView(),
                ] else if (_workspaceMode ==
                    LearningWorkspaceMode.skillsAndRubrics) ...[
                  SizedBox(height: pad),
                  const SkillsMatrixView(),
                ] else ...[
                  if (state.errorMessage != null) ...[
                    SizedBox(height: pad),
                    AppAdvisoryBanner(
                      title: 'Learning Action Failed',
                      message: state.errorMessage!,
                      tone: AppSemanticTone.error,
                      icon: Icons.error_outline,
                      actionLabel: 'Reload',
                      onAction: notifier.reload,
                    ),
                  ],
                  if (state.reconciliation != null) ...[
                    SizedBox(height: pad),
                    _LearningProgressStrip(
                      summary: state.reconciliation!,
                      density: density,
                    ),
                  ],
                  SizedBox(height: pad),
                  _buildQuickCreateBar(density, state, notifier),
                  SizedBox(height: pad),
                  _buildFilterSection(state, notifier),
                  SizedBox(height: pad),
                  if (visible.isEmpty)
                    const AppEmptyStateView(
                      title: 'No learning items match this view',
                      description: 'Add a standalone lesson, course, or learning path above — no rigid hierarchy is required.',
                      icon: Icons.menu_book_outlined,
                    )
                  else
                    for (final item in visible) ...[
                      _LearningItemCard(
                        item: item,
                        spaces: state.spaces,
                        openSession: state.openSessionByItemId[item.id],
                        sessions: state.sessionsByItemId[item.id] ?? const [],
                        density: density,
                        isSelected: state.selectedItemId == item.id,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                ],
              ],
            );

            if (!sideBySide) return mainList;

            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 6, child: mainList),
                const VerticalDivider(width: 1),
                Expanded(
                  flex: 5,
                  child: ListView(
                    padding: EdgeInsets.all(pad),
                    children: [
                      _LearningDetailPanel(
                        detail: state.selectedDetail!,
                        density: density,
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildQuickCreateBar(
    AppDensityMode density,
    LearningState state,
    LearningController notifier,
  ) {
    return AppCard(
      density: density,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Quick Add Learning Item',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 260),
                child: AppTextInput(
                  label: 'Learning Title *',
                  controller: _quickTitleCtrl,
                  hintText: 'e.g. Linear Algebra Lesson 1',
                  errorText: _quickError,
                ),
              ),
              SizedBox(
                width: 195,
                child: DropdownButtonFormField<LearningItemKind>(
                  isExpanded: true,
                  initialValue: _quickKind,
                  decoration: const InputDecoration(labelText: 'Type'),
                  items: [
                    for (final k in LearningItemKind.values.where(
                      (k) => k != LearningItemKind.custom,
                    ))
                      DropdownMenuItem(value: k, child: Text(k.name)),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _quickKind = v);
                  },
                ),
              ),
              AppPrimaryButton(
                label: 'Quick Add',
                icon: Icons.add,
                onPressed: () async {
                  final title = _quickTitleCtrl.text.trim();
                  if (title.isEmpty) {
                    setState(() => _quickError = 'Title is required.');
                    return;
                  }
                  setState(() => _quickError = null);
                  final created = await notifier.saveItem(
                    title: title,
                    kind: _quickKind,
                    spaceId: state.selectedSpaceId,
                  );
                  if (created != null && mounted) {
                    _quickTitleCtrl.clear();
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFilterSection(LearningState state, LearningController notifier) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final tab in LearningWorkspaceFilter.values)
              ChoiceChip(
                label: Text(tab.label),
                selected: state.filter == tab,
                onSelected: (_) => notifier.setFilter(tab),
              ),
          ],
        ),
        if (state.spaces.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              ChoiceChip(
                label: const Text('All Spaces'),
                selected:
                    !state.standaloneOnlyFilter &&
                    state.selectedSpaceId == null,
                onSelected: (_) => notifier.setSpaceFilter(
                  spaceId: null,
                  standaloneOnly: false,
                ),
              ),
              ChoiceChip(
                label: const Text('Standalone'),
                selected: state.standaloneOnlyFilter,
                onSelected: (_) => notifier.setSpaceFilter(
                  spaceId: null,
                  standaloneOnly: true,
                ),
              ),
              for (final space in state.spaces)
                ChoiceChip(
                  label: Text(space.title),
                  selected:
                      !state.standaloneOnlyFilter &&
                      state.selectedSpaceId == space.id,
                  onSelected: (_) => notifier.setSpaceFilter(
                    spaceId: space.id,
                    standaloneOnly: false,
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 280),
          child: AppTextInput(
            label: 'Search learning items',
            controller: _searchCtrl,
            hintText: 'Title, summary, or type',
            onChanged: notifier.setSearchQuery,
          ),
        ),
      ],
    );
  }
}

class _LearningProgressStrip extends StatelessWidget {
  const _LearningProgressStrip({required this.summary, required this.density});

  final LearningReconciliationSummary summary;
  final AppDensityMode density;

  @override
  Widget build(BuildContext context) {
    final studyDur = summary.totalStudyDuration;
    final revDur = summary.totalRevisionDuration;
    return AppCard(
      density: density,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Learning Progress & Mastery Basis',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              AppStatusBadge(
                label: 'Items: ${summary.activeItemsCount}',
                tone: AppSemanticTone.info,
                icon: Icons.menu_book_outlined,
              ),
              AppStatusBadge(
                label: 'Completed: ${summary.completedItemsCount}',
                tone: AppSemanticTone.success,
                icon: Icons.check_circle_outline,
              ),
              AppStatusBadge(
                label:
                    'Mastered: ${summary.masteredItemsCount} (${summary.passedAssessmentsCount}/${summary.totalAssessmentsCount} assessments)',
                tone: summary.masteredItemsCount > 0
                    ? AppSemanticTone.success
                    : AppSemanticTone.neutral,
                icon: Icons.verified_outlined,
              ),
              AppStatusBadge(
                label: 'Study: ${studyDur.inMinutes}m',
                tone: AppSemanticTone.info,
                icon: Icons.schedule,
              ),
              AppStatusBadge(
                label: 'Revision: ${revDur.inMinutes}m',
                tone: AppSemanticTone.neutral,
                icon: Icons.refresh,
              ),
              if (summary.activeOrPausedSessionCount > 0)
                AppStatusBadge(
                  label:
                      'Open Sessions: ${summary.activeOrPausedSessionCount} (recoverable)',
                  tone: AppSemanticTone.warning,
                  icon: Icons.pause_circle_outline,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            summary.calculationBasis,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _LearningItemCard extends ConsumerWidget {
  const _LearningItemCard({
    required this.item,
    required this.spaces,
    required this.openSession,
    required this.sessions,
    required this.density,
    required this.isSelected,
  });

  final LearningItem item;
  final List<LearningSpace> spaces;
  final LearningSession? openSession;
  final List<LearningSession> sessions;
  final AppDensityMode density;
  final bool isSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(learningControllerProvider.notifier);
    final isDeleted = item.lifecycle.deletedAtUtc != null;
    final isArchived = item.lifecycle.archivedAtUtc != null;
    final spaceTitle = spaces
        .where((s) => s.id == item.spaceId)
        .map((s) => s.title)
        .firstOrNull;
    final totalMins = sessions.fold<int>(
      0,
      (acc, s) => acc + s.duration.inMinutes,
    );

    return AppCard(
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
                headingLevel: 2,
                child: Text(
                  item.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              AppStatusBadge(
                label: item.isTemplate ? 'Template' : item.displayTypeLabel,
                tone: isSelected
                    ? AppSemanticTone.info
                    : AppSemanticTone.neutral,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xxs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              AppStatusBadge(
                label: 'Status: ${item.status.name}',
                tone: item.status == LearningCompletionStatus.completed
                    ? AppSemanticTone.success
                    : AppSemanticTone.neutral,
              ),
              AppStatusBadge(
                label: item.hasMasteryEvidence
                    ? 'Mastery Verified (${item.masteryEvidenceCount})'
                    : 'No Mastery Proof Yet',
                tone: item.hasMasteryEvidence
                    ? AppSemanticTone.success
                    : AppSemanticTone.warning,
                icon: item.hasMasteryEvidence
                    ? Icons.verified_outlined
                    : Icons.hourglass_bottom,
              ),
              if (spaceTitle != null)
                AppStatusBadge(
                  label: spaceTitle,
                  tone: AppSemanticTone.info,
                  icon: Icons.folder_outlined,
                ),
              if (openSession != null)
                AppStatusBadge(
                  label:
                      '${openSession!.isRevision ? 'Revision' : 'Study'} ${openSession!.status.name} (${openSession!.duration.inMinutes}m logged)',
                  tone: AppSemanticTone.warning,
                  icon: Icons.timer,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Logged: ${totalMins}m across ${sessions.length} session(s)'
            '${item.estimatedMinutes == null ? '' : ' • Est: ${item.estimatedMinutes}m'}',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              if (!isDeleted && !isArchived && item.isTemplate)
                AppPrimaryButton(
                  label: 'Create From Template',
                  icon: Icons.content_copy,
                  onPressed: () => notifier.createFromTemplate(item.id),
                ),
              if (!isDeleted && !isArchived && !item.isTemplate) ...[
                if (openSession == null) ...[
                  AppPrimaryButton(
                    label: 'Start Study',
                    semanticLabel: 'Start Study: ${item.title}',
                    icon: Icons.play_arrow,
                    onPressed: () =>
                        notifier.startSession(item.id, isRevision: false),
                  ),
                  AppSecondaryButton(
                    label: 'Start Revision',
                    semanticLabel: 'Start Revision: ${item.title}',
                    icon: Icons.refresh,
                    onPressed: () =>
                        notifier.startSession(item.id, isRevision: true),
                  ),
                ] else ...[
                  if (openSession!.status == LearningSessionStatus.active)
                    AppSecondaryButton(
                      label: 'Pause Session',
                      semanticLabel: 'Pause Session: ${item.title}',
                      icon: Icons.pause,
                      onPressed: () => notifier.pauseSession(openSession!.id),
                    )
                  else
                    AppPrimaryButton(
                      label: 'Resume Session',
                      semanticLabel: 'Resume Session: ${item.title}',
                      icon: Icons.play_arrow,
                      onPressed: () => notifier.resumeSession(openSession!.id),
                    ),
                  AppPrimaryButton(
                    label: 'Complete Session',
                    semanticLabel: 'Complete Session: ${item.title}',
                    icon: Icons.stop,
                    onPressed: () => notifier.completeSession(openSession!.id),
                  ),
                ],
                AppSecondaryButton(
                  label: item.status == LearningCompletionStatus.completed
                      ? 'Reopen Item'
                      : 'Mark Completed',
                  icon: Icons.check_circle_outline,
                  onPressed: () => notifier.setItemStatus(
                    item,
                    item.status == LearningCompletionStatus.completed
                        ? LearningCompletionStatus.inProgress
                        : LearningCompletionStatus.completed,
                  ),
                ),
              ],
              AppSecondaryButton(
                label: 'Details & Structure',
                icon: Icons.account_tree_outlined,
                onPressed: () => notifier.selectItem(item.id),
              ),
              if (!isDeleted && !isArchived)
                AppSecondaryButton(
                  label: 'Archive',
                  semanticLabel: 'Archive ${item.title}',
                  icon: Icons.archive_outlined,
                  onPressed: () => notifier.setArchived(item.id, true),
                ),
              if (!isDeleted)
                AppSecondaryButton(
                  label: 'Move to Trash',
                  semanticLabel: 'Move ${item.title} to Trash',
                  icon: Icons.delete_outline,
                  onPressed: () => notifier.setTrashed(item.id, true),
                ),
              if (isArchived || isDeleted)
                AppPrimaryButton(
                  label: 'Restore',
                  semanticLabel: 'Restore ${item.title}',
                  icon: Icons.restore_from_trash,
                  onPressed: () => isDeleted
                      ? notifier.setTrashed(item.id, false)
                      : notifier.setArchived(item.id, false),
                ),
              if (isDeleted)
                AppSecondaryButton(
                  label: 'Purge Permanently',
                  semanticLabel: 'Purge ${item.title} permanently',
                  icon: Icons.delete_forever,
                  onPressed: () async {
                    final confirmed = await showAppConfirmDialog(
                      context: context,
                      title: 'Permanently purge "${item.title}"?',
                      message: 'Sessions, assessments, resources, and relationships for this item will be permanently removed.',
                      confirmLabel: 'Purge Forever',
                    );
                    if (confirmed) {
                      await notifier.purgePermanently(item.id);
                    }
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LearningDetailPanel extends ConsumerStatefulWidget {
  const _LearningDetailPanel({required this.detail, required this.density});

  final LearningDetailBundle detail;
  final AppDensityMode density;

  @override
  ConsumerState<_LearningDetailPanel> createState() =>
      _LearningDetailPanelState();
}

class _LearningDetailPanelState extends ConsumerState<_LearningDetailPanel> {
  late TextEditingController _notesCtrl;

  @override
  void initState() {
    super.initState();
    _notesCtrl = TextEditingController(text: widget.detail.item.summaryNotes);
  }

  @override
  void didUpdateWidget(covariant _LearningDetailPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.detail.item.id != widget.detail.item.id ||
        oldWidget.detail.item.summaryNotes != widget.detail.item.summaryNotes) {
      _notesCtrl.text = widget.detail.item.summaryNotes;
    }
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final detail = widget.detail;
    final item = detail.item;
    final notifier = ref.read(learningControllerProvider.notifier);

    return AppCard(
      density: widget.density,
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
                headingLevel: 2,
                child: Text(
                  item.title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              AppSecondaryButton(
                label: 'Edit',
                semanticLabel: 'Edit ${item.title}',
                icon: Icons.edit_outlined,
                onPressed: () =>
                    showLearningItemDialog(context: context, existing: item),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Type: ${item.displayTypeLabel} • '
            '${item.isOrdered ? 'Ordered track' : 'Unordered collection'} • '
            'Basis: ${detail.progressSummary.calculationBasis}',
          ),
          if (item.description.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(item.description),
          ],
          const SizedBox(height: AppSpacing.sm),
          AppTextInput(
            label: 'Personal Explanations & Summary',
            controller: _notesCtrl,
            hintText: 'Summarize concepts in your own words',
          ),
          const SizedBox(height: AppSpacing.xs),
          AppSecondaryButton(
            label: 'Save Explanation',
            icon: Icons.save_outlined,
            onPressed: () => notifier.saveSummaryNotes(item, _notesCtrl.text),
          ),
          const Divider(height: AppSpacing.lg),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                header: true,
                headingLevel: 2,
                child: Text(
                  'Structure, Prerequisites & Routes',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              AppSecondaryButton(
                label: 'Add Relationship',
                icon: Icons.add_link,
                onPressed: () => showLearningRelationshipDialog(
                  context: context,
                  sourceItem: item,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          if (detail.childLinks.isEmpty)
            const Text('No nested child items attached.')
          else
            for (var i = 0; i < detail.childLinks.length; i++)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${i + 1}. ${detail.childLinks[i].item.title} '
                      '(${detail.childLinks[i].item.status.name})',
                    ),
                  ),
                  IconButton(
                    tooltip: 'Move ${detail.childLinks[i].item.title} up',
                    onPressed: i == 0
                        ? null
                        : () => notifier.reorderChildRelationship(
                            detail.childLinks,
                            i,
                            -1,
                          ),
                    icon: const Icon(Icons.arrow_upward),
                  ),
                  IconButton(
                    tooltip: 'Move ${detail.childLinks[i].item.title} down',
                    onPressed: i == detail.childLinks.length - 1
                        ? null
                        : () => notifier.reorderChildRelationship(
                            detail.childLinks,
                            i,
                            1,
                          ),
                    icon: const Icon(Icons.arrow_downward),
                  ),
                  IconButton(
                    tooltip: 'Open ${detail.childLinks[i].item.title}',
                    onPressed: () =>
                        notifier.selectItem(detail.childLinks[i].item.id),
                    icon: const Icon(Icons.open_in_new),
                  ),
                ],
              ),
          if (detail.prerequisiteLinks.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Prerequisites: ${detail.prerequisiteLinks.map((e) => e.item.title).join(', ')}',
            ),
          ],
          if (detail.alternativeLinks.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Alternative routes: ${detail.alternativeLinks.map((e) => e.item.title).join(', ')}',
            ),
          ],
          const Divider(height: AppSpacing.lg),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                header: true,
                headingLevel: 2,
                child: Text(
                  'Assessments & Mastery Evidence (${detail.assessments.length})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              AppSecondaryButton(
                label: 'Record Assessment',
                icon: Icons.verified_outlined,
                onPressed: () =>
                    showLearningAssessmentDialog(context: context, item: item),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          if (detail.assessments.isEmpty)
            const Text('No assessments recorded yet.')
          else
            for (final a in detail.assessments)
              Text(
                '• ${a.title}: ${a.passed ? 'PASSED (Mastery +1)' : 'Not Passed'}'
                '${a.scorePercent == null ? '' : ' (${a.scorePercent}%)'}'
                '${a.evidenceNotes.isEmpty ? '' : ' — ${a.evidenceNotes}'}',
              ),
          const Divider(height: AppSpacing.lg),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                header: true,
                headingLevel: 2,
                child: Text(
                  'Resources (${detail.resources.length})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              AppSecondaryButton(
                label: 'Add Resource',
                icon: Icons.link,
                onPressed: () =>
                    showLearningResourceDialog(context: context, item: item),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          if (detail.resources.isEmpty)
            const Text('No resources attached yet.')
          else
            for (final r in detail.resources)
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xxs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '• [${r.resourceType.name}] ${r.title}: ${r.urlOrPath}',
                        ),
                        if (r.resourceType == LearningResourceType.link ||
                            r.resourceType == LearningResourceType.video ||
                            r.urlOrPath.contains(':'))
                          AppSecondaryButton(
                            label: 'Open Link',
                            semanticLabel: 'Open Link: ${r.title}',
                            icon: Icons.open_in_new_outlined,
                            onPressed: () => confirmAndLaunchExternalUrl(
                              context: context,
                              ref: ref,
                              title: r.title,
                              rawUrl: r.urlOrPath,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove resource ${r.title}',
                    onPressed: () => notifier.deleteResource(r.id),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ),
          const Divider(height: AppSpacing.lg),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                header: true,
                headingLevel: 2,
                child: Text(
                  'Study & Revision Sessions (${detail.sessions.length})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              AppSecondaryButton(
                label: 'Log Manual Session',
                icon: Icons.add_alarm,
                onPressed: () =>
                    showLearningSessionDialog(context: context, item: item),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          if (detail.sessions.isEmpty)
            const Text('No study or revision sessions recorded yet.')
          else
            for (final s in detail.sessions)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '• ${s.isRevision ? 'Revision' : 'Study'} (${s.status.name}): '
                      '${s.duration.inMinutes}m'
                      '${s.correctionReason == null ? '' : ' [Corrected: ${s.correctionReason}]'}',
                    ),
                    AppSecondaryButton(
                      label: 'Correct Session',
                      onPressed: () => showLearningSessionDialog(
                        context: context,
                        item: item,
                        correctingSession: s,
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
