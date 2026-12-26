import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/app/states/universal_state_widgets.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/calendar_reminder.dart';
import 'package:activity_learning_tracker/features/calendar/calendar_controller.dart';
import 'package:activity_learning_tracker/features/calendar/calendar_dialogs.dart';
import 'package:activity_learning_tracker/features/planning/planning_dialogs.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Unified Phase 07 Calendar workspace projecting standalone events, activities,
/// learning sessions, goals, milestones, projects, tasks, and focus sessions
/// without duplicating source database rows.
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  final _searchCtrl = TextEditingController();
  final _rangeStartCtrl = TextEditingController();
  final _rangeEndCtrl = TextEditingController();
  bool _showCustomRange = false;
  String? _rangeError;

  @override
  void dispose() {
    _searchCtrl.dispose();
    _rangeStartCtrl.dispose();
    _rangeEndCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final storage = ref.watch(storageBootstrapProvider);
    final density = ref.watch(themeSettingsProvider).density;
    final state = ref.watch(calendarControllerProvider);
    final notifier = ref.read(calendarControllerProvider.notifier);
    final pad = AppSpacing.scaled(AppSpacing.md, density);

    if (storage.phase != StorageInitPhase.ready || storage.database == null) {
      return AppEmptyStateView(
        title: 'Local database not connected',
        description: 'Calendar & Reminders require local storage to project schedules and manage reminder recovery.',
        icon: Icons.calendar_month_outlined,
        actionLabel: 'Retry Storage',
        onAction: () =>
            ref.read(storageBootstrapProvider.notifier).initialize(),
      );
    }

    final window = state.activeDateWindow;
    final filtered = state.filteredItems;
    final rec = state.reconciliation;

    return ListView(
      padding: EdgeInsets.all(pad),
      children: [
        AppSectionHeader(
          title: 'Calendar & Unified Schedule',
          subtitle:
              'TZ: ${state.preferences.preferredTimezone} • '
              'Week starts ${_weekdayFullName(state.preferences.weekStartWeekday)} • '
              'Today: ${rec?.eventsTodayCount ?? 0} item(s)'
              '${(rec?.overlappingTodayCount ?? 0) > 0 ? ' • ${rec!.overlappingTodayCount} overlap(s)' : ''}',
          trailing: Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              AppPrimaryButton(
                label: 'New Event',
                icon: Icons.add_circle_outline,
                onPressed: () => showCalendarEventDialog(
                  context: context,
                  defaultDate: state.focusDate,
                ),
              ),
              AppSecondaryButton(
                label: 'Quick Task',
                icon: Icons.add_task_outlined,
                onPressed: () => showTaskDialog(context: context),
              ),
              AppSecondaryButton(
                label: 'ICS Import / Export',
                icon: Icons.import_export_outlined,
                onPressed: () => showIcsImportExportDialog(context: context),
              ),
              AppSecondaryButton(
                label: 'Preferences',
                icon: Icons.tune_outlined,
                onPressed: () =>
                    showCalendarPreferencesDialog(context: context),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (state.preferences.permissionStatus !=
            ReminderPermissionStatus.granted) ...[
          AppAdvisoryBanner(
            title: 'In-App Fallback Notification Mode',
            message:
                'Native OS notification permission is ${state.preferences.permissionStatus.name}. '
                'Reminders remain locally persisted and appear inside Calendar and Notifications without claiming background OS delivery.',
            tone: AppSemanticTone.info,
            icon: Icons.notifications_active_outlined,
            actionLabel: 'Request OS Permission',
            onAction: () => notifier.requestNotificationPermission(),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (state.lastInfoBanner != null) ...[
          AppAdvisoryBanner(
            title: 'Reminder Policy Notice',
            message: state.lastInfoBanner!,
            tone: AppSemanticTone.success,
            icon: Icons.check_circle_outline,
            liveRegion: true,
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (state.errorMessage != null) ...[
          AppAdvisoryBanner(
            title: 'Calendar Error',
            message: state.errorMessage!,
            tone: AppSemanticTone.error,
            icon: Icons.error_outline,
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        _buildViewAndNavigationCard(context, state, notifier, window),
        const SizedBox(height: AppSpacing.sm),
        _buildFilterCard(context, state, notifier),
        const SizedBox(height: AppSpacing.md),
        if (state.isLoading && state.projectedItems.isEmpty)
          const AppLoadingView(message: 'Projecting calendar schedule...')
        else
          _buildActiveView(context, state, notifier, filtered, window),
      ],
    );
  }

  Widget _buildViewAndNavigationCard(
    BuildContext context,
    CalendarState state,
    CalendarController notifier,
    ({LocalDate start, LocalDate end}) window,
  ) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final mode in CalendarViewMode.values)
                ChoiceChip(
                  label: Text(mode.label),
                  selected:
                      state.viewMode == mode && state.customRangeStart == null,
                  onSelected: (_) => notifier.setViewMode(mode),
                ),
              ChoiceChip(
                label: const Text('Custom Range'),
                selected: _showCustomRange || state.customRangeStart != null,
                onSelected: (v) => setState(() => _showCustomRange = v),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppSecondaryButton(
                label: 'Prev',
                icon: Icons.navigate_before,
                onPressed: () => notifier.navigatePeriod(-1),
              ),
              AppSecondaryButton(
                label: 'Today',
                icon: Icons.today_outlined,
                onPressed: notifier.jumpToToday,
              ),
              AppSecondaryButton(
                label: 'Next',
                icon: Icons.navigate_next,
                onPressed: () => notifier.navigatePeriod(1),
              ),
              AppSecondaryButton(
                label: 'Evaluate Reminders',
                icon: Icons.notifications_none_outlined,
                onPressed: () => notifier.evaluateRemindersNow(),
              ),
              const SizedBox(width: AppSpacing.xs),
              Text(
                'Focus: ${state.focusDate.toIsoDate()} • '
                'Window: ${window.start.toIsoDate()} to ${window.end.toIsoDate()}',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ],
          ),
          if (_showCustomRange) ...[
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 170,
                  child: AppTextInput(
                    label: 'Range Start (YYYY-MM-DD)',
                    controller: _rangeStartCtrl,
                    hintText: window.start.toIsoDate(),
                  ),
                ),
                SizedBox(
                  width: 170,
                  child: AppTextInput(
                    label: 'Range End (YYYY-MM-DD)',
                    controller: _rangeEndCtrl,
                    hintText: window.end.toIsoDate(),
                  ),
                ),
                AppPrimaryButton(
                  label: 'Apply Range',
                  onPressed: () async {
                    try {
                      final s = LocalDate.parse(
                        _rangeStartCtrl.text.trim().isEmpty
                            ? window.start.toIsoDate()
                            : _rangeStartCtrl.text.trim(),
                      );
                      final e = LocalDate.parse(
                        _rangeEndCtrl.text.trim().isEmpty
                            ? window.end.toIsoDate()
                            : _rangeEndCtrl.text.trim(),
                      );
                      if (e.compareTo(s) < 0) {
                        setState(() {
                          _rangeError = 'End date cannot precede start date.';
                        });
                        return;
                      }
                      setState(() => _rangeError = null);
                      await notifier.setCustomRange(s, e);
                    } catch (_) {
                      setState(() {
                        _rangeError = 'Enter valid YYYY-MM-DD dates.';
                      });
                    }
                  },
                ),
                AppSecondaryButton(
                  label: 'Reset Window',
                  onPressed: () async {
                    setState(() {
                      _rangeError = null;
                      _showCustomRange = false;
                    });
                    await notifier.setCustomRange(null, null);
                  },
                ),
              ],
            ),
            if (_rangeError != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Semantics(
                container: true,
                liveRegion: true,
                child: Text(
                  _rangeError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildFilterCard(
    BuildContext context,
    CalendarState state,
    CalendarController notifier,
  ) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 240,
                child: AppTextInput(
                  label: 'Search calendar items',
                  controller: _searchCtrl,
                  onChanged: notifier.setSearchQuery,
                ),
              ),
              SizedBox(
                width: 170,
                child: DropdownButtonFormField<CalendarStatusFilter>(
                  isExpanded: true,
                  initialValue: state.statusFilter,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: [
                    for (final s in CalendarStatusFilter.values)
                      DropdownMenuItem(value: s, child: Text(s.label)),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      notifier.setStatusFilter(v);
                    }
                  },
                ),
              ),
              SizedBox(
                width: 190,
                child: DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: state.selectedCategoryId,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('All categories'),
                    ),
                    for (final c in state.categories)
                      DropdownMenuItem<String?>(
                        value: c.id,
                        child: Text(c.name),
                      ),
                  ],
                  onChanged: notifier.setCategoryFilter,
                ),
              ),
              if (state.selectedModules.isNotEmpty)
                AppSecondaryButton(
                  label: 'All Modules',
                  onPressed: notifier.clearModuleFilters,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final mod in CalendarSourceModule.values)
                FilterChip(
                  label: Text(_moduleLabel(mod)),
                  selected: state.selectedModules.contains(mod),
                  onSelected: (_) => notifier.toggleModuleFilter(mod),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActiveView(
    BuildContext context,
    CalendarState state,
    CalendarController notifier,
    List<CalendarProjectedItem> items,
    ({LocalDate start, LocalDate end}) window,
  ) {
    if (state.customRangeStart != null && state.customRangeEnd != null) {
      return _buildAgendaList(context, state, notifier, items);
    }
    switch (state.viewMode) {
      case CalendarViewMode.agenda:
        return _buildAgendaList(context, state, notifier, items);
      case CalendarViewMode.day:
        return _buildDayView(context, state, notifier, items);
      case CalendarViewMode.week:
        return _buildWeekView(context, state, notifier, items, window.start);
      case CalendarViewMode.month:
        return _buildMonthView(context, state, notifier, items);
      case CalendarViewMode.year:
        return _buildYearView(context, state, notifier, items);
    }
  }

  Widget _buildAgendaList(
    BuildContext context,
    CalendarState state,
    CalendarController notifier,
    List<CalendarProjectedItem> items,
  ) {
    if (items.isEmpty) {
      return AppEmptyStateView(
        title: 'No scheduled items in this window',
        description: 'Adjust module filters or create a standalone event, activity, learning session, or task.',
        icon: Icons.event_available_outlined,
        actionLabel: 'New Event',
        onAction: () => showCalendarEventDialog(
          context: context,
          defaultDate: state.focusDate,
        ),
      );
    }

    final grouped = <LocalDate, List<CalendarProjectedItem>>{};
    for (final item in items) {
      grouped.putIfAbsent(item.localDate, () => []).add(item);
    }
    final sortedDays = grouped.keys.toList()..sort((a, b) => a.compareTo(b));
    final now = DateTime.now();
    final today = LocalDate(now.year, now.month, now.day);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final day in sortedDays) ...[
          Padding(
            padding: const EdgeInsets.only(
              top: AppSpacing.sm,
              bottom: AppSpacing.xs,
            ),
            child: Semantics(
              header: true,
              child: Row(
                children: [
                  Text(
                    '${_weekdayShortName(day.weekday)}, ${day.toIsoDate()}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (day == today) ...[
                    const SizedBox(width: AppSpacing.xs),
                    const AppStatusBadge(
                      label: 'Today',
                      tone: AppSemanticTone.info,
                      icon: Icons.today_outlined,
                    ),
                  ],
                ],
              ),
            ),
          ),
          for (final item in grouped[day]!) ...[
            _CalendarItemCard(
              item: item,
              rawEvents: state.rawEvents,
              onOpenOriginal:
                  item.sourceModule == CalendarSourceModule.standalone
                  ? null
                  : () => context.go(item.routePath),
              onEdit: () => _handleEditItem(context, state, item),
              onCompleteStandalone:
                  item.sourceModule == CalendarSourceModule.standalone &&
                      !item.isCompleted
                  ? () => _handleCompleteStandalone(notifier, state, item)
                  : null,
              onSkipOccurrence:
                  item.recurrenceRuleId != null &&
                      item.originalRecurrenceDate != null
                  ? () => notifier.overrideSingleOccurrence(
                      ruleId: item.recurrenceRuleId!,
                      originalDate: item.originalRecurrenceDate!,
                      cancelled: true,
                    )
                  : null,
              onRemind: () => _handleCreateReminderForItem(context, item),
              onDeleteStandalone:
                  item.sourceModule == CalendarSourceModule.standalone
                  ? () => _handleDeleteStandalone(context, notifier, item)
                  : null,
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
        ],
      ],
    );
  }

  Widget _buildDayView(
    BuildContext context,
    CalendarState state,
    CalendarController notifier,
    List<CalendarProjectedItem> items,
  ) {
    final dayItems = items
        .where(
          (i) =>
              state.focusDate.compareTo(i.localDate) >= 0 &&
              state.focusDate.compareTo(i.endLocalDate) <= 0,
        )
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppCard(
          child: Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(
                'Day Schedule — ${_weekdayFullName(state.focusDate.weekday)}, ${state.focusDate.toIsoDate()}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              AppSecondaryButton(
                label: 'New Event on Day',
                icon: Icons.event_note_outlined,
                onPressed: () => showCalendarEventDialog(
                  context: context,
                  defaultDate: state.focusDate,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (dayItems.isEmpty)
          AppEmptyStateView(
            title: 'Nothing scheduled on ${state.focusDate.toIsoDate()}',
            description:
                'Add a standalone event or schedule from other modules.',
            icon: Icons.calendar_today_outlined,
            actionLabel: 'New Event on Day',
            onAction: () => showCalendarEventDialog(
              context: context,
              defaultDate: state.focusDate,
            ),
          )
        else
          for (final item in dayItems) ...[
            _CalendarItemCard(
              item: item,
              rawEvents: state.rawEvents,
              onOpenOriginal:
                  item.sourceModule == CalendarSourceModule.standalone
                  ? null
                  : () => context.go(item.routePath),
              onEdit: () => _handleEditItem(context, state, item),
              onCompleteStandalone:
                  item.sourceModule == CalendarSourceModule.standalone &&
                      !item.isCompleted
                  ? () => _handleCompleteStandalone(notifier, state, item)
                  : null,
              onSkipOccurrence:
                  item.recurrenceRuleId != null &&
                      item.originalRecurrenceDate != null
                  ? () => notifier.overrideSingleOccurrence(
                      ruleId: item.recurrenceRuleId!,
                      originalDate: item.originalRecurrenceDate!,
                      cancelled: true,
                    )
                  : null,
              onRemind: () => _handleCreateReminderForItem(context, item),
              onDeleteStandalone:
                  item.sourceModule == CalendarSourceModule.standalone
                  ? () => _handleDeleteStandalone(context, notifier, item)
                  : null,
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
      ],
    );
  }

  Widget _buildWeekView(
    BuildContext context,
    CalendarState state,
    CalendarController notifier,
    List<CalendarProjectedItem> items,
    LocalDate weekStart,
  ) {
    final days = [for (var i = 0; i < 7; i++) weekStart.addDays(i)];
    final isWide = MediaQuery.sizeOf(context).width >= 880;

    if (isWide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final day in days)
                  SizedBox(
                    width: 190,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: _WeekDayColumnCard(
                        day: day,
                        isFocused: day == state.focusDate,
                        items: items.where((e) => e.localDate == day).toList(),
                        onSelectDay: () => notifier.selectDate(day),
                        onOpenDay: () async {
                          await notifier.selectDate(day);
                          await notifier.setViewMode(CalendarViewMode.day);
                        },
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          _buildDayView(context, state, notifier, items),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final day in days) ...[
          _WeekDayColumnCard(
            day: day,
            isFocused: day == state.focusDate,
            items: items.where((e) => e.localDate == day).toList(),
            onSelectDay: () => notifier.selectDate(day),
            onOpenDay: () async {
              await notifier.selectDate(day);
              await notifier.setViewMode(CalendarViewMode.day);
            },
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
      ],
    );
  }

  Widget _buildMonthView(
    BuildContext context,
    CalendarState state,
    CalendarController notifier,
    List<CalendarProjectedItem> items,
  ) {
    final first = LocalDate(state.focusDate.year, state.focusDate.month, 1);
    final totalDays = daysInCalendarMonth(
      state.focusDate.year,
      state.focusDate.month,
    );
    final weekStart = state.preferences.weekStartWeekday;
    final leadingBlanks = (first.weekday - weekStart + 7) % 7;
    final orderedWeekdays = [
      for (var i = 0; i < 7; i++) ((weekStart - 1 + i) % 7) + 1,
    ];
    final totalCells = leadingBlanks + totalDays;
    final rowCount = (totalCells / 7).ceil();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  for (final wd in orderedWeekdays)
                    Expanded(
                      child: Center(
                        child: Text(
                          _weekdayShortName(wd),
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              LayoutBuilder(
                builder: (context, gridConstraints) {
                  const minGridWidth = 7 * 48.0;
                  final effectiveWidth = gridConstraints.maxWidth < minGridWidth
                      ? minGridWidth
                      : gridConstraints.maxWidth;
                  final gridWidget = SizedBox(
                    width: effectiveWidth,
                    child: Column(
                      children: [
                        for (var r = 0; r < rowCount; r++)
                          Row(
                            children: [
                              for (var c = 0; c < 7; c++)
                                Expanded(
                                  child: Builder(
                                    builder: (context) {
                                      final cellIdx = r * 7 + c;
                                      final dayNum =
                                          cellIdx - leadingBlanks + 1;
                                      if (dayNum < 1 || dayNum > totalDays) {
                                        return const SizedBox(height: 56);
                                      }
                                      final date = LocalDate(
                                        state.focusDate.year,
                                        state.focusDate.month,
                                        dayNum,
                                      );
                                      final count = items
                                          .where((i) => i.localDate == date)
                                          .length;
                                      final selected = date == state.focusDate;
                                      return _MonthGridDayCell(
                                        date: date,
                                        dayNum: dayNum,
                                        count: count,
                                        selected: selected,
                                        onTap: () => notifier.selectDate(date),
                                        onDropItem: (item) {
                                          if (item.sourceModule ==
                                                  CalendarSourceModule
                                                      .standalone &&
                                              item.recurrenceRuleId == null) {
                                            notifier
                                                .rescheduleStandaloneEventToDate(
                                                  item.sourceId,
                                                  date,
                                                );
                                          }
                                        },
                                      );
                                    },
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                  );
                  if (gridConstraints.maxWidth < minGridWidth) {
                    return SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: gridWidget,
                    );
                  }
                  return gridWidget;
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        _buildDayView(context, state, notifier, items),
      ],
    );
  }

  Widget _buildYearView(
    BuildContext context,
    CalendarState state,
    CalendarController notifier,
    List<CalendarProjectedItem> items,
  ) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        for (var month = 1; month <= 12; month++)
          Builder(
            builder: (context) {
              final count = items
                  .where((i) => i.localDate.month == month)
                  .length;
              final overdue = items
                  .where((i) => i.localDate.month == month && i.isOverdue)
                  .length;
              final monthName = _monthShortName(month);
              return SizedBox(
                width: 220,
                child: AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$monthName ${state.focusDate.year}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text('$count scheduled / due item(s)'),
                      if (overdue > 0)
                        Text(
                          '$overdue overdue',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      const SizedBox(height: AppSpacing.xs),
                      AppSecondaryButton(
                        label: 'Open $monthName',
                        onPressed: () async {
                          await notifier.selectDate(
                            LocalDate(state.focusDate.year, month, 1),
                          );
                          await notifier.setViewMode(CalendarViewMode.month);
                        },
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Future<void> _handleEditItem(
    BuildContext context,
    CalendarState state,
    CalendarProjectedItem item,
  ) async {
    CalendarEventEntry? raw;
    if (item.sourceModule == CalendarSourceModule.standalone) {
      raw = state.rawEvents.where((e) => e.id == item.sourceId).firstOrNull;
    }
    if (item.recurrenceRuleId != null) {
      await showRecurringEditScopeDialog(
        context: context,
        item: item,
        rawEvent: raw,
      );
      return;
    }
    if (raw != null) {
      await showCalendarEventDialog(context: context, existing: raw);
    } else {
      if (!context.mounted) {
        return;
      }
      context.go(item.routePath);
    }
  }

  Future<void> _handleCompleteStandalone(
    CalendarController notifier,
    CalendarState state,
    CalendarProjectedItem item,
  ) async {
    final raw = state.rawEvents.where((e) => e.id == item.sourceId).firstOrNull;
    if (raw != null) {
      await notifier.completeStandaloneEvent(raw);
    }
  }

  Future<void> _handleDeleteStandalone(
    BuildContext context,
    CalendarController notifier,
    CalendarProjectedItem item,
  ) async {
    final confirmed = await showAppConfirmDialog(
      context: context,
      title: 'Delete Calendar Event?',
      message:
          'This moves "${item.title}" to deleted state and cancels pending reminders for it.',
      confirmLabel: 'Delete',
    );
    if (confirmed) {
      await notifier.deleteStandaloneEvent(item.sourceId);
    }
  }

  Future<void> _handleCreateReminderForItem(
    BuildContext context,
    CalendarProjectedItem item,
  ) {
    return showQuickReminderDialog(
      context: context,
      presetTitle: item.title,
      presetTargetUtc: item.startUtc,
      presetCategory: switch (item.sourceModule) {
        CalendarSourceModule.activity => ReminderCategory.activity,
        CalendarSourceModule.learning => ReminderCategory.studySession,
        CalendarSourceModule.milestone => ReminderCategory.milestone,
        CalendarSourceModule.task ||
        CalendarSourceModule.project => ReminderCategory.deadline,
        _ => ReminderCategory.general,
      },
      calendarEventId: item.sourceModule == CalendarSourceModule.standalone
          ? item.sourceId
          : null,
      activityId: item.sourceModule == CalendarSourceModule.activity
          ? item.sourceId
          : null,
      learningItemId: item.sourceModule == CalendarSourceModule.learning
          ? item.sourceId
          : null,
      goalId: item.sourceModule == CalendarSourceModule.goal
          ? item.sourceId
          : null,
      milestoneId: item.sourceModule == CalendarSourceModule.milestone
          ? item.sourceId
          : null,
      projectId: item.sourceModule == CalendarSourceModule.project
          ? item.sourceId
          : null,
      taskId: item.sourceModule == CalendarSourceModule.task
          ? item.sourceId
          : null,
    );
  }
}

class _MonthGridDayCell extends StatefulWidget {
  const _MonthGridDayCell({
    required this.date,
    required this.dayNum,
    required this.count,
    required this.selected,
    required this.onTap,
    this.onDropItem,
  });

  final LocalDate date;
  final int dayNum;
  final int count;
  final bool selected;
  final VoidCallback onTap;
  final ValueChanged<CalendarProjectedItem>? onDropItem;

  @override
  State<_MonthGridDayCell> createState() => _MonthGridDayCellState();
}

class _MonthGridDayCellState extends State<_MonthGridDayCell> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DragTarget<CalendarProjectedItem>(
      onWillAcceptWithDetails: (d) =>
          widget.onDropItem != null &&
          d.data.sourceModule == CalendarSourceModule.standalone &&
          d.data.recurrenceRuleId == null,
      onAcceptWithDetails: (d) => widget.onDropItem?.call(d.data),
      builder: (context, candidateData, _) => MergeSemantics(
        child: Semantics(
          button: true,
          selected: widget.selected,
          label: 'Select ${widget.date.toIsoDate()}, ${widget.count} item(s)',
          child: InkWell(
            onTap: widget.onTap,
            onFocusChange: (f) => setState(() => _focused = f),
            borderRadius: AppRadii.cardRadius,
            child: ExcludeSemantics(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56, minWidth: 44),
                child: Container(
                  margin: const EdgeInsets.all(2),
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    borderRadius: AppRadii.cardRadius,
                    color: candidateData.isNotEmpty
                        ? scheme.secondaryContainer
                        : (widget.selected ? scheme.primaryContainer : null),
                    border: Border.all(
                      width: (_focused || candidateData.isNotEmpty) ? 2.5 : 1,
                      color:
                          _focused ||
                              widget.selected ||
                              candidateData.isNotEmpty
                          ? scheme.primary
                          : scheme.outlineVariant,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${widget.dayNum}',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      if (widget.count > 0)
                        Text(
                          '${widget.count} item${widget.count == 1 ? '' : 's'}',
                          style: Theme.of(context).textTheme.labelSmall,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WeekDayColumnCard extends StatelessWidget {
  const _WeekDayColumnCard({
    required this.day,
    required this.isFocused,
    required this.items,
    required this.onSelectDay,
    required this.onOpenDay,
  });

  final LocalDate day;
  final bool isFocused;
  final List<CalendarProjectedItem> items;
  final VoidCallback onSelectDay;
  final VoidCallback onOpenDay;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${_weekdayShortName(day.weekday)} ${day.day}',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: isFocused ? FontWeight.w700 : null,
                  ),
                ),
              ),
              AppStatusBadge(
                label: items.any((i) => i.isOverdue)
                    ? '${items.length} overdue'
                    : '${items.length}',
                tone: items.any((i) => i.isOverdue)
                    ? AppSemanticTone.error
                    : (isFocused
                          ? AppSemanticTone.info
                          : AppSemanticTone.neutral),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          for (final item in items.take(3))
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '• ${item.title} (${_semanticsLabel(item.timeSemantics)})',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          if (items.length > 3)
            Text(
              '+${items.length - 3} more',
              style: Theme.of(context).textTheme.labelSmall,
            ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              AppSecondaryButton(label: 'Select', onPressed: onSelectDay),
              AppSecondaryButton(label: 'Day View', onPressed: onOpenDay),
            ],
          ),
        ],
      ),
    );
  }
}

class _CalendarItemCard extends StatelessWidget {
  const _CalendarItemCard({
    required this.item,
    required this.rawEvents,
    required this.onEdit,
    required this.onRemind,
    this.onOpenOriginal,
    this.onCompleteStandalone,
    this.onSkipOccurrence,
    this.onDeleteStandalone,
  });

  final CalendarProjectedItem item;
  final List<CalendarEventEntry> rawEvents;
  final VoidCallback? onOpenOriginal;
  final VoidCallback onEdit;
  final VoidCallback? onCompleteStandalone;
  final VoidCallback? onSkipOccurrence;
  final VoidCallback onRemind;
  final VoidCallback? onDeleteStandalone;

  @override
  Widget build(BuildContext context) {
    final timeStr = item.isAllDay
        ? 'All Day'
        : '${item.startWallTime?.toIsoTime() ?? '--:--'}'
              '${item.endWallTime != null ? '–${item.endWallTime!.toIsoTime()}' : ''}';

    final cardWidget = AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(item.title, style: Theme.of(context).textTheme.titleMedium),
              AppStatusBadge(
                label: _moduleLabel(item.sourceModule),
                tone: AppSemanticTone.neutral,
                icon: _moduleIcon(item.sourceModule),
              ),
              AppStatusBadge(
                label: _semanticsLabel(item.timeSemantics),
                tone: _semanticsTone(item.timeSemantics),
                icon: _semanticsIcon(item.timeSemantics),
              ),
              if (item.isCompleted)
                const AppStatusBadge(
                  label: 'Completed',
                  tone: AppSemanticTone.success,
                  icon: Icons.check_circle_outline,
                ),
              if (item.isOverdue)
                const AppStatusBadge(
                  label: 'Overdue',
                  tone: AppSemanticTone.error,
                  icon: Icons.warning_amber_rounded,
                ),
              if (item.isOverlapping)
                const AppStatusBadge(
                  label: 'Overlap',
                  tone: AppSemanticTone.warning,
                  icon: Icons.layers_outlined,
                ),
              if (item.dstAdjustment != DstAdjustment.none)
                AppStatusBadge(
                  label:
                      item.dstAdjustment ==
                          DstAdjustment.skippedGapShiftedForward
                      ? 'DST Gap Adjusted'
                      : 'DST Fold (1st Offset)',
                  tone: AppSemanticTone.info,
                  icon: Icons.schedule_outlined,
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '$timeStr (${item.ianaTimezone}) • ${item.statusLabel} • ${item.subtitle}',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              if (onOpenOriginal != null)
                AppSecondaryButton(
                  label: 'Open Original',
                  icon: Icons.open_in_new_outlined,
                  onPressed: onOpenOriginal,
                ),
              AppSecondaryButton(
                label: item.recurrenceRuleId != null
                    ? 'Edit / Reschedule'
                    : (item.sourceModule == CalendarSourceModule.standalone
                          ? 'Edit'
                          : 'View in Module'),
                semanticLabel: item.recurrenceRuleId != null
                    ? 'Edit or reschedule ${item.title}'
                    : (item.sourceModule == CalendarSourceModule.standalone
                          ? 'Edit ${item.title}'
                          : 'View ${item.title} in module'),
                icon: Icons.edit_calendar_outlined,
                onPressed: onEdit,
              ),
              AppSecondaryButton(
                label: 'Remind',
                semanticLabel: 'Add reminder for ${item.title}',
                icon: Icons.alarm_add_outlined,
                onPressed: onRemind,
              ),
              if (onCompleteStandalone != null)
                AppPrimaryButton(
                  label: 'Complete',
                  semanticLabel: 'Complete ${item.title}',
                  icon: Icons.check,
                  onPressed: onCompleteStandalone,
                ),
              if (onSkipOccurrence != null)
                AppSecondaryButton(
                  label: 'Skip Occurrence',
                  semanticLabel: 'Skip occurrence for ${item.title}',
                  icon: Icons.skip_next_outlined,
                  onPressed: onSkipOccurrence,
                ),
              if (onDeleteStandalone != null)
                AppSecondaryButton(
                  label: 'Delete',
                  semanticLabel: 'Delete ${item.title}',
                  icon: Icons.delete_outline,
                  onPressed: onDeleteStandalone,
                ),
            ],
          ),
        ],
      ),
    );

    if (item.sourceModule == CalendarSourceModule.standalone &&
        item.recurrenceRuleId == null) {
      return Draggable<CalendarProjectedItem>(
        data: item,
        feedback: Material(
          elevation: 6,
          borderRadius: AppRadii.cardRadius,
          child: SizedBox(
            width: 260,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Text(
                item.title,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
          ),
        ),
        child: cardWidget,
      );
    }
    return cardWidget;
  }
}

String _moduleLabel(CalendarSourceModule mod) => switch (mod) {
  CalendarSourceModule.standalone => 'Standalone',
  CalendarSourceModule.activity => 'Activity',
  CalendarSourceModule.learning => 'Learning',
  CalendarSourceModule.goal => 'Goal',
  CalendarSourceModule.milestone => 'Milestone',
  CalendarSourceModule.project => 'Project',
  CalendarSourceModule.task => 'Task',
  CalendarSourceModule.focus => 'Focus',
  CalendarSourceModule.routine => 'Routine',
  CalendarSourceModule.note => 'Notes & Journal',
};

IconData _moduleIcon(CalendarSourceModule mod) => switch (mod) {
  CalendarSourceModule.standalone => Icons.event_outlined,
  CalendarSourceModule.activity => Icons.check_circle_outline,
  CalendarSourceModule.learning => Icons.menu_book_outlined,
  CalendarSourceModule.goal => Icons.flag_outlined,
  CalendarSourceModule.milestone => Icons.tour_outlined,
  CalendarSourceModule.project => Icons.folder_outlined,
  CalendarSourceModule.task => Icons.task_alt_outlined,
  CalendarSourceModule.focus => Icons.timer_outlined,
  CalendarSourceModule.routine => Icons.playlist_play_outlined,
  CalendarSourceModule.note => Icons.note_alt_outlined,
};

String _semanticsLabel(CalendarTimeSemantics s) => switch (s) {
  CalendarTimeSemantics.scheduled => 'Scheduled',
  CalendarTimeSemantics.dueDate => 'Due Date',
  CalendarTimeSemantics.deadline => 'Deadline',
  CalendarTimeSemantics.actualCompletion => 'Actual Completion',
  CalendarTimeSemantics.reminder => 'Reminder',
};

AppSemanticTone _semanticsTone(CalendarTimeSemantics s) => switch (s) {
  CalendarTimeSemantics.scheduled => AppSemanticTone.info,
  CalendarTimeSemantics.dueDate => AppSemanticTone.warning,
  CalendarTimeSemantics.deadline => AppSemanticTone.error,
  CalendarTimeSemantics.actualCompletion => AppSemanticTone.success,
  CalendarTimeSemantics.reminder => AppSemanticTone.neutral,
};

IconData _semanticsIcon(CalendarTimeSemantics s) => switch (s) {
  CalendarTimeSemantics.scheduled => Icons.schedule_outlined,
  CalendarTimeSemantics.dueDate => Icons.event_busy_outlined,
  CalendarTimeSemantics.deadline => Icons.priority_high_outlined,
  CalendarTimeSemantics.actualCompletion => Icons.done_all_outlined,
  CalendarTimeSemantics.reminder => Icons.notifications_outlined,
};

String _weekdayShortName(int wd) => switch (wd) {
  1 => 'Mon',
  2 => 'Tue',
  3 => 'Wed',
  4 => 'Thu',
  5 => 'Fri',
  6 => 'Sat',
  _ => 'Sun',
};

String _weekdayFullName(int wd) => switch (wd) {
  1 => 'Monday',
  2 => 'Tuesday',
  3 => 'Wednesday',
  4 => 'Thursday',
  5 => 'Friday',
  6 => 'Saturday',
  _ => 'Sunday',
};

String _monthShortName(int month) => switch (month) {
  1 => 'Jan',
  2 => 'Feb',
  3 => 'Mar',
  4 => 'Apr',
  5 => 'May',
  6 => 'Jun',
  7 => 'Jul',
  8 => 'Aug',
  9 => 'Sep',
  10 => 'Oct',
  11 => 'Nov',
  _ => 'Dec',
};
