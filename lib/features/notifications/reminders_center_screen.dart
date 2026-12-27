import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/app/routing/app_destinations.dart';
import 'package:activity_learning_tracker/app/states/universal_state_widgets.dart';
import 'package:activity_learning_tracker/domain/entities/calendar_reminder.dart';
import 'package:activity_learning_tracker/features/calendar/calendar_controller.dart';
import 'package:activity_learning_tracker/features/calendar/calendar_dialogs.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Phase 07 Reminders & In-App Notification Center.
/// Manages scheduled reminders, quiet hours deferrals, snooze/dismiss/cancel,
/// missed-reminder recovery, and immutable delivery history without assuming OS permissions.
class RemindersCenterScreen extends ConsumerStatefulWidget {
  const RemindersCenterScreen({super.key});

  @override
  ConsumerState<RemindersCenterScreen> createState() =>
      _RemindersCenterScreenState();
}

class _RemindersCenterScreenState extends ConsumerState<RemindersCenterScreen> {
  final FocusNode _missedSectionFocus = FocusNode();
  final FocusNode _activeSectionFocus = FocusNode();
  final FocusNode _historySectionFocus = FocusNode();

  @override
  void dispose() {
    _missedSectionFocus.dispose();
    _activeSectionFocus.dispose();
    _historySectionFocus.dispose();
    super.dispose();
  }

  Future<void> _handleReminderMutation(
    Future<void> Function() action, {
    required bool fromMissed,
  }) async {
    await action();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = fromMissed ? _missedSectionFocus : _activeSectionFocus;
      if (target.canRequestFocus) {
        target.requestFocus();
      } else if (_historySectionFocus.canRequestFocus) {
        _historySectionFocus.requestFocus();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final storage = ref.watch(storageBootstrapProvider);
    final density = ref.watch(themeSettingsProvider).density;
    final state = ref.watch(calendarControllerProvider);
    final notifier = ref.read(calendarControllerProvider.notifier);
    final pad = AppSpacing.scaled(AppSpacing.md, density);

    if (storage.phase != StorageInitPhase.ready || storage.database == null) {
      return AppEmptyStateView(
        title: 'Local database not connected',
        description: 'Reminders require local storage to evaluate quiet hours, deduplication, and missed recovery.',
        icon: Icons.notifications_off_outlined,
        actionLabel: 'Retry Storage',
        onAction: () =>
            ref.read(storageBootstrapProvider.notifier).initialize(),
      );
    }

    final missed = state.reminders
        .where((r) => r.deliveryStatus == ReminderDeliveryStatus.missed)
        .toList();
    final active = state.reminders
        .where(
          (r) =>
              r.deliveryStatus == ReminderDeliveryStatus.scheduled ||
              r.deliveryStatus == ReminderDeliveryStatus.snoozed ||
              r.deliveryStatus == ReminderDeliveryStatus.deliveredBestEffort,
        )
        .toList();
    final resolved = state.reminders
        .where(
          (r) =>
              r.deliveryStatus == ReminderDeliveryStatus.dismissed ||
              r.deliveryStatus == ReminderDeliveryStatus.cancelled,
        )
        .toList();

    final prefs = state.preferences;
    final hasAnyTarget =
        state.rawEvents.isNotEmpty ||
        state.activities.isNotEmpty ||
        state.learningItems.isNotEmpty ||
        state.goals.isNotEmpty ||
        state.projects.isNotEmpty ||
        state.tasks.isNotEmpty;

    return ListView(
      padding: EdgeInsets.all(pad),
      children: [
        AppSectionHeader(
          title: 'Reminders & Notification Center',
          subtitle:
              'Permission: ${prefs.permissionStatus.name} • '
              'Quiet Hours: ${prefs.quietHoursEnabled ? '${_fmtMin(prefs.quietHoursStartMinutes)}–${_fmtMin(prefs.quietHoursEndMinutes)}' : 'Disabled'} '
              '(${prefs.preferredTimezone})',
          trailing: Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              AppPrimaryButton(
                label: 'Schedule Reminder',
                icon: Icons.alarm_add_outlined,
                onPressed: hasAnyTarget
                    ? () => _openTargetPickerReminder(context, state)
                    : null,
              ),
              AppSecondaryButton(
                label: 'Evaluate Missed & Due',
                icon: Icons.refresh_outlined,
                onPressed: () => notifier.evaluateRemindersNow(),
              ),
              AppSecondaryButton(
                label: 'Preferences',
                icon: Icons.tune_outlined,
                onPressed: () =>
                    showCalendarPreferencesDialog(context: context),
              ),
              AppSecondaryButton(
                label: 'Open Calendar',
                icon: Icons.calendar_month_outlined,
                onPressed: () => context.go(AppDestination.calendar.path),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        AppAdvisoryBanner(
          title: prefs.permissionStatus == ReminderPermissionStatus.granted
              ? 'Permission Granted (Best-Effort Local Signal)'
              : 'In-App Fallback Delivery Active',
          message: prefs.permissionStatus == ReminderPermissionStatus.granted
              ? 'Reminders remain best-effort signals and never mark source activities, learning items, or tasks completed.'
              : 'Native OS background alarm delivery is unavailable or ungranted (${prefs.permissionStatus.name}). Reminders are evaluated deterministically on startup and displayed in-app.',
          tone: prefs.permissionStatus == ReminderPermissionStatus.granted
              ? AppSemanticTone.success
              : AppSemanticTone.info,
          icon: Icons.notifications_outlined,
          actionLabel:
              prefs.permissionStatus == ReminderPermissionStatus.granted
              ? null
              : 'Request OS Permission',
          onAction: prefs.permissionStatus == ReminderPermissionStatus.granted
              ? null
              : () => notifier.requestNotificationPermission(),
        ),
        if (state.lastInfoBanner != null) ...[
          const SizedBox(height: AppSpacing.sm),
          AppAdvisoryBanner(
            title: 'Reminder Update',
            message: state.lastInfoBanner!,
            tone: AppSemanticTone.success,
            icon: Icons.check_circle_outline,
            liveRegion: true,
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            _MetricCard(
              title: 'Missed Reminders',
              value: '${missed.length}',
              tone: missed.isEmpty
                  ? AppSemanticTone.success
                  : AppSemanticTone.warning,
              icon: Icons.notification_important_outlined,
            ),
            _MetricCard(
              title: 'Active / Scheduled',
              value: '${active.length}',
              tone: AppSemanticTone.info,
              icon: Icons.alarm_on_outlined,
            ),
            _MetricCard(
              title: 'Dismissed / Cancelled',
              value: '${resolved.length}',
              tone: AppSemanticTone.neutral,
              icon: Icons.notifications_paused_outlined,
            ),
            _MetricCard(
              title: 'Audit History Entries',
              value: '${state.reminderHistory.length}',
              tone: AppSemanticTone.neutral,
              icon: Icons.history_outlined,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Semantics(
          header: true,
          headingLevel: 2,
          child: Focus(
            focusNode: _missedSectionFocus,
            skipTraversal: true,
            canRequestFocus: true,
            child: Text(
              'Missed Reminders Requiring Attention',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        if (missed.isEmpty)
          const AppCard(child: Text('No missed reminders requiring attention.'))
        else
          for (final r in missed) ...[
            _ReminderCard(
              reminder: r,
              onSnooze15m: () => _handleReminderMutation(
                () =>
                    notifier.snoozeReminder(r.id, const Duration(minutes: 15)),
                fromMissed: true,
              ),
              onSnooze1h: () => _handleReminderMutation(
                () => notifier.snoozeReminder(r.id, const Duration(hours: 1)),
                fromMissed: true,
              ),
              onDismiss: () => _handleReminderMutation(
                () => notifier.dismissReminder(r.id),
                fromMissed: true,
              ),
              onCancel: () => _handleReminderMutation(
                () => notifier.cancelReminder(r.id),
                fromMissed: true,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
        const SizedBox(height: AppSpacing.md),
        Semantics(
          header: true,
          headingLevel: 2,
          child: Focus(
            focusNode: _activeSectionFocus,
            skipTraversal: true,
            canRequestFocus: true,
            child: Text(
              'Active, Scheduled & Snoozed Reminders',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        if (active.isEmpty)
          AppEmptyStateView(
            title: 'No upcoming reminders scheduled',
            description: hasAnyTarget
                ? 'Schedule a reminder from Calendar items or using Schedule Reminder above.'
                : 'Create a calendar event, activity, learning item, goal, project, or task first.',
            icon: Icons.alarm_outlined,
            actionLabel: hasAnyTarget ? 'Schedule Reminder' : 'Open Calendar',
            onAction: hasAnyTarget
                ? () => _openTargetPickerReminder(context, state)
                : () => context.go(AppDestination.calendar.path),
          )
        else
          for (final r in active) ...[
            _ReminderCard(
              reminder: r,
              onSnooze15m: () => _handleReminderMutation(
                () =>
                    notifier.snoozeReminder(r.id, const Duration(minutes: 15)),
                fromMissed: false,
              ),
              onSnooze1h: () => _handleReminderMutation(
                () => notifier.snoozeReminder(r.id, const Duration(hours: 1)),
                fromMissed: false,
              ),
              onDismiss: () => _handleReminderMutation(
                () => notifier.dismissReminder(r.id),
                fromMissed: false,
              ),
              onCancel: () => _handleReminderMutation(
                () => notifier.cancelReminder(r.id),
                fromMissed: false,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
        const SizedBox(height: AppSpacing.md),
        Semantics(
          header: true,
          headingLevel: 2,
          child: Focus(
            focusNode: _historySectionFocus,
            skipTraversal: true,
            canRequestFocus: true,
            child: Text(
              'Reminder Audit History',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        if (state.reminderHistory.isEmpty)
          const AppCard(
            child: Text('No reminder lifecycle events recorded yet.'),
          )
        else
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final h in state.reminderHistory.take(25))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        AppStatusBadge(
                          label: _deliveryLabel(h.status),
                          tone: _deliveryTone(h.status),
                        ),
                        Text(
                          '${_fmtUtcTimestamp(h.occurredAtUtc)} — ${h.summary}',
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _openTargetPickerReminder(
    BuildContext context,
    CalendarState state,
  ) {
    if (state.rawEvents.isNotEmpty) {
      final ev = state.rawEvents.first;
      return showQuickReminderDialog(
        context: context,
        presetTitle: ev.title,
        calendarEventId: ev.id,
      );
    }
    if (state.tasks.isNotEmpty) {
      final t = state.tasks.first;
      return showQuickReminderDialog(
        context: context,
        presetTitle: t.title,
        presetCategory: ReminderCategory.deadline,
        taskId: t.id,
      );
    }
    if (state.activities.isNotEmpty) {
      final a = state.activities.first;
      return showQuickReminderDialog(
        context: context,
        presetTitle: a.title,
        presetCategory: ReminderCategory.activity,
        activityId: a.id,
      );
    }
    if (state.learningItems.isNotEmpty) {
      final l = state.learningItems.first;
      return showQuickReminderDialog(
        context: context,
        presetTitle: l.title,
        presetCategory: ReminderCategory.studySession,
        learningItemId: l.id,
      );
    }
    if (state.goals.isNotEmpty) {
      final g = state.goals.first;
      return showQuickReminderDialog(
        context: context,
        presetTitle: g.title,
        goalId: g.id,
      );
    }
    final p = state.projects.first;
    return showQuickReminderDialog(
      context: context,
      presetTitle: p.title,
      presetCategory: ReminderCategory.deadline,
      projectId: p.id,
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.title,
    required this.value,
    required this.tone,
    required this.icon,
  });

  final String title;
  final String value;
  final AppSemanticTone tone;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 210, maxWidth: 320),
      child: Semantics(
        container: true,
        excludeSemantics: true,
        label: '$title: $value',
        child: AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppStatusBadge(label: title, tone: tone, icon: icon),
              const SizedBox(height: AppSpacing.xs),
              Text(value, style: Theme.of(context).textTheme.headlineMedium),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReminderCard extends StatelessWidget {
  const _ReminderCard({
    required this.reminder,
    required this.onSnooze15m,
    required this.onSnooze1h,
    required this.onDismiss,
    required this.onCancel,
  });

  final ReminderRecord reminder;
  final VoidCallback onSnooze15m;
  final VoidCallback onSnooze1h;
  final VoidCallback onDismiss;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                reminder.title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              AppStatusBadge(
                label: _deliveryLabel(reminder.deliveryStatus),
                tone: _deliveryTone(reminder.deliveryStatus),
              ),
              AppStatusBadge(
                label: _categoryLabel(reminder.category),
                tone: AppSemanticTone.neutral,
              ),
              if (reminder.deferredByQuietHours)
                const AppStatusBadge(
                  label: 'Deferred by Quiet Hours',
                  tone: AppSemanticTone.info,
                  icon: Icons.bedtime_outlined,
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Requested UTC: ${_fmtUtcTimestamp(reminder.scheduledForUtc)} • '
            'Effective Delivery UTC: ${_fmtUtcTimestamp(reminder.effectiveDeliveryUtc)}',
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              AppSecondaryButton(
                label: 'Snooze 15m',
                semanticLabel: 'Snooze 15m — ${reminder.title}',
                icon: Icons.snooze_outlined,
                onPressed: onSnooze15m,
              ),
              AppSecondaryButton(
                label: 'Snooze 1h',
                semanticLabel: 'Snooze 1h — ${reminder.title}',
                icon: Icons.schedule_outlined,
                onPressed: onSnooze1h,
              ),
              AppPrimaryButton(
                label: 'Dismiss',
                semanticLabel: 'Dismiss — ${reminder.title}',
                icon: Icons.done_outlined,
                onPressed: onDismiss,
              ),
              AppSecondaryButton(
                label: 'Cancel',
                semanticLabel: 'Cancel — ${reminder.title}',
                icon: Icons.cancel_outlined,
                onPressed: onCancel,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String _deliveryLabel(ReminderDeliveryStatus s) => switch (s) {
  ReminderDeliveryStatus.scheduled => 'Scheduled',
  ReminderDeliveryStatus.deliveredBestEffort => 'Delivered (Best-Effort)',
  ReminderDeliveryStatus.missed => 'Missed',
  ReminderDeliveryStatus.snoozed => 'Snoozed',
  ReminderDeliveryStatus.dismissed => 'Dismissed',
  ReminderDeliveryStatus.cancelled => 'Cancelled',
};

AppSemanticTone _deliveryTone(ReminderDeliveryStatus s) => switch (s) {
  ReminderDeliveryStatus.scheduled => AppSemanticTone.info,
  ReminderDeliveryStatus.deliveredBestEffort => AppSemanticTone.success,
  ReminderDeliveryStatus.missed => AppSemanticTone.warning,
  ReminderDeliveryStatus.snoozed => AppSemanticTone.info,
  ReminderDeliveryStatus.dismissed => AppSemanticTone.neutral,
  ReminderDeliveryStatus.cancelled => AppSemanticTone.neutral,
};

String _categoryLabel(ReminderCategory c) => switch (c) {
  ReminderCategory.general => 'General',
  ReminderCategory.activity => 'Activity',
  ReminderCategory.learning => 'Learning',
  ReminderCategory.deadline => 'Deadline',
  ReminderCategory.milestone => 'Milestone',
  ReminderCategory.studySession => 'Study Session',
};

String _fmtUtcTimestamp(DateTime dt) {
  final u = dt.toUtc();
  final y = u.year.toString().padLeft(4, '0');
  final mo = u.month.toString().padLeft(2, '0');
  final d = u.day.toString().padLeft(2, '0');
  final h = u.hour.toString().padLeft(2, '0');
  final mi = u.minute.toString().padLeft(2, '0');
  return '$y-$mo-$d $h:$mi UTC';
}

String _fmtMin(int totalMinutes) {
  final h = (totalMinutes ~/ 60).toString().padLeft(2, '0');
  final m = (totalMinutes % 60).toString().padLeft(2, '0');
  return '$h:$m';
}
