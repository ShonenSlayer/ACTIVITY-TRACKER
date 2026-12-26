import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/app/states/universal_state_widgets.dart';
import 'package:activity_learning_tracker/application/services/global_search_service.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/features/search/global_search_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Unified offline cross-module Global Search screen (`/search`).
class GlobalSearchScreen extends ConsumerStatefulWidget {
  const GlobalSearchScreen({super.key});

  @override
  ConsumerState<GlobalSearchScreen> createState() => _GlobalSearchScreenState();
}

class _GlobalSearchScreenState extends ConsumerState<GlobalSearchScreen> {
  final _queryCtrl = TextEditingController();
  final _queryFocus = FocusNode();
  final _fromCtrl = TextEditingController();
  final _toCtrl = TextEditingController();
  String? _dateError;

  static const List<String> _suggestions = [
    'Focus',
    'Journal',
    'Milestone',
    'Learning',
    'Task',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(searchFocusRequestProvider) > 0) {
        _queryFocus.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _queryCtrl.dispose();
    _queryFocus.dispose();
    _fromCtrl.dispose();
    _toCtrl.dispose();
    super.dispose();
  }

  void _applyDateFilter(GlobalSearchController notifier) {
    final fromRaw = _fromCtrl.text.trim();
    final toRaw = _toCtrl.text.trim();
    try {
      final from = fromRaw.isEmpty ? null : LocalDate.parse(fromRaw);
      final to = toRaw.isEmpty ? null : LocalDate.parse(toRaw);
      setState(() => _dateError = null);
      notifier.setDateRange(from: from, to: to);
    } catch (_) {
      setState(() => _dateError = 'Dates must use YYYY-MM-DD format.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final storage = ref.watch(storageBootstrapProvider);
    final density = ref.watch(themeSettingsProvider).density;
    ref.listen<int>(searchFocusRequestProvider, (prev, next) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _queryFocus.requestFocus();
        }
      });
    });

    final state = ref.watch(globalSearchControllerProvider);
    final notifier = ref.read(globalSearchControllerProvider.notifier);
    final pad = AppSpacing.scaled(AppSpacing.md, density);

    if (storage.phase != StorageInitPhase.ready || storage.database == null) {
      return AppEmptyStateView(
        title: 'Local database not connected',
        description: 'Global Search indexes your local Activities, Learning, Goals, Tasks, Calendar, Focus, Routines, and FTS5 Notes offline.',
        icon: Icons.search_outlined,
        actionLabel: 'Retry Storage',
        onAction: () =>
            ref.read(storageBootstrapProvider.notifier).initialize(),
      );
    }

    if (_queryCtrl.text != state.query && state.query.isEmpty) {
      _queryCtrl.clear();
    }

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppBreakpoints.maxContentWidth,
        ),
        child: ListView(
          padding: EdgeInsets.all(pad),
          children: [
            AppSectionHeader(
              title: 'Global Search',
              subtitle: 'Instant local offline search across Activities, Learning, Goals, Projects, Tasks, Calendar, Reminders, Focus, Routines, Notes FTS5 & Tags',
              trailing: Semantics(
                container: true,
                liveRegion: true,
                child: AppStatusBadge(
                  label: '${state.totalCount} match(es)',
                  tone: AppSemanticTone.info,
                  icon: Icons.manage_search,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            AppCard(
              density: density,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final field = TextField(
                        controller: _queryCtrl,
                        focusNode: _queryFocus,
                        decoration: InputDecoration(
                          labelText: 'Search across all modules (Ctrl+K)',
                          hintText: 'Title, FTS5 note text, C++, tag, milestone, resource...',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: _queryCtrl.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Clear search query',
                                  icon: const Icon(Icons.clear),
                                  onPressed: () {
                                    _queryCtrl.clear();
                                    notifier.submitQuery('');
                                  },
                                ),
                        ),
                        onChanged: notifier.setQueryDebounced,
                        onSubmitted: notifier.submitQuery,
                      );
                      final btn = Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: [
                          AppPrimaryButton(
                            label: 'Search',
                            icon: Icons.search,
                            onPressed: () =>
                                notifier.submitQuery(_queryCtrl.text),
                          ),
                          if (state.isLoading || _queryCtrl.text.isNotEmpty)
                            AppSecondaryButton(
                              label: 'Cancel Search',
                              icon: Icons.cancel_outlined,
                              onPressed: notifier.cancelSearch,
                            ),
                        ],
                      );
                      if (constraints.maxWidth < 460) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            field,
                            const SizedBox(height: AppSpacing.xs),
                            btn,
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: field),
                          const SizedBox(width: AppSpacing.xs),
                          btn,
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Suggestions:',
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                      for (final s in _suggestions)
                        ActionChip(
                          label: Text(s),
                          onPressed: () {
                            _queryCtrl.text = s;
                            notifier.submitQuery(s);
                          },
                        ),
                      if (state.recentSearches.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Text(
                          'Recent:',
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        for (final r in state.recentSearches)
                          ActionChip(
                            avatar: const Icon(Icons.history, size: 16),
                            label: Text(r),
                            onPressed: () {
                              _queryCtrl.text = r;
                              notifier.submitQuery(r);
                            },
                          ),
                        TextButton(
                          onPressed: notifier.clearRecentSearches,
                          child: const Text('Clear Recent'),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilterChip(
                        label: const Text('All Types'),
                        selected: state.selectedTypes.isEmpty,
                        onSelected: (_) => notifier.clearEntityTypes(),
                      ),
                      for (final type in GlobalSearchEntityType.values)
                        FilterChip(
                          label: Text(
                            '${type.label}'
                            '${(state.groupedCounts[type] ?? 0) > 0 ? " (${state.groupedCounts[type]})" : ""}',
                          ),
                          selected: state.selectedTypes.contains(type),
                          onSelected: (_) => notifier.toggleEntityType(type),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 155,
                        child: TextField(
                          controller: _fromCtrl,
                          decoration: const InputDecoration(
                            labelText: 'From (YYYY-MM-DD)',
                            hintText: '2026-12-01',
                          ),
                          onSubmitted: (_) => _applyDateFilter(notifier),
                        ),
                      ),
                      SizedBox(
                        width: 155,
                        child: TextField(
                          controller: _toCtrl,
                          decoration: const InputDecoration(
                            labelText: 'To (YYYY-MM-DD)',
                            hintText: '2026-12-31',
                          ),
                          onSubmitted: (_) => _applyDateFilter(notifier),
                        ),
                      ),
                      AppSecondaryButton(
                        label: 'Apply Dates',
                        onPressed: () => _applyDateFilter(notifier),
                      ),
                      SizedBox(
                        width: 185,
                        child: DropdownButtonFormField<GlobalSearchSortOrder>(
                          isExpanded: true,
                          initialValue: state.sortOrder,
                          decoration: const InputDecoration(labelText: 'Sort'),
                          items: [
                            for (final o in GlobalSearchSortOrder.values)
                              DropdownMenuItem(value: o, child: Text(o.label)),
                          ],
                          onChanged: (v) {
                            if (v != null) notifier.setSortOrder(v);
                          },
                        ),
                      ),
                      FilterChip(
                        label: const Text('Grouped'),
                        selected: state.groupedByType,
                        onSelected: notifier.setGroupedByType,
                      ),
                      FilterChip(
                        label: const Text('Include Archived'),
                        selected: state.includeArchived,
                        onSelected: notifier.setIncludeArchived,
                      ),
                      FilterChip(
                        label: const Text('Include Trash'),
                        selected: state.includeDeleted,
                        onSelected: notifier.setIncludeDeleted,
                      ),
                    ],
                  ),
                  if (_dateError != null) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Semantics(
                      container: true,
                      liveRegion: true,
                      child: Text(
                        _dateError!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (state.includeDeleted) ...[
              const SizedBox(height: AppSpacing.sm),
              const AppAdvisoryBanner(
                title: 'Trash Included',
                message: 'Deleted / trashed items are currently shown because "Include Trash" was explicitly enabled.',
                tone: AppSemanticTone.warning,
                icon: Icons.delete_outline,
              ),
            ],
            if (state.errorMessage != null) ...[
              const SizedBox(height: AppSpacing.sm),
              AppErrorView(
                title: 'Search Unavailable',
                message: state.errorMessage!,
                onRetry: () => notifier.executeSearch(resetOffset: true),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            if (state.isLoading && state.items.isEmpty)
              const AppLoadingView(message: 'Searching local records...')
            else if (state.items.isEmpty)
              AppEmptyStateView(
                title: 'No matching records found',
                description: 'Try another keyword, clear module filters, or include archived items.',
                icon: Icons.search_off_outlined,
                actionLabel: 'Reset Search',
                onAction: () {
                  _queryCtrl.clear();
                  _fromCtrl.clear();
                  _toCtrl.clear();
                  notifier
                    ..setDateRange(from: null, to: null)
                    ..clearEntityTypes()
                    ..submitQuery('');
                },
              )
            else if (state.groupedByType)
              _buildGroupedResults(context, state)
            else
              _buildFlatResults(context, state),
            if (state.hasMore) ...[
              const SizedBox(height: AppSpacing.md),
              Center(
                child: AppSecondaryButton(
                  label:
                      'Load More (${state.totalCount - state.items.length} remaining)',
                  icon: Icons.expand_more,
                  onPressed: () => notifier.executeSearch(resetOffset: false),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildGroupedResults(BuildContext context, GlobalSearchState state) {
    final grouped = <GlobalSearchEntityType, List<GlobalSearchResult>>{};
    for (final item in state.items) {
      grouped
          .putIfAbsent(item.entityType, () => <GlobalSearchResult>[])
          .add(item);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in grouped.entries) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    '${entry.key.label} (${entry.value.length})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                for (final r in entry.value)
                  _buildResultTile(context, r, state.query),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ],
    );
  }

  Widget _buildFlatResults(BuildContext context, GlobalSearchState state) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final r in state.items)
            _buildResultTile(context, r, state.query),
        ],
      ),
    );
  }

  Widget _buildResultTile(
    BuildContext context,
    GlobalSearchResult result,
    String query,
  ) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _HighlightedText(text: result.title, query: query),
            const SizedBox(height: 2),
            Text(result.subtitle),
            if (result.matchedExcerpt.isNotEmpty) ...[
              const SizedBox(height: 2),
              _HighlightedText(text: result.matchedExcerpt, query: query),
            ],
            if (result.tags.isNotEmpty ||
                result.isArchived ||
                result.isDeleted) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  if (result.isDeleted)
                    const AppStatusBadge(
                      label: 'Trash',
                      tone: AppSemanticTone.error,
                    ),
                  if (result.isArchived)
                    const AppStatusBadge(
                      label: 'Archived',
                      tone: AppSemanticTone.neutral,
                    ),
                  for (final t in result.tags)
                    AppStatusBadge(
                      label: '#$t',
                      tone: AppSemanticTone.info,
                      icon: Icons.label_outline,
                    ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.xs),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: AppSecondaryButton(
                label: 'Open',
                semanticLabel: 'Open ${result.title}',
                icon: Icons.open_in_new,
                onPressed: result.isDeleted
                    ? null
                    : () => context.go(result.route),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HighlightedText extends StatelessWidget {
  const _HighlightedText({required this.text, required this.query});

  final String text;
  final String query;

  @override
  Widget build(BuildContext context) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty || !text.toLowerCase().contains(q)) {
      return Text(text);
    }
    final lower = text.toLowerCase();
    final idx = lower.indexOf(q);
    final scheme = Theme.of(context).colorScheme;
    final highlight = scheme.primaryContainer.withAlpha(180);
    return Text.rich(
      TextSpan(
        children: [
          if (idx > 0) TextSpan(text: text.substring(0, idx)),
          TextSpan(
            text: text.substring(idx, idx + q.length),
            style: TextStyle(
              backgroundColor: highlight,
              color: scheme.onPrimaryContainer,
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
