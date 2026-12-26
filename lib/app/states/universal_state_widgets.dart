import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:material_ui/material_ui.dart';

enum PersistenceSavePhase { idle, saving, saved, failed }

/// Honest saving/saved/failed indicator that never reports saved prematurely.
class AppSaveStatusChip extends StatelessWidget {
  const AppSaveStatusChip({required this.phase, this.errorDetail, super.key});

  final PersistenceSavePhase phase;
  final String? errorDetail;

  @override
  Widget build(BuildContext context) {
    final (label, tone, icon) = switch (phase) {
      PersistenceSavePhase.idle => (
        'Local Ready',
        AppSemanticTone.neutral,
        Icons.storage_outlined,
      ),
      PersistenceSavePhase.saving => (
        'Saving...',
        AppSemanticTone.info,
        Icons.sync,
      ),
      PersistenceSavePhase.saved => (
        'Saved Locally',
        AppSemanticTone.success,
        Icons.check_circle_outline,
      ),
      PersistenceSavePhase.failed => (
        errorDetail == null ? 'Save Failed' : 'Save Failed: $errorDetail',
        AppSemanticTone.error,
        Icons.error_outline,
      ),
    };

    return Semantics(
      container: true,
      liveRegion: phase != PersistenceSavePhase.idle,
      child: Tooltip(
        message: label,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 240),
          child: AppStatusBadge(label: label, tone: tone, icon: icon),
        ),
      ),
    );
  }
}

/// Sync status placeholder clarifying local-first standalone operation.
class AppSyncStatusBadge extends StatelessWidget {
  const AppSyncStatusBadge({this.isOffline = false, super.key});

  final bool isOffline;

  @override
  Widget build(BuildContext context) {
    return AppStatusBadge(
      label: isOffline ? 'Offline (Local-First)' : 'Standalone Local Mode',
      tone: isOffline ? AppSemanticTone.warning : AppSemanticTone.neutral,
      icon: isOffline ? Icons.cloud_off_outlined : Icons.offline_pin_outlined,
    );
  }
}

/// Standard loading state with accessible semantics.
class AppLoadingView extends StatelessWidget {
  const AppLoadingView({this.message = 'Loading workspace data...', super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      container: true,
      liveRegion: true,
      excludeSemantics: true,
      label: message,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (reducedMotion)
                Icon(
                  Icons.hourglass_empty,
                  size: AppIconSizes.emptyState,
                  color: Theme.of(context).colorScheme.primary,
                )
              else
                const CircularProgressIndicator(),
              const SizedBox(height: AppSpacing.md),
              Text(message, style: Theme.of(context).textTheme.bodyMedium),
            ],
          ),
        ),
      ),
    );
  }
}

/// Standard empty state with honest guidance and optional primary action.
class AppEmptyStateView extends StatelessWidget {
  const AppEmptyStateView({
    required this.title,
    required this.description,
    this.icon = Icons.inbox_outlined,
    this.actionLabel,
    this.onAction,
    super.key,
  });

  final String title;
  final String description;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: AppCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: AppIconSizes.emptyState,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: AppSpacing.sm),
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                description,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: AppSpacing.md),
                AppPrimaryButton(label: actionLabel!, onPressed: onAction),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Recoverable error / storage-unavailable state preserving user control.
class AppErrorView extends StatelessWidget {
  const AppErrorView({
    required this.title,
    required this.message,
    this.onRetry,
    this.secondaryLabel,
    this.onSecondary,
    super.key,
  });

  final String title;
  final String message;
  final VoidCallback? onRetry;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: AppCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                container: true,
                liveRegion: true,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppStatusBadge(
                      label: title,
                      tone: AppSemanticTone.error,
                      icon: Icons.error_outline,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      message,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  if (onRetry != null)
                    AppPrimaryButton(
                      label: 'Retry',
                      icon: Icons.refresh,
                      onPressed: onRetry,
                    ),
                  if (secondaryLabel != null && onSecondary != null)
                    AppSecondaryButton(
                      label: secondaryLabel!,
                      onPressed: onSecondary,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Non-dismissible warning banner when durable browser storage is unavailable.
class AppNonDurableStorageBanner extends StatelessWidget {
  const AppNonDurableStorageBanner({
    required this.backendName,
    this.onExportRecovery,
    super.key,
  });

  final String backendName;
  final VoidCallback? onExportRecovery;

  @override
  Widget build(BuildContext context) {
    final semantic = Theme.of(context).semanticColors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: semantic.warningContainer,
        borderRadius: AppRadii.cardRadius,
        border: Border.all(color: semantic.warning),
      ),
      child: Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Semantics(
            container: true,
            liveRegion: true,
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  color: semantic.onWarningContainer,
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Text(
                    'Durable storage unavailable ($backendName). Changes may be lost on restart — export a recovery backup.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: semantic.onWarningContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (onExportRecovery != null)
            AppSecondaryButton(
              label: 'Export Recovery',
              icon: Icons.download_outlined,
              onPressed: onExportRecovery,
            ),
        ],
      ),
    );
  }
}

/// Reusable banner for offline or permission-denied conditions.
class AppAdvisoryBanner extends StatelessWidget {
  const AppAdvisoryBanner({
    required this.title,
    required this.message,
    required this.tone,
    required this.icon,
    this.actionLabel,
    this.actionSemanticLabel,
    this.onAction,
    this.liveRegion,
    super.key,
  });

  final String title;
  final String message;
  final AppSemanticTone tone;
  final IconData icon;
  final String? actionLabel;
  final String? actionSemanticLabel;
  final VoidCallback? onAction;
  final bool? liveRegion;

  @override
  Widget build(BuildContext context) {
    final semantic = Theme.of(context).semanticColors;
    final (bg, fg) = switch (tone) {
      AppSemanticTone.warning => (
        semantic.warningContainer,
        semantic.onWarningContainer,
      ),
      AppSemanticTone.error => (
        semantic.errorContainer,
        semantic.onErrorContainer,
      ),
      AppSemanticTone.info => (
        semantic.infoContainer,
        semantic.onInfoContainer,
      ),
      AppSemanticTone.success => (
        semantic.successContainer,
        semantic.onSuccessContainer,
      ),
      AppSemanticTone.neutral => (
        semantic.surfaceSubtle,
        Theme.of(context).colorScheme.onSurface,
      ),
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: AppRadii.cardRadius,
        border: Border.all(color: semantic.borderSubtle),
      ),
      child: Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Semantics(
            container: true,
            liveRegion:
                liveRegion ??
                (tone == AppSemanticTone.error ||
                    tone == AppSemanticTone.warning),
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Icon(icon, color: fg, size: AppIconSizes.md),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 700),
                  child: Text(
                    '$title: $message',
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: fg),
                  ),
                ),
              ],
            ),
          ),
          if (actionLabel != null && onAction != null)
            AppSecondaryButton(
              label: actionLabel!,
              semanticLabel: actionSemanticLabel,
              onPressed: onAction,
            ),
        ],
      ),
    );
  }
}

/// Shows an accessible confirmation & undo SnackBar.
void showUndoActionSnackBar({
  required BuildContext context,
  required String message,
  required VoidCallback onUndo,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        action: SnackBarAction(label: 'Undo', onPressed: onUndo),
      ),
    );
}
