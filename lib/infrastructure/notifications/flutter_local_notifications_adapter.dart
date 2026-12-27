import 'dart:convert';

import 'package:activity_learning_tracker/app/app_identity.dart';
import 'package:activity_learning_tracker/core/security/sensitive_data_redactor.dart';
import 'package:activity_learning_tracker/domain/entities/calendar_reminder.dart';
import 'package:activity_learning_tracker/infrastructure/notifications/notification_platform_adapter.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// Real cross-platform local notification bridge wrapping `flutter_local_notifications`
/// (`v23.2.0`) with lazy initialization, deterministic IDs, privacy masking, and
/// graceful in-app fallback when OS plugins/permissions are unavailable.
final class PluginNotificationPlatformAdapter
    implements NotificationPlatformAdapter {
  PluginNotificationPlatformAdapter({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;
  bool _tzInitialized = false;
  final Map<int, String> _scheduledFingerprints = <int, String>{};

  static const String _androidChannelId = 'alt_reminders_channel';
  static const String _androidChannelName = 'Reminders & Schedule';
  static const String _androidChannelDesc =
      'Local-first scheduled reminders and study alerts';
  static const String _windowsAppUserModelId =
      'Com.ActivityLearningTracker.App';
  static const String _windowsGuid = '8c8249d3-1567-4be0-9464-e41b69a2c445';

  /// Deterministic positive 31-bit FNV-1a ID preventing duplicate OS slots across restarts.
  static int stableNotificationId(String reminderId) {
    var hash = 0x811c9dc5;
    for (final byte in utf8.encode(reminderId)) {
      hash ^= byte;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    final masked = hash & 0x7FFFFFFF;
    return masked == 0 ? 1 : masked;
  }

  /// Privacy-first title & body avoiding private journal/reflection leakage or
  /// raw notes/tokens on OS lock screens.
  static ({String title, String body}) buildSafeNotificationContent(
    ReminderRecord reminder,
  ) {
    final lowerTitle = reminder.title.toLowerCase();
    final lowerKey = reminder.deduplicationKey.toLowerCase();
    final isSensitive =
        lowerKey.contains('journal') ||
        lowerKey.contains('private') ||
        lowerKey.contains('diary') ||
        lowerTitle.contains('journal') ||
        lowerTitle.contains('diary') ||
        lowerTitle.contains('reflection') ||
        lowerTitle.contains('private') ||
        lowerTitle.contains('therapy') ||
        lowerTitle.contains('confidential');
    if (isSensitive) {
      return const (
        title: 'Reflection Reminder Due',
        body: 'Open Activity & Learning Tracker to view your scheduled item.',
      );
    }
    final safeTitle = SensitiveDataRedactor.redactText(reminder.title).trim();
    final bounded = safeTitle.isEmpty
        ? 'Scheduled Reminder'
        : (safeTitle.length > 80
              ? '${safeTitle.substring(0, 77)}...'
              : safeTitle);
    return (
      title: bounded,
      body: 'Scheduled for ${reminder.category.name} — tap to inspect in app.',
    );
  }

  Future<bool> _ensureInitialized() async {
    if (!_tzInitialized) {
      try {
        tz_data.initializeTimeZones();
      } catch (_) {}
      _tzInitialized = true;
    }
    if (_initialized) return true;
    try {
      const androidSettings = AndroidInitializationSettings(
        '@mipmap/ic_launcher',
      );
      const darwinSettings = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      const linuxSettings = LinuxInitializationSettings(
        defaultActionName: 'Open Reminder',
      );
      final windowsSettings = WindowsInitializationSettings(
        appName: AppIdentityConfig.defaultConfig.applicationName,
        appUserModelId: _windowsAppUserModelId,
        guid: _windowsGuid,
      );
      final initSettings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
        macOS: darwinSettings,
        linux: linuxSettings,
        windows: windowsSettings,
      );
      final ok = await _plugin.initialize(settings: initSettings);
      _initialized = ok ?? true;
      return _initialized;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<ReminderPermissionStatus> queryPermissionStatus() async {
    final ready = await _ensureInitialized();
    if (!ready) return ReminderPermissionStatus.unsupported;
    try {
      if (kIsWeb) {
        return ReminderPermissionStatus.unknown;
      }
      if (defaultTargetPlatform == TargetPlatform.android) {
        final android = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        final enabled = await android?.areNotificationsEnabled();
        if (enabled == true) return ReminderPermissionStatus.granted;
        if (enabled == false) return ReminderPermissionStatus.denied;
        return ReminderPermissionStatus.unknown;
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final ios = _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
        final perms = await ios?.checkPermissions();
        if (perms?.isEnabled == true) return ReminderPermissionStatus.granted;
        if (perms != null && !perms.isEnabled) {
          return ReminderPermissionStatus.denied;
        }
        return ReminderPermissionStatus.unknown;
      }
      if (defaultTargetPlatform == TargetPlatform.macOS) {
        final mac = _plugin
            .resolvePlatformSpecificImplementation<
              MacOSFlutterLocalNotificationsPlugin
            >();
        final perms = await mac?.checkPermissions();
        if (perms?.isEnabled == true) return ReminderPermissionStatus.granted;
        if (perms != null && !perms.isEnabled) {
          return ReminderPermissionStatus.denied;
        }
        return ReminderPermissionStatus.unknown;
      }
      if (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux) {
        return ReminderPermissionStatus.granted;
      }
      return ReminderPermissionStatus.unsupported;
    } catch (_) {
      return ReminderPermissionStatus.unsupported;
    }
  }

  @override
  Future<ReminderPermissionStatus> requestPermission() async {
    final ready = await _ensureInitialized();
    if (!ready) return ReminderPermissionStatus.unsupported;
    try {
      if (kIsWeb) {
        final webPlugin = _plugin
            .resolvePlatformSpecificImplementation<
              WebFlutterLocalNotificationsPlugin
            >();
        final granted = await webPlugin?.requestNotificationsPermission();
        if (granted == true) return ReminderPermissionStatus.granted;
        if (granted == false) return ReminderPermissionStatus.denied;
        return ReminderPermissionStatus.unsupported;
      }
      if (defaultTargetPlatform == TargetPlatform.android) {
        final android = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        final granted = await android?.requestNotificationsPermission();
        return granted == true
            ? ReminderPermissionStatus.granted
            : ReminderPermissionStatus.denied;
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final ios = _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
        final granted = await ios?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        return granted == true
            ? ReminderPermissionStatus.granted
            : ReminderPermissionStatus.denied;
      }
      if (defaultTargetPlatform == TargetPlatform.macOS) {
        final mac = _plugin
            .resolvePlatformSpecificImplementation<
              MacOSFlutterLocalNotificationsPlugin
            >();
        final granted = await mac?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        return granted == true
            ? ReminderPermissionStatus.granted
            : ReminderPermissionStatus.denied;
      }
      return await queryPermissionStatus();
    } catch (_) {
      return ReminderPermissionStatus.unsupported;
    }
  }

  @override
  Future<bool> scheduleNativeBestEffort(ReminderRecord reminder) async {
    final perm = await queryPermissionStatus();
    if (perm != ReminderPermissionStatus.granted) {
      return false;
    }
    final ready = await _ensureInitialized();
    if (!ready) return false;
    final deliveryUtc = reminder.effectiveDeliveryUtc.toUtc();
    if (!deliveryUtc.isAfter(DateTime.now().toUtc())) {
      return false;
    }
    final slotId = stableNotificationId(reminder.id);
    final content = buildSafeNotificationContent(reminder);
    final fingerprint =
        '${deliveryUtc.millisecondsSinceEpoch}:${content.title}:${reminder.deduplicationKey}';
    if (_scheduledFingerprints[slotId] == fingerprint) {
      return true;
    }
    try {
      final tz.TZDateTime scheduledTz = tz.TZDateTime.from(
        deliveryUtc,
        tz.local,
      );
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          _androidChannelId,
          _androidChannelName,
          channelDescription: _androidChannelDesc,
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          visibility: NotificationVisibility.private,
        ),
        iOS: DarwinNotificationDetails(),
        macOS: DarwinNotificationDetails(),
        linux: LinuxNotificationDetails(),
        windows: WindowsNotificationDetails(
          duration: WindowsNotificationDuration.short,
        ),
      );
      await _plugin.zonedSchedule(
        id: slotId,
        title: content.title,
        body: content.body,
        scheduledDate: scheduledTz,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: reminder.id,
      );
      _scheduledFingerprints[slotId] = fingerprint;
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> cancelNative(String reminderId) async {
    final slotId = stableNotificationId(reminderId);
    _scheduledFingerprints.remove(slotId);
    final ready = await _ensureInitialized();
    if (!ready) return;
    try {
      await _plugin.cancel(id: slotId);
    } catch (_) {}
  }

  @override
  String get capabilityDescription =>
      'Native OS notifications enabled via flutter_local_notifications (privacy-masked payloads, stable IDs) with deterministic SQLite in-app fallback.';
}
