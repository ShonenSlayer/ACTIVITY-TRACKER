import 'dart:convert';

import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/app/design_system/safe_link_launcher.dart';
import 'package:activity_learning_tracker/application/services/support_diagnostics_builder.dart';
import 'package:activity_learning_tracker/domain/services/update_manifest_codec.dart';
import 'package:activity_learning_tracker/infrastructure/platform/platform_capability_matrix.dart';
import 'package:activity_learning_tracker/l10n/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// In-app Help, Feedback & Redacted Diagnostics screen (`/settings/support`, `REQ-SUP-01`).
class SupportDiagnosticsScreen extends ConsumerStatefulWidget {
  const SupportDiagnosticsScreen({super.key});

  static const String defaultIssuesUrl =
      'https://github.com/ShonenSlayer/ACTIVITY-TRACKER/issues';

  @override
  ConsumerState<SupportDiagnosticsScreen> createState() =>
      _SupportDiagnosticsScreenState();
}

class _SupportDiagnosticsScreenState
    extends ConsumerState<SupportDiagnosticsScreen> {
  String _diagnosticsJson = '';
  String? _statusMessage;
  bool _statusIsError = false;
  DateTime? _generatedUtc;
  bool _optInUpdateCheckEnabled = false;
  final _manifestUrlCtrl = TextEditingController(
    text: 'https://github.com/ShonenSlayer/ACTIVITY-TRACKER/releases/latest/download/update-manifest.json',
  );
  String? _updateStatus;

  @override
  void dispose() {
    _manifestUrlCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_diagnosticsJson.isEmpty) {
      _refreshDiagnostics(announce: false);
    }
  }

  void _refreshDiagnostics({bool announce = true}) {
    final identity = ref.read(appIdentityProvider);
    final storage = ref.read(storageBootstrapProvider);
    final theme = ref.read(themeSettingsProvider);
    final capReport = PlatformCapabilityReport.current(
      notificationGranted: false,
      osKeyProtectorAvailable: storage.securitySummary.osKeyProtectorAvailable,
    );
    final db = storage.database;
    final now = DateTime.now().toUtc();
    final json = SupportDiagnosticsBuilder.buildPrettyJson(
      applicationName: identity.applicationName,
      version: '1.0.0+1',
      schemaVersion: db?.schemaVersion ?? 17,
      storageBackend: storage.backendName,
      isDurable: storage.isDurable,
      encryptionMode: storage.securitySummary.mode.name,
      encryptionActive: storage.securitySummary.encryptionActive,
      localeCode: theme.localePreference.code,
      themeMode: theme.themePreference.name,
      density: theme.density.name,
      textScale: theme.textScale,
      reduceMotion: theme.reduceMotion,
      aggregateCounts: <String, int>{
        'activities': storage.persistedActivityCount ?? 0,
        'learning': storage.persistedLearningCount ?? 0,
        'goals': storage.persistedGoalCount ?? 0,
        'notes': storage.persistedNoteCount ?? 0,
      },
      platformCapabilities: capReport.all
          .map((c) => '${c.featureName}:${c.state.name}')
          .toList(growable: false),
      recentStatusMessage: storage.errorMessage,
      generatedAtUtc: now,
    );
    setState(() {
      _diagnosticsJson = json;
      _generatedUtc = now;
      if (announce) {
        _statusIsError = false;
        _statusMessage = 'Refreshed redacted support diagnostic bundle.';
      }
    });
  }

  Future<void> _copyDiagnostics() async {
    if (_diagnosticsJson.isEmpty) {
      _refreshDiagnostics(announce: false);
    }
    await Clipboard.setData(ClipboardData(text: _diagnosticsJson));
    if (!mounted) return;
    setState(() {
      _statusIsError = false;
      _statusMessage = 'Copied redacted support diagnostics JSON to clipboard.';
    });
  }

  Future<void> _saveDiagnostics() async {
    if (_diagnosticsJson.isEmpty) {
      _refreshDiagnostics(announce: false);
    }
    try {
      final bytes = Uint8List.fromList(utf8.encode(_diagnosticsJson));
      final picker = ref.read(filePickerAdapterProvider);
      final saved = await picker.saveExportFile(
        fileName: 'alt_redacted_diagnostics.json',
        bytes: bytes,
        mimeType: 'application/json',
        dialogTitle: 'Save Redacted Support Diagnostics',
      );
      if (!mounted) return;
      if (!saved) {
        setState(() {
          _statusIsError = false;
          _statusMessage = 'Diagnostic export cancelled.';
        });
        return;
      }
      setState(() {
        _statusIsError = false;
        _statusMessage = 'Saved redacted diagnostic bundle cleanly.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusIsError = true;
        _statusMessage = 'Failed to save diagnostics bundle.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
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
              title:
                  l10n?.supportScreenTitle ??
                  'Help, Privacy & Support Diagnostics',
              subtitle: l10n?.supportScreenSubtitle ?? 'Offline quick-start reference, keyboard shortcuts, license summary, and zero-PII diagnostic export.',
              trailing: AppSecondaryButton(
                label: l10n?.supportReturnToSettings ?? 'Back to Settings',
                icon: Icons.arrow_back,
                onPressed: () => context.go('/settings'),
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
                    title:
                        l10n?.supportQuickStartTitle ??
                        'Offline Quick-Start & Accessibility Shortcuts',
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  const Text(
                    '1. Local-First Persistence: All activities, flashcards, focus sessions, goals, tasks, and notes live locally on your device.\n'
                    '2. Backups & Recovery: Visit Settings -> Data Management to create verified AES-256-GCM (.altbak.enc) snapshots before major changes.\n'
                    '3. Keyboard Navigation: Alt+1..9 jump across main modules; Alt+B toggles the sidebar; Ctrl+K focuses Universal Search; Ctrl+B / Ctrl+I format Notes body.\n'
                    '4. Screen Readers: Windows Narrator (Win+Ctrl+Enter) and NVDA (https://www.nvaccess.org/) navigation checklists are available in project release docs.',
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
                    title:
                        l10n?.supportPrivacyTitle ??
                        'Privacy & Data Ownership Guarantees',
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  const Text(
                    '• Free-to-use under Apache-2.0 with zero mandatory accounts, telemetry SDKs, analytics beacons, or ads.\n'
                    '• Optional AI features stay off by default and require explicit provider configuration and consent.\n'
                    '• Diagnostic bundles below pass strictly through SensitiveDataRedactor to strip OS usernames, home paths, raw hex keys, and passphrases, and never read private note contents.',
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
                    title:
                        l10n?.supportDiagnosticsTitle ??
                        'Redacted Support Diagnostics Bundle',
                    subtitle: _generatedUtc == null
                        ? null
                        : 'Generated UTC: ${_generatedUtc!.toIso8601String()}',
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      AppPrimaryButton(
                        label:
                            l10n?.supportGenerateDiagnostics ??
                            'Refresh Redacted Diagnostics',
                        icon: Icons.refresh,
                        onPressed: _refreshDiagnostics,
                      ),
                      AppSecondaryButton(
                        label:
                            l10n?.supportCopyDiagnostics ?? 'Copy Bundle JSON',
                        icon: Icons.copy_all_outlined,
                        onPressed: _copyDiagnostics,
                      ),
                      AppSecondaryButton(
                        label:
                            l10n?.supportSaveDiagnostics ??
                            'Save Bundle (.json)',
                        icon: Icons.download_outlined,
                        onPressed: _saveDiagnostics,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Semantics(
                    container: true,
                    liveRegion: true,
                    child: _statusMessage == null
                        ? const SizedBox.shrink()
                        : Text(
                            _statusMessage!,
                            style: TextStyle(
                              color: _statusIsError
                                  ? semantic.error
                                  : semantic.success,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Semantics(
                    container: true,
                    label: 'Redacted diagnostic JSON preview',
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      decoration: BoxDecoration(
                        color: semantic.surfaceSubtle,
                        borderRadius: AppRadii.controlRadius,
                        border: Border.all(color: semantic.borderSubtle),
                      ),
                      child: SelectableText(
                        _diagnosticsJson,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(fontFamily: 'monospace'),
                      ),
                    ),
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
                    title: 'Release Integrity & Opt-In Update Manifest',
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  const Text(
                    'Current build: v1.0.0+1. Background update polling and telemetry are permanently OFF. Signed manifest verification (`alt-update-manifest/v1`, Ed25519 + SHA-256) runs only when explicitly requested.',
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Enable manual opt-in manifest verification',
                    ),
                    subtitle: const Text(
                      'Default OFF — zero background HTTP requests ever occur automatically.',
                    ),
                    value: _optInUpdateCheckEnabled,
                    onChanged: (v) => setState(() {
                      _optInUpdateCheckEnabled = v;
                      _updateStatus = v
                          ? 'Manual HTTPS/Ed25519 manifest check armed (zero background traffic).'
                          : 'Standalone offline mode: update checks disabled.';
                    }),
                  ),
                  if (_optInUpdateCheckEnabled) ...[
                    AppTextInput(
                      label: 'HTTPS Manifest URL',
                      controller: _manifestUrlCtrl,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    AppSecondaryButton(
                      label: 'Validate Manifest URL Policy',
                      icon: Icons.verified_user_outlined,
                      onPressed: () {
                        final ok = UpdateManifestCodec.isTrustedHttpsUrl(
                          _manifestUrlCtrl.text,
                        );
                        setState(() {
                          _updateStatus = ok
                              ? 'HTTPS URL accepted. No release manifest fetched until a signed manifest endpoint is published.'
                              : 'Rejected URL: only clean HTTPS release origins without credentials are allowed.';
                        });
                      },
                    ),
                  ],
                  if (_updateStatus != null) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Semantics(
                      container: true,
                      liveRegion: true,
                      child: Text(_updateStatus!),
                    ),
                  ],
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
                    title:
                        l10n?.supportFeedbackTitle ??
                        'Feedback & Issue Reporting',
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  const Text(
                    'Before posting a bug report externally, review the redacted diagnostics bundle above and confirm you are not pasting private note content, files, or passphrases.',
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppSecondaryButton(
                    label:
                        l10n?.supportOpenIssuesButton ??
                        'Open GitHub Issues (Safe Confirmation)',
                    icon: Icons.open_in_new,
                    onPressed: () => confirmAndLaunchExternalUrl(
                      context: context,
                      ref: ref,
                      title: 'Activity & Learning Tracker — GitHub Issues',
                      rawUrl: SupportDiagnosticsScreen.defaultIssuesUrl,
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
