import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/bootstrap/app_state_providers.dart';
import '../../app/design_system/app_components.dart';
import '../../app/design_system/design_tokens.dart';
import '../../app/routing/app_destinations.dart';
import '../../application/services/notes_journal_service.dart';
import '../../core/security/sensitive_data_redactor.dart';
import '../../domain/services/backup_bundle_codec.dart';
import '../../domain/services/csv_portability_codec.dart';
import '../../infrastructure/backup/backup_file_adapter.dart';
import '../../infrastructure/repositories/drift_backup_repository.dart';
import 'data_management_controller.dart';

/// Unified Data Management, Backup, Portable Import/Export, and Recovery hub.
class DataManagementScreen extends ConsumerStatefulWidget {
  const DataManagementScreen({super.key});

  @override
  ConsumerState<DataManagementScreen> createState() =>
      _DataManagementScreenState();
}

class _DataManagementScreenState extends ConsumerState<DataManagementScreen> {
  final _backupPasswordCtrl = TextEditingController();
  final _backupConfirmPasswordCtrl = TextEditingController();
  final _backupDirCtrl = TextEditingController();
  final _restorePathCtrl = TextEditingController();
  final _restorePayloadCtrl = TextEditingController();
  final _restorePasswordCtrl = TextEditingController();
  final _csvInputCtrl = TextEditingController();
  String? _pickedRestoreFileName;
  String? _pickedCsvFileName;
  String? _restorePickerError;
  String? _csvPickerError;

  BackupKind _selectedBackupKind = BackupKind.full;
  bool _encryptBackup = false;
  BackupDependencyPolicy _dependencyPolicy =
      BackupDependencyPolicy.preserveWithDisclosure;
  final Set<BackupModuleCategory> _selectedBackupModules = BackupModuleCategory
      .values
      .toSet();

  BackupRestoreMode _restoreMode = BackupRestoreMode.mergePreserveExisting;
  final Set<BackupModuleCategory> _selectedRestoreModules = BackupModuleCategory
      .values
      .toSet();

  String _csvEntityType = 'task';
  CsvImportConflictPolicy _csvConflictPolicy =
      CsvImportConflictPolicy.skipDuplicates;

  bool _autoEnabled = false;
  int _autoIntervalHours = 24;
  int _retentionCount = 5;
  bool _prefsSeeded = false;
  String? _backupPasswordError;
  String? _backupConfirmError;

  late final BackupFileAdapter _adapterInfo;

  @override
  void initState() {
    super.initState();
    _adapterInfo =
        ref.read(backupFileAdapterOverrideProvider) ??
        createBackupFileAdapter();
    _backupDirCtrl.text = _adapterInfo.defaultDirectoryPath;
  }

  @override
  void dispose() {
    _backupPasswordCtrl.dispose();
    _backupConfirmPasswordCtrl.dispose();
    _backupDirCtrl.dispose();
    _restorePathCtrl.dispose();
    _restorePayloadCtrl.dispose();
    _restorePasswordCtrl.dispose();
    _csvInputCtrl.dispose();
    super.dispose();
  }

  void _syncPreferencesOnce(BackupPreferencesEntry? prefs) {
    if (_prefsSeeded || prefs == null) {
      return;
    }
    _prefsSeeded = true;
    _autoEnabled = prefs.autoBackupEnabled;
    _autoIntervalHours = prefs.autoBackupIntervalHours;
    _retentionCount = prefs.retentionCount;
    if (prefs.customDestinationDir != null &&
        prefs.customDestinationDir!.isNotEmpty) {
      _backupDirCtrl.text = prefs.customDestinationDir!;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(dataManagementControllerProvider);
    final storage = ref.watch(storageBootstrapProvider);
    final controller = ref.read(dataManagementControllerProvider.notifier);

    _syncPreferencesOnce(state.preferences);

    final width = MediaQuery.sizeOf(context).width;
    final horizontalPadding = width >= AppBreakpoints.tabletMax
        ? AppSpacing.lg
        : AppSpacing.md;

    return Semantics(
      label: 'Data management, backup and recovery workspace',
      child: Column(
        children: [
          if (state.busy)
            Semantics(
              liveRegion: true,
              label: 'Backup operation in progress',
              child: LinearProgressIndicator(
                value:
                    (MediaQuery.disableAnimationsOf(context) ||
                        ref.watch(themeSettingsProvider).reduceMotion)
                    ? 1.0
                    : null,
              ),
            ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: AppSpacing.md,
              ),
              children: [
                AppSectionHeader(
                  title: 'Data Management & Recovery',
                  subtitle: 'Local-first verified backups, encrypted recovery bundles, portable exports, and database integrity checks.',
                  trailing: AppSecondaryButton(
                    label: 'Back to Settings',
                    icon: Icons.arrow_back,
                    onPressed: () => context.go(AppDestination.settings.path),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                if (!storage.isDurable) ...[
                  Semantics(
                    container: true,
                    liveRegion: true,
                    child: const AppCard(
                      child: Row(
                        children: [
                          Icon(Icons.warning_amber_rounded),
                          SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              'Browser storage is currently non-durable in-memory. '
                              'Download a Full Application Backup below before closing this tab.',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                if (state.isOverdueNotice) ...[
                  Semantics(
                    container: true,
                    liveRegion: true,
                    child: const AppCard(
                      child: Row(
                        children: [
                          Icon(Icons.schedule),
                          SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              'Scheduled auto-backup interval has elapsed since the last verified backup. '
                              'Create a fresh backup below whenever convenient.',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                if (state.errorMessage != null) ...[
                  Semantics(
                    container: true,
                    liveRegion: true,
                    child: AppCard(
                      child: Row(
                        children: [
                          const AppStatusBadge(
                            label: 'Action Blocked',
                            tone: AppSemanticTone.error,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(child: Text(state.errorMessage!)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ] else if (state.statusMessage != null) ...[
                  Semantics(
                    container: true,
                    liveRegion: true,
                    child: AppCard(
                      child: Row(
                        children: [
                          const AppStatusBadge(
                            label: 'Status',
                            tone: AppSemanticTone.info,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(child: Text(state.statusMessage!)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],

                _buildOverviewCard(state),
                const SizedBox(height: AppSpacing.md),
                _buildCreateBackupCard(state, controller),
                const SizedBox(height: AppSpacing.md),
                _buildVerifyRestoreCard(state, controller),
                const SizedBox(height: AppSpacing.md),
                _buildPortableExportImportCard(state, controller),
                const SizedBox(height: AppSpacing.md),
                _buildPreferencesAndDiagnosticsCard(state, controller),
                const SizedBox(height: AppSpacing.md),
                _buildBackupHistoryCard(state),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOverviewCard(DataManagementState state) {
    final lastMs = state.preferences?.lastSuccessfulBackupAtUtcMs;
    final lastLabel = lastMs == null
        ? 'No verified backup recorded yet'
        : DateTime.fromMillisecondsSinceEpoch(
            lastMs,
            isUtc: true,
          ).toLocal().toString().substring(0, 16);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              AppStatusBadge(
                label: lastMs == null ? 'Never Backed Up' : 'Backup Recorded',
                tone: lastMs == null
                    ? AppSemanticTone.warning
                    : AppSemanticTone.success,
                icon: Icons.verified_user_outlined,
              ),
              AppStatusBadge(
                label: _adapterInfo.platformDescription,
                tone: AppSemanticTone.neutral,
                icon: Icons.storage_outlined,
              ),
              AppStatusBadge(
                label:
                    ref
                        .watch(storageBootstrapProvider)
                        .securitySummary
                        .encryptionActive
                    ? 'DB Encrypted at Rest'
                    : 'DB Unencrypted / Sandbox',
                tone:
                    ref
                        .watch(storageBootstrapProvider)
                        .securitySummary
                        .encryptionActive
                    ? AppSemanticTone.success
                    : AppSemanticTone.warning,
                icon: Icons.enhanced_encryption_outlined,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text('Last verified backup: $lastLabel'),
          const SizedBox(height: 4),
          Text(
            'Security note: SHA-256 digests verify bundle integrity relative to the '
            'manifest; enabling AES-256-GCM adds authenticated password encryption '
            '(PBKDF2-HMAC-SHA256, 210,000 iterations).',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _buildCreateBackupCard(
    DataManagementState state,
    DataManagementController controller,
  ) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AppSectionHeader(
            title: 'Create Backup',
            subtitle: 'Choose Full Application Backup (all data + attachments), Selective Backup, or raw SQLite Snapshot.',
            headingLevel: 2,
          ),
          const SizedBox(height: AppSpacing.sm),
          DropdownButtonFormField<BackupKind>(
            initialValue: _selectedBackupKind,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Backup Type',
              border: OutlineInputBorder(),
            ),
            items: const [
              DropdownMenuItem(
                value: BackupKind.full,
                child: Text('Full Application Backup (.altbak)'),
              ),
              DropdownMenuItem(
                value: BackupKind.selective,
                child: Text('Selective Module Backup (.altbak)'),
              ),
              DropdownMenuItem(
                value: BackupKind.databaseSnapshot,
                child: Text('Database-Only SQLite Snapshot (.sqlite)'),
              ),
            ],
            onChanged: state.busy
                ? null
                : (v) {
                    if (v != null) {
                      setState(() => _selectedBackupKind = v);
                    }
                  },
          ),
          if (_selectedBackupKind == BackupKind.databaseSnapshot) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              _adapterInfo.supportsDatabaseSnapshot
                  ? (ref
                            .watch(storageBootstrapProvider)
                            .securitySummary
                            .encryptionActive
                        ? 'Uses SQLite VACUUM INTO encrypted with your active SQLite3MultipleCiphers key. '
                              'External attachment binaries on disk are NOT embedded.'
                        : 'Uses SQLite VACUUM INTO for a consistent point-in-time relational DB file. '
                              'External attachment binaries on disk are NOT embedded.')
                  : 'Raw SQLite snapshots are unavailable in Web browsers. Choose Full Application Backup (.altbak) instead.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (_selectedBackupKind == BackupKind.selective) ...[
            const SizedBox(height: AppSpacing.sm),
            const Text('Select modules to include:'),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final module in BackupModuleCategory.values)
                  FilterChip(
                    label: Text(module.label),
                    selected: _selectedBackupModules.contains(module),
                    onSelected: (selected) {
                      setState(() {
                        if (selected) {
                          _selectedBackupModules.add(module);
                        } else {
                          _selectedBackupModules.remove(module);
                        }
                      });
                    },
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            DropdownButtonFormField<BackupDependencyPolicy>(
              initialValue: _dependencyPolicy,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Unselected Dependency Policy',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                  value: BackupDependencyPolicy.preserveWithDisclosure,
                  child: Text(
                    'Clear & disclose unresolved cross-module links (never pulls excluded private notes)',
                  ),
                ),
                DropdownMenuItem(
                  value: BackupDependencyPolicy.requireExplicitDependencies,
                  child: Text(
                    'Block backup until referenced modules are included',
                  ),
                ),
              ],
              onChanged: (val) {
                if (val != null) {
                  setState(() => _dependencyPolicy = val);
                }
              },
            ),
          ],
          if (_selectedBackupKind != BackupKind.databaseSnapshot) ...[
            const SizedBox(height: AppSpacing.sm),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Encrypt backup with password (AES-256-GCM)'),
              subtitle: Text(
                _encryptBackup
                    ? 'Forgotten passwords cannot be recovered.'
                    : 'Unencrypted plaintext JSON bundle.',
              ),
              value: _encryptBackup,
              onChanged: state.busy
                  ? null
                  : (v) => setState(() => _encryptBackup = v),
            ),
            if (!_encryptBackup)
              const Padding(
                padding: EdgeInsets.only(bottom: AppSpacing.xs),
                child: AppStatusBadge(
                  label: 'Unencrypted Backup Mode',
                  tone: AppSemanticTone.warning,
                  icon: Icons.lock_open,
                ),
              ),
            if (_encryptBackup) ...[
              TextField(
                controller: _backupPasswordCtrl,
                obscureText: true,
                onChanged: (_) {
                  if (_backupPasswordError != null) {
                    setState(() => _backupPasswordError = null);
                  }
                },
                decoration: InputDecoration(
                  labelText: 'Backup Encryption Password (min 8 chars)',
                  errorText: _backupPasswordError,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              TextField(
                controller: _backupConfirmPasswordCtrl,
                obscureText: true,
                onChanged: (_) {
                  if (_backupConfirmError != null) {
                    setState(() => _backupConfirmError = null);
                  }
                },
                decoration: InputDecoration(
                  labelText: 'Confirm Encryption Password',
                  errorText: _backupConfirmError,
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ],
          if (_adapterInfo.supportsLocalBackupDirectory) ...[
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _backupDirCtrl,
              decoration: const InputDecoration(
                labelText: 'Destination Directory',
                border: OutlineInputBorder(),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              AppPrimaryButton(
                label: 'Create Verified Backup',
                icon: Icons.backup_outlined,
                onPressed: state.busy
                    ? null
                    : () => _handleCreateBackup(controller),
              ),
              if (state.lastCreatedResult != null &&
                  state.lastCreatedResult!.serializedPayload.isNotEmpty)
                AppSecondaryButton(
                  label: 'Copy Last Bundle',
                  icon: Icons.copy,
                  onPressed: () {
                    final payload = state.lastCreatedResult!.serializedPayload;
                    Clipboard.setData(ClipboardData(text: payload));
                    _restorePayloadCtrl.text = payload;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Backup payload copied and loaded into Restore input for quick testing.',
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
          if (state.lastCreatedResult != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Latest artifact: ${state.lastCreatedResult!.record.fileName} '
              '(${state.lastCreatedResult!.record.sizeBytes} bytes)'
              '${state.lastCreatedResult!.writeOutcome.savedFilePath != null ? ' -> ${state.lastCreatedResult!.writeOutcome.savedFilePath}' : ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildVerifyRestoreCard(
    DataManagementState state,
    DataManagementController controller,
  ) {
    final preview = state.restorePreview;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AppSectionHeader(
            title: 'Verify & Restore Backup',
            subtitle: 'Validate integrity, preview record counts & conflicts, then choose Full Replacement, Merge, or Selective Restore.',
            headingLevel: 2,
          ),
          const SizedBox(height: AppSpacing.sm),
          if (_adapterInfo.supportsLocalBackupDirectory) ...[
            TextField(
              controller: _restorePathCtrl,
              decoration: const InputDecoration(
                labelText: 'Backup File Path (.altbak or .altbak.enc)',
                hintText: r'C:\...\full_backup_....altbak',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppSecondaryButton(
                label: 'Pick Backup File...',
                icon: Icons.folder_open_outlined,
                onPressed: state.busy
                    ? null
                    : () async {
                        setState(() => _restorePickerError = null);
                        try {
                          final picked = await ref
                              .read(filePickerAdapterProvider)
                              .pickTextImportFile(
                                allowedExtensions: const [
                                  'altbak',
                                  'enc',
                                  'json',
                                  'txt',
                                ],
                              );
                          if (!mounted || picked == null) return;
                          _restorePayloadCtrl.text = utf8.decode(picked.bytes);
                          _restorePathCtrl.clear();
                          setState(
                            () => _pickedRestoreFileName = picked.fileName,
                          );
                        } catch (e) {
                          if (mounted) {
                            setState(
                              () => _restorePickerError =
                                  SensitiveDataRedactor.redactError(e),
                            );
                          }
                        }
                      },
              ),
              if (_pickedRestoreFileName != null)
                Semantics(
                  container: true,
                  liveRegion: true,
                  child: AppStatusBadge(
                    label: 'Selected: $_pickedRestoreFileName',
                    tone: AppSemanticTone.info,
                  ),
                ),
            ],
          ),
          if (_restorePickerError != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Semantics(
              container: true,
              liveRegion: true,
              label: 'Error: $_restorePickerError',
              child: MergeSemantics(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.error_outline,
                      color: Theme.of(context).colorScheme.error,
                      size: 18,
                    ),
                    const SizedBox(width: AppSpacing.xxs),
                    Expanded(
                      child: Text(
                        'Error: $_restorePickerError',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.xs),
          TextField(
            controller: _restorePayloadCtrl,
            minLines: 2,
            maxLines: 5,
            decoration: const InputDecoration(
              labelText: 'Or Paste Backup Payload JSON / Encrypted Envelope',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          TextField(
            controller: _restorePasswordCtrl,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Decryption Password (required for .altbak.enc)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          AppSecondaryButton(
            label: 'Verify & Preview Restore',
            icon: Icons.fact_check_outlined,
            onPressed: state.busy
                ? null
                : () => controller.verifyAndPreviewRestore(
                    filePath: _restorePathCtrl.text,
                    rawPayload: _restorePayloadCtrl.text,
                    passphrase: _restorePasswordCtrl.text,
                    selectiveModules:
                        _restoreMode == BackupRestoreMode.selectiveModules
                        ? _selectedRestoreModules
                        : null,
                  ),
          ),
          if (preview != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(AppRadii.md),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      AppStatusBadge(
                        label: preview.isValid
                            ? 'Verification Passed'
                            : 'Verification Failed',
                        tone: preview.isValid
                            ? AppSemanticTone.success
                            : AppSemanticTone.error,
                      ),
                      if (preview.manifest != null)
                        AppStatusBadge(
                          label: preview.manifest!.isEncrypted
                              ? 'Encrypted AES-256-GCM'
                              : 'Unencrypted',
                          tone: preview.manifest!.isEncrypted
                              ? AppSemanticTone.info
                              : AppSemanticTone.warning,
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(preview.integrityNote),
                  if (preview.manifest != null) ...[
                    Text(
                      'Schema: v${preview.manifest!.schemaVersion} | '
                      'New records: ${preview.newRecordCount} | '
                      'Existing ID conflicts: ${preview.existingConflictCount} | '
                      'Attachments: ${preview.manifest!.attachmentCount}',
                    ),
                  ],
                  for (final w in preview.warnings)
                    Text(
                      'Warning: $w',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  for (final e in preview.errors)
                    Text(
                      'Error: $e',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  if (preview.isValid) ...[
                    const SizedBox(height: AppSpacing.sm),
                    DropdownButtonFormField<BackupRestoreMode>(
                      initialValue: _restoreMode,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Restore Strategy',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final mode in BackupRestoreMode.values)
                          DropdownMenuItem(
                            value: mode,
                            child: Text(mode.label),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          setState(() => _restoreMode = v);
                        }
                      },
                    ),
                    if (_restoreMode == BackupRestoreMode.selectiveModules) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final mod in preview.manifest!.includedModules)
                            FilterChip(
                              label: Text(mod.label),
                              selected: _selectedRestoreModules.contains(mod),
                              onSelected: (selected) {
                                setState(() {
                                  if (selected) {
                                    _selectedRestoreModules.add(mod);
                                  } else {
                                    _selectedRestoreModules.remove(mod);
                                  }
                                });
                              },
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: AppSpacing.sm),
                    AppPrimaryButton(
                      label: 'Execute Restore (Creates Safety Snapshot First)',
                      icon: Icons.restore,
                      onPressed: state.busy
                          ? null
                          : () => _confirmAndRestore(controller),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPortableExportImportCard(
    DataManagementState state,
    DataManagementController controller,
  ) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AppSectionHeader(
            title: 'Portable Exports & CSV Import',
            subtitle: 'Human-readable portability formats (CSV, Markdown, JSON, ICS). Partial exports do not replace full backups.',
            headingLevel: 2,
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              AppSecondaryButton(
                label: 'Activities CSV',
                icon: Icons.table_chart_outlined,
                onPressed: state.busy ? null : controller.exportActivitiesCsv,
              ),
              AppSecondaryButton(
                label: 'Tasks CSV',
                icon: Icons.checklist_outlined,
                onPressed: state.busy ? null : controller.exportTasksCsv,
              ),
              AppSecondaryButton(
                label: 'Notes Markdown',
                icon: Icons.description_outlined,
                onPressed: state.busy
                    ? null
                    : () => controller.exportNotes(NoteExportFormat.markdown),
              ),
              AppSecondaryButton(
                label: 'Calendar ICS',
                icon: Icons.calendar_month_outlined,
                onPressed: state.busy ? null : controller.exportCalendarIcs,
              ),
              AppSecondaryButton(
                label: 'Analytics CSV',
                icon: Icons.analytics_outlined,
                onPressed: state.busy
                    ? null
                    : () => controller.exportAnalytics(asCsv: true),
              ),
            ],
          ),
          if (state.lastExportedArtifact != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Exported ${state.lastExportedArtifact!.outcome.fileName}: '
              '${state.lastExportedArtifact!.disclosure}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const Divider(height: 24),
          Semantics(
            header: true,
            headingLevel: 2,
            child: Text(
              'Validated CSV Import',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          DropdownButtonFormField<String>(
            initialValue: _csvEntityType,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Target Record Type',
              border: OutlineInputBorder(),
            ),
            items: const [
              DropdownMenuItem(value: 'task', child: Text('Tasks CSV')),
              DropdownMenuItem(
                value: 'activity',
                child: Text('Activities CSV'),
              ),
            ],
            onChanged: (v) {
              if (v != null) {
                setState(() => _csvEntityType = v);
              }
            },
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppSecondaryButton(
                label: 'Pick CSV File...',
                icon: Icons.upload_file_outlined,
                onPressed: state.busy
                    ? null
                    : () async {
                        setState(() => _csvPickerError = null);
                        try {
                          final picked = await ref
                              .read(filePickerAdapterProvider)
                              .pickTextImportFile(
                                allowedExtensions: const ['csv', 'txt'],
                              );
                          if (!mounted || picked == null) return;
                          _csvInputCtrl.text = utf8.decode(picked.bytes);
                          setState(() => _pickedCsvFileName = picked.fileName);
                        } catch (e) {
                          if (mounted) {
                            setState(
                              () => _csvPickerError =
                                  SensitiveDataRedactor.redactError(e),
                            );
                          }
                        }
                      },
              ),
              if (_pickedCsvFileName != null)
                Semantics(
                  container: true,
                  liveRegion: true,
                  child: AppStatusBadge(
                    label: 'CSV: $_pickedCsvFileName',
                    tone: AppSemanticTone.info,
                  ),
                ),
            ],
          ),
          if (_csvPickerError != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Semantics(
              container: true,
              liveRegion: true,
              label: 'Error: $_csvPickerError',
              child: MergeSemantics(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.error_outline,
                      color: Theme.of(context).colorScheme.error,
                      size: 18,
                    ),
                    const SizedBox(width: AppSpacing.xxs),
                    Expanded(
                      child: Text(
                        'Error: $_csvPickerError',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.xs),
          TextField(
            controller: _csvInputCtrl,
            minLines: 2,
            maxLines: 5,
            decoration: const InputDecoration(
              labelText: 'Paste CSV Content (requires "title" column)',
              hintText: 'title,priority,scheduled_date\nRead chapter 4,high,2026-12-20',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              AppSecondaryButton(
                label: 'Preview CSV Import',
                icon: Icons.preview_outlined,
                onPressed: state.busy
                    ? null
                    : () => controller.previewCsvImport(
                        csvText: _csvInputCtrl.text,
                        entityType: _csvEntityType,
                      ),
              ),
              if (state.csvPreview != null && state.csvPreview!.validCount > 0)
                AppPrimaryButton(
                  label: 'Commit Valid CSV Rows',
                  icon: Icons.file_download_done,
                  onPressed: state.busy
                      ? null
                      : () => controller.commitCsvImport(_csvConflictPolicy),
                ),
            ],
          ),
          if (state.csvPreview != null) ...[
            const SizedBox(height: AppSpacing.xs),
            DropdownButtonFormField<CsvImportConflictPolicy>(
              initialValue: _csvConflictPolicy,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Duplicate Conflict Policy',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final p in CsvImportConflictPolicy.values)
                  DropdownMenuItem(value: p, child: Text(p.label)),
              ],
              onChanged: (v) {
                if (v != null) {
                  setState(() => _csvConflictPolicy = v);
                }
              },
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Valid: ${state.csvPreview!.validCount}, Duplicates: '
              '${state.csvPreview!.duplicateCount}, Invalid: '
              '${state.csvPreview!.invalidCount}. '
              '${state.csvPreview!.lossinessDisclosure}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPreferencesAndDiagnosticsCard(
    DataManagementState state,
    DataManagementController controller,
  ) {
    final diag = state.diagnostics;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AppSectionHeader(
            title: 'Auto-Backup Retention & Database Diagnostics',
            subtitle: 'Opt-in background backups preserve your most recent verified snapshot and manual backups.',
            headingLevel: 2,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Enable automatic local backups on startup'),
            subtitle: Text(
              _adapterInfo.supportsLocalBackupDirectory
                  ? 'Prunes old auto-backups only after a newer verified backup succeeds.'
                  : 'Automatic disk backups are unavailable on Web browsers.',
            ),
            value: _autoEnabled,
            onChanged: _adapterInfo.supportsLocalBackupDirectory
                ? (v) => setState(() => _autoEnabled = v)
                : null,
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final intervalDropdown = DropdownButtonFormField<int>(
                initialValue: _autoIntervalHours,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Backup Interval',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 12, child: Text('Every 12 hours')),
                  DropdownMenuItem(value: 24, child: Text('Every 24 hours')),
                  DropdownMenuItem(value: 72, child: Text('Every 3 days')),
                  DropdownMenuItem(value: 168, child: Text('Weekly')),
                ],
                onChanged: (v) {
                  if (v != null) {
                    setState(() => _autoIntervalHours = v);
                  }
                },
              );
              final retentionDropdown = DropdownButtonFormField<int>(
                initialValue: _retentionCount,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Auto-Backups Kept',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 3, child: Text('Keep 3')),
                  DropdownMenuItem(value: 5, child: Text('Keep 5')),
                  DropdownMenuItem(value: 10, child: Text('Keep 10')),
                  DropdownMenuItem(value: 20, child: Text('Keep 20')),
                ],
                onChanged: (v) {
                  if (v != null) {
                    setState(() => _retentionCount = v);
                  }
                },
              );
              if (constraints.maxWidth < 520) {
                return Column(
                  children: [
                    intervalDropdown,
                    const SizedBox(height: AppSpacing.sm),
                    retentionDropdown,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: intervalDropdown),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: retentionDropdown),
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              AppSecondaryButton(
                label: 'Save Auto-Backup Policy',
                icon: Icons.save_outlined,
                onPressed: state.busy
                    ? null
                    : () {
                        final current =
                            state.preferences ??
                            BackupPreferencesEntry.defaults(
                              DateTime.now().toUtc().millisecondsSinceEpoch,
                            );
                        controller.updatePreferences(
                          current.copyWith(
                            autoBackupEnabled: _autoEnabled,
                            autoBackupIntervalHours: _autoIntervalHours,
                            retentionCount: _retentionCount,
                            customDestinationDir:
                                _backupDirCtrl.text.trim().isEmpty
                                ? null
                                : _backupDirCtrl.text.trim(),
                            updatedAtUtcMs: DateTime.now()
                                .toUtc()
                                .millisecondsSinceEpoch,
                          ),
                        );
                      },
              ),
              AppSecondaryButton(
                label: 'Run Integrity & FK Check',
                icon: Icons.health_and_safety_outlined,
                onPressed: state.busy ? null : controller.runDiagnostics,
              ),
            ],
          ),
          if (diag != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Integrity: ${diag.integrityPassed ? "OK" : diag.integrityMessages.join(", ")} | '
              'FK Violations: ${diag.foreignKeyViolationCount} | '
              'Missing Disk Attachments: ${diag.missingAttachmentIds.length} | '
              'Schema v${diag.schemaVersion}',
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBackupHistoryCard(DataManagementState state) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AppSectionHeader(
            title: 'Backup & Restore History',
            subtitle:
                'Recent local verification, snapshot, and restore events.',
            headingLevel: 2,
          ),
          const SizedBox(height: AppSpacing.sm),
          if (state.history.isEmpty)
            const Text('No backup operations recorded yet.')
          else
            Column(
              children: [
                for (final entry in state.history.take(10))
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      entry.isEncrypted
                          ? Icons.lock_outline
                          : Icons.archive_outlined,
                    ),
                    title: Text('${entry.fileName} (${entry.backupKind})'),
                    subtitle: Text(
                      'Status: ${entry.status} | Records: ${entry.recordCount} | '
                      'Schema v${entry.schemaVersionAtCreation}'
                      '${entry.manifestSha256.isNotEmpty ? ' | SHA-256 ${entry.manifestSha256.substring(0, 8)}...' : ''}',
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _handleCreateBackup(DataManagementController controller) async {
    if (_encryptBackup && _selectedBackupKind != BackupKind.databaseSnapshot) {
      String? pwErr;
      String? confirmErr;
      if (_backupPasswordCtrl.text.length < 8) {
        pwErr = 'Encryption password must be at least 8 characters.';
      }
      if (_backupPasswordCtrl.text != _backupConfirmPasswordCtrl.text) {
        confirmErr = 'Backup passwords do not match.';
      }
      if (pwErr != null || confirmErr != null) {
        setState(() {
          _backupPasswordError = pwErr;
          _backupConfirmError = confirmErr;
        });
        return;
      }
      setState(() {
        _backupPasswordError = null;
        _backupConfirmError = null;
      });
    }

    final dir = _backupDirCtrl.text.trim();
    if (_selectedBackupKind == BackupKind.databaseSnapshot) {
      final res = await controller.createDatabaseSnapshot(
        targetDirectory: dir.isEmpty ? null : dir,
      );
      if (res?.record.filePath != null && mounted) {
        _restorePathCtrl.text = res!.record.filePath!;
      }
      return;
    }

    if (_selectedBackupKind == BackupKind.selective) {
      final res = await controller.createSelectiveBackup(
        modules: _selectedBackupModules,
        dependencyPolicy: _dependencyPolicy,
        encrypt: _encryptBackup,
        passphrase: _backupPasswordCtrl.text,
        targetDirectory: dir.isEmpty ? null : dir,
      );
      if (res != null && mounted) {
        if (res.record.filePath != null) {
          _restorePathCtrl.text = res.record.filePath!;
        } else {
          _restorePayloadCtrl.text = res.serializedPayload;
        }
      }
      return;
    }

    final res = await controller.createFullBackup(
      encrypt: _encryptBackup,
      passphrase: _backupPasswordCtrl.text,
      targetDirectory: dir.isEmpty ? null : dir,
    );
    if (res != null && mounted) {
      if (res.record.filePath != null) {
        _restorePathCtrl.text = res.record.filePath!;
      } else {
        _restorePayloadCtrl.text = res.serializedPayload;
      }
    }
  }

  Future<void> _confirmAndRestore(DataManagementController controller) async {
    final isEncrypted = ref
        .read(storageBootstrapProvider)
        .securitySummary
        .encryptionActive;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text('Confirm ${_restoreMode.label}'),
        content: Text(
          isEncrypted
              ? 'An automatic encrypted pre-restore safety snapshot inheriting your '
                    'workspace protection will be created before modifying the database. '
                    'Proceed with restoring this verified backup?'
              : 'An automatic pre-restore safety snapshot will be created before '
                    'modifying the database. Proceed with restoring this verified backup?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Create Safety Snapshot & Restore'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    await controller.executeRestore(
      mode: _restoreMode,
      filePath: _restorePathCtrl.text,
      rawPayload: _restorePayloadCtrl.text,
      passphrase: _restorePasswordCtrl.text,
      selectiveModules: _restoreMode == BackupRestoreMode.selectiveModules
          ? _selectedRestoreModules
          : null,
    );
  }
}
