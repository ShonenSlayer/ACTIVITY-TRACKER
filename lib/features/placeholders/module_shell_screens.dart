import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/app/routing/app_destinations.dart';
import 'package:activity_learning_tracker/app/states/universal_state_widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Clean shell destination placeholder for modules implemented in Phases 04–11.
class ModulePlaceholderScreen extends ConsumerWidget {
  const ModulePlaceholderScreen({required this.destination, super.key});

  final AppDestination destination;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final density = ref.watch(themeSettingsProvider).density;
    final pad = AppSpacing.scaled(AppSpacing.md, density);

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
              title: destination.label,
              subtitle: 'Phase 03 navigation destination shell. Domain & database foundation is wired; module workflows follow in subsequent phases.',
              trailing: AppStatusBadge(
                label: 'Shell Route: ${destination.path}',
                tone: AppSemanticTone.info,
                icon: destination.icon,
              ),
            ),
            SizedBox(height: pad),
            AppEmptyStateView(
              title: '${destination.label} module is queued',
              description: 'No placeholder metrics or fake workflows are shown here. Use Settings to verify themes, density, accessibility, and storage states.',
              icon: destination.icon,
              actionLabel: 'Back to Dashboard',
              onAction: () => context.go(AppDestination.home.path),
            ),
          ],
        ),
      ),
    );
  }
}

/// Analytics & Reports shell demonstrating accessible chart + data table toggle.
class AnalyticsShellScreen extends ConsumerWidget {
  const AnalyticsShellScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final density = ref.watch(themeSettingsProvider).density;
    final pad = AppSpacing.scaled(AppSpacing.md, density);

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppBreakpoints.maxContentWidth,
        ),
        child: ListView(
          padding: EdgeInsets.all(pad),
          children: [
            const AppSectionHeader(
              title: 'Analytics & Reports',
              subtitle: 'Accessible chart-and-table pattern preview. Real deterministic metrics will compute from canonical records in Phase 10.',
            ),
            SizedBox(height: pad),
            const AppAccessibleChartPlaceholder(
              title: 'Weekly Focus Pattern (Accessible Chart Pattern)',
              isSampleData: true,
              rows: [
                (label: 'Mon', value: 45, unit: 'min'),
                (label: 'Tue', value: 60, unit: 'min'),
                (label: 'Wed', value: 30, unit: 'min'),
                (label: 'Thu', value: 75, unit: 'min'),
                (label: 'Fri', value: 50, unit: 'min'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
