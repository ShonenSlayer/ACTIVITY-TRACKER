import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/calendar_reminder.dart';
import 'package:timezone/timezone.dart' as tz;

/// Outcome of evaluating a reminder candidate against permission, quiet hours, and dedup rules.
final class ReminderPolicyDecision {
  const ReminderPolicyDecision({
    required this.allowed,
    required this.effectiveDeliveryUtc,
    required this.deferredByQuietHours,
    required this.inAppFallbackOnly,
    required this.reason,
  });

  final bool allowed;
  final DateTime effectiveDeliveryUtc;
  final bool deferredByQuietHours;
  final bool inAppFallbackOnly;
  final String reason;
}

/// Productionized Phase 01 notification policy engine (pure Dart).
///
/// Enforces:
/// - Permission denial & unsupported platform fallback (never crashes or blocks entities)
/// - User-controlled notification categories
/// - Quiet-hours deferral resolved in the user's configured IANA timezone
/// - Deduplication across target entities + time slots
/// - Restart/clock-change missed-reminder detection without claiming completion
abstract final class NotificationPolicyEngine {
  static String buildDedupKey({
    required String targetEntityId,
    required DateTime scheduledForUtc,
    required ReminderTriggerType triggerType,
  }) {
    final utc = scheduledForUtc.toUtc();
    final minuteBucket = utc.millisecondsSinceEpoch ~/ 60000;
    return '$targetEntityId@${triggerType.name}@$minuteBucket';
  }

  static ReminderPolicyDecision evaluateSchedule({
    required DateTime requestedUtc,
    required ReminderCategory category,
    required String dedupKey,
    required Set<String> activeDedupKeys,
    required ReminderPreferenceConfig preferences,
  }) {
    if (!preferences.enabledCategories.contains(category)) {
      return ReminderPolicyDecision(
        allowed: false,
        effectiveDeliveryUtc: requestedUtc.toUtc(),
        deferredByQuietHours: false,
        inAppFallbackOnly: true,
        reason: 'category_disabled_${category.name}',
      );
    }
    if (activeDedupKeys.contains(dedupKey)) {
      return ReminderPolicyDecision(
        allowed: false,
        effectiveDeliveryUtc: requestedUtc.toUtc(),
        deferredByQuietHours: false,
        inAppFallbackOnly: false,
        reason: 'duplicate_reminder',
      );
    }

    var effectiveUtc = requestedUtc.toUtc();
    var deferred = false;
    final quiet = preferences.quietHoursWindow;
    if (quiet != null) {
      final loc = resolveIanaLocation(preferences.preferredTimezone);
      final zoned = tz.TZDateTime.from(effectiveUtc, loc);
      final minuteOfDay = zoned.hour * 60 + zoned.minute;
      if (quiet.containsMinuteOfDay(minuteOfDay)) {
        deferred = true;
        final deltaMinutes = minuteOfDay < quiet.endMinutesFromMidnight
            ? (quiet.endMinutesFromMidnight - minuteOfDay)
            : (1440 - minuteOfDay + quiet.endMinutesFromMidnight);
        effectiveUtc = effectiveUtc.add(Duration(minutes: deltaMinutes));
      }
    }

    final fallbackOnly =
        preferences.permissionStatus == ReminderPermissionStatus.denied ||
        preferences.permissionStatus == ReminderPermissionStatus.unsupported;
    return ReminderPolicyDecision(
      allowed: true,
      effectiveDeliveryUtc: effectiveUtc,
      deferredByQuietHours: deferred,
      inAppFallbackOnly: fallbackOnly,
      reason: fallbackOnly
          ? 'in_app_fallback_${preferences.permissionStatus.name}'
          : (deferred ? 'deferred_quiet_hours' : 'scheduled_ok'),
    );
  }

  /// Evaluates reminders across restart, offline window, or clock jumps.
  static List<ReminderRecord> evaluateDueOrMissed({
    required List<ReminderRecord> reminders,
    required DateTime nowUtc,
  }) {
    final utc = nowUtc.toUtc();
    final updated = <ReminderRecord>[];
    for (final r in reminders) {
      if (r.lifecycle.deletedAtUtc != null ||
          r.lifecycle.archivedAtUtc != null) {
        continue;
      }
      final triggerAt = r.deliveryStatus == ReminderDeliveryStatus.snoozed
          ? (r.snoozedUntilUtc ?? r.effectiveDeliveryUtc)
          : r.effectiveDeliveryUtc;
      final isWaiting =
          r.deliveryStatus == ReminderDeliveryStatus.scheduled ||
          r.deliveryStatus == ReminderDeliveryStatus.snoozed;
      if (isWaiting && triggerAt.isBefore(utc)) {
        updated.add(
          r.copyWith(
            deliveryStatus: ReminderDeliveryStatus.missed,
            lastEvaluatedUtc: utc,
            lifecycle: r.lifecycle.touch(utc),
          ),
        );
      }
    }
    return updated;
  }

  /// Snoozes a reminder by [duration] from [nowUtc], respecting quiet hours when configured.
  static ReminderRecord applySnooze({
    required ReminderRecord reminder,
    required Duration duration,
    required DateTime nowUtc,
    ReminderPreferenceConfig? preferences,
  }) {
    final utc = nowUtc.toUtc();
    var targetUtc = utc.add(duration);
    var deferred = false;
    if (preferences?.quietHoursWindow != null) {
      final loc = resolveIanaLocation(preferences!.preferredTimezone);
      final zoned = tz.TZDateTime.from(targetUtc, loc);
      final mod = zoned.hour * 60 + zoned.minute;
      final q = preferences.quietHoursWindow!;
      if (q.containsMinuteOfDay(mod)) {
        deferred = true;
        final delta = mod < q.endMinutesFromMidnight
            ? (q.endMinutesFromMidnight - mod)
            : (1440 - mod + q.endMinutesFromMidnight);
        targetUtc = targetUtc.add(Duration(minutes: delta));
      }
    }
    return reminder.copyWith(
      deliveryStatus: ReminderDeliveryStatus.snoozed,
      snoozedUntilUtc: targetUtc,
      effectiveDeliveryUtc: targetUtc,
      deferredByQuietHours: deferred,
      lastEvaluatedUtc: utc,
      lifecycle: reminder.lifecycle.touch(utc),
    );
  }
}
