import 'dart:async';

import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/states/universal_state_widgets.dart';
import 'package:activity_learning_tracker/application/services/domain_services.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/security/sensitive_data_redactor.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/core/units/measurement.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/automation.dart';
import 'package:activity_learning_tracker/domain/entities/taxonomy.dart';
import 'package:activity_learning_tracker/domain/services/recurrence_engine.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_activity_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Supported view tabs in the Activities & Habits module.
enum ActivityTrackerFilter {
  active('Active'),
  habits('Habits'),
  scheduledToday('Today'),
  templates('Templates'),
  archive('Archive'),
  trash('Trash');

  const ActivityTrackerFilter(this.label);

  final String label;
}

/// Complete detail snapshot for one selected activity or habit.
final class ActivityDetailBundle {
  const ActivityDetailBundle({
    required this.activity,
    required this.tags,
    required this.customFieldValues,
    required this.occurrences,
    required this.completionEvents,
    required this.corrections,
    required this.sessions,
    required this.upcomingSchedule,
    this.recurrenceRule,
    this.sessionTransitionsBySessionId = const {},
    this.sessionCorrectionsBySessionId = const {},
  });

  final ActivityDefinition activity;
  final RecurrenceRule? recurrenceRule;
  final List<Tag> tags;
  final List<ActivityCustomFieldValue> customFieldValues;
  final List<ActivityOccurrence> occurrences;
  final List<ActivityCompletionEvent> completionEvents;
  final List<ActivityCorrection> corrections;
  final List<ActivitySession> sessions;
  final Map<String, List<ActivitySessionTransition>>
  sessionTransitionsBySessionId;
  final Map<String, List<ActivitySessionCorrection>>
  sessionCorrectionsBySessionId;
  final List<ResolvedOccurrence> upcomingSchedule;
}

/// Immutable UI & domain state for the Activities & Habits workspace.
final class ActivitiesState {
  const ActivitiesState({
    this.isLoading = false,
    this.errorMessage,
    this.filter = ActivityTrackerFilter.active,
    this.selectedCategoryId,
    this.selectedTagId,
    this.searchQuery = '',
    this.activities = const [],
    this.categories = const [],
    this.tags = const [],
    this.customFields = const [],
    this.rulesById = const {},
    this.tagsByActivityId = const {},
    this.occurrencesByActivityId = const {},
    this.activeSessionByActivityId = const {},
    this.recoverableSessions = const [],
    this.tickNowUtc,
    this.reconciliation,
    this.selectedActivityId,
    this.selectedDetail,
  });

  final bool isLoading;
  final String? errorMessage;
  final ActivityTrackerFilter filter;
  final String? selectedCategoryId;
  final String? selectedTagId;
  final String searchQuery;
  final List<ActivityDefinition> activities;
  final List<Category> categories;
  final List<Tag> tags;
  final List<CustomFieldDefinition> customFields;
  final Map<String, RecurrenceRule> rulesById;
  final Map<String, List<Tag>> tagsByActivityId;
  final Map<String, List<ActivityOccurrence>> occurrencesByActivityId;
  final Map<String, ActivitySession> activeSessionByActivityId;
  final List<ActivitySession> recoverableSessions;
  final DateTime? tickNowUtc;
  final ActivityReconciliationSummary? reconciliation;
  final String? selectedActivityId;
  final ActivityDetailBundle? selectedDetail;

  ActivitiesState copyWith({
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
    ActivityTrackerFilter? filter,
    String? selectedCategoryId,
    bool clearSelectedCategory = false,
    String? selectedTagId,
    bool clearSelectedTag = false,
    String? searchQuery,
    List<ActivityDefinition>? activities,
    List<Category>? categories,
    List<Tag>? tags,
    List<CustomFieldDefinition>? customFields,
    Map<String, RecurrenceRule>? rulesById,
    Map<String, List<Tag>>? tagsByActivityId,
    Map<String, List<ActivityOccurrence>>? occurrencesByActivityId,
    Map<String, ActivitySession>? activeSessionByActivityId,
    List<ActivitySession>? recoverableSessions,
    DateTime? tickNowUtc,
    bool clearTick = false,
    ActivityReconciliationSummary? reconciliation,
    String? selectedActivityId,
    bool clearSelectedActivity = false,
    ActivityDetailBundle? selectedDetail,
    bool clearSelectedDetail = false,
  }) {
    return ActivitiesState(
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      filter: filter ?? this.filter,
      selectedCategoryId: clearSelectedCategory
          ? null
          : (selectedCategoryId ?? this.selectedCategoryId),
      selectedTagId: clearSelectedTag
          ? null
          : (selectedTagId ?? this.selectedTagId),
      searchQuery: searchQuery ?? this.searchQuery,
      activities: activities ?? this.activities,
      categories: categories ?? this.categories,
      tags: tags ?? this.tags,
      customFields: customFields ?? this.customFields,
      rulesById: rulesById ?? this.rulesById,
      tagsByActivityId: tagsByActivityId ?? this.tagsByActivityId,
      occurrencesByActivityId:
          occurrencesByActivityId ?? this.occurrencesByActivityId,
      activeSessionByActivityId:
          activeSessionByActivityId ?? this.activeSessionByActivityId,
      recoverableSessions: recoverableSessions ?? this.recoverableSessions,
      tickNowUtc: clearTick ? null : (tickNowUtc ?? this.tickNowUtc),
      reconciliation: reconciliation ?? this.reconciliation,
      selectedActivityId: clearSelectedActivity
          ? null
          : (selectedActivityId ?? this.selectedActivityId),
      selectedDetail: clearSelectedDetail
          ? null
          : (selectedDetail ?? this.selectedDetail),
    );
  }

  /// Filters activities cleanly by tab, category, tag, and search query.
  List<ActivityDefinition> visibleActivities(LocalDate today) {
    final q = searchQuery.trim().toLowerCase();
    return activities.where((a) {
      final matchesTab = switch (filter) {
        ActivityTrackerFilter.active =>
          a.lifecycle.deletedAtUtc == null &&
              a.lifecycle.archivedAtUtc == null &&
              !a.isTemplate,
        ActivityTrackerFilter.habits =>
          a.lifecycle.deletedAtUtc == null &&
              a.lifecycle.archivedAtUtc == null &&
              !a.isTemplate &&
              a.kind == ActivityKind.habit,
        ActivityTrackerFilter.scheduledToday =>
          a.lifecycle.deletedAtUtc == null &&
              a.lifecycle.archivedAtUtc == null &&
              !a.isTemplate &&
              _isScheduledOnDate(a, today),
        ActivityTrackerFilter.templates =>
          a.lifecycle.deletedAtUtc == null &&
              a.lifecycle.archivedAtUtc == null &&
              a.isTemplate,
        ActivityTrackerFilter.archive =>
          a.lifecycle.deletedAtUtc == null && a.lifecycle.archivedAtUtc != null,
        ActivityTrackerFilter.trash => a.lifecycle.deletedAtUtc != null,
      };
      if (!matchesTab) return false;
      if (selectedCategoryId != null && a.categoryId != selectedCategoryId) {
        return false;
      }
      if (selectedTagId != null) {
        final itemTags = tagsByActivityId[a.id] ?? const [];
        if (!itemTags.any((t) => t.id == selectedTagId)) return false;
      }
      if (q.isNotEmpty) {
        final inTitle = a.title.toLowerCase().contains(q);
        final inDesc = a.description.toLowerCase().contains(q);
        final inUnit = a.measurement.unit.toLowerCase().contains(q);
        if (!inTitle && !inDesc && !inUnit) return false;
      }
      return true;
    }).toList();
  }

  bool _isScheduledOnDate(ActivityDefinition a, LocalDate date) {
    final ruleId = a.recurrenceRuleId;
    if (ruleId == null) {
      return a.status != ActivityExecutionStatus.completed &&
          a.status != ActivityExecutionStatus.cancelled;
    }
    final rule = rulesById[ruleId];
    if (rule == null) return false;
    return RecurrenceEngine.generateOccurrences(
      rule: rule,
      rangeStart: date,
      rangeEnd: date,
    ).isNotEmpty;
  }
}

/// Application controller mediating Activities UI with [DomainFoundationService].
final class ActivitiesController extends Notifier<ActivitiesState> {
  static const UuidV4Generator _ids = UuidV4Generator();
  Timer? _uiTimer;
  int _ticksSinceHeartbeat = 0;

  @override
  ActivitiesState build() {
    ref.onDispose(_stopUiTicker);
    final storageKey = ref.watch(
      storageBootstrapProvider.select((s) => (s.phase, s.database)),
    );
    if (storageKey.$1 == StorageInitPhase.ready && storageKey.$2 != null) {
      Future.microtask(reload);
      return const ActivitiesState(isLoading: true);
    }
    return const ActivitiesState();
  }

  LocalDate todayLocal() {
    final now = DateTime.now();
    return LocalDate(now.year, now.month, now.day);
  }

  ({DriftActivityRepository repo, DomainFoundationService service})?
  _wiredServices() {
    final db = ref.read(storageBootstrapProvider).database;
    if (db == null) return null;
    final activityRepo = DriftActivityRepository(db, _ids);
    return (repo: activityRepo, service: createDomainFoundationService(db));
  }

  Future<void> reload() async {
    final wired = _wiredServices();
    if (wired == null) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final today = todayLocal();
      final allActivities = await wired.repo.listActivities(
        includeArchived: true,
        includeDeleted: true,
      );
      final categories = await wired.repo.listCategories();
      final tags = await wired.repo.listTags();
      final customFields = await wired.repo.listCustomFieldDefinitions();
      final rules = await wired.repo.listRecurrenceRules();
      final occurrences = await wired.repo.listAllOccurrences();
      final reconciliation = await wired.service.computeActivityReconciliation(
        today: today,
      );

      final tagsMap = <String, List<Tag>>{};
      for (final a in allActivities) {
        tagsMap[a.id] = await wired.repo.listTagsForActivity(a.id);
      }

      final occMap = <String, List<ActivityOccurrence>>{};
      for (final o in occurrences) {
        occMap.putIfAbsent(o.activityId, () => []).add(o);
      }

      final nowUtc = DateTime.now().toUtc();
      final openSessions = await wired.repo.listOpenActivitySessions();
      final activeSessionMap = <String, ActivitySession>{};
      final recoverable = <ActivitySession>[];
      for (final s in openSessions) {
        if (s.status == ActivitySessionStatus.needsRecovery) {
          recoverable.add(s);
        }
        activeSessionMap.putIfAbsent(s.activityId, () => s);
      }
      recoverable.sort((a, b) => b.startedAtUtc.compareTo(a.startedAtUtc));

      final rulesById = {for (final r in rules) r.id: r};

      ActivityDetailBundle? detail;
      final selectedId = state.selectedActivityId;
      if (selectedId != null && allActivities.any((a) => a.id == selectedId)) {
        detail = await _loadDetailBundle(wired.repo, selectedId, today);
      }

      state = state.copyWith(
        isLoading: false,
        activities: allActivities,
        categories: categories,
        tags: tags,
        customFields: customFields,
        rulesById: rulesById,
        tagsByActivityId: tagsMap,
        occurrencesByActivityId: occMap,
        activeSessionByActivityId: activeSessionMap,
        recoverableSessions: recoverable,
        tickNowUtc: nowUtc,
        reconciliation: reconciliation,
        selectedDetail: detail,
        clearSelectedActivity: selectedId != null && detail == null,
        clearSelectedDetail: detail == null,
        clearError: true,
      );
      _syncUiTicker();
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: SensitiveDataRedactor.redactError(e),
      );
    }
  }

  Future<ActivityDetailBundle?> _loadDetailBundle(
    DriftActivityRepository repo,
    String activityId,
    LocalDate today,
  ) async {
    final activity = await repo.findActivityById(activityId);
    if (activity == null) return null;
    final tags = await repo.listTagsForActivity(activityId);
    final customValues = await repo.listCustomFieldValuesForActivity(
      activityId,
    );
    final occs = await repo.listOccurrencesForActivity(activityId);
    occs.sort((a, b) => b.localDate.compareTo(a.localDate));
    final events = await repo.listCompletionEvents(activityId);
    events.sort((a, b) => b.completedAtUtc.compareTo(a.completedAtUtc));
    final sessions = await repo.listSessionsForActivity(activityId);
    sessions.sort((a, b) => b.startedAtUtc.compareTo(a.startedAtUtc));

    final sessionTransitionsBySessionId =
        <String, List<ActivitySessionTransition>>{};
    final sessionCorrectionsBySessionId =
        <String, List<ActivitySessionCorrection>>{};
    for (final s in sessions) {
      final txs = await repo.listSessionTransitions(s.id);
      txs.sort((a, b) => a.occurredAtUtc.compareTo(b.occurredAtUtc));
      sessionTransitionsBySessionId[s.id] = txs;
      final corrs = await repo.listSessionCorrections(s.id);
      corrs.sort((a, b) => b.correctedAtUtc.compareTo(a.correctedAtUtc));
      sessionCorrectionsBySessionId[s.id] = corrs;
    }

    final corrections = <ActivityCorrection>[];
    for (final o in occs) {
      corrections.addAll(await repo.listCorrectionsForOccurrence(o.id));
    }
    corrections.sort((a, b) => b.correctedAtUtc.compareTo(a.correctedAtUtc));

    RecurrenceRule? rule;
    var schedule = const <ResolvedOccurrence>[];
    if (activity.recurrenceRuleId != null) {
      rule = await repo.findRecurrenceRuleById(activity.recurrenceRuleId!);
      if (rule != null) {
        final overrides = await repo.listOverridesForRule(rule.id);
        final overrideMap = {for (final o in overrides) o.originalDate: o};
        schedule = RecurrenceEngine.generateOccurrences(
          rule: rule,
          rangeStart: today,
          rangeEnd: today.addDays(7),
          overrides: overrideMap,
        );
      }
    }

    return ActivityDetailBundle(
      activity: activity,
      recurrenceRule: rule,
      tags: tags,
      customFieldValues: customValues,
      occurrences: occs,
      completionEvents: events,
      corrections: corrections,
      sessions: sessions,
      sessionTransitionsBySessionId: sessionTransitionsBySessionId,
      sessionCorrectionsBySessionId: sessionCorrectionsBySessionId,
      upcomingSchedule: schedule,
    );
  }

  void setFilter(ActivityTrackerFilter filter) =>
      state = state.copyWith(filter: filter);

  void setCategoryFilter(String? categoryId) => state = state.copyWith(
    selectedCategoryId: categoryId,
    clearSelectedCategory: categoryId == null,
  );

  void setTagFilter(String? tagId) => state = state.copyWith(
    selectedTagId: tagId,
    clearSelectedTag: tagId == null,
  );

  void setSearchQuery(String query) =>
      state = state.copyWith(searchQuery: query);

  Future<void> selectActivity(String? activityId) async {
    if (activityId == null) {
      state = state.copyWith(
        clearSelectedActivity: true,
        clearSelectedDetail: true,
      );
      return;
    }
    final wired = _wiredServices();
    if (wired == null) return;
    final detail = await _loadDetailBundle(
      wired.repo,
      activityId,
      todayLocal(),
    );
    state = state.copyWith(
      selectedActivityId: activityId,
      selectedDetail: detail,
    );
  }

  Future<T?> _runPersistedWrite<T>(Future<T> Function() action) async {
    final storageNotifier = ref.read(storageBootstrapProvider.notifier);
    storageNotifier.setSavePhase(PersistenceSavePhase.saving);
    try {
      final result = await action();
      await reload();
      await storageNotifier.refreshMetrics();
      storageNotifier.setSavePhase(PersistenceSavePhase.saved);
      return result;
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

  Future<ActivityDefinition?> quickCreate({
    required String title,
    required ActivityKind kind,
    required MeasurementKind measurementKind,
    required String unit,
    double? targetValue,
    bool isTemplate = false,
  }) async {
    final wired = _wiredServices();
    if (wired == null) return null;
    return _runPersistedWrite(() async {
      final nowUtc = DateTime.now().toUtc();
      final measurement = MeasurementDefinition(
        kind: measurementKind,
        unit: unit.trim(),
        precision: measurementKind == MeasurementKind.boolean ? 0 : 1,
        targetValue: targetValue,
      );
      RecurrenceRule? rule;
      if (kind == ActivityKind.habit || kind == ActivityKind.recurring) {
        rule = RecurrenceRule(
          id: _ids.nextId(),
          frequency: RecurrenceFrequency.daily,
          interval: 1,
          startLocalDate: todayLocal(),
          wallTime: const LocalWallTime(9, 0),
          ianaTimezone: 'UTC',
        );
      }
      final def = ActivityDefinition(
        id: _ids.nextId(),
        title: title,
        kind: kind,
        measurement: measurement,
        recurrenceRuleId: rule?.id,
        isTemplate: isTemplate,
        lifecycle: LifecycleMetadata.created(nowUtc),
      );
      return wired.service.saveActivityBundle(
        activity: def,
        recurrenceRule: rule,
        nowUtc: nowUtc,
      );
    });
  }

  Future<ActivityDefinition?> saveAdvanced({
    required String title,
    required String description,
    required ActivityKind kind,
    required MeasurementDefinition measurement,
    required List<String> tagIds,
    required Map<String, String> customFieldValuesByFieldId,
    required bool isTemplate,
    ActivityDefinition? existing,
    String? categoryId,
    RecurrenceRule? recurrenceRule,
  }) async {
    final wired = _wiredServices();
    if (wired == null) return null;
    return _runPersistedWrite(() async {
      final nowUtc = DateTime.now().toUtc();
      final activityId = existing?.id ?? _ids.nextId();
      final activity = existing == null
          ? ActivityDefinition(
              id: activityId,
              title: title,
              description: description,
              kind: kind,
              measurement: measurement,
              categoryId: categoryId,
              recurrenceRuleId: recurrenceRule?.id,
              isTemplate: isTemplate,
              lifecycle: LifecycleMetadata.created(nowUtc),
            )
          : existing.copyWith(
              title: title,
              description: description,
              kind: kind,
              measurement: measurement,
              categoryId: categoryId,
              clearCategoryId: categoryId == null,
              recurrenceRuleId: recurrenceRule?.id,
              clearRecurrenceRuleId: recurrenceRule == null,
              isTemplate: isTemplate,
              lifecycle: existing.lifecycle.touch(nowUtc),
            );

      final cfValues = <ActivityCustomFieldValue>[
        for (final entry in customFieldValuesByFieldId.entries)
          if (entry.value.trim().isNotEmpty)
            ActivityCustomFieldValue(
              id: _ids.nextId(),
              activityId: activityId,
              fieldId: entry.key,
              valueText: entry.value.trim(),
              updatedAtUtc: nowUtc,
            ),
      ];

      return wired.service.saveActivityBundle(
        activity: activity,
        recurrenceRule: recurrenceRule,
        tagIds: tagIds,
        customFieldValues: cfValues,
        nowUtc: nowUtc,
      );
    });
  }

  Future<ActivityDefinition?> createFromTemplate(
    String templateId, {
    String? titleOverride,
  }) async {
    final wired = _wiredServices();
    if (wired == null) return null;
    return _runPersistedWrite(() {
      return wired.service.instantiateActivityFromTemplate(
        templateId: templateId,
        nowUtc: DateTime.now().toUtc(),
        titleOverride: titleOverride,
      );
    });
  }

  Future<void> completeToday(String activityId, {double? value}) async {
    final wired = _wiredServices();
    if (wired == null) return;
    await _runPersistedWrite(() async {
      final occ = await wired.service.completeActivityForDate(
        activityId: activityId,
        localDate: todayLocal(),
        nowUtc: DateTime.now().toUtc(),
        value: value,
      );
      await dispatchAutomationTrigger(
        ref,
        triggerType: AutomationTriggerType.activityCompleted,
        triggerEventId: occ.id,
        eventContext: <String, dynamic>{
          'entityType': 'activity',
          'entityId': activityId,
          'activityId': activityId,
          'status': 'completed',
          'isCompleted': true,
          'numericValue': ?value,
        },
      );
      return occ;
    });
  }

  Future<void> skipToday(String activityId) async {
    final wired = _wiredServices();
    if (wired == null) return;
    await _runPersistedWrite(() async {
      final occ = await wired.service.skipActivityForDate(
        activityId: activityId,
        localDate: todayLocal(),
        nowUtc: DateTime.now().toUtc(),
      );
      await dispatchAutomationTrigger(
        ref,
        triggerType: AutomationTriggerType.activitySkipped,
        triggerEventId: occ.id,
        eventContext: <String, dynamic>{
          'entityType': 'activity',
          'entityId': activityId,
          'activityId': activityId,
          'status': 'skipped',
          'isCompleted': false,
        },
      );
      return occ;
    });
  }

  void _syncUiTicker() {
    final hasActiveTimer = state.activeSessionByActivityId.values.any(
      (s) => s.status == ActivitySessionStatus.active,
    );
    if (hasActiveTimer) {
      _uiTimer ??= Timer.periodic(const Duration(seconds: 1), (_) {
        final nowUtc = DateTime.now().toUtc();
        state = state.copyWith(tickNowUtc: nowUtc);
        _ticksSinceHeartbeat++;
        if (_ticksSinceHeartbeat >= 15) {
          _ticksSinceHeartbeat = 0;
          unawaited(_persistHeartbeats(nowUtc));
        }
      });
    } else {
      _stopUiTicker();
    }
  }

  void _stopUiTicker() {
    _uiTimer?.cancel();
    _uiTimer = null;
    _ticksSinceHeartbeat = 0;
  }

  Future<void> _persistHeartbeats(DateTime nowUtc) async {
    final wired = _wiredServices();
    if (wired == null) return;
    var needsReload = false;
    for (final s in state.activeSessionByActivityId.values) {
      if (s.status == ActivitySessionStatus.active) {
        try {
          final updated = await wired.service.recordActivitySessionHeartbeat(
            sessionId: s.id,
            nowUtc: nowUtc,
          );
          if (updated.status != ActivitySessionStatus.active) {
            needsReload = true;
          }
        } catch (_) {
          // Non-fatal: periodic heartbeat will retry on the next tick.
        }
      }
    }
    if (needsReload) {
      await reload();
    }
  }

  Future<void> startTimer(
    String activityId, {
    int? plannedDurationMinutes,
  }) async {
    final wired = _wiredServices();
    if (wired == null) return;
    await _runPersistedWrite(() {
      return wired.service.startActivitySession(
        activityId: activityId,
        nowUtc: DateTime.now().toUtc(),
        plannedDurationMinutes: plannedDurationMinutes,
      );
    });
  }

  Future<void> pauseTimer(String sessionId) async {
    final wired = _wiredServices();
    if (wired == null) return;
    await _runPersistedWrite(() {
      return wired.service.pauseActivitySession(
        sessionId: sessionId,
        nowUtc: DateTime.now().toUtc(),
      );
    });
  }

  Future<void> resumeTimer(String sessionId) async {
    final wired = _wiredServices();
    if (wired == null) return;
    await _runPersistedWrite(() {
      return wired.service.resumeActivitySession(
        sessionId: sessionId,
        nowUtc: DateTime.now().toUtc(),
      );
    });
  }

  Future<void> cancelTimer(String sessionId) async {
    final wired = _wiredServices();
    if (wired == null) return;
    await _runPersistedWrite(() {
      return wired.service.cancelActivitySession(
        sessionId: sessionId,
        nowUtc: DateTime.now().toUtc(),
      );
    });
  }

  Future<void> resolveRecoveredSession({
    required String sessionId,
    required ActivitySessionRecoveryResolution resolution,
    int? manualActiveSeconds,
    String? correctionReason,
    bool completeOccurrence = false,
  }) async {
    final wired = _wiredServices();
    if (wired == null) return;
    await _runPersistedWrite(() {
      return wired.service.resolveRecoveredActivitySession(
        sessionId: sessionId,
        resolution: resolution,
        nowUtc: DateTime.now().toUtc(),
        manualActiveSeconds: manualActiveSeconds,
        correctionReason: correctionReason,
        completeOccurrence: completeOccurrence,
        localDate: todayLocal(),
      );
    });
  }

  Future<void> correctSessionDuration({
    required String sessionId,
    required int correctedActiveSeconds,
    required String reason,
  }) async {
    final wired = _wiredServices();
    if (wired == null) return;
    await _runPersistedWrite(() {
      return wired.service.correctActivitySessionDuration(
        sessionId: sessionId,
        newActiveSeconds: correctedActiveSeconds,
        reason: reason,
        nowUtc: DateTime.now().toUtc(),
      );
    });
  }

  Future<void> stopTimer(
    String sessionId, {
    bool completeOccurrence = true,
  }) async {
    final wired = _wiredServices();
    if (wired == null) return;
    await _runPersistedWrite(() {
      return wired.service.stopActivitySession(
        sessionId: sessionId,
        nowUtc: DateTime.now().toUtc(),
        completeOccurrence: completeOccurrence,
        localDate: todayLocal(),
      );
    });
  }

  Future<bool> correctOccurrence({
    required String occurrenceId,
    required ActivityExecutionStatus correctedStatus,
    required String reason,
    double? correctedValue,
  }) async {
    final wired = _wiredServices();
    if (wired == null) return false;
    final res = await _runPersistedWrite(() {
      return wired.service.correctOccurrence(
        occurrenceId: occurrenceId,
        correctedStatus: correctedStatus,
        reason: reason,
        correctedValue: correctedValue,
        nowUtc: DateTime.now().toUtc(),
      );
    });
    return res != null;
  }

  Future<void> setArchived(String activityId, bool archived) async {
    final wired = _wiredServices();
    if (wired == null) return;
    await _runPersistedWrite(() {
      return wired.service.setActivityArchived(
        activityId: activityId,
        archived: archived,
        nowUtc: DateTime.now().toUtc(),
      );
    });
  }

  Future<void> setTrashed(String activityId, bool trashed) async {
    final wired = _wiredServices();
    if (wired == null) return;
    await _runPersistedWrite(() {
      return wired.service.setActivityTrashed(
        activityId: activityId,
        trashed: trashed,
        nowUtc: DateTime.now().toUtc(),
      );
    });
  }

  Future<void> purgePermanently(String activityId) async {
    final wired = _wiredServices();
    if (wired == null) return;
    await _runPersistedWrite(() async {
      await wired.repo.purgeActivityPermanently(activityId);
      if (state.selectedActivityId == activityId) {
        state = state.copyWith(
          clearSelectedActivity: true,
          clearSelectedDetail: true,
        );
      }
    });
  }

  Future<Category?> createCategory({
    required String name,
    String? parentId,
  }) async {
    final wired = _wiredServices();
    if (wired == null) return null;
    return _runPersistedWrite(() async {
      final cat = Category(
        id: _ids.nextId(),
        name: name,
        parentId: parentId,
        lifecycle: LifecycleMetadata.created(DateTime.now().toUtc()),
      );
      await wired.repo.saveCategory(cat);
      return cat;
    });
  }

  Future<Tag?> createTag({required String name}) async {
    final wired = _wiredServices();
    if (wired == null) return null;
    return _runPersistedWrite(() async {
      final tag = Tag(
        id: _ids.nextId(),
        name: name,
        createdAtUtc: DateTime.now().toUtc(),
      );
      await wired.repo.saveTag(tag);
      return tag;
    });
  }

  Future<CustomFieldDefinition?> createCustomField({
    required String name,
    required CustomFieldType fieldType,
  }) async {
    final wired = _wiredServices();
    if (wired == null) return null;
    return _runPersistedWrite(() async {
      final field = CustomFieldDefinition(
        id: _ids.nextId(),
        name: name,
        fieldType: fieldType,
        lifecycle: LifecycleMetadata.created(DateTime.now().toUtc()),
      );
      await wired.repo.saveCustomFieldDefinition(field);
      return field;
    });
  }
}

final activitiesControllerProvider =
    NotifierProvider<ActivitiesController, ActivitiesState>(
      ActivitiesController.new,
    );
