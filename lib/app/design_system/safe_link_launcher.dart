import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/core/validation/safe_url_policy.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

enum ExternalLaunchOutcome { opened, cancelled, blockedInvalid, failedToLaunch }

/// Validates [rawUrl], shows a mandatory external-navigation confirmation modal
/// with scheme/host transparency, and launches via [SafeExternalLauncherAdapter].
Future<ExternalLaunchOutcome> confirmAndLaunchExternalUrl({
  required BuildContext context,
  required WidgetRef ref,
  required String title,
  required String rawUrl,
}) async {
  final validation = SafeUrlPolicy.validateExternalUri(rawUrl);
  if (!validation.isAllowed || validation.normalizedUri == null) {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('External Link Blocked'),
        content: Text(
          validation.rejectionReason ??
              'This resource is not a permitted HTTPS/HTTP URL.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
    return ExternalLaunchOutcome.blockedInvalid;
  }

  final uri = validation.normalizedUri!;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: const Text('Open External Link?'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(ctx).textTheme.titleSmall),
            const SizedBox(height: AppSpacing.xs),
            AppStatusBadge(
              label: validation.isHighRisk
                  ? 'Warning: ${uri.scheme.toUpperCase()} link'
                  : 'Verified HTTPS link',
              tone: validation.isHighRisk
                  ? AppSemanticTone.warning
                  : AppSemanticTone.success,
              icon: validation.isHighRisk
                  ? Icons.warning_amber_rounded
                  : Icons.verified_user_outlined,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Host: ${uri.host}${uri.hasPort ? ':${uri.port}' : ''}\n'
              'Target: ${uri.toString()}',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
            if (validation.warningMessage != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                validation.warningMessage!,
                style: Theme.of(ctx).textTheme.bodySmall
                    ?.copyWith(color: Theme.of(ctx).colorScheme.error),
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            const Text(
              'No private app data, notes, or credentials are attached when opening external links.',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Open in Browser'),
        ),
      ],
    ),
  );

  if (confirmed != true) {
    return ExternalLaunchOutcome.cancelled;
  }

  final launcher = ref.read(externalLauncherAdapterProvider);
  final ok = await launcher.launchExternal(uri);
  if (!ok && context.mounted) {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Unable to Open Link'),
        content: Text(
          'Your operating system or browser could not open "${uri.host}". '
          'Check that a default browser handler is configured.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
    return ExternalLaunchOutcome.failedToLaunch;
  }
  return ok
      ? ExternalLaunchOutcome.opened
      : ExternalLaunchOutcome.failedToLaunch;
}
