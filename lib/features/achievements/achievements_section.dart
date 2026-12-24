import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/app/states/universal_state_widgets.dart';
import 'package:activity_learning_tracker/application/services/achievement_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

final class AchievementController extends Notifier<AchievementCenterSnapshot?> {
  @override
  AchievementCenterSnapshot? build() {
    final storageKey = ref.watch(
      storageBootstrapProvider.select(
        (s) => (s.phase, s.database, s.analyticsEpoch),
      ),
    );
    if (storageKey.$1 == StorageInitPhase.ready && storageKey.$2 != null) {
      Future.microtask(refresh);
    }
    return null;
  }

  Future<void> refresh() async {
    final db = ref.read(storageBootstrapProvider).database;
    if (db == null) return;
    final snap = await createAchievementService(db)
        .evaluateAndSync(nowUtc: DateTime.now().toUtc());
    state = snap;
  }

  Future<void> setEnabled(bool enabled) async {
    final db = ref.read(storageBootstrapProvider).database;
    if (db == null) return;
    await createAchievementService(db)
        .setEnabled(enabled: enabled, nowUtc: DateTime.now().toUtc());
    await refresh();
  }

  Future<void> setShowCelebrationBanners(bool show) async {
    final db = ref.read(storageBootstrapProvider).database;
    if (db == null) return;
    await createAchievementService(db)
        .setShowCelebrationBanners(show: show, nowUtc: DateTime.now().toUtc());
    await refresh();
  }

  Future<void> acknowledgeUnlock(String unlockId) async {
    final db = ref.read(storageBootstrapProvider).database;
    if (db == null) return;
    await createAchievementService(db)
        .acknowledgeUnlock(unlockId, DateTime.now().toUtc());
    await refresh();
  }
}

final achievementControllerProvider =
    NotifierProvider<AchievementController, AchievementCenterSnapshot?>(
      AchievementController.new,
    );

/// Calm, non-manipulative Positive Achievements showcase rendered on Dashboard
/// only when [AchievementPreferences.achievementsEnabled] is enabled.
class AchievementsOverviewCard extends ConsumerWidget {
  const AchievementsOverviewCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snap = ref.watch(achievementControllerProvider);
    final density = ref.watch(themeSettingsProvider).density;
    if (snap == null || !snap.preferences.achievementsEnabled) {
      return const SizedBox.shrink();
    }

    final unack = snap.allUnlockEvents
        .where((e) => e.acknowledgedAtUtc == null)
        .toList();

    return AppCard(
      density: density,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                header: true,
                headingLevel: 2,
                child: Text(
                  'Positive Milestones (${snap.unlockedCount}/${snap.statuses.length})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const AppStatusBadge(
                label: 'Optional • No Streaks',
                tone: AppSemanticTone.info,
                icon: Icons.emoji_events_outlined,
              ),
            ],
          ),
          if (snap.preferences.showCelebrationBanners && unack.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            for (final ev in unack.take(2))
              Builder(
                builder: (context) {
                  final title =
                      snap.statuses
                          .where((s) => s.definition.key == ev.achievementKey)
                          .firstOrNull
                          ?.definition
                          .title ??
                      ev.achievementKey;
                  return AppAdvisoryBanner(
                    title: 'Milestone Unlocked: $title',
                    message: ev.evidenceSummary,
                    tone: AppSemanticTone.success,
                    icon: Icons.celebration_outlined,
                    actionLabel: 'Dismiss',
                    actionSemanticLabel: 'Dismiss $title',
                    onAction: () => ref
                        .read(achievementControllerProvider.notifier)
                        .acknowledgeUnlock(ev.id),
                  );
                },
              ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              for (final st in snap.statuses)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: MergeSemantics(
                    child: AppCard(
                      density: AppDensityMode.compact,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                st.isUnlocked
                                    ? Icons.check_circle
                                    : Icons.radio_button_unchecked,
                                size: 18,
                                semanticLabel: st.isUnlocked
                                    ? 'Unlocked'
                                    : 'Locked',
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  st.definition.title,
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${st.isUnlocked ? 'Unlocked' : 'Locked'} • ${st.currentCount}/${st.targetCount} • ${st.definition.conditionSummary}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Settings card giving full opt-out & notification control without deleting history.
class AchievementSettingsCard extends ConsumerWidget {
  const AchievementSettingsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snap = ref.watch(achievementControllerProvider);
    final ctrl = ref.read(achievementControllerProvider.notifier);
    final density = ref.watch(themeSettingsProvider).density;
    final enabled = snap?.preferences.achievementsEnabled ?? true;
    final banners = snap?.preferences.showCelebrationBanners ?? true;
    final unlockedTotal = snap?.allUnlockEvents.length ?? 0;

    return AppCard(
      density: density,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            headingLevel: 2,
            child: Text(
              'Positive Achievements (Optional)',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Achievements recognize completed milestones without daily streak anxiety. '
            'Disabling hides achievement cards while preserving your $unlockedTotal unlocked record(s).',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Enable Positive Achievements'),
            value: enabled,
            onChanged: ctrl.setEnabled,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Show Milestone Unlock Banners'),
            value: banners,
            onChanged: enabled ? ctrl.setShowCelebrationBanners : null,
          ),
        ],
      ),
    );
  }
}
