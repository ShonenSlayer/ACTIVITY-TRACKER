import 'dart:convert';
import 'dart:math' as math;

import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/app/states/universal_state_widgets.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/services/analytics_engine.dart';
import 'package:activity_learning_tracker/features/analytics/analytics_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Unified deterministic Analytics & Reports workspace (`/analytics`).
class AnalyticsScreen extends ConsumerStatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  ConsumerState<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends ConsumerState<AnalyticsScreen> {
  final _customStartCtrl = TextEditingController();
  final _customEndCtrl = TextEditingController();
  String? _dateError;

  bool _showTrendTable = false;
  bool _showHeatmapTable = false;
  bool _showDonutTable = false;
  bool _showDefinitions = false;

  @override
  void dispose() {
    _customStartCtrl.dispose();
    _customEndCtrl.dispose();
    super.dispose();
  }

  void _applyCustomDates(
    AnalyticsController notifier,
    AnalyticsFilter current,
  ) {
    try {
      final start = _customStartCtrl.text.trim().isEmpty
          ? null
          : LocalDate.parse(_customStartCtrl.text.trim());
      final end = _customEndCtrl.text.trim().isEmpty
          ? null
          : LocalDate.parse(_customEndCtrl.text.trim());
      setState(() => _dateError = null);
      notifier.updateFilter(
        AnalyticsFilter(
          preset: AnalyticsDateRangePreset.custom,
          customStart: start,
          customEnd: end,
          weekStartWeekday: current.weekStartWeekday,
          includeComparison: current.includeComparison,
          moduleScope: current.moduleScope,
          categoryId: current.categoryId,
          tagId: current.tagId,
          goalId: current.goalId,
          projectId: current.projectId,
          learningItemId: current.learningItemId,
          activityId: current.activityId,
          focusOnly: current.focusOnly,
        ),
      );
    } catch (_) {
      setState(() => _dateError = 'Use YYYY-MM-DD for custom dates.');
    }
  }

  Future<void> _openExportDialog(
    BuildContext context,
    AnalyticsController notifier,
    UnifiedAnalyticsReport report,
  ) {
    var format = 'csv';
    var status = '';
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setLocal) {
          final isBinary = format == 'pdf' || format == 'xlsx';
          final textPayload = switch (format) {
            'csv' => notifier.exportCsv(),
            'json' => notifier.exportJson(),
            'pdf' =>
              'PDF 1.4 Report Ready (${notifier.exportPdfBytes().length} bytes)\n'
                  'Contains summary metrics, date range, and daily trend rows with private note bodies excluded.\n'
                  'Click "Save File" below to export alt_analytics_report.pdf.',
            _ =>
              'OOXML XLSX Workbook Ready (${notifier.exportXlsxBytes().length} bytes)\n'
                  'Contains structured worksheet "Analytics Report" with formula-injection neutralization.\n'
                  'Click "Save File" below to export alt_analytics_report.xlsx.',
          };
          return AlertDialog(
            scrollable: true,
            title: const Text('Export Analytics Report'),
            content: SizedBox(
              width: 580,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Scope: ${report.rangeStart.toIsoDate()} .. ${report.rangeEnd.toIsoDate()} '
                    '(${report.displayTimezone}) • Module: ${report.filter.moduleScope.label}\n'
                    'Privacy: Aggregate metrics & metadata only — private note and journal body text are never exported.',
                    style: Theme.of(dialogContext).textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Formats available locally offline: RFC 4180 CSV, Structured JSON (alt-analytics-report/v1), PDF 1.4 (.pdf), and OOXML XLSX (.xlsx).',
                    style: Theme.of(dialogContext).textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'csv', label: Text('CSV')),
                        ButtonSegment(value: 'json', label: Text('JSON')),
                        ButtonSegment(value: 'pdf', label: Text('PDF')),
                        ButtonSegment(value: 'xlsx', label: Text('XLSX')),
                      ],
                      selected: {format},
                      onSelectionChanged: (s) => setLocal(() {
                        format = s.first;
                        status = '';
                      }),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Container(
                    padding: const EdgeInsets.all(10),
                    constraints: const BoxConstraints(maxHeight: 260),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadii.sm),
                      border: Border.all(
                        color: Theme.of(dialogContext).dividerColor,
                      ),
                    ),
                    child: SingleChildScrollView(
                      child: SelectableText(textPayload),
                    ),
                  ),
                  Semantics(
                    container: true,
                    liveRegion: true,
                    child: status.isEmpty
                        ? const SizedBox.shrink()
                        : Padding(
                            padding: const EdgeInsets.only(top: AppSpacing.xs),
                            child: Text(status),
                          ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Close'),
              ),
              if (!isBinary)
                TextButton.icon(
                  icon: const Icon(Icons.copy_outlined),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: textPayload));
                    setLocal(
                      () => status = 'Copied ${format.toUpperCase()} report.',
                    );
                  },
                  label: Text('Copy ${format.toUpperCase()}'),
                ),
              FilledButton.icon(
                icon: const Icon(Icons.save_alt_outlined),
                onPressed: () async {
                  final picker = ref.read(filePickerAdapterProvider);
                  final (ext, mime, bytes) = switch (format) {
                    'pdf' => (
                      'pdf',
                      'application/pdf',
                      notifier.exportPdfBytes(),
                    ),
                    'xlsx' => (
                      'xlsx',
                      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
                      notifier.exportXlsxBytes(),
                    ),
                    'json' => (
                      'json',
                      'application/json',
                      Uint8List.fromList(utf8.encode(textPayload)),
                    ),
                    _ => (
                      'csv',
                      'text/csv',
                      Uint8List.fromList(utf8.encode(textPayload)),
                    ),
                  };
                  final ok = await picker.saveExportFile(
                    fileName: 'alt_analytics_report.$ext',
                    bytes: bytes,
                    mimeType: mime,
                    dialogTitle:
                        'Save Analytics Report (.${ext.toUpperCase()})',
                  );
                  setLocal(
                    () => status = ok
                        ? 'Saved alt_analytics_report.$ext (${bytes.length} bytes).'
                        : 'Save cancelled.',
                  );
                },
                label: Text('Save .${format.toUpperCase()} File'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _openSavePresetDialog(
    BuildContext context,
    AnalyticsController notifier,
  ) async {
    final nameCtrl = TextEditingController();
    final saved = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Save Custom Report Preset'),
        content: SizedBox(
          width: 420,
          child: TextField(
            controller: nameCtrl,
            decoration: const InputDecoration(
              labelText: 'Preset Name',
              hintText: 'e.g. Weekly Learning & Focus',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(nameCtrl.text),
            child: const Text('Save Preset'),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
    if (saved != null && saved.trim().isNotEmpty) {
      await notifier.saveCustomReportPreset(saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final storage = ref.watch(storageBootstrapProvider);
    final density = ref.watch(themeSettingsProvider).density;
    final state = ref.watch(analyticsControllerProvider);
    final notifier = ref.read(analyticsControllerProvider.notifier);
    final pad = AppSpacing.scaled(AppSpacing.md, density);

    if (storage.phase != StorageInitPhase.ready || storage.database == null) {
      return AppEmptyStateView(
        title: 'Local database not connected',
        description: 'Analytics computes deterministic local metrics directly from persisted Activities, Learning, Goals, Tasks, Focus, Routines, and Notes.',
        icon: Icons.insights_outlined,
        actionLabel: 'Retry Storage',
        onAction: () =>
            ref.read(storageBootstrapProvider.notifier).initialize(),
      );
    }

    final report = state.report;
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
              title: 'Analytics & Reports',
              subtitle: 'Deterministic local progress insights matching Dashboard definitions & FocusRoutineAnalytics',
              trailing: Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  AppSecondaryButton(
                    label: 'Refresh',
                    icon: Icons.refresh,
                    onPressed: notifier.reload,
                  ),
                  AppPrimaryButton(
                    label: 'Export Report',
                    icon: Icons.download_outlined,
                    onPressed: report == null
                        ? null
                        : () => _openExportDialog(context, notifier, report),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            _buildFilterBar(context, state, notifier, density),
            const SizedBox(height: AppSpacing.md),
            if (state.errorMessage != null) ...[
              AppErrorView(
                title: 'Analytics Error',
                message: state.errorMessage!,
                onRetry: notifier.reload,
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            if (state.isLoading && report == null)
              const AppLoadingView(
                message: 'Computing deterministic analytics...',
              )
            else if (report != null) ...[
              if (report.isPartialPeriod) ...[
                AppAdvisoryBanner(
                  title: 'Partial Current Period',
                  message:
                      'Showing ${report.rangeStart.toIsoDate()} through ${report.rangeEnd.toIsoDate()} (${report.displayTimezone}). Current period is still in progress.',
                  tone: AppSemanticTone.info,
                  icon: Icons.schedule,
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              if (report.comparison != null) ...[
                _buildComparisonCard(context, report.comparison!),
                const SizedBox(height: AppSpacing.md),
              ],
              _buildVisualizationsGrid(context, report, density),
              const SizedBox(height: AppSpacing.md),
              _buildModuleDetails(context, report),
              const SizedBox(height: AppSpacing.md),
              _buildMetricDefinitionsCard(context, report),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFilterBar(
    BuildContext context,
    AnalyticsViewState state,
    AnalyticsController notifier,
    AppDensityMode density,
  ) {
    final f = state.filter;
    return AppCard(
      density: density,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final preset in AnalyticsDateRangePreset.values)
                ChoiceChip(
                  label: Text(preset.label),
                  selected: f.preset == preset,
                  onSelected: (_) {
                    notifier.updateFilter(
                      AnalyticsFilter(
                        preset: preset,
                        customStart: f.customStart,
                        customEnd: f.customEnd,
                        weekStartWeekday: f.weekStartWeekday,
                        includeComparison: f.includeComparison,
                        moduleScope: f.moduleScope,
                        categoryId: f.categoryId,
                        tagId: f.tagId,
                        goalId: f.goalId,
                        projectId: f.projectId,
                        learningItemId: f.learningItemId,
                        activityId: f.activityId,
                        focusOnly: f.focusOnly,
                      ),
                    );
                  },
                ),
              FilterChip(
                label: const Text('Compare Previous Period'),
                selected: f.includeComparison,
                onSelected: f.preset == AnalyticsDateRangePreset.allTime
                    ? null
                    : (v) {
                        notifier.updateFilter(
                          AnalyticsFilter(
                            preset: f.preset,
                            customStart: f.customStart,
                            customEnd: f.customEnd,
                            weekStartWeekday: f.weekStartWeekday,
                            includeComparison: v,
                            moduleScope: f.moduleScope,
                            categoryId: f.categoryId,
                            tagId: f.tagId,
                            goalId: f.goalId,
                            projectId: f.projectId,
                            learningItemId: f.learningItemId,
                            activityId: f.activityId,
                            focusOnly: f.focusOnly,
                          ),
                        );
                      },
              ),
            ],
          ),
          if (f.preset == AnalyticsDateRangePreset.custom) ...[
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 165,
                  child: TextField(
                    controller: _customStartCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Start (YYYY-MM-DD)',
                      hintText: '2026-12-01',
                    ),
                  ),
                ),
                SizedBox(
                  width: 165,
                  child: TextField(
                    controller: _customEndCtrl,
                    decoration: const InputDecoration(
                      labelText: 'End (YYYY-MM-DD)',
                      hintText: '2026-12-15',
                    ),
                  ),
                ),
                AppSecondaryButton(
                  label: 'Apply Range',
                  onPressed: () => _applyCustomDates(notifier, f),
                ),
              ],
            ),
            if (_dateError != null) ...[
              const SizedBox(height: 4),
              Semantics(
                container: true,
                liveRegion: true,
                child: Text(
                  _dateError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          ],
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 210,
                child: DropdownButtonFormField<AnalyticsModuleScope>(
                  isExpanded: true,
                  initialValue: f.moduleScope,
                  decoration: const InputDecoration(labelText: 'Module Scope'),
                  items: [
                    for (final s in AnalyticsModuleScope.values)
                      DropdownMenuItem(value: s, child: Text(s.label)),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    notifier.updateFilter(
                      AnalyticsFilter(
                        preset: f.preset,
                        customStart: f.customStart,
                        customEnd: f.customEnd,
                        weekStartWeekday: f.weekStartWeekday,
                        includeComparison: f.includeComparison,
                        moduleScope: v,
                        categoryId: f.categoryId,
                        tagId: f.tagId,
                        goalId: f.goalId,
                        projectId: f.projectId,
                        learningItemId: f.learningItemId,
                        activityId: f.activityId,
                        focusOnly: f.focusOnly,
                      ),
                    );
                  },
                ),
              ),
              SizedBox(
                width: 185,
                child: DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue:
                      state.categories.any((c) => c.id == f.categoryId)
                      ? f.categoryId
                      : null,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('All Categories'),
                    ),
                    for (final c in state.categories)
                      DropdownMenuItem<String?>(
                        value: c.id,
                        child: Text(c.name),
                      ),
                  ],
                  onChanged: (v) => notifier.updateFilter(
                    AnalyticsFilter(
                      preset: f.preset,
                      customStart: f.customStart,
                      customEnd: f.customEnd,
                      weekStartWeekday: f.weekStartWeekday,
                      includeComparison: f.includeComparison,
                      moduleScope: f.moduleScope,
                      categoryId: v,
                      tagId: f.tagId,
                      goalId: f.goalId,
                      projectId: f.projectId,
                      learningItemId: f.learningItemId,
                      activityId: f.activityId,
                      focusOnly: f.focusOnly,
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 170,
                child: DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: state.tags.any((t) => t.id == f.tagId)
                      ? f.tagId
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
                  onChanged: (v) => notifier.updateFilter(
                    AnalyticsFilter(
                      preset: f.preset,
                      customStart: f.customStart,
                      customEnd: f.customEnd,
                      weekStartWeekday: f.weekStartWeekday,
                      includeComparison: f.includeComparison,
                      moduleScope: f.moduleScope,
                      categoryId: f.categoryId,
                      tagId: v,
                      goalId: f.goalId,
                      projectId: f.projectId,
                      learningItemId: f.learningItemId,
                      activityId: f.activityId,
                      focusOnly: f.focusOnly,
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 195,
                child: DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: state.goals.any((g) => g.id == f.goalId)
                      ? f.goalId
                      : null,
                  decoration: const InputDecoration(labelText: 'Goal'),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('All Goals'),
                    ),
                    for (final g in state.goals)
                      DropdownMenuItem<String?>(
                        value: g.id,
                        child: Text(g.title),
                      ),
                  ],
                  onChanged: (v) => notifier.updateFilter(
                    AnalyticsFilter(
                      preset: f.preset,
                      customStart: f.customStart,
                      customEnd: f.customEnd,
                      weekStartWeekday: f.weekStartWeekday,
                      includeComparison: f.includeComparison,
                      moduleScope: f.moduleScope,
                      categoryId: f.categoryId,
                      tagId: f.tagId,
                      goalId: v,
                      projectId: f.projectId,
                      learningItemId: f.learningItemId,
                      activityId: f.activityId,
                      focusOnly: f.focusOnly,
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 195,
                child: DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: state.projects.any((p) => p.id == f.projectId)
                      ? f.projectId
                      : null,
                  decoration: const InputDecoration(labelText: 'Project'),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('All Projects'),
                    ),
                    for (final p in state.projects)
                      DropdownMenuItem<String?>(
                        value: p.id,
                        child: Text(p.title),
                      ),
                  ],
                  onChanged: (v) => notifier.updateFilter(
                    AnalyticsFilter(
                      preset: f.preset,
                      customStart: f.customStart,
                      customEnd: f.customEnd,
                      weekStartWeekday: f.weekStartWeekday,
                      includeComparison: f.includeComparison,
                      moduleScope: f.moduleScope,
                      categoryId: f.categoryId,
                      tagId: f.tagId,
                      goalId: f.goalId,
                      projectId: v,
                      learningItemId: f.learningItemId,
                      activityId: f.activityId,
                      focusOnly: f.focusOnly,
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 195,
                child: DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue:
                      state.learningItems.any((l) => l.id == f.learningItemId)
                      ? f.learningItemId
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Course / Learning Item',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('All Learning Items'),
                    ),
                    for (final l in state.learningItems)
                      DropdownMenuItem<String?>(
                        value: l.id,
                        child: Text(l.title),
                      ),
                  ],
                  onChanged: (v) => notifier.updateFilter(
                    AnalyticsFilter(
                      preset: f.preset,
                      customStart: f.customStart,
                      customEnd: f.customEnd,
                      weekStartWeekday: f.weekStartWeekday,
                      includeComparison: f.includeComparison,
                      moduleScope: f.moduleScope,
                      categoryId: f.categoryId,
                      tagId: f.tagId,
                      goalId: f.goalId,
                      projectId: f.projectId,
                      learningItemId: v,
                      activityId: f.activityId,
                      focusOnly: f.focusOnly,
                    ),
                  ),
                ),
              ),
              if (f.categoryId != null ||
                  f.tagId != null ||
                  f.goalId != null ||
                  f.projectId != null ||
                  f.learningItemId != null ||
                  f.activityId != null ||
                  f.moduleScope != AnalyticsModuleScope.all)
                TextButton(
                  onPressed: () => notifier.updateFilter(
                    AnalyticsFilter(
                      preset: f.preset,
                      weekStartWeekday: f.weekStartWeekday,
                      includeComparison: f.includeComparison,
                    ),
                  ),
                  child: const Text('Clear Filters'),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppSecondaryButton(
                label: 'Save Report Preset',
                icon: Icons.bookmark_add_outlined,
                onPressed: () => _openSavePresetDialog(context, notifier),
              ),
              for (final preset in state.savedReports)
                InputChip(
                  avatar: const Icon(Icons.analytics_outlined, size: 16),
                  label: Text('${preset.name} (${preset.periodKind})'),
                  deleteButtonTooltipMessage: 'Delete ${preset.name}',
                  onPressed: () => notifier.applySavedReportPreset(preset),
                  onDeleted: () => notifier.deleteSavedReportPreset(preset.id),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildComparisonCard(
    BuildContext context,
    AnalyticsComparisonSummary cmp,
  ) {
    String fmtDelta(int v, String unit) => v >= 0 ? '+$v $unit' : '$v $unit';
    return AppCard(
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
                  'Period Comparison (vs ${cmp.previousStart.toIsoDate()} .. ${cmp.previousEnd.toIsoDate()})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (cmp.isPartialCurrentPeriod)
                const AppStatusBadge(
                  label: 'Current period partial',
                  tone: AppSemanticTone.warning,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              AppStatusBadge(
                label:
                    'Occurrences: ${fmtDelta(cmp.completedOccurrencesDelta, '')}',
                tone: AppSemanticTone.info,
              ),
              AppStatusBadge(
                label:
                    'Verified Focus: ${fmtDelta(cmp.focusMinutesDelta, 'm')}',
                tone: AppSemanticTone.info,
              ),
              AppStatusBadge(
                label:
                    'Learning Time: ${fmtDelta(cmp.learningMinutesDelta, 'm')}',
                tone: AppSemanticTone.info,
              ),
              AppStatusBadge(
                label: 'Tasks Done: ${fmtDelta(cmp.tasksCompletedDelta, '')}',
                tone: AppSemanticTone.info,
              ),
              AppStatusBadge(
                label:
                    'Journal Entries: ${fmtDelta(cmp.journalEntriesDelta, '')}',
                tone: AppSemanticTone.info,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildVisualizationsGrid(
    BuildContext context,
    UnifiedAnalyticsReport report,
    AppDensityMode density,
  ) {
    final trends = report.dailyTrends;
    final focusMin = report.focusRoutines.totalVerifiedActiveDuration.inMinutes;
    final learnMin =
        report.learning.totalStudyMinutes +
        report.learning.totalRevisionMinutes;
    final breakMin = report.focusRoutines.totalBreakDuration.inMinutes;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Line Trend Chart + Table Toggle
        AppCard(
          density: density,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Semantics(
                    header: true,
                    headingLevel: 2,
                    child: Text(
                      'Daily Focus & Activity Trend (${report.rangeStart.toIsoDate()} .. ${report.rangeEnd.toIsoDate()})',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  AppSecondaryButton(
                    label: _showTrendTable ? 'Chart View' : 'Table View',
                    icon: _showTrendTable
                        ? Icons.show_chart
                        : Icons.table_chart_outlined,
                    onPressed: () =>
                        setState(() => _showTrendTable = !_showTrendTable),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              if (trends.isEmpty)
                const Text('No recorded trend points in the selected range.')
              else if (_showTrendTable)
                _buildDailyTrendDataTable(trends)
              else ...[
                Wrap(
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.xs,
                  children: [
                    _ChartLegendItem(
                      color: Theme.of(context).colorScheme.primary,
                      icon: Icons.circle,
                      label: 'Verified Focus Minutes (solid, circle)',
                    ),
                    _ChartLegendItem(
                      color: Theme.of(context).colorScheme.secondary,
                      icon: Icons.square_outlined,
                      label: 'Completed Occurrences & Tasks (dashed, square)',
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Semantics(
                  container: true,
                  excludeSemantics: true,
                  label:
                      'Line chart showing daily verified focus minutes and completed activities across ${trends.length} days.',
                  child: SizedBox(
                    height: 150,
                    width: double.infinity,
                    child: CustomPaint(
                      painter: _DailyTrendLinePainter(
                        points: trends,
                        primaryColor: Theme.of(context).colorScheme.primary,
                        secondaryColor: Theme.of(context).colorScheme.secondary,
                        gridColor: Theme.of(context).dividerColor,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        // 2. Heatmap + Donut Distribution
        LayoutBuilder(
          builder: (context, constraints) {
            final twoCols = constraints.maxWidth >= 820;
            final heatmapCard = AppCard(
              density: density,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: AppSpacing.xs,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Semantics(
                        header: true,
                        headingLevel: 2,
                        child: Text(
                          'Cadence Heatmap',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      AppSecondaryButton(
                        label: _showHeatmapTable ? 'Grid View' : 'Table View',
                        icon: _showHeatmapTable
                            ? Icons.grid_view
                            : Icons.table_chart_outlined,
                        onPressed: () => setState(
                          () => _showHeatmapTable = !_showHeatmapTable,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (trends.isEmpty)
                    const Text('No activity dates recorded in range.')
                  else if (_showHeatmapTable)
                    _buildDailyTrendDataTable(trends)
                  else
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final p in trends)
                          Builder(
                            builder: (context) {
                              final scheme = Theme.of(context).colorScheme;
                              final totalActions =
                                  p.completedOccurrences +
                                  p.tasksCompleted +
                                  p.journalEntries +
                                  (p.focusMinutes > 0 ? 1 : 0) +
                                  (p.learningMinutes > 0 ? 1 : 0);
                              final intensity = (totalActions / 5).clamp(
                                0.15,
                                1.0,
                              );
                              final fillColor = scheme.primary.withAlpha(
                                (intensity * 210).round(),
                              );
                              final blendedBg = Color.alphaBlend(
                                fillColor,
                                scheme.surface,
                              );
                              final isDarkBg =
                                  ThemeData.estimateBrightnessForColor(
                                    blendedBg,
                                  ) ==
                                  Brightness.dark;
                              final cellFg = isDarkBg
                                  ? Colors.white
                                  : Colors.black;
                              return Semantics(
                                container: true,
                                excludeSemantics: true,
                                label:
                                    '${p.date.toIsoDate()}: $totalActions recorded completions or sessions, '
                                    '${p.completedOccurrences} occ, ${p.tasksCompleted} tasks, '
                                    '${p.focusMinutes}m focus, ${p.learningMinutes}m learn',
                                child: Tooltip(
                                  excludeFromSemantics: true,
                                  message:
                                      '${p.date.toIsoDate()}: ${p.completedOccurrences} occ, ${p.tasksCompleted} tasks, ${p.focusMinutes}m focus, ${p.learningMinutes}m learn',
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      minWidth: 36,
                                      minHeight: 36,
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 4,
                                      ),
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: fillColor,
                                        borderRadius: BorderRadius.circular(4),
                                        border: Border.all(
                                          color: scheme.outline,
                                        ),
                                      ),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            '${p.date.day}',
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall
                                                ?.copyWith(
                                                  color: cellFg,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                          if (totalActions > 0)
                                            Text(
                                              totalActions >= 5
                                                  ? '•••'
                                                  : (totalActions >= 2
                                                        ? '••'
                                                        : '•'),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelSmall
                                                  ?.copyWith(
                                                    color: cellFg,
                                                    height: 0.9,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                ],
              ),
            );

            final donutCard = AppCard(
              density: density,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: AppSpacing.xs,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Time Breakdown (Focus vs Learning vs Break)',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      AppSecondaryButton(
                        label: _showDonutTable ? 'Chart View' : 'Table View',
                        icon: _showDonutTable
                            ? Icons.pie_chart_outline
                            : Icons.table_chart_outlined,
                        onPressed: () =>
                            setState(() => _showDonutTable = !_showDonutTable),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (focusMin == 0 && learnMin == 0 && breakMin == 0)
                    const Text(
                      'No verified focus, study, or break minutes in range.',
                    )
                  else if (_showDonutTable)
                    Semantics(
                      container: true,
                      label: 'Time breakdown table: Verified Focus, Study and Revision, and Tracked Breaks',
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: DataTable(
                          dataRowMinHeight: 48,
                          dataRowMaxHeight: double.infinity,
                          columns: const [
                            DataColumn(label: Text('Category')),
                            DataColumn(label: Text('Minutes'), numeric: true),
                          ],
                          rows: [
                            DataRow(
                              cells: [
                                const DataCell(Text('Verified Focus Active')),
                                DataCell(Text('$focusMin min')),
                              ],
                            ),
                            DataRow(
                              cells: [
                                const DataCell(Text('Study & Revision')),
                                DataCell(Text('$learnMin min')),
                              ],
                            ),
                            DataRow(
                              cells: [
                                const DataCell(Text('Focus Breaks (Excluded)')),
                                DataCell(Text('$breakMin min')),
                              ],
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    Row(
                      children: [
                        Semantics(
                          label:
                              'Donut breakdown: $focusMin minutes verified focus, $learnMin minutes learning, $breakMin minutes break.',
                          child: SizedBox(
                            width: 110,
                            height: 110,
                            child: CustomPaint(
                              painter: _DonutBreakdownPainter(
                                values: [
                                  focusMin.toDouble(),
                                  learnMin.toDouble(),
                                  breakMin.toDouble(),
                                ],
                                colors: [
                                  Theme.of(context).colorScheme.primary,
                                  Theme.of(context).colorScheme.secondary,
                                  Theme.of(context).colorScheme.tertiary,
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _ChartLegendItem(
                                color: Theme.of(context).colorScheme.primary,
                                icon: Icons.timer_outlined,
                                label: 'Verified Focus: ${focusMin}m',
                              ),
                              const SizedBox(height: 4),
                              _ChartLegendItem(
                                color: Theme.of(context).colorScheme.secondary,
                                icon: Icons.menu_book_outlined,
                                label: 'Study & Revision: ${learnMin}m',
                              ),
                              const SizedBox(height: 4),
                              _ChartLegendItem(
                                color: Theme.of(context).colorScheme.tertiary,
                                icon: Icons.coffee_outlined,
                                label: 'Tracked Breaks: ${breakMin}m',
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            );

            if (!twoCols) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  heatmapCard,
                  const SizedBox(height: AppSpacing.md),
                  donutCard,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: heatmapCard),
                const SizedBox(width: AppSpacing.md),
                Expanded(child: donutCard),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildDailyTrendDataTable(List<DailyAnalyticsTrendPoint> trends) {
    return Semantics(
      container: true,
      label: 'Daily activity trend table with ${trends.length} days',
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          dataRowMinHeight: 48,
          dataRowMaxHeight: double.infinity,
          columns: const [
            DataColumn(label: Text('Date')),
            DataColumn(label: Text('Activities'), numeric: true),
            DataColumn(label: Text('Tasks'), numeric: true),
            DataColumn(label: Text('Focus (m)'), numeric: true),
            DataColumn(label: Text('Learn (m)'), numeric: true),
            DataColumn(label: Text('Journal'), numeric: true),
          ],
          rows: [
            for (final p in trends)
              DataRow(
                cells: [
                  DataCell(Text(p.date.toIsoDate())),
                  DataCell(Text('${p.completedOccurrences}')),
                  DataCell(Text('${p.tasksCompleted}')),
                  DataCell(Text('${p.focusMinutes}')),
                  DataCell(Text('${p.learningMinutes}')),
                  DataCell(Text('${p.journalEntries}')),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildModuleDetails(
    BuildContext context,
    UnifiedAnalyticsReport report,
  ) {
    final scope = report.filter.moduleScope;
    bool show(AnalyticsModuleScope target) =>
        scope == AnalyticsModuleScope.all || scope == target;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (show(AnalyticsModuleScope.activities)) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Activities & Habits (${report.activities.activeActivitiesCount} active, ${report.activities.activeHabitsCount} habits)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  'Occurrences in range: ${report.activities.totalOccurrences} • '
                  'Completed: ${report.activities.completedOccurrences} • '
                  'Skipped: ${report.activities.skippedOccurrences} • '
                  'Missed: ${report.activities.missedOccurrences} • '
                  'Rate: ${report.activities.completionRatePercent == null ? "N/A" : "${report.activities.completionRatePercent!.toStringAsFixed(1)}%"}',
                ),
                Text(
                  'Sessions: ${report.activities.activeSessionCount} (${report.activities.activeSessionMinutes}m) • '
                  'Target achievements: ${report.activities.targetAchievementsCount} • '
                  'Recurring definitions: ${report.activities.recurringActivitiesCount}',
                ),
                if (report.activities.quantityByUnit.isNotEmpty)
                  Text(
                    'Quantities by unit (never mixed): ${report.activities.quantityByUnit.entries.map((e) => "${e.value.toStringAsFixed(1)} ${e.key}").join(" • ")}',
                  ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final e
                        in report.activities.timeOfDayDistribution.entries)
                      AppStatusBadge(
                        label: '${e.key}: ${e.value}',
                        tone: AppSemanticTone.neutral,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (show(AnalyticsModuleScope.learning)) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Learning Analytics (${report.learning.completedItemsCount}/${report.learning.totalItemsCount} items completed)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  'Study: ${report.learning.totalStudyMinutes}m (${report.learning.studySessionCount} sessions) • '
                  'Revision: ${report.learning.totalRevisionMinutes}m (${report.learning.revisionSessionCount} sessions) • '
                  'Path progress: ${report.learning.learningPathProgressPercent == null ? "N/A" : "${report.learning.learningPathProgressPercent!.toStringAsFixed(1)}%"}',
                ),
                Text(
                  'Assessments: ${report.learning.assessmentsPassedCount}/${report.learning.assessmentsCount} passed • '
                  'Avg score: ${report.learning.averageAssessmentScore == null ? "N/A" : "${report.learning.averageAssessmentScore!.toStringAsFixed(1)}%"} • '
                  'Verified mastery proof: ${report.learning.topicsWithEvidenceCount} item(s) • '
                  'Verified skills: ${report.learning.verifiedSkillsCount}',
                ),
                Text(
                  'SRS Flashcards: ${report.learning.srsDueCardsCount} due now • '
                  '${report.learning.srsKnownCardsCount} known • '
                  '${report.learning.srsMissedOrDifficultCount} missed/difficult • '
                  '${report.learning.srsTotalReviewsCount} reviews in range • '
                  'Achievements unlocked: ${report.learning.achievementsUnlockedCount}',
                ),
                Text(
                  'Topics needing review: ${report.learning.topicsNeedingReviewCount}'
                  '${report.learning.topicsNeedingReviewTitles.isEmpty ? "" : " (${report.learning.topicsNeedingReviewTitles.join(", ")})"}. '
                  'Time logged never marks mastery automatically.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (show(AnalyticsModuleScope.planning)) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Goals, Projects & Tasks (${report.planning.tasksCompletedInRange} completed in range)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  'Goals: ${report.planning.completedGoalsCount}/${report.planning.activeGoalsCount} completed '
                  '(Manual progress basis: ${report.planning.manualProgressGoalsCount}, Calculated basis: ${report.planning.calculatedProgressGoalsCount}, Qualitative: ${report.planning.qualitativeGoalsCount})',
                ),
                Text(
                  'Milestones: ${report.planning.milestonesCompleted}/${report.planning.milestonesTotal} • '
                  'Projects: ${report.planning.activeProjectsCount} active (${report.planning.completedProjectsCount} completed) • '
                  'Tasks open: ${report.planning.tasksOpenNowCount} (${report.planning.tasksOverdueNowCount} overdue, ${report.planning.tasksBlockedNowCount} blocked, ${report.planning.tasksRescheduledOrCorrectedCount} corrected)',
                ),
                Text(
                  'Effort: Planned (estimated) ${report.planning.plannedEffortMinutes}m vs Actual (recorded) ${report.planning.actualEffortMinutes}m. Linked tasks deduplicated across goals & projects.',
                ),
                if (report.planning.projectBreakdown.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  AppAccessibleChartPlaceholder(
                    title: 'Project Task Completion',
                    isSampleData: false,
                    rows: [
                      for (final p in report.planning.projectBreakdown.take(6))
                        (
                          label: p.title,
                          value: p.pct.roundToDouble(),
                          unit: '%',
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (show(AnalyticsModuleScope.focus)) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Focus & Routines (Reusing Phase 08 FocusRoutineAnalytics)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  'Verified Focus: ${report.focusRoutines.totalVerifiedActiveDuration.inMinutes}m '
                  '(${report.focusRoutines.completedSessionsCount} completed sessions) • '
                  'Break: ${report.focusRoutines.totalBreakDuration.inMinutes}m • '
                  'Uncertain gaps: ${report.focusRoutines.totalUncertainDuration.inMinutes}m • '
                  'Planned: ${report.focusRoutines.totalPlannedDuration.inMinutes}m',
                ),
                Text(
                  'Avg session: ${report.focusRoutines.averageCompletedDuration.inMinutes}m • '
                  'Median session: ${report.focusRoutines.medianCompletedDuration.inMinutes}m • '
                  'Routine runs: ${report.focusRoutines.completedRoutineRuns}/${report.focusRoutines.totalRoutineRuns} completed (${report.focusRoutines.totalRoutineStepsSkipped} skipped steps)',
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (show(AnalyticsModuleScope.notes)) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Notes & Daily Journal (${report.notesJournal.activeNotesCount} active notes)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  'Created in range: ${report.notesJournal.notesCreatedInRange} • '
                  'Updated in range: ${report.notesJournal.notesUpdatedInRange} • '
                  'Journal entries in range: ${report.notesJournal.journalEntriesInRange} across ${report.notesJournal.distinctJournalDaysInRange} day(s) • '
                  'Knowledge links: ${report.notesJournal.knowledgeConnectionsCount}',
                ),
                if (report.notesJournal.folderBreakdown.isNotEmpty)
                  Text(
                    'Folders: ${report.notesJournal.folderBreakdown.entries.map((e) => "${e.key} (${e.value})").join(" • ")}',
                  ),
                if (report.notesJournal.tagBreakdown.isNotEmpty)
                  Text(
                    'Tags: ${report.notesJournal.tagBreakdown.entries.map((e) => "#${e.key} (${e.value})").join(" • ")}',
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildMetricDefinitionsCard(
    BuildContext context,
    UnifiedAnalyticsReport report,
  ) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Metric Definitions & Transparency (${report.metricDefinitions.length})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              AppSecondaryButton(
                label: _showDefinitions
                    ? 'Hide Definitions'
                    : 'Show Definitions',
                onPressed: () =>
                    setState(() => _showDefinitions = !_showDefinitions),
              ),
            ],
          ),
          if (_showDefinitions) ...[
            const Divider(),
            for (final d in report.metricDefinitions)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text('${d.name} [${d.provenance.label}] — ${d.module}'),
                subtitle: Text(
                  '${d.definition}\nIncluded: ${d.includedRecords} • Excluded: ${d.excludedRecords} • Boundary: ${d.dateBoundaryRule}',
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _DailyTrendLinePainter extends CustomPainter {
  const _DailyTrendLinePainter({
    required this.points,
    required this.primaryColor,
    required this.secondaryColor,
    required this.gridColor,
  });

  final List<DailyAnalyticsTrendPoint> points;
  final Color primaryColor;
  final Color secondaryColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(0, size.height - 16),
      Offset(size.width, size.height - 16),
      gridPaint,
    );
    if (points.isEmpty) return;

    final maxFocus = points.fold<int>(1, (m, p) => math.max(m, p.focusMinutes));
    final maxOcc = points.fold<int>(
      1,
      (m, p) => math.max(m, p.completedOccurrences + p.tasksCompleted),
    );

    final focusPath = Path();
    final occPath = Path();
    final focusPaint = Paint()
      ..color = primaryColor
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    final occPaint = Paint()
      ..color = secondaryColor
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;

    for (var i = 0; i < points.length; i++) {
      final x = points.length == 1
          ? size.width / 2
          : (i / (points.length - 1)) * (size.width - 16) + 8;
      final yFocus =
          (size.height - 22) -
          (points[i].focusMinutes / maxFocus) * (size.height - 34);
      final yOcc =
          (size.height - 22) -
          ((points[i].completedOccurrences + points[i].tasksCompleted) /
                  maxOcc) *
              (size.height - 34);

      if (i == 0) {
        focusPath.moveTo(x, yFocus);
        occPath.moveTo(x, yOcc);
      } else {
        focusPath.lineTo(x, yFocus);
        occPath.lineTo(x, yOcc);
      }
      canvas.drawCircle(Offset(x, yFocus), 3.5, Paint()..color = primaryColor);
      canvas.drawRect(
        Rect.fromCenter(center: Offset(x, yOcc), width: 7, height: 7),
        Paint()..color = secondaryColor,
      );
    }

    canvas.drawPath(focusPath, focusPaint);
    // Render secondary series dashed so shape/stroke never rely on color alone.
    for (final metric in occPath.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + 6, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), occPaint);
        distance += 10;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DailyTrendLinePainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.primaryColor != primaryColor ||
      oldDelegate.secondaryColor != secondaryColor ||
      oldDelegate.gridColor != gridColor;
}

class _ChartLegendItem extends StatelessWidget {
  const _ChartLegendItem({
    required this.color,
    required this.icon,
    required this.label,
  });

  final Color color;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(color: Theme.of(context).colorScheme.outline),
          ),
        ),
        const SizedBox(width: 4),
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(label, style: Theme.of(context).textTheme.bodySmall),
        ),
      ],
    );
  }
}

class _DonutBreakdownPainter extends CustomPainter {
  const _DonutBreakdownPainter({required this.values, required this.colors});

  final List<double> values;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final total = values.fold<double>(0, (a, b) => a + b);
    if (total <= 0) return;
    final rect = Offset.zero & size;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 18;
    final activeSlices = values.where((v) => v > 0).length;
    final gapAngle = activeSlices > 1 ? 0.04 : 0.0;
    var startAngle = -math.pi / 2;
    for (var i = 0; i < values.length; i++) {
      final rawSweep = (values[i] / total) * (math.pi * 2);
      if (rawSweep <= 0) continue;
      final drawSweep = math.max(0.02, rawSweep - gapAngle);
      stroke.color = colors[i % colors.length];
      canvas.drawArc(rect.deflate(12), startAngle, drawSweep, false, stroke);
      startAngle += rawSweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutBreakdownPainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.colors != colors;
}
