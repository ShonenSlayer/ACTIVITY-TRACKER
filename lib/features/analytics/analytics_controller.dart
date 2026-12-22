import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/goal.dart';
import 'package:activity_learning_tracker/domain/entities/learning.dart';
import 'package:activity_learning_tracker/domain/entities/project_task.dart';
import 'package:activity_learning_tracker/domain/entities/taxonomy.dart';
import 'package:activity_learning_tracker/domain/services/analytics_engine.dart';
import 'package:activity_learning_tracker/domain/services/analytics_report_codec.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_activity_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_calendar_reminder_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_goal_project_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_learning_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final class AnalyticsViewState {
  const AnalyticsViewState({
    this.isLoading = false,
    this.filter = const AnalyticsFilter(),
    this.report,
    this.categories = const [],
    this.tags = const [],
    this.goals = const [],
    this.projects = const [],
    this.learningItems = const [],
    this.activities = const [],
    this.errorMessage,
  });

  final bool isLoading;
  final AnalyticsFilter filter;
  final UnifiedAnalyticsReport? report;
  final List<Category> categories;
  final List<Tag> tags;
  final List<Goal> goals;
  final List<Project> projects;
  final List<LearningItem> learningItems;
  final List<ActivityDefinition> activities;
  final String? errorMessage;

  AnalyticsViewState copyWith({
    bool? isLoading,
    AnalyticsFilter? filter,
    UnifiedAnalyticsReport? report,
    List<Category>? categories,
    List<Tag>? tags,
    List<Goal>? goals,
    List<Project>? projects,
    List<LearningItem>? learningItems,
    List<ActivityDefinition>? activities,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AnalyticsViewState(
      isLoading: isLoading ?? this.isLoading,
      filter: filter ?? this.filter,
      report: report ?? this.report,
      categories: categories ?? this.categories,
      tags: tags ?? this.tags,
      goals: goals ?? this.goals,
      projects: projects ?? this.projects,
      learningItems: learningItems ?? this.learningItems,
      activities: activities ?? this.activities,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final class AnalyticsController extends Notifier<AnalyticsViewState> {
  @override
  AnalyticsViewState build() {
    final key = ref.watch(
      storageBootstrapProvider.select(
        (s) => (s.phase, s.database, s.analyticsEpoch),
      ),
    );
    if (key.$1 == StorageInitPhase.ready && key.$2 != null) {
      Future.microtask(reload);
      return AnalyticsViewState(
        isLoading: true,
        filter: stateOrDefaultFilter(),
      );
    }
    return const AnalyticsViewState();
  }

  AnalyticsFilter stateOrDefaultFilter() => const AnalyticsFilter();

  Future<void> reload() async {
    final db = ref.read(storageBootstrapProvider).database;
    if (db == null) return;
    final sharedService =
        ref.read(storageBootstrapProvider.notifier).activeAnalyticsService ??
        createAnalyticsService(db);

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      const ids = UuidV4Generator();
      final actRepo = DriftActivityRepository(db, ids);
      final learnRepo = DriftLearningRepository(db, ids);
      final planRepo = DriftGoalProjectRepository(db, ids);
      final calRepo = DriftCalendarReminderRepository(db);

      final calPrefs = await calRepo.loadPreferences();
      final effectiveFilter = AnalyticsFilter(
        preset: state.filter.preset,
        customStart: state.filter.customStart,
        customEnd: state.filter.customEnd,
        weekStartWeekday: calPrefs.weekStartWeekday,
        includeComparison: state.filter.includeComparison,
        moduleScope: state.filter.moduleScope,
        categoryId: state.filter.categoryId,
        tagId: state.filter.tagId,
        goalId: state.filter.goalId,
        projectId: state.filter.projectId,
        learningItemId: state.filter.learningItemId,
        activityId: state.filter.activityId,
        focusOnly: state.filter.focusOnly,
      );

      final nowLocal = DateTime.now();
      final today = LocalDate(nowLocal.year, nowLocal.month, nowLocal.day);
      final nowUtc = DateTime.now().toUtc();

      final report = await sharedService.computeReport(
        filter: effectiveFilter,
        today: today,
        nowUtc: nowUtc,
        displayTimezone: calPrefs.preferredTimezone,
      );

      final categories = await actRepo.listCategories();
      final tags = await actRepo.listTags();
      final goals = (await planRepo.listGoals())
          .where((g) => !g.isTemplate)
          .toList();
      final projects = await planRepo.listProjects();
      final learningItems = (await learnRepo.listLearningItems())
          .where((i) => !i.isTemplate)
          .toList();
      final activities = (await actRepo.listActivities())
          .where((a) => !a.isTemplate)
          .toList();

      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        filter: effectiveFilter,
        report: report,
        categories: categories,
        tags: tags,
        goals: goals,
        projects: projects,
        learningItems: learningItems,
        activities: activities,
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Unable to compute analytics: $e',
      );
    }
  }

  Future<void> updateFilter(AnalyticsFilter filter) async {
    state = state.copyWith(filter: filter);
    await reload();
  }

  String exportCsv() {
    final r = state.report;
    if (r == null) return '';
    return AnalyticsReportCodec.toCsvReport(r);
  }

  String exportJson() {
    final r = state.report;
    if (r == null) return '';
    return AnalyticsReportCodec.toJsonReport(r);
  }
}

final analyticsControllerProvider =
    NotifierProvider<AnalyticsController, AnalyticsViewState>(
      AnalyticsController.new,
    );
