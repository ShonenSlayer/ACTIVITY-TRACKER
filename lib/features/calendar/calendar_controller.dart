import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/states/universal_state_widgets.dart';
import 'package:activity_learning_tracker/application/services/calendar_reminder_service.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/security/sensitive_data_redactor.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/calendar_reminder.dart';
import 'package:activity_learning_tracker/domain/entities/goal.dart';
import 'package:activity_learning_tracker/domain/entities/learning.dart';
import 'package:activity_learning_tracker/domain/entities/project_task.dart';
import 'package:activity_learning_tracker/domain/entities/taxonomy.dart';
import 'package:activity_learning_tracker/domain/services/ics_codec.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_activity_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_calendar_reminder_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_goal_project_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_learning_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum CalendarViewMode {
  agenda('Agenda'),
  day('Day'),
  week('Week'),
  month('Month'),
  year('Year');

  const CalendarViewMode(this.label);
  final String label;
}

enum CalendarStatusFilter {
  all('All'),
  open('Open'),
  completed('Completed'),
  overdue('Overdue');

  const CalendarStatusFilter(this.label);
  final String label;
}

final class CalendarState {
  CalendarState({
    required this.focusDate,
    required this.preferences,
    this.isLoading = false,
    this.viewMode = CalendarViewMode.agenda,
    this.customRangeStart,
    this.customRangeEnd,
    this.projectedItems = const [],
    this.rawEvents = const [],
    this.reminders = const [],
    this.reminderHistory = const [],
    this.categories = const [],
    this.activities = const [],
    this.learningItems = const [],
    this.goals = const [],
    this.projects = const [],
    this.tasks = const [],
    this.reconciliation,
    this.selectedModules = const {},
    this.statusFilter = CalendarStatusFilter.all,
    this.selectedCategoryId,
    this.searchQuery = '',
    this.lastInfoBanner,
    this.errorMessage,
  });

  final bool isLoading;
  final CalendarViewMode viewMode;
  final LocalDate focusDate;
  final LocalDate? customRangeStart;
  final LocalDate? customRangeEnd;
  final List<CalendarProjectedItem> projectedItems;
  final List<CalendarEventEntry> rawEvents;
  final List<ReminderRecord> reminders;
  final List<ReminderHistoryRecord> reminderHistory;
  final ReminderPreferenceConfig preferences;
  final List<Category> categories;
  final List<ActivityDefinition> activities;
  final List<LearningItem> learningItems;
  final List<Goal> goals;
  final List<Project> projects;
  final List<TaskItem> tasks;
  final CalendarReconciliationSummary? reconciliation;
  final Set<CalendarSourceModule> selectedModules;
  final CalendarStatusFilter statusFilter;
  final String? selectedCategoryId;
  final String searchQuery;
  final String? lastInfoBanner;
  final String? errorMessage;

  ({LocalDate start, LocalDate end}) get activeDateWindow {
    if (customRangeStart != null && customRangeEnd != null) {
      return (start: customRangeStart!, end: customRangeEnd!);
    }
    switch (viewMode) {
      case CalendarViewMode.day:
        return (start: focusDate, end: focusDate);
      case CalendarViewMode.week:
        final offset =
            (focusDate.weekday - preferences.weekStartWeekday + 7) % 7;
        final start = focusDate.addDays(-offset);
        return (start: start, end: start.addDays(6));
      case CalendarViewMode.month:
        final start = LocalDate(focusDate.year, focusDate.month, 1);
        final lastDom = daysInCalendarMonth(focusDate.year, focusDate.month);
        return (
          start: start,
          end: LocalDate(focusDate.year, focusDate.month, lastDom),
        );
      case CalendarViewMode.year:
        return (
          start: LocalDate(focusDate.year, 1, 1),
          end: LocalDate(focusDate.year, 12, 31),
        );
      case CalendarViewMode.agenda:
        return (start: focusDate.addDays(-3), end: focusDate.addDays(30));
    }
  }

  List<CalendarProjectedItem> get filteredItems {
    final q = searchQuery.trim().toLowerCase();
    return projectedItems.where((item) {
      if (selectedModules.isNotEmpty &&
          !selectedModules.contains(item.sourceModule)) {
        return false;
      }
      if (selectedCategoryId != null && item.categoryId != selectedCategoryId) {
        return false;
      }
      final matchesStatus = switch (statusFilter) {
        CalendarStatusFilter.all => true,
        CalendarStatusFilter.open => !item.isCompleted,
        CalendarStatusFilter.completed => item.isCompleted,
        CalendarStatusFilter.overdue => item.isOverdue,
      };
      if (!matchesStatus) return false;
      if (q.isNotEmpty) {
        return item.title.toLowerCase().contains(q) ||
            item.subtitle.toLowerCase().contains(q) ||
            item.sourceModule.name.toLowerCase().contains(q);
      }
      return true;
    }).toList();
  }

  CalendarState copyWith({
    bool? isLoading,
    CalendarViewMode? viewMode,
    LocalDate? focusDate,
    LocalDate? customRangeStart,
    LocalDate? customRangeEnd,
    bool clearCustomRange = false,
    List<CalendarProjectedItem>? projectedItems,
    List<CalendarEventEntry>? rawEvents,
    List<ReminderRecord>? reminders,
    List<ReminderHistoryRecord>? reminderHistory,
    ReminderPreferenceConfig? preferences,
    List<Category>? categories,
    List<ActivityDefinition>? activities,
    List<LearningItem>? learningItems,
    List<Goal>? goals,
    List<Project>? projects,
    List<TaskItem>? tasks,
    CalendarReconciliationSummary? reconciliation,
    Set<CalendarSourceModule>? selectedModules,
    CalendarStatusFilter? statusFilter,
    String? selectedCategoryId,
    bool clearCategory = false,
    String? searchQuery,
    String? lastInfoBanner,
    bool clearInfoBanner = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return CalendarState(
      isLoading: isLoading ?? this.isLoading,
      viewMode: viewMode ?? this.viewMode,
      focusDate: focusDate ?? this.focusDate,
      customRangeStart: clearCustomRange
          ? null
          : (customRangeStart ?? this.customRangeStart),
      customRangeEnd: clearCustomRange
          ? null
          : (customRangeEnd ?? this.customRangeEnd),
      projectedItems: projectedItems ?? this.projectedItems,
      rawEvents: rawEvents ?? this.rawEvents,
      reminders: reminders ?? this.reminders,
      reminderHistory: reminderHistory ?? this.reminderHistory,
      preferences: preferences ?? this.preferences,
      categories: categories ?? this.categories,
      activities: activities ?? this.activities,
      learningItems: learningItems ?? this.learningItems,
      goals: goals ?? this.goals,
      projects: projects ?? this.projects,
      tasks: tasks ?? this.tasks,
      reconciliation: reconciliation ?? this.reconciliation,
      selectedModules: selectedModules ?? this.selectedModules,
      statusFilter: statusFilter ?? this.statusFilter,
      selectedCategoryId: clearCategory
          ? null
          : (selectedCategoryId ?? this.selectedCategoryId),
      searchQuery: searchQuery ?? this.searchQuery,
      lastInfoBanner: clearInfoBanner
          ? null
          : (lastInfoBanner ?? this.lastInfoBanner),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Application controller mediating Calendar & Reminders UI with [CalendarReminderService].
final class CalendarController extends Notifier<CalendarState> {
  static const UuidV4Generator _ids = UuidV4Generator();

  @override
  CalendarState build() {
    final nowLocal = DateTime.now();
    final today = LocalDate(nowLocal.year, nowLocal.month, nowLocal.day);
    final storageKey = ref.watch(
      storageBootstrapProvider.select((s) => (s.phase, s.database)),
    );
    final initial = CalendarState(
      focusDate: today,
      preferences: ReminderPreferenceConfig(
        updatedAtUtc: DateTime.now().toUtc(),
      ),
      isLoading:
          storageKey.$1 == StorageInitPhase.ready && storageKey.$2 != null,
    );
    if (storageKey.$1 == StorageInitPhase.ready && storageKey.$2 != null) {
      Future.microtask(reload);
    }
    return initial;
  }

  ({
    DriftCalendarReminderRepository calRepo,
    DriftActivityRepository actRepo,
    DriftLearningRepository learnRepo,
    DriftGoalProjectRepository planRepo,
    CalendarReminderService service,
  })?
  _wired() {
    final db = ref.read(storageBootstrapProvider).database;
    if (db == null) return null;
    return (
      calRepo: DriftCalendarReminderRepository(db, _ids),
      actRepo: DriftActivityRepository(db, _ids),
      learnRepo: DriftLearningRepository(db, _ids),
      planRepo: DriftGoalProjectRepository(db, _ids),
      service: createCalendarReminderService(
        db,
        platformAdapter: ref.read(notificationAdapterProvider),
      ),
    );
  }

  Future<void> reload() async {
    final wired = _wired();
    if (wired == null) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final nowUtc = DateTime.now().toUtc();
      final nowLocal = DateTime.now();
      final today = LocalDate(nowLocal.year, nowLocal.month, nowLocal.day);

      await wired.service.reconcileAndRecover(nowUtc);
      var prefs = await wired.calRepo.loadPreferences();
      final livePerm = await ref
          .read(notificationAdapterProvider)
          .queryPermissionStatus();
      if (prefs.permissionStatus == ReminderPermissionStatus.granted &&
          (livePerm == ReminderPermissionStatus.denied ||
              livePerm == ReminderPermissionStatus.unsupported)) {
        prefs = prefs.copyWith(
          permissionStatus: livePerm,
          updatedAtUtc: nowUtc,
        );
        await wired.calRepo.savePreferences(prefs);
        await wired.service.reconcileAndRecover(nowUtc);
      }
      final nextStateBase = state.copyWith(preferences: prefs);
      final window = nextStateBase.activeDateWindow;

      final projected = await wired.service.projectRange(
        rangeStart: window.start,
        rangeEnd: window.end,
        displayTimezone: prefs.preferredTimezone,
        nowUtc: nowUtc,
      );
      final rawEvents = await wired.calRepo.listCalendarEvents();
      final reminders = await wired.calRepo.listReminders();
      final history = await wired.calRepo.listReminderHistory();
      final categories = await wired.actRepo.listCategories();
      final activities = await wired.actRepo.listActivities();
      final learningItems = await wired.learnRepo.listLearningItems();
      final goals = (await wired.planRepo.listGoals())
          .where((g) => !g.isTemplate)
          .toList();
      final projects = await wired.planRepo.listProjects();
      final tasks = await wired.planRepo.listTasks();
      final recon = await wired.service.computeCalendarReconciliation(
        today: today,
        nowUtc: nowUtc,
      );

      state = state.copyWith(
        isLoading: false,
        preferences: prefs,
        projectedItems: projected,
        rawEvents: rawEvents,
        reminders: reminders,
        reminderHistory: history,
        categories: categories,
        activities: activities,
        learningItems: learningItems,
        goals: goals,
        projects: projects,
        tasks: tasks,
        reconciliation: recon,
        clearError: true,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: SensitiveDataRedactor.redactError(e),
      );
    }
  }

  Future<void> setViewMode(CalendarViewMode mode) async {
    state = state.copyWith(viewMode: mode, clearCustomRange: true);
    await reload();
  }

  Future<void> selectDate(LocalDate date) async {
    state = state.copyWith(focusDate: date);
    await reload();
  }

  Future<void> jumpToToday() async {
    final now = DateTime.now();
    state = state.copyWith(
      focusDate: LocalDate(now.year, now.month, now.day),
      clearCustomRange: true,
    );
    await reload();
  }

  Future<void> navigatePeriod(int direction) async {
    final f = state.focusDate;
    final next = switch (state.viewMode) {
      CalendarViewMode.day => f.addDays(direction),
      CalendarViewMode.week => f.addDays(7 * direction),
      CalendarViewMode.month => _shiftMonths(f, direction),
      CalendarViewMode.year => _shiftMonths(f, 12 * direction),
      CalendarViewMode.agenda => f.addDays(14 * direction),
    };
    state = state.copyWith(focusDate: next, clearCustomRange: true);
    await reload();
  }

  LocalDate _shiftMonths(LocalDate base, int delta) {
    final total = base.year * 12 + (base.month - 1) + delta;
    final y = total ~/ 12;
    final m = (total % 12) + 1;
    final maxD = daysInCalendarMonth(y, m);
    return LocalDate(y, m, base.day > maxD ? maxD : base.day);
  }

  Future<void> setCustomRange(LocalDate? start, LocalDate? end) async {
    if (start == null || end == null) {
      state = state.copyWith(clearCustomRange: true);
    } else {
      state = state.copyWith(customRangeStart: start, customRangeEnd: end);
    }
    await reload();
  }

  void toggleModuleFilter(CalendarSourceModule mod) {
    final next = Set<CalendarSourceModule>.from(state.selectedModules);
    if (!next.add(mod)) next.remove(mod);
    state = state.copyWith(selectedModules: next);
  }

  void clearModuleFilters() =>
      state = state.copyWith(selectedModules: const {});

  void setStatusFilter(CalendarStatusFilter f) =>
      state = state.copyWith(statusFilter: f);

  void setCategoryFilter(String? categoryId) => state = state.copyWith(
    selectedCategoryId: categoryId,
    clearCategory: categoryId == null,
  );

  void setSearchQuery(String q) => state = state.copyWith(searchQuery: q);

  Future<T?> _runPersistedWrite<T>(Future<T> Function() action) async {
    final storageNotifier = ref.read(storageBootstrapProvider.notifier);
    storageNotifier.setSavePhase(PersistenceSavePhase.saving);
    try {
      final res = await action();
      await reload();
      await storageNotifier.refreshMetrics();
      storageNotifier.setSavePhase(PersistenceSavePhase.saved);
      return res;
    } catch (e) {
      final redacted = SensitiveDataRedactor.redactError(e);
      storageNotifier.setSavePhase(
        PersistenceSavePhase.failed,
        errorDetail: redacted,
      );
      state = state.copyWith(errorMessage: redacted);
      return null;
    }
  }

  Future<CalendarEventEntry?> saveStandaloneEvent({
    required String title,
    required LocalDate startDate,
    required LocalDate endDate,
    required bool isAllDay,
    required String ianaTimezone,
    String description = '',
    String notes = '',
    String? categoryId,
    LocalWallTime? startWallTime,
    LocalWallTime? endWallTime,
    RecurrenceFrequency? recurrenceFrequency,
    int recurrenceInterval = 1,
    LocalDate? untilDate,
    int? maxOccurrences,
    Set<int> byWeekdays = const {},
    CalendarEventEntry? existing,
  }) async {
    final wired = _wired();
    if (wired == null) return null;
    return _runPersistedWrite(() async {
      final nowUtc = DateTime.now().toUtc();
      String? ruleId = existing?.recurrenceRuleId;
      if (recurrenceFrequency != null) {
        ruleId ??= _ids.nextId();
        await wired.actRepo.saveRecurrenceRule(
          RecurrenceRule(
            id: ruleId,
            frequency: recurrenceFrequency,
            interval: recurrenceInterval,
            startLocalDate: startDate,
            wallTime: startWallTime ?? const LocalWallTime(9, 0),
            ianaTimezone: ianaTimezone,
            untilLocalDate: untilDate,
            maxOccurrences: maxOccurrences,
            byWeekdays: byWeekdays,
          ),
        );
      }

      final event = existing == null
          ? CalendarEventEntry(
              id: _ids.nextId(),
              title: title,
              description: description,
              notes: notes,
              categoryId: categoryId,
              startDate: startDate,
              endDate: endDate,
              isAllDay: isAllDay,
              startWallTime: isAllDay ? null : startWallTime,
              endWallTime: isAllDay ? null : endWallTime,
              ianaTimezone: ianaTimezone,
              recurrenceRuleId: ruleId,
              lifecycle: LifecycleMetadata.created(nowUtc),
            )
          : existing.copyWith(
              title: title,
              description: description,
              notes: notes,
              categoryId: categoryId,
              clearCategory: categoryId == null,
              startDate: startDate,
              endDate: endDate,
              isAllDay: isAllDay,
              startWallTime: isAllDay ? null : startWallTime,
              clearStartWallTime: isAllDay,
              endWallTime: isAllDay ? null : endWallTime,
              clearEndWallTime: isAllDay,
              ianaTimezone: ianaTimezone,
              recurrenceRuleId: ruleId,
              lifecycle: existing.lifecycle.touch(nowUtc),
            );
      await wired.calRepo.saveCalendarEvent(event);
      return event;
    });
  }

  Future<void> completeStandaloneEvent(CalendarEventEntry event) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(() async {
      final nowUtc = DateTime.now().toUtc();
      await wired.calRepo.saveCalendarEvent(
        event.copyWith(
          status: CalendarEventStatus.completed,
          completedAtUtc: nowUtc,
          lifecycle: event.lifecycle.touch(nowUtc),
        ),
      );
      await wired.service.reconcileAndRecover(nowUtc);
    });
  }

  /// Reschedules a standalone non-recurring [CalendarEventEntry] to [targetDate].
  Future<void> rescheduleStandaloneEventToDate(
    String eventId,
    LocalDate targetDate,
  ) async {
    final wired = _wired();
    if (wired == null) return;
    final match = state.rawEvents.where((e) => e.id == eventId).firstOrNull;
    if (match == null || match.recurrenceRuleId != null) return;
    final startUtc = DateTime.utc(
      match.startDate.year,
      match.startDate.month,
      match.startDate.day,
    );
    final endUtc = DateTime.utc(
      match.endDate.year,
      match.endDate.month,
      match.endDate.day,
    );
    final spanDays = endUtc.difference(startUtc).inDays;
    final newEndUtc = DateTime.utc(
      targetDate.year,
      targetDate.month,
      targetDate.day,
    ).add(Duration(days: spanDays < 0 ? 0 : spanDays));
    final newEndDate = LocalDate(
      newEndUtc.year,
      newEndUtc.month,
      newEndUtc.day,
    );
    await _runPersistedWrite(() async {
      final nowUtc = DateTime.now().toUtc();
      await wired.calRepo.saveCalendarEvent(
        match.copyWith(
          startDate: targetDate,
          endDate: newEndDate,
          lifecycle: match.lifecycle.touch(nowUtc),
        ),
      );
    });
  }

  Future<void> deleteStandaloneEvent(String eventId) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(() async {
      final ev = await wired.calRepo.findCalendarEventById(eventId);
      if (ev != null) {
        final nowUtc = DateTime.now().toUtc();
        await wired.calRepo.saveCalendarEvent(
          ev.copyWith(lifecycle: ev.lifecycle.softDelete(nowUtc)),
        );
        await wired.service.reconcileAndRecover(nowUtc);
      }
    });
  }

  Future<void> overrideSingleOccurrence({
    required String ruleId,
    required LocalDate originalDate,
    LocalDate? rescheduledDate,
    LocalWallTime? overrideWallTime,
    bool cancelled = false,
  }) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.overrideSingleOccurrence(
        ruleId: ruleId,
        originalDate: originalDate,
        rescheduledDate: rescheduledDate,
        overrideWallTime: overrideWallTime,
        cancelled: cancelled,
      ),
    );
  }

  Future<void> editRecurringSeriesThisAndFuture({
    required CalendarEventEntry event,
    required LocalDate splitFromDate,
    required LocalWallTime newWallTime,
    required int newInterval,
  }) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.editRecurringEventThisAndFuture(
        event: event,
        splitFromDate: splitFromDate,
        newWallTime: newWallTime,
        newInterval: newInterval,
        nowUtc: DateTime.now().toUtc(),
      ),
    );
  }

  Future<({ReminderRecord? reminder, String info})> scheduleReminder({
    required String title,
    required ReminderCategory category,
    required ReminderTriggerType triggerType,
    required DateTime targetEventUtc,
    int? offsetMinutesBefore,
    DateTime? exactScheduledUtc,
    String? calendarEventId,
    String? activityId,
    String? learningItemId,
    String? goalId,
    String? milestoneId,
    String? projectId,
    String? taskId,
    String? routineTemplateId,
  }) async {
    final wired = _wired();
    if (wired == null) {
      return (reminder: null, info: 'Database unavailable.');
    }
    final res = await _runPersistedWrite(
      () => wired.service.scheduleReminder(
        title: title,
        category: category,
        triggerType: triggerType,
        targetEventUtc: targetEventUtc,
        offsetMinutesBefore: offsetMinutesBefore,
        exactScheduledUtc: exactScheduledUtc,
        calendarEventId: calendarEventId,
        activityId: activityId,
        learningItemId: learningItemId,
        goalId: goalId,
        milestoneId: milestoneId,
        projectId: projectId,
        taskId: taskId,
        routineTemplateId: routineTemplateId,
        nowUtc: DateTime.now().toUtc(),
      ),
    );
    if (res == null) {
      return (
        reminder: null,
        info: state.errorMessage ?? 'Failed to schedule reminder.',
      );
    }
    final info = res.reminder == null
        ? 'Skipped reminder: ${res.decision.reason}'
        : (res.decision.deferredByQuietHours
              ? 'Reminder scheduled & deferred until quiet hours end (${res.decision.reason}).'
              : 'Reminder scheduled (${res.decision.reason}).');
    state = state.copyWith(lastInfoBanner: info);
    return (reminder: res.reminder, info: info);
  }

  Future<void> snoozeReminder(String id, Duration duration) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.snoozeReminder(
        reminderId: id,
        duration: duration,
        nowUtc: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> dismissReminder(String id) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.dismissReminder(
        reminderId: id,
        nowUtc: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> cancelReminder(String id) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.cancelReminder(
        reminderId: id,
        nowUtc: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> evaluateRemindersNow({DateTime? overrideNowUtc}) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(
      () => wired.service.reconcileAndRecover(
        overrideNowUtc ?? DateTime.now().toUtc(),
      ),
    );
  }

  Future<ReminderPermissionStatus> requestNotificationPermission() async {
    final adapter = ref.read(notificationAdapterProvider);
    final status = await adapter.requestPermission();
    final wired = _wired();
    if (wired == null) return status;
    final nowUtc = DateTime.now().toUtc();
    final nextPrefs = state.preferences.copyWith(
      permissionStatus: status,
      updatedAtUtc: nowUtc,
    );
    await _runPersistedWrite(() async {
      await wired.calRepo.savePreferences(nextPrefs);
      await wired.service.reconcileAndRecover(nowUtc);
    });
    state = state.copyWith(
      lastInfoBanner: switch (status) {
        ReminderPermissionStatus.granted => 'OS/browser notification permission granted. Upcoming reminders scheduled best-effort.',
        ReminderPermissionStatus.denied => 'Notification permission denied. In-app reminder fallback remains active.',
        ReminderPermissionStatus.unsupported => 'Native notification permission prompt unavailable in this runtime; in-app reminder fallback remains active.',
        ReminderPermissionStatus.unknown =>
          'Notification permission undecided; in-app reminder fallback active.',
      },
    );
    return status;
  }

  Future<void> updatePreferences(ReminderPreferenceConfig prefs) async {
    final wired = _wired();
    if (wired == null) return;
    await _runPersistedWrite(() async {
      await wired.calRepo.savePreferences(prefs);
      await wired.service.reconcileAndRecover(prefs.updatedAtUtc);
    });
  }

  String exportVisibleItemsToIcs() =>
      IcsCodec.exportEvents(state.filteredItems);

  Future<IcsImportPreview?> previewIcs(String rawIcs) async {
    final wired = _wired();
    if (wired == null) return null;
    try {
      return await wired.service.previewIcsImport(
        rawIcs: rawIcs,
        nowUtc: DateTime.now().toUtc(),
      );
    } catch (e) {
      state = state.copyWith(
        errorMessage: SensitiveDataRedactor.redactError(e),
      );
      return null;
    }
  }

  Future<int> commitIcsImport(List<CalendarEventEntry> events) async {
    final wired = _wired();
    if (wired == null) return 0;
    final count = await _runPersistedWrite(
      () => wired.service.commitIcsImport(events),
    );
    return count ?? 0;
  }
}

final calendarControllerProvider =
    NotifierProvider<CalendarController, CalendarState>(CalendarController.new);
