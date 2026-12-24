import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/app/states/universal_state_widgets.dart';
import 'package:activity_learning_tracker/features/achievements/achievements_section.dart';
import 'package:activity_learning_tracker/features/settings/database_security_card.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Interactive settings shell verifying themes, density, accessibility, identity, and storage states.
class SettingsShellScreen extends ConsumerWidget {
  const SettingsShellScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final identity = ref.watch(appIdentityProvider);
    final themeSettings = ref.watch(themeSettingsProvider);
    final themeNotifier = ref.read(themeSettingsProvider.notifier);
    final storage = ref.watch(storageBootstrapProvider);
    final storageNotifier = ref.read(storageBootstrapProvider.notifier);
    final pad = AppSpacing.scaled(AppSpacing.md, themeSettings.density);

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
              title: 'Settings & Diagnostics',
              subtitle: 'Customize appearance, accessibility, and inspect local-first storage and universal states.',
            ),
            SizedBox(height: pad),
            AppCard(
              density: themeSettings.density,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      'Theme & Accessibility',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      for (final pref in AppThemePreference.values)
                        ChoiceChip(
                          label: Text(_themeLabel(pref)),
                          selected: themeSettings.themePreference == pref,
                          onSelected: (_) =>
                              themeNotifier.setThemePreference(pref),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Density Mode',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      for (final d in AppDensityMode.values)
                        ChoiceChip(
                          label: Text(
                            d.name[0].toUpperCase() + d.name.substring(1),
                          ),
                          selected: themeSettings.density == d,
                          onSelected: (_) => themeNotifier.setDensity(d),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Accent Preset',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      for (final a in AppAccentPreset.values)
                        ChoiceChip(
                          label: Text(a.label),
                          selected: themeSettings.accent == a,
                          onSelected: (_) => themeNotifier.setAccent(a),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final labelWidget = Text(
                        'Text Scaling (${themeSettings.textScale.toStringAsFixed(2)}x)',
                      );
                      final sliderWidget = Semantics(
                        label: 'Text scaling factor',
                        child: Slider(
                          value: themeSettings.textScale,
                          min: 0.85,
                          max: 2.0,
                          divisions: 23,
                          label:
                              '${themeSettings.textScale.toStringAsFixed(2)}x',
                          semanticFormatterCallback: (v) =>
                              '${v.toStringAsFixed(2)}x',
                          onChanged: themeNotifier.setTextScale,
                        ),
                      );
                      if (constraints.maxWidth < 520) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [labelWidget, sliderWidget],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: labelWidget),
                          Expanded(flex: 2, child: sliderWidget),
                        ],
                      );
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Reduce Motion'),
                    subtitle: const Text(
                      'Disables shell animations alongside system accessibility settings.',
                    ),
                    value: themeSettings.reduceMotion,
                    onChanged: themeNotifier.setReduceMotion,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  AppSecondaryButton(
                    label: 'Reset Appearance Defaults',
                    onPressed: () async {
                      final confirmed = await showAppConfirmDialog(
                        context: context,
                        title: 'Reset appearance settings?',
                        message: 'Theme, accent, density, and text scale will revert to defaults.',
                        confirmLabel: 'Reset',
                      );
                      if (!confirmed || !context.mounted) return;
                      final prev = themeSettings;
                      themeNotifier.resetDefaults();
                      showUndoActionSnackBar(
                        context: context,
                        message: 'Appearance settings reset.',
                        onUndo: () => themeNotifier.applyState(prev),
                      );
                    },
                  ),
                ],
              ),
            ),
            SizedBox(height: pad),
            AppCard(
              density: themeSettings.density,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      'Application Identity & Local Storage State',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text('Name: ${identity.applicationName}'),
                  Text('Package ID: ${identity.packageId}'),
                  Text('Storage Backend: ${storage.backendName}'),
                  Text('Durable: ${storage.isDurable}'),
                  const SizedBox(height: AppSpacing.sm),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Simulate Offline Banner'),
                    value: storage.isOfflineMode,
                    onChanged: storageNotifier.setOfflineMode,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Simulate Non-Durable Storage Warning'),
                    value: !storage.isDurable,
                    onChanged: storageNotifier.simulateNonDurableFallback,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Simulate Permission Denied Banner'),
                    value: storage.isPermissionDenied,
                    onChanged: storageNotifier.setPermissionDenied,
                  ),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      AppSecondaryButton(
                        label: 'Show Saving',
                        onPressed: () => storageNotifier.setSavePhase(
                          PersistenceSavePhase.saving,
                        ),
                      ),
                      AppSecondaryButton(
                        label: 'Show Saved',
                        onPressed: () => storageNotifier.setSavePhase(
                          PersistenceSavePhase.saved,
                        ),
                      ),
                      AppSecondaryButton(
                        label: 'Show Save Failure',
                        onPressed: () => storageNotifier.setSavePhase(
                          PersistenceSavePhase.failed,
                          errorDetail: 'Disk write check',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            const AchievementSettingsCard(),
            const SizedBox(height: AppSpacing.md),
            const DatabaseSecurityCard(),
            const SizedBox(height: AppSpacing.md),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      'Data Management, Backups & Recovery',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  const Text(
                    'Create verified full or selective backups, encrypt bundles with '
                    'AES-256-GCM, export portable CSV/ICS/Markdown files, and inspect database health.',
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppPrimaryButton(
                    label: 'Open Data Management & Backups',
                    icon: Icons.backup_outlined,
                    onPressed: () => context.go('/settings/data'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      'Optional AI & Deterministic Automation',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  const Text(
                    'Configure off-by-default assistant providers, strict privacy permissions, '
                    'or AI-independent trigger-condition-action automation rules.',
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppPrimaryButton(
                    label: 'Open AI & Automation Studio',
                    icon: Icons.auto_awesome_outlined,
                    onPressed: () => context.go('/settings/assistant'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _themeLabel(AppThemePreference pref) => switch (pref) {
    AppThemePreference.system => 'System',
    AppThemePreference.light => 'Light',
    AppThemePreference.dark => 'Dark',
    AppThemePreference.highContrast => 'High Contrast',
  };
}
