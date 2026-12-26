import 'dart:convert';

import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/app/states/universal_state_widgets.dart';
import 'package:activity_learning_tracker/application/services/e2ee_sync_service.dart';
import 'package:activity_learning_tracker/core/security/sensitive_data_redactor.dart';
import 'package:activity_learning_tracker/domain/services/sync_protocol_codec.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Optional Account Identity & E2EE Incremental Sync Screen (`/settings/sync`, `REQ-ACC-01`).
class SyncEngineScreen extends ConsumerStatefulWidget {
  const SyncEngineScreen({super.key});

  @override
  ConsumerState<SyncEngineScreen> createState() => _SyncEngineScreenState();
}

class _SyncEngineScreenState extends ConsumerState<SyncEngineScreen> {
  final _accountCtrl = TextEditingController();
  final _endpointCtrl = TextEditingController();
  final _passphraseCtrl = TextEditingController();
  final _importCtrl = TextEditingController();

  db_schema.DeviceSyncProfile? _profile;
  List<db_schema.SyncConflictRecord> _conflicts = const [];
  String _lastExportJson = '';
  String? _statusMessage;
  bool _statusIsError = false;
  bool _busy = false;
  SyncTransportKind _selectedKind = SyncTransportKind.unlinked;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  @override
  void dispose() {
    _accountCtrl.dispose();
    _endpointCtrl.dispose();
    _passphraseCtrl.dispose();
    _importCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final db = ref.read(storageBootstrapProvider).database;
    if (db == null) return;
    final svc = E2eeSyncService(db);
    final profile = await svc.getOrCreateProfile();
    final conflicts = await svc.listPendingConflicts();
    if (!mounted) return;
    setState(() {
      _profile = profile;
      _conflicts = conflicts;
      _selectedKind = SyncTransportKind.parse(profile.transportKind);
      if (_accountCtrl.text.isEmpty) {
        _accountCtrl.text = profile.accountLabel;
      }
      if (_endpointCtrl.text.isEmpty) {
        _endpointCtrl.text = profile.endpointOrPath;
      }
    });
  }

  Future<void> _saveProfile() async {
    final db = ref.read(storageBootstrapProvider).database;
    if (db == null) return;
    setState(() => _busy = true);
    try {
      final svc = E2eeSyncService(db);
      final saved = await svc.configureProfile(
        accountLabel: _accountCtrl.text,
        transportKind: _selectedKind,
        endpointOrPath: _endpointCtrl.text,
        passphraseForFingerprint: _passphraseCtrl.text.isNotEmpty
            ? _passphraseCtrl.text
            : null,
        nowUtc: DateTime.now().toUtc(),
      );
      if (!mounted) return;
      setState(() {
        _profile = saved;
        _statusIsError = false;
        _statusMessage = 'Saved sync profile (${_selectedKind.label}).';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusIsError = true;
        _statusMessage = SensitiveDataRedactor.redactError(e);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unlink() async {
    final db = ref.read(storageBootstrapProvider).database;
    if (db == null) return;
    setState(() => _busy = true);
    try {
      final saved = await E2eeSyncService(db)
          .unlinkProfile(nowUtc: DateTime.now().toUtc());
      if (!mounted) return;
      setState(() {
        _profile = saved;
        _selectedKind = SyncTransportKind.unlinked;
        _endpointCtrl.clear();
        _statusIsError = false;
        _statusMessage = 'Returned to Standalone Local Mode (Unlinked).';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportDelta() async {
    final db = ref.read(storageBootstrapProvider).database;
    if (db == null) return;
    setState(() => _busy = true);
    try {
      final res = await E2eeSyncService(db).exportEncryptedDelta(
        syncPassphrase: _passphraseCtrl.text,
        nowUtc: DateTime.now().toUtc(),
      );
      if (!mounted) return;
      await _load();
      setState(() {
        _lastExportJson = res.envelopeJson;
        _statusIsError = false;
        _statusMessage =
            'Sealed E2EE delta #${res.packet.sequenceNumber} (${res.packet.records.length} record(s)).';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusIsError = true;
        _statusMessage = SensitiveDataRedactor.redactError(e);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveExportFile() async {
    if (_lastExportJson.isEmpty) return;
    final picker = ref.read(filePickerAdapterProvider);
    final ok = await picker.saveExportFile(
      fileName: 'alt_sync_delta.e2ee.json',
      bytes: Uint8List.fromList(utf8.encode(_lastExportJson)),
      mimeType: 'application/json',
      dialogTitle: 'Save Encrypted Sync Delta Packet',
    );
    if (!mounted) return;
    setState(() {
      _statusIsError = false;
      _statusMessage = ok
          ? 'Saved encrypted delta packet cleanly.'
          : 'Delta save cancelled.';
    });
  }

  Future<void> _importDelta() async {
    final db = ref.read(storageBootstrapProvider).database;
    if (db == null) return;
    setState(() => _busy = true);
    try {
      final report = await E2eeSyncService(db).importEncryptedDelta(
        encryptedEnvelopeJson: _importCtrl.text.trim(),
        syncPassphrase: _passphraseCtrl.text,
        nowUtc: DateTime.now().toUtc(),
      );
      await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
      await _load();
      if (!mounted) return;
      setState(() {
        _statusIsError = false;
        _statusMessage =
            'Merged packet #${report.sequenceNumber}: +${report.appliedInserts} inserted, '
            '${report.appliedUpdates} updated, ${report.newConflicts} conflict(s).';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusIsError = true;
        _statusMessage = SensitiveDataRedactor.redactError(e);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resolve(
    String conflictId,
    SyncConflictResolutionChoice choice,
  ) async {
    final db = ref.read(storageBootstrapProvider).database;
    if (db == null) return;
    await E2eeSyncService(db).resolveConflict(
      conflictId: conflictId,
      choice: choice,
      nowUtc: DateTime.now().toUtc(),
    );
    await ref.read(storageBootstrapProvider.notifier).refreshMetrics();
    await _load();
    if (!mounted) return;
    setState(() {
      _statusIsError = false;
      _statusMessage = 'Resolved conflict (${choice.label}).';
    });
  }

  @override
  Widget build(BuildContext context) {
    final density = ref.watch(themeSettingsProvider).density;
    final pad = AppSpacing.scaled(AppSpacing.md, density);
    final semantic = Theme.of(context).semanticColors;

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
              headingLevel: 1,
              title: 'Optional Account & E2EE Incremental Sync',
              subtitle: 'Zero mandatory cloud sign-in; client-side AES-256-GCM delta packets kept separate from .altbak backups.',
              trailing: AppSecondaryButton(
                label: 'Back to Settings',
                icon: Icons.arrow_back,
                onPressed: () => context.go('/settings'),
              ),
            ),
            SizedBox(height: pad),
            AppAdvisoryBanner(
              title: _selectedKind == SyncTransportKind.unlinked
                  ? 'Standalone Local Mode Active'
                  : 'Optional Sync Transport Configured',
              message: _selectedKind == SyncTransportKind.unlinked
                  ? 'Device is unlinked. Zero network traffic occurs and full offline operation remains intact.'
                  : 'Sync uses AES-256-GCM (PBKDF2 210k) E2EE delta packets over ${_selectedKind.label}.',
              tone: _selectedKind == SyncTransportKind.unlinked
                  ? AppSemanticTone.info
                  : AppSemanticTone.success,
              icon: Icons.sync_lock_outlined,
            ),
            if (_statusMessage != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Semantics(
                container: true,
                liveRegion: true,
                child: Text(
                  _statusMessage!,
                  style: TextStyle(
                    color: _statusIsError ? semantic.error : semantic.success,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            SizedBox(height: pad),
            AppCard(
              density: density,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const AppSectionHeader(
                    headingLevel: 2,
                    title: 'Device Identity & Open Transport',
                  ),
                  if (_profile != null) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Device ID: ${_profile!.deviceId} · Outbound Seq: ${_profile!.lastSyncedSeq}',
                    ),
                  ],
                  const SizedBox(height: AppSpacing.sm),
                  AppTextInput(
                    label: 'Optional Account / Device Label',
                    controller: _accountCtrl,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  DropdownButtonFormField<SyncTransportKind>(
                    isExpanded: true,
                    initialValue: _selectedKind,
                    decoration: const InputDecoration(
                      labelText: 'Sync Transport Mode',
                    ),
                    items: [
                      for (final kind in SyncTransportKind.values)
                        DropdownMenuItem(value: kind, child: Text(kind.label)),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _selectedKind = v);
                    },
                  ),
                  if (_selectedKind != SyncTransportKind.unlinked) ...[
                    const SizedBox(height: AppSpacing.sm),
                    AppTextInput(
                      label: _selectedKind == SyncTransportKind.localFolder
                          ? 'Sync Directory Path'
                          : 'HTTPS / LAN Sync Endpoint URL',
                      controller: _endpointCtrl,
                    ),
                  ],
                  const SizedBox(height: AppSpacing.sm),
                  AppTextInput(
                    label: 'E2EE Sync Passphrase (min 8 chars)',
                    controller: _passphraseCtrl,
                    obscureText: true,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      AppPrimaryButton(
                        label: 'Save Sync Configuration',
                        icon: Icons.save_outlined,
                        onPressed: _busy ? null : _saveProfile,
                      ),
                      AppSecondaryButton(
                        label: 'Unlink / Standalone Mode',
                        icon: Icons.link_off,
                        onPressed: _busy ? null : _unlink,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            SizedBox(height: pad),
            AppCard(
              density: density,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const AppSectionHeader(
                    headingLevel: 2,
                    title: 'Encrypted Delta Exchange',
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      AppPrimaryButton(
                        label: 'Export Encrypted Delta',
                        icon: Icons.upload_outlined,
                        onPressed: _busy ? null : _exportDelta,
                      ),
                      AppSecondaryButton(
                        label: 'Save Delta File (.e2ee.json)',
                        icon: Icons.download_outlined,
                        onPressed: _lastExportJson.isEmpty
                            ? null
                            : _saveExportFile,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppTextInput(
                    label: 'Paste Incoming E2EE Delta Packet JSON',
                    controller: _importCtrl,
                    maxLines: 3,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppSecondaryButton(
                    label: 'Decrypt & Merge Incoming Delta',
                    icon: Icons.merge_type,
                    onPressed: _busy ? null : _importDelta,
                  ),
                ],
              ),
            ),
            SizedBox(height: pad),
            AppCard(
              density: density,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppSectionHeader(
                    headingLevel: 2,
                    title: 'Conflict Resolution Queue (${_conflicts.length})',
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  if (_conflicts.isEmpty)
                    const Text('No pending multi-device sync conflicts.')
                  else
                    for (final c in _conflicts)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${c.entityTableName} (${c.entityId}) · v${c.localVersion} vs v${c.remoteVersion}',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Wrap(
                              spacing: AppSpacing.xs,
                              runSpacing: AppSpacing.xs,
                              children: [
                                AppSecondaryButton(
                                  label: 'Keep Local',
                                  onPressed: () => _resolve(
                                    c.id,
                                    SyncConflictResolutionChoice.keepLocal,
                                  ),
                                ),
                                AppSecondaryButton(
                                  label: 'Accept Remote',
                                  onPressed: () => _resolve(
                                    c.id,
                                    SyncConflictResolutionChoice.keepRemote,
                                  ),
                                ),
                                AppPrimaryButton(
                                  label: 'Keep Both Copies',
                                  onPressed: () => _resolve(
                                    c.id,
                                    SyncConflictResolutionChoice.keepBoth,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
