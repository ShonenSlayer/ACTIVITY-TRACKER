import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/domain/services/db_key_envelope_codec.dart';
import 'package:activity_learning_tracker/infrastructure/security/db_key_lifecycle.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Interactive setup, unlock, and recovery screen shown whenever encrypted local
/// storage requires a user passphrase or recovery key before opening SQLite.
class DatabaseUnlockView extends ConsumerStatefulWidget {
  const DatabaseUnlockView({super.key});

  @override
  ConsumerState<DatabaseUnlockView> createState() => _DatabaseUnlockViewState();
}

class _DatabaseUnlockViewState extends ConsumerState<DatabaseUnlockView> {
  final _passphraseCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  final _recoveryCtrl = TextEditingController();
  final _passphraseFocus = FocusNode();
  final _confirmFocus = FocusNode();
  final _recoveryFocus = FocusNode();
  bool _obscurePassphrase = true;
  bool _obscureConfirm = true;
  bool _obscureRecovery = true;
  bool _useRecoveryMode = false;
  bool _busy = false;
  String? _localValidationError;
  String? _passphraseFieldError;
  String? _confirmFieldError;
  String? _recoveryFieldError;

  @override
  void dispose() {
    _passphraseCtrl.dispose();
    _confirmCtrl.dispose();
    _recoveryCtrl.dispose();
    _passphraseFocus.dispose();
    _confirmFocus.dispose();
    _recoveryFocus.dispose();
    super.dispose();
  }

  Widget _buildSecretField({
    required TextEditingController controller,
    required FocusNode focusNode,
    required String labelText,
    required bool obscure,
    required VoidCallback onToggleObscure,
    required String toggleNoun,
    required TextInputAction textInputAction,
    required ValueChanged<String> onSubmitted,
    String? errorText,
    bool autofocus = false,
  }) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      obscureText: obscure,
      autofocus: autofocus,
      textInputAction: textInputAction,
      onSubmitted: onSubmitted,
      onChanged: (_) {
        if (_localValidationError != null ||
            _passphraseFieldError != null ||
            _confirmFieldError != null ||
            _recoveryFieldError != null) {
          setState(() {
            _localValidationError = null;
            _passphraseFieldError = null;
            _confirmFieldError = null;
            _recoveryFieldError = null;
          });
        }
      },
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

  @override
  Widget build(BuildContext context) {
    final storage = ref.watch(storageBootstrapProvider);
    final security = storage.securitySummary;
    final density = ref.watch(themeSettingsProvider).density;
    final pad = AppSpacing.scaled(AppSpacing.md, density);

    final isFirstSetup =
        security.status == DbStartupStatus.passphraseSetupRequired;
    final mustRecover =
        security.status == DbStartupStatus.missingKeyMetadata ||
        security.status == DbStartupStatus.corruptedKeyMetadata ||
        security.status == DbStartupStatus.osKeyUnavailable;
    final showRecoveryForm = _useRecoveryMode || mustRecover;
    final displayError = _localValidationError ?? storage.errorMessage;
    final hasAnyFieldError =
        _passphraseFieldError != null ||
        _confirmFieldError != null ||
        _recoveryFieldError != null;
    final fallbackFieldError = !hasAnyFieldError ? storage.errorMessage : null;
    final effectiveRecoveryError =
        _recoveryFieldError ?? (showRecoveryForm ? fallbackFieldError : null);
    final effectivePassphraseError =
        _passphraseFieldError ??
        (!showRecoveryForm ? fallbackFieldError : null);
    final effectiveConfirmError = _confirmFieldError;

    final title = isFirstSetup
        ? 'Set Up Encrypted Local Database'
        : (mustRecover
              ? 'Database Key Recovery Required'
              : 'Unlock Encrypted Workspace');

    final subtitle = isFirstSetup
        ? 'OS-protected key storage is unavailable on this host. Set a passphrase '
              '(minimum 8 characters) to initialize your SQLite3MultipleCiphers database.'
        : (mustRecover
              ? 'No plaintext fallback is permitted while encrypted storage is intact. '
                    'Provide your 64-character hexadecimal recovery key to unlock.'
              : 'Enter your passphrase (or switch to Recovery Key) to decrypt and open local storage.');

    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(pad),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: AppCard(
            density: density,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppSectionHeader(
                  title: title,
                  subtitle: subtitle,
                  trailing: const AppStatusBadge(
                    label: 'Encrypted Lock',
                    tone: AppSemanticTone.warning,
                    icon: Icons.lock_outline,
                  ),
                ),
                SizedBox(height: pad),
                Semantics(
                  container: true,
                  liveRegion: true,
                  label: displayError != null && displayError.trim().isNotEmpty
                      ? 'Blocked: $displayError'
                      : null,
                  child: displayError != null && displayError.trim().isNotEmpty
                      ? Padding(
                          padding: EdgeInsets.only(bottom: pad),
                          child: AppCard(
                            density: density,
                            child: MergeSemantics(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const AppStatusBadge(
                                    label: 'Blocked',
                                    tone: AppSemanticTone.error,
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(displayError),
                                ],
                              ),
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                if (!showRecoveryForm) ...[
                  _buildSecretField(
                    controller: _passphraseCtrl,
                    focusNode: _passphraseFocus,
                    labelText: isFirstSetup
                        ? 'Create Database Passphrase'
                        : 'Database Passphrase',
                    obscure: _obscurePassphrase,
                    onToggleObscure: () => setState(
                      () => _obscurePassphrase = !_obscurePassphrase,
                    ),
                    toggleNoun: 'passphrase',
                    autofocus: true,
                    errorText: effectivePassphraseError,
                    textInputAction: isFirstSetup
                        ? TextInputAction.next
                        : TextInputAction.done,
                    onSubmitted: (_) {
                      if (isFirstSetup) {
                        _confirmFocus.requestFocus();
                      } else {
                        _submit(isFirstSetup, mustRecover);
                      }
                    },
                  ),
                  if (isFirstSetup) ...[
                    const SizedBox(height: AppSpacing.sm),
                    _buildSecretField(
                      controller: _confirmCtrl,
                      focusNode: _confirmFocus,
                      labelText: 'Confirm Passphrase',
                      obscure: _obscureConfirm,
                      onToggleObscure: () =>
                          setState(() => _obscureConfirm = !_obscureConfirm),
                      toggleNoun: 'confirmation passphrase',
                      errorText: effectiveConfirmError,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _submit(isFirstSetup, mustRecover),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    const Text(
                      'Important: There is no cloud reset or passphrase backdoor. '
                      'Record your recovery key or create verified .altbak backups regularly.',
                    ),
                  ],
                ] else ...[
                  _buildSecretField(
                    controller: _recoveryCtrl,
                    focusNode: _recoveryFocus,
                    labelText: '64-Character Hex Recovery Key',
                    obscure: _obscureRecovery,
                    onToggleObscure: () =>
                        setState(() => _obscureRecovery = !_obscureRecovery),
                    toggleNoun: 'recovery key',
                    autofocus: true,
                    errorText: effectiveRecoveryError,
                    textInputAction: TextInputAction.next,
                    onSubmitted: (_) => _passphraseFocus.requestFocus(),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _buildSecretField(
                    controller: _passphraseCtrl,
                    focusNode: _passphraseFocus,
                    labelText: 'Optional New Passphrase (to re-bind unlock)',
                    obscure: _obscurePassphrase,
                    onToggleObscure: () => setState(
                      () => _obscurePassphrase = !_obscurePassphrase,
                    ),
                    toggleNoun: 'new passphrase',
                    errorText: _passphraseFieldError,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _submit(isFirstSetup, mustRecover),
                  ),
                ],
                SizedBox(height: pad),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    AppPrimaryButton(
                      label: _busy
                          ? 'Unlocking...'
                          : (isFirstSetup
                                ? 'Create Encrypted Database'
                                : 'Unlock Database'),
                      icon: Icons.lock_open_outlined,
                      onPressed: _busy
                          ? null
                          : () => _submit(isFirstSetup, mustRecover),
                    ),
                    if (!isFirstSetup && !mustRecover)
                      AppSecondaryButton(
                        label: _useRecoveryMode
                            ? 'Use Passphrase Instead'
                            : 'Use Recovery Key',
                        onPressed: _busy
                            ? null
                            : () {
                                _passphraseCtrl.clear();
                                _confirmCtrl.clear();
                                _recoveryCtrl.clear();
                                setState(() {
                                  _useRecoveryMode = !_useRecoveryMode;
                                  _localValidationError = null;
                                  _passphraseFieldError = null;
                                  _confirmFieldError = null;
                                  _recoveryFieldError = null;
                                });
                                WidgetsBinding.instance.addPostFrameCallback((
                                  _,
                                ) {
                                  if (!mounted) return;
                                  (_useRecoveryMode
                                          ? _recoveryFocus
                                          : _passphraseFocus)
                                      .requestFocus();
                                });
                              },
                      ),
                    if (security.status == DbStartupStatus.osKeyUnavailable)
                      AppSecondaryButton(
                        label: 'Retry OS Keychain',
                        onPressed: _busy
                            ? null
                            : () => ref
                                  .read(storageBootstrapProvider.notifier)
                                  .initialize(),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _submit(bool isFirstSetup, bool mustRecover) async {
    setState(() {
      _localValidationError = null;
      _passphraseFieldError = null;
      _confirmFieldError = null;
      _recoveryFieldError = null;
    });
    final notifier = ref.read(storageBootstrapProvider.notifier);

    if (_useRecoveryMode || mustRecover) {
      final recovery = _recoveryCtrl.text.trim();
      if (!RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(recovery)) {
        const msg = 'Recovery key must be exactly 64 hexadecimal characters.';
        setState(() {
          _localValidationError = msg;
          _recoveryFieldError = msg;
        });
        _recoveryFocus.requestFocus();
        return;
      }
      final optionalPass = _passphraseCtrl.text;
      if (optionalPass.isNotEmpty &&
          optionalPass.length < DbKeyEnvelopeCodec.minPassphraseLength) {
        const msg =
            'Replacement passphrase must be at least 8 characters long.';
        setState(() {
          _localValidationError = msg;
          _passphraseFieldError = msg;
        });
        _passphraseFocus.requestFocus();
        return;
      }
      setState(() => _busy = true);
      try {
        await notifier.unlockWithRecoveryKey(
          recovery,
          newPassphrase: optionalPass.isEmpty ? null : optionalPass,
        );
      } finally {
        if (mounted) {
          _recoveryCtrl.clear();
          _passphraseCtrl.clear();
          setState(() => _busy = false);
        }
      }
      return;
    }

    final pass = _passphraseCtrl.text;
    if (pass.isEmpty) {
      const msg = 'Please enter a passphrase.';
      setState(() {
        _localValidationError = msg;
        _passphraseFieldError = msg;
      });
      _passphraseFocus.requestFocus();
      return;
    }
    if (isFirstSetup) {
      if (pass.length < DbKeyEnvelopeCodec.minPassphraseLength) {
        const msg = 'Passphrase must be at least 8 characters long.';
        setState(() {
          _localValidationError = msg;
          _passphraseFieldError = msg;
        });
        _passphraseFocus.requestFocus();
        return;
      }
      if (pass != _confirmCtrl.text) {
        const msg = 'Passphrases do not match.';
        setState(() {
          _localValidationError = msg;
          _confirmFieldError = msg;
        });
        _confirmFocus.requestFocus();
        return;
      }
    }

    setState(() => _busy = true);
    try {
      await notifier.unlockWithPassphrase(pass);
    } finally {
      if (mounted) {
        _passphraseCtrl.clear();
        _confirmCtrl.clear();
        setState(() => _busy = false);
      }
    }
  }
}
