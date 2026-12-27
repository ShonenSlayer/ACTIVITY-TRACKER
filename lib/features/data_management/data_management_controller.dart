import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/bootstrap/app_state_providers.dart';
import '../../application/services/backup_recovery_service.dart';
import '../../application/services/notes_journal_service.dart';
import '../../core/security/sensitive_data_redactor.dart';
import '../../core/time/local_date.dart';
import '../../domain/services/analytics_engine.dart';
import '../../domain/services/backup_bundle_codec.dart';
import '../../domain/services/backup_crypto_codec.dart';
import '../../domain/services/csv_portability_codec.dart';
import '../../infrastructure/backup/backup_file_adapter.dart';
import '../../infrastructure/repositories/drift_backup_repository.dart';

/// Immutable UI view-model for Data Management, Backups & Recovery.
final class DataManagementState {
  const DataManagementState({
    this.loading = true,
    this.busy = false,
    this.preferences,
    this.history = const <BackupRecordEntry>[],
    this.diagnostics,
    this.lastCreatedResult,
    this.lastExportedArtifact,
    this.restorePreview,
    this.lastRestoreOutcome,
    this.csvPreview,
    this.statusMessage,
    this.errorMessage,
  });

  final bool loading;
  final bool busy;
  final BackupPreferencesEntry? preferences;
  final List<BackupRecordEntry> history;
  final DatabaseDiagnosticsSummary? diagnostics;
  final BackupCreationResult? lastCreatedResult;
  final PortableExportArtifact? lastExportedArtifact;
  final BackupVerificationResult? restorePreview;
  final BackupRestoreOutcome? lastRestoreOutcome;
  final CsvImportPreviewResult? csvPreview;
  final String? statusMessage;
  final String? errorMessage;

  bool get isOverdueNotice {
    final prefs = preferences;
    if (prefs == null || !prefs.autoBackupEnabled) {
      return false;
    }
    final last = prefs.lastSuccessfulBackupAtUtcMs;
    if (last == null) {
      return true;
    }
    final elapsedMs = DateTime.now().toUtc().millisecondsSinceEpoch - last;
    return elapsedMs > prefs.autoBackupIntervalHours * 3600 * 1000;
  }

  DataManagementState copyWith({
    bool? loading,
    bool? busy,
    BackupPreferencesEntry? preferences,
    List<BackupRecordEntry>? history,
    DatabaseDiagnosticsSummary? diagnostics,
    BackupCreationResult? lastCreatedResult,
    PortableExportArtifact? lastExportedArtifact,
    BackupVerificationResult? restorePreview,
    bool clearRestorePreview = false,
    BackupRestoreOutcome? lastRestoreOutcome,
    CsvImportPreviewResult? csvPreview,
    bool clearCsvPreview = false,
    String? statusMessage,
    bool clearStatus = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return DataManagementState(
      loading: loading ?? this.loading,
      busy: busy ?? this.busy,
      preferences: preferences ?? this.preferences,
      history: history ?? this.history,
      diagnostics: diagnostics ?? this.diagnostics,
      lastCreatedResult: lastCreatedResult ?? this.lastCreatedResult,
      lastExportedArtifact: lastExportedArtifact ?? this.lastExportedArtifact,
      restorePreview: clearRestorePreview
          ? null
          : (restorePreview ?? this.restorePreview),
      lastRestoreOutcome: lastRestoreOutcome ?? this.lastRestoreOutcome,
      csvPreview: clearCsvPreview ? null : (csvPreview ?? this.csvPreview),
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Optional factory override for unit/widget tests injecting fake/temp adapters.
final backupFileAdapterOverrideProvider = Provider<BackupFileAdapter?>(
  (ref) => null,
);

final dataManagementControllerProvider =
    NotifierProvider<DataManagementController, DataManagementState>(
      DataManagementController.new,
    );

class DataManagementController extends Notifier<DataManagementState> {
  @override
  DataManagementState build() {
    ref.watch(storageBootstrapProvider.select((s) => s.database));
    Future.microtask(refresh);
    return const DataManagementState();
  }

  BackupRecoveryService? _service() {
    final bootstrap = ref.read(storageBootstrapProvider);
    final db = bootstrap.database;
    if (db == null) {
      return null;
    }
    final notifier = ref.read(storageBootstrapProvider.notifier);
    return createBackupRecoveryService(
      db,
      analyticsService: notifier.activeAnalyticsService,
      fileAdapter: ref.read(backupFileAdapterOverrideProvider),
      notificationAdapter: ref.read(notificationAdapterProvider),
      isDatabaseEncrypted: bootstrap.securitySummary.encryptionActive,
      databaseHexKey256Provider: notifier.revealRecoveryHexKeyIfUnlocked,
    );
  }

  Future<void> refresh() async {
    final svc = _service();
    if (svc == null) {
      state = state.copyWith(loading: false);
      return;
    }
    try {
      final prefs = await svc.getPreferences();
      final history = await svc.listHistory();
      state = state.copyWith(
        loading: false,
        preferences: prefs,
        history: history,
        clearError: true,
      );
    } catch (e) {
      state = state.copyWith(
        loading: false,
        errorMessage: SensitiveDataRedactor.redactError(e),
      );
    }
  }

  Future<BackupCreationResult?> createFullBackup({
    required bool encrypt,
    String? passphrase,
    String? targetDirectory,
    bool triggerDownload = true,
  }) async {
    return _runGuard<
      BackupCreationResult?
    >('Creating full application backup...', (svc) async {
      final res = await svc.createBackup(
        kind: BackupKind.full,
        encrypt: encrypt,
        passphrase: passphrase,
        targetDirectory: targetDirectory,
        triggerBrowserDownload: triggerDownload,
      );
      await _reloadLists(svc);
      state = state.copyWith(
        lastCreatedResult: res,
        statusMessage: encrypt
            ? 'Encrypted full backup "${res.record.fileName}" verified (${res.record.recordCount} records).'
            : 'Unencrypted full backup "${res.record.fileName}" verified (${res.record.recordCount} records).',
      );
      return res;
    });
  }

  Future<BackupCreationResult?> createSelectiveBackup({
    required Set<BackupModuleCategory> modules,
    required BackupDependencyPolicy dependencyPolicy,
    required bool encrypt,
    String? passphrase,
    String? targetDirectory,
    bool triggerDownload = true,
  }) async {
    return _runGuard<BackupCreationResult?>('Creating selective backup...', (
      svc,
    ) async {
      final res = await svc.createBackup(
        kind: BackupKind.selective,
        selectedModules: modules,
        dependencyPolicy: dependencyPolicy,
        encrypt: encrypt,
        passphrase: passphrase,
        targetDirectory: targetDirectory,
        triggerBrowserDownload: triggerDownload,
      );
      await _reloadLists(svc);
      state = state.copyWith(
        lastCreatedResult: res,
        statusMessage:
            'Selective backup "${res.record.fileName}" verified (${res.record.recordCount} records across ${modules.length} module groups).',
      );
      return res;
    });
  }

  Future<BackupCreationResult?> createDatabaseSnapshot({
    String? targetDirectory,
  }) async {
    return _runGuard<
      BackupCreationResult?
    >('Creating SQLite VACUUM INTO snapshot...', (svc) async {
      final res = await svc.createBackup(
        kind: BackupKind.databaseSnapshot,
        targetDirectory: targetDirectory,
      );
      await _reloadLists(svc);
      state = state.copyWith(
        lastCreatedResult: res,
        statusMessage:
            'Database-only SQLite snapshot "${res.record.fileName}" created (disk attachments excluded).',
      );
      return res;
    });
  }

  Future<BackupVerificationResult?> verifyAndPreviewRestore({
    String? rawPayload,
    String? filePath,
    String? passphrase,
    Set<BackupModuleCategory>? selectiveModules,
  }) async {
    return _runGuard<BackupVerificationResult?>(
      'Verifying backup integrity...',
      (svc) async {
        final preview = await svc.verifyAndPreview(
          rawPayload: rawPayload,
          filePath: filePath,
          passphrase: passphrase,
          selectiveRestoreModules: selectiveModules,
        );
        state = state.copyWith(
          restorePreview: preview,
          statusMessage: preview.isValid ? preview.integrityNote : null,
          errorMessage: preview.isValid
              ? null
              : (preview.errors.isEmpty
                    ? preview.integrityNote
                    : preview.errors.join(' ')),
        );
        return preview;
      },
    );
  }

  Future<BackupRestoreOutcome?> executeRestore({
    required BackupRestoreMode mode,
    String? rawPayload,
    String? filePath,
    String? passphrase,
    String? safetySnapshotPassphrase,
    Set<BackupModuleCategory>? selectiveModules,
  }) async {
    return _runGuard<BackupRestoreOutcome?>(
      'Creating safety snapshot & restoring...',
      (svc) async {
        final outcome = await svc.executeRestore(
          mode: mode,
          rawPayload: rawPayload,
          filePath: filePath,
          passphrase: passphrase,
          safetySnapshotPassphrase: safetySnapshotPassphrase,
          selectiveModules: selectiveModules,
        );
        await _reloadLists(svc);
        await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
        state = state.copyWith(
          lastRestoreOutcome: outcome,
          clearRestorePreview: true,
          statusMessage:
              'Restore completed (${outcome.summary.insertedCount} inserted, '
              '${outcome.summary.updatedCount} updated, '
              '${outcome.summary.skippedCount} skipped). '
              'Safety backup: ${outcome.safetyBackupFileName}.',
        );
        return outcome;
      },
    );
  }

  Future<void> runDiagnostics() async {
    await _runGuard<void>('Checking database & attachment integrity...', (
      svc,
    ) async {
      final summary = await svc.runDiagnostics();
      state = state.copyWith(
        diagnostics: summary,
        statusMessage:
            summary.integrityPassed && summary.foreignKeyViolationCount == 0
            ? 'Database integrity & foreign-key checks passed (schema v${summary.schemaVersion}).'
            : 'Database diagnostics flagged issues that need attention.',
      );
    });
  }

  Future<void> updatePreferences(BackupPreferencesEntry prefs) async {
    await _runGuard<void>('Saving backup preferences...', (svc) async {
      await svc.savePreferences(prefs);
      state = state.copyWith(
        preferences: prefs,
        statusMessage: 'Backup & retention preferences saved.',
      );
    });
  }

  Future<PortableExportArtifact?> exportActivitiesCsv() =>
      _runGuard<PortableExportArtifact?>('Exporting Activities CSV...', (
        svc,
      ) async {
        final art = await svc.exportActivitiesCsv();
        state = state.copyWith(
          lastExportedArtifact: art,
          statusMessage: art.disclosure,
        );
        return art;
      });

  Future<PortableExportArtifact?> exportTasksCsv() =>
      _runGuard<PortableExportArtifact?>('Exporting Tasks CSV...', (svc) async {
        final art = await svc.exportTasksCsv();
        state = state.copyWith(
          lastExportedArtifact: art,
          statusMessage: art.disclosure,
        );
        return art;
      });

  Future<PortableExportArtifact?> exportNotes(NoteExportFormat format) =>
      _runGuard<PortableExportArtifact?>('Exporting Notes...', (svc) async {
        final art = await svc.exportNotesBundle(format: format);
        state = state.copyWith(
          lastExportedArtifact: art,
          statusMessage: art.disclosure,
        );
        return art;
      });

  Future<PortableExportArtifact?> exportCalendarIcs() =>
      _runGuard<PortableExportArtifact?>('Exporting Calendar ICS...', (
        svc,
      ) async {
        final nowLocal = DateTime.now().toLocal();
        final today = LocalDate(nowLocal.year, nowLocal.month, nowLocal.day);
        final art = await svc.exportCalendarIcs(
          rangeStart: today.addDays(-30),
          rangeEnd: today.addDays(180),
        );
        state = state.copyWith(
          lastExportedArtifact: art,
          statusMessage: art.disclosure,
        );
        return art;
      });

  Future<PortableExportArtifact?> exportAnalytics({required bool asCsv}) =>
      _runGuard<PortableExportArtifact?>('Exporting Analytics Report...', (
        svc,
      ) async {
        final art = await svc.exportAnalyticsReport(
          preset: AnalyticsDateRangePreset.last30Days,
          asCsv: asCsv,
        );
        state = state.copyWith(
          lastExportedArtifact: art,
          statusMessage: art.disclosure,
        );
        return art;
      });

  Future<CsvImportPreviewResult?> previewCsvImport({
    required String csvText,
    required String entityType,
  }) => _runGuard<CsvImportPreviewResult?>('Previewing CSV import...', (
    svc,
  ) async {
    final res = await svc.previewCsvImport(
      csvText: csvText,
      entityType: entityType,
    );
    state = state.copyWith(
      csvPreview: res,
      statusMessage:
          'CSV preview ready: ${res.validCount} valid, ${res.duplicateCount} duplicates, ${res.invalidCount} invalid.',
    );
    return res;
  });

  Future<int> commitCsvImport(CsvImportConflictPolicy policy) async {
    final preview = state.csvPreview;
    if (preview == null) {
      return 0;
    }
    final count = await _runGuard<int>('Importing validated CSV rows...', (
      svc,
    ) async {
      final n = await svc.commitCsvImport(preview: preview, policy: policy);
      await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
      state = state.copyWith(
        clearCsvPreview: true,
        statusMessage: 'Imported $n ${preview.entityType} record(s).',
      );
      return n;
    });
    return count ?? 0;
  }

  Future<void> _reloadLists(BackupRecoveryService svc) async {
    final prefs = await svc.getPreferences();
    final history = await svc.listHistory();
    state = state.copyWith(preferences: prefs, history: history);
  }

  Future<T?> _runGuard<T>(
    String busyLabel,
    Future<T> Function(BackupRecoveryService svc) action,
  ) async {
    final svc = _service();
    if (svc == null) {
      state = state.copyWith(
        errorMessage: 'Local database is not initialized yet.',
      );
      return null;
    }
    state = state.copyWith(
      busy: true,
      clearError: true,
      statusMessage: busyLabel,
    );
    try {
      final result = await action(svc);
      state = state.copyWith(busy: false);
      return result;
    } on BackupCryptoException catch (e) {
      state = state.copyWith(busy: false, errorMessage: e.message);
      return null;
    } on BackupBundleException catch (e) {
      state = state.copyWith(
        busy: false,
        errorMessage: SensitiveDataRedactor.redactText(e.message),
      );
      return null;
    } catch (e) {
      state = state.copyWith(
        busy: false,
        errorMessage: SensitiveDataRedactor.redactError(e),
      );
      return null;
    }
  }
}
