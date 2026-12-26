import 'package:activity_learning_tracker/domain/entities/calendar_reminder.dart';
import 'package:activity_learning_tracker/infrastructure/notifications/flutter_local_notifications_adapter.dart';

/// Replaceable platform adapter for OS notification permission and best-effort delivery.
abstract interface class NotificationPlatformAdapter {
  Future<ReminderPermissionStatus> queryPermissionStatus();
  Future<ReminderPermissionStatus> requestPermission();
  Future<bool> scheduleNativeBestEffort(ReminderRecord reminder);
  Future<void> cancelNative(String reminderId);
  String get capabilityDescription;
}

/// Returns the production OS notification bridge (gracefully falling back to
/// in-app delivery whenever permissions or native plugin channels are unavailable).
NotificationPlatformAdapter createDefaultNotificationAdapter() =>
    PluginNotificationPlatformAdapter();

/// Honest local-first in-app fallback adapter when native C++ plugins
/// (e.g. Windows without Developer Mode, unsupported desktop/web contexts) are unavailable.
final class InAppFallbackNotificationAdapter
    implements NotificationPlatformAdapter {
  const InAppFallbackNotificationAdapter();

  @override
  Future<ReminderPermissionStatus> queryPermissionStatus() async =>
      ReminderPermissionStatus.unsupported;

  @override
  Future<ReminderPermissionStatus> requestPermission() async =>
      ReminderPermissionStatus.unsupported;

  @override
  Future<bool> scheduleNativeBestEffort(ReminderRecord reminder) async => false;

  @override
  Future<void> cancelNative(String reminderId) async {}

  @override
  String get capabilityDescription =>
      'Native OS background notification plugins are deferred (Windows Developer Mode OFF / plugin-free core). '
      'Reminders persist durably in SQLite and surface reliably inside Calendar & Dashboard.';
}
