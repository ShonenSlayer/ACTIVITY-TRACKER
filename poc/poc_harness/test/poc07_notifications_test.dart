import 'package:flutter_test/flutter_test.dart';
import 'package:poc_harness/poc07_notifications.dart';

void main() {
  group('POC-07 Notifications Lifecycle & Policy Engine', () {
    test(
      'handles permission denial gracefully without blocking scheduling',
      () {
        final engine = NotificationPolicyEngine();
        final res = engine.schedule(
          request: ReminderRequest(
            id: 'rem-1',
            targetEntityId: 'act-1',
            scheduledLocalDate: '2026-12-13',
            scheduledHour: 9,
            scheduledMinute: 0,
            scheduledUtc: DateTime.utc(2026, 12, 13, 9, 0),
          ),
          permission: ReminderPermissionStatus.denied,
        );

        expect(res.record, isNull);
        expect(res.skippedReason, 'permission_ReminderPermissionStatus.denied');
        expect(engine.scheduled, isEmpty);
      },
    );

    test('defers quiet-hours reminders, deduplicates, cancels, and marks missed signals', () {
      final engine = NotificationPolicyEngine();
      const quiet = QuietHoursWindow(
        startMinutesFromMidnight: 22 * 60,
        endMinutesFromMidnight: 7 * 60,
      );

      final req = ReminderRequest(
        id: 'rem-night',
        targetEntityId: 'act-read',
        scheduledLocalDate: '2026-12-13',
        scheduledHour: 23,
        scheduledMinute: 30,
        scheduledUtc: DateTime.utc(2026, 12, 13, 23, 30),
      );

      final first = engine.schedule(
        request: req,
        permission: ReminderPermissionStatus.granted,
        quietHours: quiet,
      );
      expect(first.record, isNotNull);
      expect(first.record!.deferredByQuietHours, isTrue);
      expect(
        first.record!.effectiveDeliveryUtc,
        DateTime.utc(2026, 12, 14, 7, 0),
      );
      expect(first.record!.impliesEntityCompletion, isFalse);

      // Duplicate schedule for same entity + local slot is deduplicated.
      final dup = engine.schedule(
        request: ReminderRequest(
          id: 'rem-night-dup',
          targetEntityId: 'act-read',
          scheduledLocalDate: '2026-12-13',
          scheduledHour: 23,
          scheduledMinute: 30,
          scheduledUtc: DateTime.utc(2026, 12, 13, 23, 30),
        ),
        permission: ReminderPermissionStatus.granted,
        quietHours: quiet,
      );
      expect(dup.record, isNull);
      expect(dup.skippedReason, 'duplicate_reminder');

      // Missed reminder evaluation updates delivery state without marking activity done.
      final missed = engine.evaluateMissedReminders(
        DateTime.utc(2026, 12, 14, 8, 0),
      );
      expect(missed.length, 1);
      expect(missed.first.status, ReminderDeliveryStatus.missed);

      // Cancellation removes scheduled reminder and frees dedup key.
      engine.cancel('rem-night');
      expect(engine.scheduled, isEmpty);
    });
  });
}
