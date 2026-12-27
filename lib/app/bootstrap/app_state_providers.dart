import 'dart:async' show unawaited;

import 'package:activity_learning_tracker/app/app_identity.dart';
import 'package:activity_learning_tracker/app/states/universal_state_widgets.dart';
import 'package:activity_learning_tracker/application/services/achievement_service.dart';
import 'package:activity_learning_tracker/application/services/ai_assistant_service.dart';
import 'package:activity_learning_tracker/application/services/analytics_service.dart';
import 'package:activity_learning_tracker/application/services/automation_engine_service.dart';
import 'package:activity_learning_tracker/application/services/backup_recovery_service.dart';
import 'package:activity_learning_tracker/application/services/calendar_reminder_service.dart';
import 'package:activity_learning_tracker/application/services/domain_services.dart';
import 'package:activity_learning_tracker/application/services/flashcard_srs_service.dart';
import 'package:activity_learning_tracker/application/services/focus_routine_service.dart';
import 'package:activity_learning_tracker/application/services/global_search_service.dart';
import 'package:activity_learning_tracker/application/services/notes_journal_service.dart';
import 'package:activity_learning_tracker/application/services/skill_competency_service.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/security/sensitive_data_redactor.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/ai_assistant.dart';
import 'package:activity_learning_tracker/domain/entities/automation.dart';
import 'package:activity_learning_tracker/domain/services/ai_provider_contract.dart';
import 'package:activity_learning_tracker/domain/services/analytics_engine.dart';
import 'package:activity_learning_tracker/domain/services/db_key_envelope_codec.dart';
import 'package:activity_learning_tracker/infrastructure/attachments/attachment_storage_adapter.dart';
import 'package:activity_learning_tracker/infrastructure/attachments/platform_file_picker_adapter.dart';
import 'package:activity_learning_tracker/infrastructure/audio/focus_audio_cue_adapter.dart';
import 'package:activity_learning_tracker/infrastructure/backup/backup_file_adapter.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart';
import 'package:activity_learning_tracker/infrastructure/database/connection/db_connection.dart';
import 'package:activity_learning_tracker/infrastructure/database/connection/platform_database_opener.dart';
import 'package:activity_learning_tracker/infrastructure/launcher/safe_external_launcher.dart';
import 'package:activity_learning_tracker/infrastructure/notifications/notification_platform_adapter.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_activity_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_ai_automation_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_backup_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_calendar_reminder_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_flashcard_achievement_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_focus_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_goal_project_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_learning_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_note_journal_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_preferences_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_routine_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_transaction_runner.dart';
import 'package:activity_learning_tracker/infrastructure/security/db_key_lifecycle.dart';
import 'package:activity_learning_tracker/infrastructure/security/flutter_secure_storage_adapter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

export 'package:activity_learning_tracker/app/bootstrap/theme_settings_provider.dart';

typedef PlatformDatabaseOpener = Future<DatabaseConnectionResult> Function({
  required String databaseName,
  String? nativeDirectoryPath,
  String? hexKey256,
});

/// Global epoch incremented whenever user activates Search shortcut or top-bar icon.
final class SearchFocusRequestNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void requestFocus() => state = state + 1;
}

final searchFocusRequestProvider =
    NotifierProvider<SearchFocusRequestNotifier, int>(
      SearchFocusRequestNotifier.new,
    );

/// Central identity provider (never hardcodes provisional brand names).
final appIdentityProvider = Provider<AppIdentityConfig>(
  (ref) => AppIdentityConfig.defaultConfig,
);

/// Optional platform database opener injected at startup (null in isolated widget tests).
final databaseOpenerProvider = Provider<PlatformDatabaseOpener?>((ref) => null);

/// Optional native storage directory override (for isolated integration tests).
final nativeDirectoryOverrideProvider = Provider<String?>((ref) => null);

/// Optional key-lifecycle manager override for native encryption verification tests.
final dbKeyLifecycleManagerProvider = Provider<DbKeyLifecycleManager?>(
  (ref) => null,
);

/// Tracks local storage initialization, lock state, and simulation flags.
enum StorageInitPhase { idle, loading, locked, ready, unavailable, error }

final class StorageBootstrapState {
  const StorageBootstrapState({
    this.phase = StorageInitPhase.idle,
    this.backendName = 'not_initialized',
    this.isDurable = true,
    this.isOfflineMode = false,
    this.isPermissionDenied = false,
    this.savePhase = PersistenceSavePhase.idle,
    this.errorMessage,
    this.securitySummary = const DatabaseSecuritySummary(),
    this.hydratedAppearance,
    this.persistedActivityCount,
    this.persistedLearningCount,
    this.persistedGoalCount,
    this.persistedNoteCount,
    this.activitySummary,
    this.learningSummary,
    this.recentCompletionTitles = const [],
    this.recentLearningSessionSummaries = const [],
    this.upcomingLearningTitles = const [],
    this.planningSummary,
    this.calendarSummary,
    this.focusSummary,
    this.notesSummary,
    this.todayAnalytics,
    this.attentionInsights = const [],
    this.analyticsEpoch = 0,
    this.dashboardGoalLines = const [],
    this.dashboardTaskUpcomingLines = const [],
    this.recentTaskCompletions = const [],
    this.recentFocusSummaries = const [],
    this.recentNoteSummaries = const [],
    this.database,
  });

  final StorageInitPhase phase;
  final String backendName;
  final bool isDurable;
  final bool isOfflineMode;
  final bool isPermissionDenied;
  final PersistenceSavePhase savePhase;
  final String? errorMessage;
  final DatabaseSecuritySummary securitySummary;
  final AppearancePreferencesRecord? hydratedAppearance;
  final int? persistedActivityCount;
  final int? persistedLearningCount;
  final int? persistedGoalCount;
  final int? persistedNoteCount;
  final ActivityReconciliationSummary? activitySummary;
  final LearningReconciliationSummary? learningSummary;
  final PlanningReconciliationSummary? planningSummary;
  final CalendarReconciliationSummary? calendarSummary;
  final FocusDashboardSummary? focusSummary;
  final NotesDashboardSummary? notesSummary;
  final UnifiedAnalyticsReport? todayAnalytics;
  final List<AttentionInsight> attentionInsights;
  final int analyticsEpoch;
  final List<String> recentCompletionTitles;
  final List<String> recentLearningSessionSummaries;
  final List<String> upcomingLearningTitles;
  final List<String> dashboardGoalLines;
  final List<String> dashboardTaskUpcomingLines;
  final List<String> recentTaskCompletions;
  final List<String> recentFocusSummaries;
  final List<String> recentNoteSummaries;
  final AppDatabase? database;

  StorageBootstrapState copyWith({
    StorageInitPhase? phase,
    String? backendName,
    bool? isDurable,
    bool? isOfflineMode,
    bool? isPermissionDenied,
    PersistenceSavePhase? savePhase,
    String? errorMessage,
    bool clearError = false,
    DatabaseSecuritySummary? securitySummary,
    AppearancePreferencesRecord? hydratedAppearance,
    int? persistedActivityCount,
    int? persistedLearningCount,
    int? persistedGoalCount,
    int? persistedNoteCount,
    ActivityReconciliationSummary? activitySummary,
    LearningReconciliationSummary? learningSummary,
    PlanningReconciliationSummary? planningSummary,
    CalendarReconciliationSummary? calendarSummary,
    FocusDashboardSummary? focusSummary,
    NotesDashboardSummary? notesSummary,
    UnifiedAnalyticsReport? todayAnalytics,
    List<AttentionInsight>? attentionInsights,
    int? analyticsEpoch,
    List<String>? recentCompletionTitles,
    List<String>? recentLearningSessionSummaries,
    List<String>? upcomingLearningTitles,
    List<String>? dashboardGoalLines,
    List<String>? dashboardTaskUpcomingLines,
    List<String>? recentTaskCompletions,
    List<String>? recentFocusSummaries,
    List<String>? recentNoteSummaries,
    bool clearDatabase = false,
    AppDatabase? database,
  }) {
    return StorageBootstrapState(
      phase: phase ?? this.phase,
      backendName: backendName ?? this.backendName,
      isDurable: isDurable ?? this.isDurable,
      isOfflineMode: isOfflineMode ?? this.isOfflineMode,
      isPermissionDenied: isPermissionDenied ?? this.isPermissionDenied,
      savePhase: savePhase ?? this.savePhase,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      securitySummary: securitySummary ?? this.securitySummary,
      hydratedAppearance: hydratedAppearance ?? this.hydratedAppearance,
      persistedActivityCount:
          persistedActivityCount ?? this.persistedActivityCount,
      persistedLearningCount:
          persistedLearningCount ?? this.persistedLearningCount,
      persistedGoalCount: persistedGoalCount ?? this.persistedGoalCount,
      persistedNoteCount: persistedNoteCount ?? this.persistedNoteCount,
      activitySummary: activitySummary ?? this.activitySummary,
      learningSummary: learningSummary ?? this.learningSummary,
      planningSummary: planningSummary ?? this.planningSummary,
      calendarSummary: calendarSummary ?? this.calendarSummary,
      focusSummary: focusSummary ?? this.focusSummary,
      notesSummary: notesSummary ?? this.notesSummary,
      todayAnalytics: todayAnalytics ?? this.todayAnalytics,
      attentionInsights: attentionInsights ?? this.attentionInsights,
      analyticsEpoch: analyticsEpoch ?? this.analyticsEpoch,
      recentCompletionTitles:
          recentCompletionTitles ?? this.recentCompletionTitles,
      recentLearningSessionSummaries:
          recentLearningSessionSummaries ?? this.recentLearningSessionSummaries,
      upcomingLearningTitles:
          upcomingLearningTitles ?? this.upcomingLearningTitles,
      dashboardGoalLines: dashboardGoalLines ?? this.dashboardGoalLines,
      dashboardTaskUpcomingLines:
          dashboardTaskUpcomingLines ?? this.dashboardTaskUpcomingLines,
      recentTaskCompletions:
          recentTaskCompletions ?? this.recentTaskCompletions,
      recentFocusSummaries: recentFocusSummaries ?? this.recentFocusSummaries,
      recentNoteSummaries: recentNoteSummaries ?? this.recentNoteSummaries,
      database: clearDatabase ? null : (database ?? this.database),
    );
  }
}

final class StorageBootstrapNotifier extends Notifier<StorageBootstrapState> {
  AppDatabase? _activeDb;
  AnalyticsService? _analyticsService;
  String? _activeHexKey256;

  AnalyticsService? get activeAnalyticsService => _analyticsService;

  @override
  StorageBootstrapState build() {
    ref.onDispose(() {
      final db = _activeDb;
      _activeDb = null;
      _activeHexKey256 = null;
      if (db != null) {
        unawaited(db.close());
      }
    });
    return const StorageBootstrapState();
  }

  DbKeyLifecycleManager? _resolveLifecycleIfEnabled(
    PlatformDatabaseOpener opener,
  ) {
    final overrideMgr = ref.read(dbKeyLifecycleManagerProvider);
    if (overrideMgr != null) {
      return overrideMgr;
    }
    final customDir = ref.read(nativeDirectoryOverrideProvider);
    if (identical(opener, openPlatformDatabase) || customDir != null) {
      final mgr = createDbKeyLifecycleManager();
      return mgr.isPlatformSupported ? mgr : null;
    }
    return null;
  }

  Future<void> initialize({
    String? passphrase,
    String? recoveryHexKey256,
  }) async {
    final opener = ref.read(databaseOpenerProvider);
    if (opener == null) {
      state = state.copyWith(
        phase: StorageInitPhase.idle,
        backendName: 'shell_no_opener',
        isDurable: true,
        clearError: true,
      );
      return;
    }

    state = state.copyWith(phase: StorageInitPhase.loading, clearError: true);
    try {
      final nativeDir = ref.read(nativeDirectoryOverrideProvider);
      final lifecycle = _resolveLifecycleIfEnabled(opener);
      String? resolvedHexKey;
      DbStartupResolution? keyResolution;

      if (lifecycle != null) {
        keyResolution = await lifecycle.resolveStartupOpen(
          databaseName: 'alt_main_db',
          nativeDirectoryPath: nativeDir,
          passphrase: passphrase,
          recoveryHexKey256: recoveryHexKey256,
        );
        if (!keyResolution.canOpenDatabase) {
          _activeHexKey256 = null;
          final prevDb = _activeDb;
          _activeDb = null;
          _analyticsService = null;
          if (prevDb != null) {
            await prevDb.close();
          }
          state = state.copyWith(
            phase: StorageInitPhase.locked,
            isDurable: true,
            clearDatabase: true,
            securitySummary: keyResolution.toSafeSummary(),
            errorMessage: keyResolution.message,
          );
          return;
        }
        resolvedHexKey = keyResolution.hexKey256;
      }

      _activeHexKey256 = resolvedHexKey;
      final conn = await opener(
        databaseName: 'alt_main_db',
        nativeDirectoryPath: nativeDir,
        hexKey256: resolvedHexKey,
      );
      final db = AppDatabase(conn.executor);
      final prevDb = _activeDb;
      _activeDb = db;
      _analyticsService = createAnalyticsService(db);
      if (prevDb != null && !identical(prevDb, db)) {
        unawaited(prevDb.close());
      }
      final hydratedAppearance = await DriftPreferencesRepository(db)
          .loadAppearancePreferences();
      final bootNowUtc = DateTime.now().toUtc();
      await createDomainFoundationService(db)
          .recoverInterruptedActivitySessionsOnStartup(bootNowUtc);
      final focusService = createFocusRoutineService(db);
      await focusService.recoverInterruptedFocusOnStartup(bootNowUtc);
      await focusService.recoverInterruptedRoutinesOnStartup(bootNowUtc);
      final metrics = await _loadMetrics(db, _analyticsService!);
      // Verify actual cipher activation post-open when native encryption is enabled.
      final actualCipher = conn.readCipherName?.call();
      final summary = keyResolution != null
          ? keyResolution.toSafeSummary(cipherName: actualCipher)
          : DatabaseSecuritySummary(
              supportedOnPlatform: conn.encryptionActive,
              encryptionActive: conn.encryptionActive,
              mode: conn.encryptionActive
                  ? DbProtectionMode.osProtected
                  : DbProtectionMode.legacyUnencrypted,
              cipherName: actualCipher,
              status: conn.encryptionActive
                  ? DbStartupStatus.readyEncrypted
                  : DbStartupStatus.notApplicable,
            );
      // Defer background auto-backup and scheduled automation until initial metrics are ready.
      final notificationAdapter = ref.read(notificationAdapterProvider);
      unawaited(
        createBackupRecoveryService(
              db,
              analyticsService: _analyticsService,
              notificationAdapter: notificationAdapter,
              isDatabaseEncrypted: conn.encryptionActive,
              databaseHexKey256Provider: () => _activeHexKey256,
            )
            .runAutoBackupIfDue(nowUtc: bootNowUtc, passphrase: passphrase)
            .catchError((_) => null),
      );
      unawaited(
        createAutomationEngineService(
              db,
              analyticsService: _analyticsService,
              notificationAdapter: notificationAdapter,
            )
            .evaluateDueScheduledRulesOnForeground(nowUtc: bootNowUtc)
            .catchError((_) => const <AutomationExecutionRecord>[]),
      );
      state = state.copyWith(
        phase: StorageInitPhase.ready,
        backendName: conn.backendName,
        isDurable: conn.isDurable,
        securitySummary: summary,
        hydratedAppearance: hydratedAppearance,
        persistedActivityCount: metrics.activityCount,
        persistedLearningCount: metrics.learningCount,
        persistedGoalCount: metrics.goalCount,
        persistedNoteCount: metrics.noteCount,
        activitySummary: metrics.activitySummary,
        learningSummary: metrics.learningSummary,
        planningSummary: metrics.planningSummary,
        calendarSummary: metrics.calendarSummary,
        focusSummary: metrics.focusSummary,
        notesSummary: metrics.notesSummary,
        todayAnalytics: metrics.todayAnalytics,
        attentionInsights: metrics.attentionInsights,
        analyticsEpoch: state.analyticsEpoch + 1,
        recentCompletionTitles: metrics.recentTitles,
        recentLearningSessionSummaries: metrics.recentLearningSessions,
        upcomingLearningTitles: metrics.upcomingLearning,
        dashboardGoalLines: metrics.goalLines,
        dashboardTaskUpcomingLines: metrics.taskUpcomingLines,
        recentTaskCompletions: metrics.recentTaskCompletions,
        recentFocusSummaries: metrics.recentFocusSummaries,
        recentNoteSummaries: metrics.recentNoteSummaries,
        database: db,
        clearError: true,
      );
    } catch (e) {
      _activeHexKey256 = null;
      state = state.copyWith(
        phase: StorageInitPhase.error,
        isDurable: false,
        clearDatabase: true,
        errorMessage: SensitiveDataRedactor.redactError(e),
      );
    }
  }

  /// Attempts unlock with a user passphrase without silently falling back to plaintext.
  Future<void> unlockWithPassphrase(String passphrase) =>
      initialize(passphrase: passphrase);

  /// Attempts recovery unlock using an exported 64-character hex recovery key.
  Future<void> unlockWithRecoveryKey(
    String recoveryHexKey256, {
    String? newPassphrase,
  }) => initialize(
    passphrase: newPassphrase,
    recoveryHexKey256: recoveryHexKey256,
  );

  /// Clears in-memory key material, closes SQLite, and enters lock screen state.
  Future<void> lockDatabase() async {
    _activeHexKey256 = null;
    final db = _activeDb;
    _activeDb = null;
    _analyticsService = null;
    if (db != null) {
      await db.close();
    }
    final nextMode =
        state.securitySummary.mode == DbProtectionMode.legacyUnencrypted
        ? DbProtectionMode.passphrase
        : state.securitySummary.mode;
    state = StorageBootstrapState(
      phase: StorageInitPhase.locked,
      backendName: state.backendName,
      isDurable: state.isDurable,
      isOfflineMode: state.isOfflineMode,
      isPermissionDenied: state.isPermissionDenied,
      securitySummary: DatabaseSecuritySummary(
        supportedOnPlatform: state.securitySummary.supportedOnPlatform,
        encryptionActive: false,
        mode: nextMode,
        osKeyProtectorAvailable: state.securitySummary.osKeyProtectorAvailable,
        keyId: state.securitySummary.keyId,
        status: nextMode == DbProtectionMode.passphrase
            ? DbStartupStatus.passphraseRequired
            : DbStartupStatus.osKeyUnavailable,
        statusMessage: 'Workspace locked by user.',
      ),
    );
  }

  /// Upgrades an existing legacy unencrypted database to encrypted `sqlite3mc`
  /// atomically, reopening immediately with verified encryption.
  Future<void> enableEncryptionOnLegacyDatabase({
    required DbProtectionMode targetMode,
    String? passphrase,
  }) async {
    final opener = ref.read(databaseOpenerProvider);
    if (opener == null) return;
    final lifecycle = _resolveLifecycleIfEnabled(opener);
    if (lifecycle == null) return;

    final nativeDir = ref.read(nativeDirectoryOverrideProvider);
    final db = _activeDb;
    _activeDb = null;
    _analyticsService = null;
    if (db != null) {
      await db.close();
    }
    try {
      await lifecycle.encryptPlaintextDatabase(
        databaseName: 'alt_main_db',
        targetMode: targetMode,
        nativeDirectoryPath: nativeDir,
        passphrase: passphrase,
      );
    } catch (_) {
      // Reopen the rolled-back legacy database cleanly so state.database never
      // retains a closed AppDatabase instance when modal upgrade errors out.
      await initialize();
      rethrow;
    }
    await initialize(passphrase: passphrase);
  }

  /// Switches key protection mode (`osProtected <-> passphrase`) or rotates passphrase
  /// for the currently unlocked encrypted database without altering DB pages.
  Future<void> switchEncryptionProtection({
    required DbProtectionMode targetMode,
    String? newPassphrase,
  }) async {
    final opener = ref.read(databaseOpenerProvider);
    if (opener == null) return;
    final lifecycle = _resolveLifecycleIfEnabled(opener);
    final activeKey = _activeHexKey256;
    if (lifecycle == null || activeKey == null) {
      throw StateError('No active unlocked encrypted key is present.');
    }
    final nativeDir = ref.read(nativeDirectoryOverrideProvider);
    final resolution = await lifecycle.switchProtectionMode(
      databaseName: 'alt_main_db',
      currentHexKey256: activeKey,
      targetMode: targetMode,
      nativeDirectoryPath: nativeDir,
      newPassphrase: newPassphrase,
    );
    state = state.copyWith(
      securitySummary: resolution.toSafeSummary(
        cipherName: state.securitySummary.cipherName,
      ),
    );
  }

  /// Returns the current 256-bit DEK only on explicit user recovery confirmation;
  /// never stored in logs or immutable state objects.
  String? revealRecoveryHexKeyIfUnlocked() => _activeHexKey256;

  /// Refreshes reconciled counts from the open database after domain mutations
  /// and invalidates any cached analytics reports cleanly.
  Future<void> refreshMetrics() async {
    final db = _activeDb;
    if (db == null || state.phase != StorageInitPhase.ready) return;
    final analyticsSvc = _analyticsService ??= createAnalyticsService(db);
    analyticsSvc.invalidateCache();
    final metrics = await _loadMetrics(db, analyticsSvc);
    state = state.copyWith(
      persistedActivityCount: metrics.activityCount,
      persistedLearningCount: metrics.learningCount,
      persistedGoalCount: metrics.goalCount,
      persistedNoteCount: metrics.noteCount,
      activitySummary: metrics.activitySummary,
      learningSummary: metrics.learningSummary,
      planningSummary: metrics.planningSummary,
      calendarSummary: metrics.calendarSummary,
      focusSummary: metrics.focusSummary,
      notesSummary: metrics.notesSummary,
      todayAnalytics: metrics.todayAnalytics,
      attentionInsights: metrics.attentionInsights,
      analyticsEpoch: state.analyticsEpoch + 1,
      recentCompletionTitles: metrics.recentTitles,
      recentLearningSessionSummaries: metrics.recentLearningSessions,
      upcomingLearningTitles: metrics.upcomingLearning,
      dashboardGoalLines: metrics.goalLines,
      dashboardTaskUpcomingLines: metrics.taskUpcomingLines,
      recentTaskCompletions: metrics.recentTaskCompletions,
      recentFocusSummaries: metrics.recentFocusSummaries,
      recentNoteSummaries: metrics.recentNoteSummaries,
    );
  }

  Future<
    ({
      int activityCount,
      int learningCount,
      int goalCount,
      int noteCount,
      ActivityReconciliationSummary activitySummary,
      LearningReconciliationSummary learningSummary,
      PlanningReconciliationSummary planningSummary,
      CalendarReconciliationSummary calendarSummary,
      FocusDashboardSummary focusSummary,
      NotesDashboardSummary notesSummary,
      UnifiedAnalyticsReport todayAnalytics,
      List<AttentionInsight> attentionInsights,
      List<String> recentTitles,
      List<String> recentLearningSessions,
      List<String> upcomingLearning,
      List<String> goalLines,
      List<String> taskUpcomingLines,
      List<String> recentTaskCompletions,
      List<String> recentFocusSummaries,
      List<String> recentNoteSummaries,
    })
  >
  _loadMetrics(AppDatabase db, AnalyticsService analyticsService) async {
    const ids = UuidV4Generator();
    final activityRepo = DriftActivityRepository(db, ids);
    final learningRepo = DriftLearningRepository(db, ids);
    final planningRepo = DriftGoalProjectRepository(db, ids);
    final focusRepo = DriftFocusRepository(db, ids);
    final service = createDomainFoundationService(db);
    final calService = createCalendarReminderService(
      db,
      platformAdapter: ref.read(notificationAdapterProvider),
    );
    final focusService = createFocusRoutineService(db);
    final notesService = createNotesJournalService(db);
    final nowUtc = DateTime.now().toUtc();
    final nowLocal = DateTime.now();
    final today = LocalDate(nowLocal.year, nowLocal.month, nowLocal.day);
    await calService.reconcileAndRecover(nowUtc);
    final (
      (
        activitySummary,
        learningSummary,
        planningSummary,
        calendarSummary,
        focusSummary,
        notesSummary,
        todayAnalytics,
        attentionInsights,
      ),
      (
        focusSessions,
        events,
        learningItems,
        learningSessions,
        allGoals,
        tasks,
        taskCompletions,
      ),
    ) = await (
      (
        service.computeActivityReconciliation(today: today),
        service.computeLearningReconciliation(),
        service.computePlanningReconciliation(today: today, nowUtc: nowUtc),
        calService.computeCalendarReconciliation(today: today, nowUtc: nowUtc),
        focusService.computeDashboardSummary(today: today, nowUtc: nowUtc),
        notesService.computeDashboardSummary(),
        analyticsService.computeReport(
          filter: const AnalyticsFilter(preset: AnalyticsDateRangePreset.today),
          today: today,
          nowUtc: nowUtc,
        ),
        analyticsService.computeAttentionInsights(today: today, nowUtc: nowUtc),
      ).wait,
      (
        focusRepo.listAllFocusSessions(),
        activityRepo.listAllCompletionEvents(),
        learningRepo.listLearningItems(),
        learningRepo.listAllLearningSessions(),
        planningRepo.listGoals(),
        planningRepo.listTasks(),
        planningRepo.listTaskCompletionEvents(),
      ).wait,
    ).wait;
    final goals = allGoals.where((g) => !g.isTemplate).toList();
    final itemTitleById = {for (final i in learningItems) i.id: i.title};
    final recentNoteSummaries = [
      ...notesSummary.recentJournalLines,
      ...notesSummary.recentNoteLines,
    ].take(4).toList();
    final recentFocusSummaries = focusSessions
        .take(4)
        .map(
          (f) =>
              'Focus: ${f.title} — ${f.verifiedActiveDuration.inMinutes}m verified (${f.status.name})',
        )
        .toList();
    final noteCount =
        notesSummary.totalNotesCount + notesSummary.journalEntriesCount;
    final upcomingLearning = learningItems
        .where((i) => !i.isTemplate && i.status.name != 'completed')
        .take(4)
        .map((i) => '${i.title} (${i.displayTypeLabel}, ${i.status.name})')
        .toList();
    final recentLearningSessions = learningSessions.take(4).map((s) {
      final title = itemTitleById[s.learningItemId] ?? 'Learning item';
      final mode = s.isRevision ? 'Revision' : 'Study';
      return '$mode: $title — ${s.duration.inMinutes}m (${s.status.name})';
    }).toList();
    final goalLines = <String>[];
    for (final g in goals.take(3)) {
      final eval = await service.evaluateGoalProgressSummary(g.id);
      goalLines.add('${g.title}: ${eval.explanation}');
    }
    final openTasks = tasks
        .where(
          (t) => t.status.name != 'completed' && t.status.name != 'cancelled',
        )
        .toList();
    final taskUpcomingLines = openTasks.take(4).map((t) {
      final over = t.isOverdueAt(nowUtc) ? 'OVERDUE • ' : '';
      final when =
          t.scheduledDate?.toIsoDate() ??
          (t.deadlineUtc == null
              ? 'unscheduled'
              : t.deadlineUtc!.toLocal().toIso8601String().substring(0, 10));
      return '$over${t.title} [${t.priority.name}, $when]';
    }).toList();
    final recentTaskCompletions = taskCompletions
        .take(4)
        .map((c) => 'Task done: ${c.titleSnapshot}')
        .toList();
    return (
      activityCount: activitySummary.activeCount,
      learningCount: learningSummary.activeItemsCount,
      goalCount: planningSummary.activeGoalsCount,
      noteCount: noteCount,
      activitySummary: activitySummary,
      learningSummary: learningSummary,
      planningSummary: planningSummary,
      calendarSummary: calendarSummary,
      focusSummary: focusSummary,
      notesSummary: notesSummary,
      todayAnalytics: todayAnalytics,
      attentionInsights: attentionInsights,
      recentTitles: events
          .take(4)
          .map(
            (e) => e.numericValue == null
                ? '${e.titleSnapshot} (${e.unitSnapshot})'
                : '${e.titleSnapshot}: ${e.numericValue} ${e.unitSnapshot}',
          )
          .toList(),
      recentLearningSessions: recentLearningSessions,
      upcomingLearning: upcomingLearning,
      goalLines: goalLines,
      taskUpcomingLines: taskUpcomingLines,
      recentTaskCompletions: recentTaskCompletions,
      recentFocusSummaries: recentFocusSummaries,
      recentNoteSummaries: recentNoteSummaries,
    );
  }

  void setOfflineMode(bool offline) =>
      state = state.copyWith(isOfflineMode: offline);

  void setPermissionDenied(bool denied) =>
      state = state.copyWith(isPermissionDenied: denied);

  void simulateNonDurableFallback(bool nonDurable) => state = state.copyWith(
    isDurable: !nonDurable,
    backendName: nonDurable ? 'wasm:inMemory (simulated)' : 'local_verified',
  );

  void setSavePhase(PersistenceSavePhase phase, {String? errorDetail}) {
    state = state.copyWith(
      savePhase: phase,
      errorMessage: errorDetail == null
          ? null
          : SensitiveDataRedactor.redactText(errorDetail),
    );
  }
}

final storageBootstrapProvider =
    NotifierProvider<StorageBootstrapNotifier, StorageBootstrapState>(
      StorageBootstrapNotifier.new,
    );

/// Shared factory creating a transaction-wired [DomainFoundationService].
DomainFoundationService createDomainFoundationService(AppDatabase db) {
  const ids = UuidV4Generator();
  return DomainFoundationService(
    tx: DriftTransactionRunner(db),
    ids: ids,
    activities: DriftActivityRepository(db, ids),
    learning: DriftLearningRepository(db, ids),
    planning: DriftGoalProjectRepository(db),
  );
}

/// Shared factory creating a transaction-wired [CalendarReminderService].
CalendarReminderService createCalendarReminderService(
  AppDatabase db, {
  NotificationPlatformAdapter? platformAdapter,
}) {
  const ids = UuidV4Generator();
  return CalendarReminderService(
    tx: DriftTransactionRunner(db),
    ids: ids,
    calendarRepo: DriftCalendarReminderRepository(db, ids),
    activities: DriftActivityRepository(db, ids),
    learning: DriftLearningRepository(db, ids),
    planning: DriftGoalProjectRepository(db, ids),
    focus: DriftFocusRepository(db, ids),
    routines: DriftRoutineRepository(db, ids),
    notes: DriftNoteJournalRepository(db, ids),
    platformAdapter: platformAdapter ?? createDefaultNotificationAdapter(),
  );
}

/// Shared factory creating a transaction-wired [NotesJournalService].
NotesJournalService createNotesJournalService(
  AppDatabase db, {
  AttachmentStorageAdapter? attachmentStorage,
}) {
  const ids = UuidV4Generator();
  return NotesJournalService(
    tx: DriftTransactionRunner(db),
    ids: ids,
    notesRepo: DriftNoteJournalRepository(db, ids),
    activityRepo: DriftActivityRepository(db, ids),
    attachmentStorage: attachmentStorage ?? createAttachmentStorageAdapter(),
  );
}

/// Shared factory creating a transaction-wired [FocusRoutineService].
FocusRoutineService createFocusRoutineService(AppDatabase db) {
  const ids = UuidV4Generator();
  return FocusRoutineService(
    tx: DriftTransactionRunner(db),
    ids: ids,
    focusRepo: DriftFocusRepository(db, ids),
    routineRepo: DriftRoutineRepository(db, ids),
    activities: DriftActivityRepository(db, ids),
    learning: DriftLearningRepository(db, ids),
    planning: DriftGoalProjectRepository(db, ids),
  );
}

/// Shared factory creating a unified [GlobalSearchService].
GlobalSearchService createGlobalSearchService(AppDatabase db) {
  const ids = UuidV4Generator();
  return GlobalSearchService(
    activities: DriftActivityRepository(db, ids),
    learning: DriftLearningRepository(db, ids),
    planning: DriftGoalProjectRepository(db, ids),
    calendarRepo: DriftCalendarReminderRepository(db, ids),
    focusRepo: DriftFocusRepository(db, ids),
    routineRepo: DriftRoutineRepository(db, ids),
    notesRepo: DriftNoteJournalRepository(db, ids),
    flashcards: DriftFlashcardRepository(db, ids),
  );
}

/// Shared factory creating a unified cached [AnalyticsService].
AnalyticsService createAnalyticsService(AppDatabase db) {
  const ids = UuidV4Generator();
  return AnalyticsService(
    activities: DriftActivityRepository(db, ids),
    learning: DriftLearningRepository(db, ids),
    planning: DriftGoalProjectRepository(db, ids),
    calendarRepo: DriftCalendarReminderRepository(db, ids),
    focusRepo: DriftFocusRepository(db, ids),
    routineRepo: DriftRoutineRepository(db, ids),
    notesRepo: DriftNoteJournalRepository(db, ids),
    flashcardsRepo: DriftFlashcardRepository(db, ids),
    achievementsRepo: DriftAchievementRepository(db),
  );
}

/// Shared factory creating [FlashcardSrsService] for Learning Center SRS decks & queues.
FlashcardSrsService createFlashcardSrsService(AppDatabase db) {
  const ids = UuidV4Generator();
  return FlashcardSrsService(
    flashcards: DriftFlashcardRepository(db, ids),
    learning: DriftLearningRepository(db, ids),
    calendarRepo: DriftCalendarReminderRepository(db, ids),
    ids: ids,
  );
}

/// Shared factory creating [SkillCompetencyService] for rubrics & verified competency matrix.
SkillCompetencyService createSkillCompetencyService(AppDatabase db) {
  const ids = UuidV4Generator();
  return SkillCompetencyService(
    tx: DriftTransactionRunner(db),
    learning: DriftLearningRepository(db, ids),
    ids: ids,
  );
}

/// Shared factory creating [AchievementService] for non-manipulative opt-out milestones.
AchievementService createAchievementService(AppDatabase db) {
  const ids = UuidV4Generator();
  return AchievementService(
    achievements: DriftAchievementRepository(db),
    learning: DriftLearningRepository(db, ids),
    flashcards: DriftFlashcardRepository(db, ids),
    planning: DriftGoalProjectRepository(db, ids),
    notes: DriftNoteJournalRepository(db, ids),
    backupRepo: DriftBackupRepository(db),
    ids: ids,
  );
}

/// Shared factory creating a transaction-wired [BackupRecoveryService].
BackupRecoveryService createBackupRecoveryService(
  AppDatabase db, {
  AnalyticsService? analyticsService,
  BackupFileAdapter? fileAdapter,
  AttachmentStorageAdapter? attachmentStorage,
  NotificationPlatformAdapter? notificationAdapter,
  bool isDatabaseEncrypted = false,
  String? Function()? databaseHexKey256Provider,
}) {
  const ids = UuidV4Generator();
  return BackupRecoveryService(
    db: db,
    ids: ids,
    fileAdapter: fileAdapter ?? createBackupFileAdapter(),
    attachmentStorage: attachmentStorage ?? createAttachmentStorageAdapter(),
    foundationService: createDomainFoundationService(db),
    activityRepo: DriftActivityRepository(db, ids),
    planningRepo: DriftGoalProjectRepository(db, ids),
    calendarService: createCalendarReminderService(
      db,
      platformAdapter: notificationAdapter,
    ),
    notesService: createNotesJournalService(db),
    analyticsService: analyticsService ?? createAnalyticsService(db),
    isDatabaseEncrypted: isDatabaseEncrypted,
    databaseHexKey256Provider: databaseHexKey256Provider,
  );
}

/// Ephemeral in-memory vault holding user-supplied API keys strictly in RAM.
final aiSessionKeyVaultProvider = Provider<AiSessionKeyVault>((ref) {
  final vault = AiSessionKeyVault();
  ref.onDispose(vault.clearAll);
  return vault;
});

/// Optional override map injected in tests to exercise provider behaviors deterministically.
final aiProviderOverridesProvider =
    Provider<Map<AiProviderKind, AiProviderAdapter>?>((ref) => null);

/// Shared factory creating the optional privacy-gated [AiAssistantService].
AiAssistantService createAiAssistantService(
  AppDatabase db, {
  required AiSessionKeyVault keyVault,
  AnalyticsService? analyticsService,
  Map<AiProviderKind, AiProviderAdapter>? providerOverrides,
}) {
  const ids = UuidV4Generator();
  return AiAssistantService(
    repo: DriftAiAutomationRepository(db),
    foundation: createDomainFoundationService(db),
    notesRepo: DriftNoteJournalRepository(db, ids),
    focusService: createFocusRoutineService(db),
    analyticsService: analyticsService ?? createAnalyticsService(db),
    keyVault: keyVault,
    ids: ids,
    providerOverrides: providerOverrides,
  );
}

/// Shared factory creating the deterministic AI-independent [AutomationEngineService].
AutomationEngineService createAutomationEngineService(
  AppDatabase db, {
  AnalyticsService? analyticsService,
  NotificationPlatformAdapter? notificationAdapter,
}) {
  const ids = UuidV4Generator();
  return AutomationEngineService(
    repo: DriftAiAutomationRepository(db),
    foundation: createDomainFoundationService(db),
    calendarService: createCalendarReminderService(
      db,
      platformAdapter: notificationAdapter,
    ),
    focusService: createFocusRoutineService(db),
    analyticsService: analyticsService ?? createAnalyticsService(db),
    ids: ids,
  );
}

/// Non-throwing helper dispatching deterministic domain events to enabled automation rules.
Future<void> dispatchAutomationTrigger(
  Ref ref, {
  required AutomationTriggerType triggerType,
  required String triggerEventId,
  Map<String, dynamic> eventContext = const {},
}) async {
  try {
    final storage = ref.read(storageBootstrapProvider);
    final db = storage.database;
    if (db == null) return;
    final analytics = ref
        .read(storageBootstrapProvider.notifier)
        .activeAnalyticsService;
    await createAutomationEngineService(
      db,
      analyticsService: analytics,
      notificationAdapter: ref.read(notificationAdapterProvider),
    ).dispatchEvent(
      triggerType: triggerType,
      triggerEventId: triggerEventId,
      eventContext: eventContext,
    );
  } catch (_) {}
}

/// Canonical IDs for the 10 configurable dashboard widgets.
enum DashboardWidgetId {
  dailyOverview('Daily overview', 'Summary of your plan and storage health'),
  quickActions('Quick actions', 'Entry points for planned core workflows'),
  todayActivities(
    "Today's activities",
    'Scheduled activities and completion status',
  ),
  upcomingSchedule('Upcoming schedule', 'Chronological agenda preview'),
  learningProgress(
    'Learning progress',
    'Active courses, lessons, and revision',
  ),
  tasksAndDeadlines('Tasks and deadlines', 'Prioritized project work'),
  goals('Goals', 'Long-term and short-term milestone tracking'),
  focusSessions('Focus sessions', 'Timestamped active focus summary'),
  habits('Habits', 'Calm habit cadence overview'),
  recentActivity('Recent activity', 'Latest recorded domain changes');

  const DashboardWidgetId(this.title, this.subtitle);

  final String title;
  final String subtitle;
}

enum DashboardWidgetSize {
  compact('Compact'),
  standard('Standard'),
  wide('Wide');

  const DashboardWidgetSize(this.label);
  final String label;

  static DashboardWidgetSize parse(
    String? raw, {
    DashboardWidgetSize fallback = DashboardWidgetSize.standard,
  }) {
    for (final v in DashboardWidgetSize.values) {
      if (v.name == raw) return v;
    }
    return fallback;
  }
}

final class DashboardWidgetPlacement {
  const DashboardWidgetPlacement({
    required this.id,
    this.visible = true,
    this.size = DashboardWidgetSize.standard,
  });

  final DashboardWidgetId id;
  final bool visible;
  final DashboardWidgetSize size;

  bool get wideSpan => size == DashboardWidgetSize.wide;

  DashboardWidgetPlacement copyWith({
    bool? visible,
    DashboardWidgetSize? size,
    bool? wideSpan,
  }) {
    final nextSize =
        size ??
        (wideSpan == null
            ? this.size
            : (wideSpan
                  ? DashboardWidgetSize.wide
                  : DashboardWidgetSize.standard));
    return DashboardWidgetPlacement(
      id: id,
      visible: visible ?? this.visible,
      size: nextSize,
    );
  }
}

final class DashboardLayoutState {
  const DashboardLayoutState({
    required this.widgets,
    this.showSamplePreview = false,
  });

  factory DashboardLayoutState.defaults() => DashboardLayoutState(
    widgets: [
      for (final id in DashboardWidgetId.values)
        DashboardWidgetPlacement(
          id: id,
          visible: true,
          size:
              (id == DashboardWidgetId.dailyOverview ||
                  id == DashboardWidgetId.quickActions)
              ? DashboardWidgetSize.wide
              : DashboardWidgetSize.standard,
        ),
    ],
  );

  final List<DashboardWidgetPlacement> widgets;
  final bool showSamplePreview;

  DashboardLayoutState copyWith({
    List<DashboardWidgetPlacement>? widgets,
    bool? showSamplePreview,
  }) {
    return DashboardLayoutState(
      widgets: widgets ?? this.widgets,
      showSamplePreview: showSamplePreview ?? this.showSamplePreview,
    );
  }
}

final class DashboardLayoutNotifier extends Notifier<DashboardLayoutState> {
  AppDatabase? _loadedForDb;

  @override
  DashboardLayoutState build() {
    ref.listen<AppDatabase?>(
      storageBootstrapProvider.select((s) => s.database),
      (prev, next) {
        if (next != null && !identical(next, _loadedForDb)) {
          _loadedForDb = next;
          unawaited(_loadFromDb(next));
        }
      },
    );
    final currentDb = ref.read(storageBootstrapProvider).database;
    if (currentDb != null && !identical(currentDb, _loadedForDb)) {
      _loadedForDb = currentDb;
      unawaited(Future.microtask(() => _loadFromDb(currentDb)));
    }
    return DashboardLayoutState.defaults();
  }

  Future<void> _loadFromDb(AppDatabase db) async {
    final rec = await DriftPreferencesRepository(db).loadDashboardPreferences();
    if (!ref.mounted || rec == null) return;
    if (rec.widgetOrder.isEmpty &&
        rec.hiddenWidgetIds.isEmpty &&
        rec.wideWidgetIds.isEmpty &&
        rec.widgetSizes.isEmpty &&
        !rec.showSamplePreview) {
      return;
    }
    final defaults = DashboardLayoutState.defaults();
    final byId = {for (final w in defaults.widgets) w.id.name: w.id};
    DashboardWidgetSize resolveSize(DashboardWidgetId id) {
      final explicit = rec.widgetSizes[id.name];
      if (explicit != null) {
        return DashboardWidgetSize.parse(explicit);
      }
      if (rec.wideWidgetIds.isNotEmpty) {
        return rec.wideWidgetIds.contains(id.name)
            ? DashboardWidgetSize.wide
            : DashboardWidgetSize.standard;
      }
      return (id == DashboardWidgetId.dailyOverview ||
              id == DashboardWidgetId.quickActions)
          ? DashboardWidgetSize.wide
          : DashboardWidgetSize.standard;
    }

    final ordered = <DashboardWidgetPlacement>[];
    final seen = <DashboardWidgetId>{};
    for (final name in rec.widgetOrder) {
      final id = byId[name];
      if (id != null && seen.add(id)) {
        ordered.add(
          DashboardWidgetPlacement(
            id: id,
            visible: !rec.hiddenWidgetIds.contains(name),
            size: resolveSize(id),
          ),
        );
      }
    }
    for (final def in defaults.widgets) {
      if (seen.add(def.id)) {
        ordered.add(
          def.copyWith(
            visible: !rec.hiddenWidgetIds.contains(def.id.name),
            size: resolveSize(def.id),
          ),
        );
      }
    }
    state = DashboardLayoutState(
      widgets: ordered,
      showSamplePreview: rec.showSamplePreview,
    );
  }

  void _persistCurrent() {
    final db = ref.read(storageBootstrapProvider).database;
    if (db == null) return;
    unawaited(
      DriftPreferencesRepository(db).saveDashboardLayout(
        widgetOrder: [for (final w in state.widgets) w.id.name],
        hiddenWidgetIds: {
          for (final w in state.widgets)
            if (!w.visible) w.id.name,
        },
        wideWidgetIds: {
          for (final w in state.widgets)
            if (w.wideSpan) w.id.name,
        },
        widgetSizes: {for (final w in state.widgets) w.id.name: w.size.name},
        showSamplePreview: state.showSamplePreview,
        nowUtc: DateTime.now().toUtc(),
      ),
    );
  }

  void toggleVisible(DashboardWidgetId id) {
    state = state.copyWith(
      widgets: [
        for (final w in state.widgets)
          if (w.id == id) w.copyWith(visible: !w.visible) else w,
      ],
    );
    _persistCurrent();
  }

  void setWidgetSize(DashboardWidgetId id, DashboardWidgetSize size) {
    state = state.copyWith(
      widgets: [
        for (final w in state.widgets)
          if (w.id == id) w.copyWith(size: size) else w,
      ],
    );
    _persistCurrent();
  }

  void toggleWideSpan(DashboardWidgetId id) {
    state = state.copyWith(
      widgets: [
        for (final w in state.widgets)
          if (w.id == id) w.copyWith(wideSpan: !w.wideSpan) else w,
      ],
    );
    _persistCurrent();
  }

  void moveUp(DashboardWidgetId id) {
    final list = List<DashboardWidgetPlacement>.of(state.widgets);
    final idx = list.indexWhere((w) => w.id == id);
    if (idx <= 0) return;
    final item = list.removeAt(idx);
    list.insert(idx - 1, item);
    state = state.copyWith(widgets: list);
    _persistCurrent();
  }

  void moveDown(DashboardWidgetId id) {
    final list = List<DashboardWidgetPlacement>.of(state.widgets);
    final idx = list.indexWhere((w) => w.id == id);
    if (idx < 0 || idx >= list.length - 1) return;
    final item = list.removeAt(idx);
    list.insert(idx + 1, item);
    state = state.copyWith(widgets: list);
    _persistCurrent();
  }

  void setShowSamplePreview(bool value) {
    state = state.copyWith(showSamplePreview: value);
    _persistCurrent();
  }

  void restoreDefaults() {
    state = DashboardLayoutState.defaults();
    final db = ref.read(storageBootstrapProvider).database;
    if (db != null) {
      unawaited(
        DriftPreferencesRepository(db)
            .resetDashboardLayout(nowUtc: DateTime.now().toUtc()),
      );
    }
  }
}

final dashboardLayoutProvider =
    NotifierProvider<DashboardLayoutNotifier, DashboardLayoutState>(
      DashboardLayoutNotifier.new,
    );

/// Cross-platform B04 OS/Web notification adapter provider (overridable in tests).
final notificationAdapterProvider = Provider<NotificationPlatformAdapter>(
  (ref) => createDefaultNotificationAdapter(),
);

/// Cross-platform B04 file picker adapter provider (overridable in tests).
final filePickerAdapterProvider = Provider<PlatformFilePickerAdapter>(
  (ref) => const PluginFilePickerAdapter(),
);

/// Cross-platform B04 confirmed external URL launcher adapter provider.
final externalLauncherAdapterProvider = Provider<SafeExternalLauncherAdapter>(
  (ref) => const PluginExternalLauncherAdapter(),
);

/// Cross-platform B04 Focus session completion chime adapter provider.
final focusAudioCueAdapterProvider = Provider<FocusAudioCueAdapter>((ref) {
  final adapter = PluginFocusAudioCueAdapter();
  ref.onDispose(() {
    unawaited(adapter.dispose());
  });
  return adapter;
});

/// Cross-OS secure keystore adapter provider.
final secureKeyStorageAdapterProvider = Provider<SecureKeyStorageAdapter>(
  (ref) => PluginSecureKeyStorageAdapter(),
);

/// Optional test override isolating attachment disk storage in widget tests.
final attachmentStorageOverrideProvider = Provider<AttachmentStorageAdapter?>(
  (ref) => null,
);
