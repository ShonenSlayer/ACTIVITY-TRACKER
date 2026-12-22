enum ReminderPermissionStatus { unknown, granted, denied, unsupported }

enum ReminderDeliveryStatus {
  scheduled,
  deliveredBestEffort,
  missed,
  snoozed,
  dismissed,
  cancelled,
}

final class QuietHoursWindow {
  const QuietHoursWindow({
    required this.startMinutesFromMidnight,
    required this.endMinutesFromMidnight,
  });

  final int startMinutesFromMidnight;
  final int endMinutesFromMidnight;

  bool containsMinuteOfDay(int minuteOfDay) {
    if (startMinutesFromMidnight == endMinutesFromMidnight) {
      return false;
    }
    if (startMinutesFromMidnight < endMinutesFromMidnight) {
      return minuteOfDay >= startMinutesFromMidnight &&
          minuteOfDay < endMinutesFromMidnight;
    }
    // Overnight window, e.g., 22:00 (1320) -> 07:00 (420).
    return minuteOfDay >= startMinutesFromMidnight ||
        minuteOfDay < endMinutesFromMidnight;
  }
}

final class ReminderRequest {
  const ReminderRequest({
    required this.id,
    required this.targetEntityId,
    required this.scheduledLocalDate,
    required this.scheduledHour,
    required this.scheduledMinute,
    required this.scheduledUtc,
  });

  final String id;
  final String targetEntityId;
  final String scheduledLocalDate;
  final int scheduledHour;
  final int scheduledMinute;
  final DateTime scheduledUtc;

  String get deduplicationKey =>
      '$targetEntityId@$scheduledLocalDate@${scheduledHour.toString().padLeft(2, '0')}:${scheduledMinute.toString().padLeft(2, '0')}';
}

final class ScheduledReminderRecord {
  const ScheduledReminderRecord({
    required this.request,
    required this.effectiveDeliveryUtc,
    required this.deferredByQuietHours,
    required this.status,
  });

  final ReminderRequest request;
  final DateTime effectiveDeliveryUtc;
  final bool deferredByQuietHours;
  final ReminderDeliveryStatus status;

  /// Notifications are strictly best-effort signals, never canonical completion.
  bool get impliesEntityCompletion => false;
}

/// Pure-Dart notification planner handling permission denial, quiet hours, dedup, and missed signals.
final class NotificationPolicyEngine {
  final Map<String, ScheduledReminderRecord> _byId = {};
  final Set<String> _dedupKeys = {};

  List<ScheduledReminderRecord> get scheduled =>
      List.unmodifiable(_byId.values);

  ({ScheduledReminderRecord? record, String? skippedReason}) schedule({
    required ReminderRequest request,
    required ReminderPermissionStatus permission,
    QuietHoursWindow? quietHours,
  }) {
    // Permission denial must never block entity creation or throw fatal errors.
    if (permission == ReminderPermissionStatus.denied ||
        permission == ReminderPermissionStatus.unsupported) {
      return (record: null, skippedReason: 'permission_$permission');
    }

    if (_dedupKeys.contains(request.deduplicationKey)) {
      return (record: null, skippedReason: 'duplicate_reminder');
    }

    var effectiveUtc = request.scheduledUtc;
    var deferred = false;
    if (quietHours != null) {
      final minuteOfDay = request.scheduledHour * 60 + request.scheduledMinute;
      if (quietHours.containsMinuteOfDay(minuteOfDay)) {
        deferred = true;
        final deltaMinutes = minuteOfDay < quietHours.endMinutesFromMidnight
            ? (quietHours.endMinutesFromMidnight - minuteOfDay)
            : (1440 - minuteOfDay + quietHours.endMinutesFromMidnight);
        effectiveUtc = effectiveUtc.add(Duration(minutes: deltaMinutes));
      }
    }

    final rec = ScheduledReminderRecord(
      request: request,
      effectiveDeliveryUtc: effectiveUtc,
      deferredByQuietHours: deferred,
      status: ReminderDeliveryStatus.scheduled,
    );
    _byId[request.id] = rec;
    _dedupKeys.add(request.deduplicationKey);
    return (record: rec, skippedReason: null);
  }

  void cancel(String reminderId) {
    final existing = _byId.remove(reminderId);
    if (existing != null) {
      _dedupKeys.remove(existing.request.deduplicationKey);
    }
  }

  List<ScheduledReminderRecord> evaluateMissedReminders(DateTime nowUtc) {
    final missed = <ScheduledReminderRecord>[];
    for (final entry in _byId.entries.toList()) {
      if (entry.value.status == ReminderDeliveryStatus.scheduled &&
          entry.value.effectiveDeliveryUtc.isBefore(nowUtc)) {
        final updated = ScheduledReminderRecord(
          request: entry.value.request,
          effectiveDeliveryUtc: entry.value.effectiveDeliveryUtc,
          deferredByQuietHours: entry.value.deferredByQuietHours,
          status: ReminderDeliveryStatus.missed,
        );
        _byId[entry.key] = updated;
        missed.add(updated);
      }
    }
    return missed;
  }
}
