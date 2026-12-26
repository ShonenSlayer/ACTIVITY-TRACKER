import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/core/security/sensitive_data_redactor.dart';
import 'package:activity_learning_tracker/domain/entities/calendar_reminder.dart';
import 'package:activity_learning_tracker/domain/services/db_key_envelope_codec.dart';
import 'package:activity_learning_tracker/features/calendar/calendar_controller.dart';
import 'package:activity_learning_tracker/infrastructure/platform/platform_capability_matrix.dart';
import 'package:activity_learning_tracker/infrastructure/security/db_key_lifecycle.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Displays native SQLite3MultipleCiphers encryption status and exposes
/// key lifecycle actions (lock, enable encryption, mode switch, recovery key).
class DatabaseSecurityCard extends ConsumerWidget {
  const DatabaseSecurityCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final storage = ref.watch(storageBootstrapProvider);
    final density = ref.watch(themeSettingsProvider).density;
    final security = storage.securitySummary;
    final notificationGranted =
        storage.database != null &&
        ref.watch(
          calendarControllerProvider.select(
            (s) =>
                s.preferences.permissionStatus ==
                ReminderPermissionStatus.granted,
          ),
        );

    final badge = switch (security.status) {
      DbStartupStatus.readyEncrypted => const AppStatusBadge(
        label: 'Encrypted at Rest (sqlite3mc)',
        tone: AppSemanticTone.success,
        icon: Icons.enhanced_encryption_outlined,
      ),
      DbStartupStatus.readyLegacyUnencrypted => const AppStatusBadge(
        label: 'Unencrypted Legacy DB',
        tone: AppSemanticTone.warning,
        icon: Icons.no_encryption_outlined,
      ),
      DbStartupStatus.notApplicable => const AppStatusBadge(
        label: 'Web Origin Sandbox',
        tone: AppSemanticTone.neutral,
        icon: Icons.public_outlined,
      ),
      _ => const AppStatusBadge(
        label: 'Locked',
        tone: AppSemanticTone.warning,
        icon: Icons.lock_outline,
      ),
    };

    return AppCard(
      density: density,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            headingLevel: 2,
            child: Text(
              'Database Encryption & Key Protection',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              badge,
              if (security.cipherName != null &&
                  security.cipherName!.isNotEmpty)
                AppStatusBadge(
                  label: 'Cipher: ${security.cipherName}',
                  tone: AppSemanticTone.info,
                  icon: Icons.vpn_key_outlined,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text('Protection Mode: ${security.mode.label}'),
          if (security.statusMessage != null &&
              security.statusMessage!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              security.statusMessage!,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (storage.database != null &&
              security.status == DbStartupStatus.readyLegacyUnencrypted) ...[
            const SizedBox(height: AppSpacing.sm),
            AppPrimaryButton(
              label: 'Encrypt Local Database Now',
              icon: Icons.enhanced_encryption_outlined,
              onPressed: () => _openEncryptLegacyDialog(context, ref, security),
            ),
          ],
          if (storage.database != null &&
              security.status == DbStartupStatus.readyEncrypted &&
              security.supportedOnPlatform) ...[
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                AppSecondaryButton(
                  label: 'Lock Workspace Now',
                  icon: Icons.lock_outline,
                  onPressed: () => ref
                      .read(storageBootstrapProvider.notifier)
                      .lockDatabase(),
                ),
                AppSecondaryButton(
                  label: security.mode == DbProtectionMode.osProtected
                      ? 'Switch to Passphrase Lock'
                      : 'Change Passphrase / Unlock Mode',
                  icon: Icons.password_outlined,
                  onPressed: () =>
                      _openSwitchModeDialog(context, ref, security),
                ),
                AppSecondaryButton(
                  label: 'View Recovery Key',
                  icon: Icons.key_outlined,
                  onPressed: () => _openRecoveryKeyDialog(context, ref),
                ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          _PlatformCapabilitiesSection(
            osKeyProtectorAvailable: security.osKeyProtectorAvailable,
            notificationGranted: notificationGranted,
          ),
        ],
      ),
    );
  }

  Widget _buildDialogSecretField({
    required TextEditingController controller,
    required FocusNode focusNode,
    required String labelText,
    required bool obscure,
    required VoidCallback onToggleObscure,
    required String toggleNoun,
    required TextInputAction textInputAction,
    required ValueChanged<String> onSubmitted,
    required VoidCallback onChanged,
    String? errorText,
  }) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      obscureText: obscure,
      textInputAction: textInputAction,
      onSubmitted: onSubmitted,
      onChanged: (_) => onChanged(),
      decoration: InputDecoration(
        labelText: labelText,
        errorText: errorText,
        errorMaxLines: 3,
        border: const OutlineInputBorder(),
        suffixIcon: IconButton(
          tooltip: obscure ? 'Show $toggleNoun' : 'Hide $toggleNoun',
          icon: Icon(
            obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
          ),
          onPressed: onToggleObscure,
        ),
      ),
    );
  }

  Widget _buildDialogErrorRegion(BuildContext ctx, String? error) {
    final errorColor = Theme.of(ctx).colorScheme.error;
    return Semantics(
      container: true,
      liveRegion: true,
      label: error == null ? null : 'Error: $error',
      child: error == null
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: MergeSemantics(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.error_outline,
                      color: errorColor,
                      size: 18,
                      semanticLabel: 'Error',
                    ),
                    const SizedBox(width: AppSpacing.xxs),
                    Expanded(
                      child: Text(
                        'Error: $error',
                        style: TextStyle(color: errorColor),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Future<void> _openEncryptLegacyDialog(
    BuildContext context,
    WidgetRef ref,
    DatabaseSecuritySummary security,
  ) async {
    var mode = security.osKeyProtectorAvailable
        ? DbProtectionMode.osProtected
        : DbProtectionMode.passphrase;
    final passCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    final passFocus = FocusNode();
    final confirmFocus = FocusNode();
    var obscurePass = true;
    var obscureConfirm = true;
    String? error;
    String? passError;
    String? confirmError;
    var busy = false;

    Future<void> submit(
      BuildContext ctx,
      void Function(void Function()) setModalState,
    ) async {
      if (busy) return;
      if (mode == DbProtectionMode.passphrase) {
        if (passCtrl.text.length < DbKeyEnvelopeCodec.minPassphraseLength) {
          const msg = 'Passphrase must be at least 8 characters.';
          setModalState(() {
            error = msg;
            passError = msg;
            confirmError = null;
          });
          passFocus.requestFocus();
          return;
        }
        if (passCtrl.text != confirmCtrl.text) {
          const msg = 'Passphrases do not match.';
          setModalState(() {
            error = msg;
            passError = null;
            confirmError = msg;
          });
          confirmFocus.requestFocus();
          return;
        }
      }
      setModalState(() {
        busy = true;
        error = null;
        passError = null;
        confirmError = null;
      });
      try {
        await ref
            .read(storageBootstrapProvider.notifier)
            .enableEncryptionOnLegacyDatabase(
              targetMode: mode,
              passphrase: mode == DbProtectionMode.passphrase
                  ? passCtrl.text
                  : null,
            );
        if (ctx.mounted) Navigator.of(ctx).pop();
      } catch (e) {
        final redacted = SensitiveDataRedactor.redactError(e);
        setModalState(() {
          busy = false;
          error = redacted;
          if (mode == DbProtectionMode.passphrase) {
            passError = redacted;
          }
        });
      }
    }

    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) => PopScope(
            canPop: !busy,
            child: AlertDialog(
              scrollable: true,
              title: const Text('Encrypt Existing Local Database'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Creates an atomic pre-encryption snapshot before converting '
                    'local SQLite storage to SQLite3MultipleCiphers encryption.',
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  DropdownButtonFormField<DbProtectionMode>(
                    initialValue: mode,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Key Protection Mode',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      if (security.osKeyProtectorAvailable)
                        const DropdownMenuItem(
                          value: DbProtectionMode.osProtected,
                          child: Text('OS-Protected Keychain (Windows DPAPI)'),
                        ),
                      const DropdownMenuItem(
                        value: DbProtectionMode.passphrase,
                        child: Text('Custom Passphrase Lock (PBKDF2 + GCM)'),
                      ),
                    ],
                    onChanged: busy
                        ? null
                        : (v) {
                            if (v != null) {
                              setModalState(() {
                                mode = v;
                                error = null;
                                passError = null;
                                confirmError = null;
                              });
                            }
                          },
                  ),
                  if (mode == DbProtectionMode.passphrase) ...[
                    const SizedBox(height: AppSpacing.sm),
                    _buildDialogSecretField(
                      controller: passCtrl,
                      focusNode: passFocus,
                      labelText: 'Passphrase (min 8 chars)',
                      obscure: obscurePass,
                      onToggleObscure: () =>
                          setModalState(() => obscurePass = !obscurePass),
                      toggleNoun: 'passphrase',
                      errorText: passError,
                      textInputAction: TextInputAction.next,
                      onSubmitted: (_) => confirmFocus.requestFocus(),
                      onChanged: () => setModalState(() {
                        error = null;
                        passError = null;
                      }),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    _buildDialogSecretField(
                      controller: confirmCtrl,
                      focusNode: confirmFocus,
                      labelText: 'Confirm Passphrase',
                      obscure: obscureConfirm,
                      onToggleObscure: () =>
                          setModalState(() => obscureConfirm = !obscureConfirm),
                      toggleNoun: 'confirmation passphrase',
                      errorText: confirmError,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => submit(ctx, setModalState),
                      onChanged: () => setModalState(() {
                        error = null;
                        confirmError = null;
                      }),
                    ),
                  ],
                  _buildDialogErrorRegion(ctx, error),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: busy ? null : () => Navigator.of(ctx).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: busy ? null : () => submit(ctx, setModalState),
                  child: Text(busy ? 'Encrypting...' : 'Encrypt Database'),
                ),
              ],
            ),
          ),
        ),
      );
    } finally {
      passCtrl.dispose();
      confirmCtrl.dispose();
      passFocus.dispose();
      confirmFocus.dispose();
    }
  }

  Future<void> _openSwitchModeDialog(
    BuildContext context,
    WidgetRef ref,
    DatabaseSecuritySummary security,
  ) async {
    var mode = security.mode == DbProtectionMode.osProtected
        ? DbProtectionMode.passphrase
        : (security.osKeyProtectorAvailable
              ? DbProtectionMode.osProtected
              : DbProtectionMode.passphrase);
    final passCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    final passFocus = FocusNode();
    final confirmFocus = FocusNode();
    var obscurePass = true;
    var obscureConfirm = true;
    String? error;
    String? passError;
    String? confirmError;
    var busy = false;

    Future<void> submit(
      BuildContext ctx,
      void Function(void Function()) setModalState,
    ) async {
      if (busy) return;
      if (mode == DbProtectionMode.passphrase) {
        if (passCtrl.text.length < DbKeyEnvelopeCodec.minPassphraseLength) {
          const msg = 'Passphrase must be at least 8 characters.';
          setModalState(() {
            error = msg;
            passError = msg;
            confirmError = null;
          });
          passFocus.requestFocus();
          return;
        }
        if (passCtrl.text != confirmCtrl.text) {
          const msg = 'Passphrases do not match.';
          setModalState(() {
            error = msg;
            passError = null;
            confirmError = msg;
          });
          confirmFocus.requestFocus();
          return;
        }
      }
      setModalState(() {
        busy = true;
        error = null;
        passError = null;
        confirmError = null;
      });
      try {
        await ref
            .read(storageBootstrapProvider.notifier)
            .switchEncryptionProtection(
              targetMode: mode,
              newPassphrase: mode == DbProtectionMode.passphrase
                  ? passCtrl.text
                  : null,
            );
        if (ctx.mounted) Navigator.of(ctx).pop();
      } catch (e) {
        final redacted = SensitiveDataRedactor.redactError(e);
        setModalState(() {
          busy = false;
          error = redacted;
          if (mode == DbProtectionMode.passphrase) {
            passError = redacted;
          }
        });
      }
    }

    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) => PopScope(
            canPop: !busy,
            child: AlertDialog(
              scrollable: true,
              title: const Text('Update Key Protection Mode'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<DbProtectionMode>(
                    initialValue: mode,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Key Protection Mode',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      if (security.osKeyProtectorAvailable)
                        const DropdownMenuItem(
                          value: DbProtectionMode.osProtected,
                          child: Text('OS-Protected Keychain (Windows DPAPI)'),
                        ),
                      const DropdownMenuItem(
                        value: DbProtectionMode.passphrase,
                        child: Text('Custom Passphrase Lock (PBKDF2 + GCM)'),
                      ),
                    ],
                    onChanged: busy
                        ? null
                        : (v) {
                            if (v != null) {
                              setModalState(() {
                                mode = v;
                                error = null;
                                passError = null;
                                confirmError = null;
                              });
                            }
                          },
                  ),
                  if (mode == DbProtectionMode.passphrase) ...[
                    const SizedBox(height: AppSpacing.sm),
                    _buildDialogSecretField(
                      controller: passCtrl,
                      focusNode: passFocus,
                      labelText: 'New Passphrase (min 8 chars)',
                      obscure: obscurePass,
                      onToggleObscure: () =>
                          setModalState(() => obscurePass = !obscurePass),
                      toggleNoun: 'new passphrase',
                      errorText: passError,
                      textInputAction: TextInputAction.next,
                      onSubmitted: (_) => confirmFocus.requestFocus(),
                      onChanged: () => setModalState(() {
                        error = null;
                        passError = null;
                      }),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    _buildDialogSecretField(
                      controller: confirmCtrl,
                      focusNode: confirmFocus,
                      labelText: 'Confirm Passphrase',
                      obscure: obscureConfirm,
                      onToggleObscure: () =>
                          setModalState(() => obscureConfirm = !obscureConfirm),
                      toggleNoun: 'confirmation passphrase',
                      errorText: confirmError,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => submit(ctx, setModalState),
                      onChanged: () => setModalState(() {
                        error = null;
                        confirmError = null;
                      }),
                    ),
                  ],
                  _buildDialogErrorRegion(ctx, error),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: busy ? null : () => Navigator.of(ctx).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: busy ? null : () => submit(ctx, setModalState),
                  child: Text(busy ? 'Saving...' : 'Save Protection Mode'),
                ),
              ],
            ),
          ),
        ),
      );
    } finally {
      passCtrl.dispose();
      confirmCtrl.dispose();
      passFocus.dispose();
      confirmFocus.dispose();
    }
  }

  Future<void> _openRecoveryKeyDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final confirmed = await showAppConfirmDialog(
      context: context,
      title: 'Reveal 256-bit Database Recovery Key?',
      message:
          'Anyone holding this 64-character hex key can decrypt your local '
          'SQLite database. Ensure nobody else is viewing your screen.',
      confirmLabel: 'Reveal Key',
    );
    if (!confirmed || !context.mounted) return;
    final keyHex = ref
        .read(storageBootstrapProvider.notifier)
        .revealRecoveryHexKeyIfUnlocked();
    if (keyHex == null || keyHex.isEmpty) return;

    final messenger = ScaffoldMessenger.maybeOf(context);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Database Recovery Key (256-bit Hex)'),
        content: SelectableText(keyHex),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: keyHex));
              Navigator.of(ctx).pop();
              messenger?.showSnackBar(
                const SnackBar(
                  content: Text(
                    'Recovery key copied to clipboard. Clear clipboard when finished.',
                  ),
                ),
              );
            },
            child: const Text('Copy & Close'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

class _PlatformCapabilitiesSection extends StatelessWidget {
  const _PlatformCapabilitiesSection({
    required this.osKeyProtectorAvailable,
    required this.notificationGranted,
  });

  final bool osKeyProtectorAvailable;
  final bool notificationGranted;

  @override
  Widget build(BuildContext context) {
    final report = PlatformCapabilityReport.current(
      notificationGranted: notificationGranted,
      osKeyProtectorAvailable: osKeyProtectorAvailable,
    );
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(top: AppSpacing.xs),
      title: Text(
        'Platform & OS Capabilities (${report.platformLabel})',
        style: Theme.of(context).textTheme.titleSmall,
      ),
      subtitle: const Text(
        'Honest status of local keystore, notifications, file picker, audio cue, and external link bridges',
      ),
      children: [
        for (final cap in report.all)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: Semantics(
              container: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xxs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        cap.featureName,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      AppStatusBadge(
                        label: switch (cap.state) {
                          CapabilitySupportState.nativeActive =>
                            'Native Active',
                          CapabilitySupportState.pluginCompiledViaCi =>
                            'Plugin Wired (CI)',
                          CapabilitySupportState.webSupported =>
                            'Web Supported',
                          CapabilitySupportState.inAppFallbackOnly =>
                            'In-App Fallback',
                          CapabilitySupportState.unavailable => 'Unavailable',
                        },
                        tone: switch (cap.state) {
                          CapabilitySupportState.nativeActive ||
                          CapabilitySupportState.webSupported =>
                            AppSemanticTone.success,
                          CapabilitySupportState.pluginCompiledViaCi =>
                            AppSemanticTone.info,
                          CapabilitySupportState.inAppFallbackOnly =>
                            AppSemanticTone.warning,
                          CapabilitySupportState.unavailable =>
                            AppSemanticTone.neutral,
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    cap.detail,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
