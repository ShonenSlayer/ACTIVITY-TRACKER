@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/application/services/notes_journal_service.dart';
import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/core/validation/input_validators.dart';
import 'package:activity_learning_tracker/core/validation/safe_url_policy.dart';
import 'package:activity_learning_tracker/domain/entities/calendar_reminder.dart';
import 'package:activity_learning_tracker/domain/entities/focus.dart';
import 'package:activity_learning_tracker/domain/services/backup_bundle_codec.dart';
import 'package:activity_learning_tracker/domain/services/db_key_envelope_codec.dart';
import 'package:activity_learning_tracker/features/focus/focus_routine_controller.dart';
import 'package:activity_learning_tracker/infrastructure/attachments/attachment_storage_native.dart';
import 'package:activity_learning_tracker/infrastructure/attachments/platform_file_picker_adapter.dart';
import 'package:activity_learning_tracker/infrastructure/audio/focus_audio_cue_adapter.dart';
import 'package:activity_learning_tracker/infrastructure/backup/backup_file_native.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/database/connection/db_connection.dart';
import 'package:activity_learning_tracker/infrastructure/database/connection/db_connection_native.dart';
import 'package:activity_learning_tracker/infrastructure/launcher/safe_external_launcher.dart';
import 'package:activity_learning_tracker/infrastructure/notifications/flutter_local_notifications_adapter.dart';
import 'package:activity_learning_tracker/infrastructure/notifications/notification_platform_adapter.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_activity_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_calendar_reminder_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_note_journal_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_transaction_runner.dart';
import 'package:activity_learning_tracker/infrastructure/security/db_key_lifecycle_io.dart';
import 'package:activity_learning_tracker/infrastructure/security/flutter_secure_storage_adapter.dart';
import 'package:activity_learning_tracker/infrastructure/security/os_key_protector.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;
import 'package:timezone/data/latest.dart' as tz_data;

final class _FakeNotificationAdapter implements NotificationPlatformAdapter {
  ReminderPermissionStatus currentStatus = ReminderPermissionStatus.denied;
  ReminderPermissionStatus nextRequestResult = ReminderPermissionStatus.granted;
  final List<String> scheduledIds = <String>[];
  final List<String> cancelledIds = <String>[];

  @override
  Future<ReminderPermissionStatus> queryPermissionStatus() async =>
      currentStatus;

  @override
  Future<ReminderPermissionStatus> requestPermission() async {
    currentStatus = nextRequestResult;
    return currentStatus;
  }

  @override
  Future<bool> scheduleNativeBestEffort(ReminderRecord reminder) async {
    if (currentStatus != ReminderPermissionStatus.granted) return false;
    scheduledIds.add(reminder.id);
    return true;
  }

  @override
  Future<void> cancelNative(String reminderId) async {
    cancelledIds.add(reminderId);
  }

  @override
  String get capabilityDescription => 'Fake controllable notification adapter';
}

final class _FakeUnsupportedOsKeyProtector implements OsKeyProtector {
  @override
  bool get isSupported => false;

  @override
  String get providerName => 'unsupported';

  @override
  Uint8List protect(Uint8List plainBytes) => throw UnsupportedError('none');

  @override
  Uint8List unprotect(Uint8List protectedBlob) =>
      throw UnsupportedError('none');
}

final class _FakeSupportedOsKeyProtector implements OsKeyProtector {
  @override
  bool get isSupported => true;

  @override
  String get providerName => 'fake_win32_dpapi';

  @override
  Uint8List protect(Uint8List plainBytes) =>
      Uint8List.fromList(plainBytes.reversed.toList());

  @override
  Uint8List unprotect(Uint8List protectedBlob) =>
      Uint8List.fromList(protectedBlob.reversed.toList());
}

final class _FakeSecureKeyStorageAdapter implements SecureKeyStorageAdapter {
  bool available = true;
  final Map<String, String> vault = <String, String>{};

  @override
  bool get isHardwareOrOsKeystore => available;

  @override
  String get storageBackendName => 'fake_keystore';

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<String?> readSecret(String key) async => available ? vault[key] : null;

  @override
  Future<void> writeSecret(String key, String value) async {
    if (!available) {
      throw StateError('Keystore locked');
    }
    vault[key] = value;
  }

  @override
  Future<void> deleteSecret(String key) async {
    vault.remove(key);
  }
}

final class _RecordingFocusAudioAdapter implements FocusAudioCueAdapter {
  int playCount = 0;
  bool shouldSucceed = true;
  double? lastVolume;

  @override
  bool get supportsAudioPlayback => shouldSucceed;

  @override
  Future<bool> playCompletionChime({double volume = 0.55}) async {
    lastVolume = volume;
    if (!shouldSucceed) return false;
    playCount++;
    return true;
  }

  @override
  Future<void> dispose() async {}
}

void main() {
  tz_data.initializeTimeZones();
  const ids = UuidV4Generator();

  group('B04.1 SafeUrlPolicy & External Launcher (REQ-LRN-04)', () {
    test('blocks dangerous schemes, credentials, control chars, and malformed hosts', () {
      for (final bad in [
        '',
        '   ',
        'example.com/no-scheme',
        'javascript:alert(1)',
        'JAVASCRIPT:void(0)',
        'data:text/html,<script>alert(1)</script>',
        'file:///C:/Windows/System32/drivers/etc/hosts',
        'vbscript:msgbox(1)',
        'blob:https://example.com/id',
        'about:blank',
        'cmd:calc.exe',
        'ms-msdt:id',
        'https://user:pass@example.com/private',
        'https://example.com/has space',
        'https://example.com/\x07bell',
        'https://../traversal',
        'https://example.com/${'a' * 2048}',
      ]) {
        final res = SafeUrlPolicy.validateExternalUri(bad);
        expect(res.isAllowed, isFalse, reason: 'Expected block for: $bad');
        expect(res.rejectionReason, isNotEmpty);
      }
    });

    test('permits clean https links without warning and flags http/localhost/IP warnings', () {
      final clean = SafeUrlPolicy.validateExternalUri(
        'https://dart.dev/guides',
      );
      expect(clean.isAllowed, isTrue);
      expect(clean.isHighRisk, isFalse);
      expect(clean.warningMessage, isNull);
      expect(clean.normalizedUri?.toString(), 'https://dart.dev/guides');

      final httpRes = SafeUrlPolicy.validateExternalUri(
        'http://example.com/doc',
      );
      expect(httpRes.isAllowed, isTrue);
      expect(httpRes.isHighRisk, isTrue);
      expect(httpRes.warningMessage, contains('Unencrypted'));

      expect(
        SafeUrlPolicy.validateExternalUri(
          'http://example.com/doc',
          allowHttp: false,
        ).isAllowed,
        isFalse,
      );

      final localRes = SafeUrlPolicy.validateExternalUri(
        'https://127.0.0.1:8080/a',
      );
      expect(localRes.isAllowed, isTrue);
      expect(localRes.isHighRisk, isTrue);
      expect(localRes.warningMessage, contains('local'));
    });

    test('PluginExternalLauncherAdapter enforces scheme boundary & survives headless VM cleanly', () async {
      const adapter = PluginExternalLauncherAdapter();
      expect(
        await adapter.canLaunch(Uri.parse('javascript:alert(1)')),
        isFalse,
      );
      expect(
        await adapter.launchExternal(Uri.parse('file:///C:/Windows/win.ini')),
        isFalse,
      );
      expect(
        await adapter.launchExternal(Uri.parse('https://dart.dev')),
        isFalse,
      );
      const unsupported = UnsupportedExternalLauncherAdapter();
      expect(unsupported.supportsExternalLaunch, isFalse);
      expect(
        await unsupported.launchExternal(Uri.parse('https://dart.dev')),
        isFalse,
      );
    });
  });

  group('B04.2 Notifications Adapter & Reminder Integration (REQ-NTF-02)', () {
    test('stableNotificationId is deterministic positive 31-bit and private content is masked', () {
      final a1 = PluginNotificationPlatformAdapter.stableNotificationId(
        'id-alpha',
      );
      final a2 = PluginNotificationPlatformAdapter.stableNotificationId(
        'id-alpha',
      );
      final b1 = PluginNotificationPlatformAdapter.stableNotificationId(
        'id-beta',
      );
      expect(a1, equals(a2));
      expect(a1, greaterThan(0));
      expect(a1 <= 0x7FFFFFFF, isTrue);
      expect(b1, isNot(equals(a1)));

      final now = DateTime.utc(2026, 12, 20, 10);
      final sensitive = ReminderRecord(
        id: ids.nextId(),
        title: 'Private Journal Reflection about Therapy',
        category: ReminderCategory.general,
        triggerType: ReminderTriggerType.exactDateTime,
        exactScheduledUtc: now,
        scheduledForUtc: now,
        effectiveDeliveryUtc: now,
        deduplicationKey: 'rem_daily_check_1',
        taskId: ids.nextId(),
        lifecycle: LifecycleMetadata.created(now),
      );
      final masked =
          PluginNotificationPlatformAdapter.buildSafeNotificationContent(
            sensitive,
          );
      expect(masked.title, 'Reflection Reminder Due');
      expect(masked.title, isNot(contains('Therapy')));
      expect(masked.body, isNot(contains('Therapy')));
    });

    test('CalendarReminderService respects permission grant/denial, avoids duplicate schedules, and cancels on dismiss/cancel', () async {
      final db = db_schema.AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final fakeAdapter = _FakeNotificationAdapter();
      final service = createCalendarReminderService(
        db,
        platformAdapter: fakeAdapter,
      );
      final calRepo = DriftCalendarReminderRepository(db, ids);
      final now = DateTime.utc(2026, 12, 20, 9, 0);

      final evt = CalendarEventEntry(
        id: ids.nextId(),
        title: 'Algorithms Review',
        startDate: const LocalDate(2026, 12, 20),
        endDate: const LocalDate(2026, 12, 20),
        isAllDay: false,
        startWallTime: const LocalWallTime(12, 0),
        endWallTime: const LocalWallTime(13, 0),
        ianaTimezone: 'UTC',
        lifecycle: LifecycleMetadata.created(now),
      );
      await calRepo.saveCalendarEvent(evt);

      // 1) Unknown & denied permission in ReminderPreferenceConfig NEVER schedule OS alerts,
      // even if the underlying adapter would allow scheduling.
      fakeAdapter.currentStatus = ReminderPermissionStatus.granted;
      await calRepo.savePreferences(
        ReminderPreferenceConfig(
          updatedAtUtc: now,
          permissionStatus: ReminderPermissionStatus.unknown,
        ),
      );
      final dueNow = now.add(const Duration(minutes: 10));
      final schedDue = await service.scheduleReminder(
        title: 'Due Study Slot',
        category: ReminderCategory.studySession,
        triggerType: ReminderTriggerType.exactDateTime,
        targetEventUtc: dueNow,
        exactScheduledUtc: dueNow,
        calendarEventId: evt.id,
        nowUtc: now,
      );
      final remDue = schedDue.reminder!;
      expect(remDue.impliesEntityCompletion, isFalse);
      expect(fakeAdapter.scheduledIds, isEmpty);

      // Evaluate past grace window -> marks missed (never auto-completes source event)
      await service.reconcileAndRecover(
        dueNow.add(const Duration(minutes: 20)),
      );
      final allRems = await calRepo.listReminders();
      expect(
        allRems.firstWhere((r) => r.id == remDue.id).deliveryStatus,
        ReminderDeliveryStatus.missed,
      );

      // 2) Grant permission in both adapter & persisted prefs -> future reminders schedule cleanly
      fakeAdapter.currentStatus = ReminderPermissionStatus.denied;
      await fakeAdapter.requestPermission();
      await calRepo.savePreferences(
        ReminderPreferenceConfig(
          updatedAtUtc: now,
          permissionStatus: ReminderPermissionStatus.granted,
        ),
      );
      final futureTarget = now.add(const Duration(hours: 4));
      final schedFuture = await service.scheduleReminder(
        title: 'Afternoon Study',
        category: ReminderCategory.studySession,
        triggerType: ReminderTriggerType.exactDateTime,
        targetEventUtc: futureTarget,
        exactScheduledUtc: futureTarget,
        calendarEventId: evt.id,
        nowUtc: now,
      );
      final remFuture = schedFuture.reminder!;
      expect(fakeAdapter.scheduledIds, contains(remFuture.id));
      await service.snoozeReminder(
        reminderId: remFuture.id,
        duration: const Duration(minutes: 30),
        nowUtc: now.add(const Duration(minutes: 2)),
      );
      expect(fakeAdapter.cancelledIds, contains(remFuture.id));
      expect(
        fakeAdapter.scheduledIds.where((id) => id == remFuture.id).length,
        2,
      );
      await service.cancelReminder(
        reminderId: remFuture.id,
        nowUtc: now.add(const Duration(minutes: 5)),
      );
      expect(
        fakeAdapter.cancelledIds.where((id) => id == remFuture.id).length,
        2,
      );

      // Headless real plugin degrades gracefully without throwing (including post-restart cancelNative)
      final realAdapter = PluginNotificationPlatformAdapter();
      expect(
        await realAdapter.queryPermissionStatus(),
        ReminderPermissionStatus.unsupported,
      );
      expect(await realAdapter.scheduleNativeBestEffort(remFuture), isFalse);
      await realAdapter.cancelNative(remFuture.id);
    });

    test('permission revocation, disabled categories, privacy redaction, and TZ/DST quiet hours reconcile safely', () async {
      final db = db_schema.AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final fakeAdapter = _FakeNotificationAdapter()
        ..currentStatus = ReminderPermissionStatus.granted;
      final service = createCalendarReminderService(
        db,
        platformAdapter: fakeAdapter,
      );
      final calRepo = DriftCalendarReminderRepository(db, ids);

      // DST spring-forward date in America/New_York (2026-03-08 02:00 jumps to 03:00;
      // 2026-03-08 03:30Z is 22:30 EST previous night -> inside 22:00-07:00 quiet hours).
      final dstNow = DateTime.utc(2026, 3, 7, 18, 0);
      final targetInQuiet = DateTime.utc(2026, 3, 8, 3, 30);
      await calRepo.savePreferences(
        ReminderPreferenceConfig(
          updatedAtUtc: dstNow,
          preferredTimezone: 'America/New_York',
          quietHoursEnabled: true,
          quietHoursStartMinutes: 22 * 60,
          quietHoursEndMinutes: 7 * 60,
          permissionStatus: ReminderPermissionStatus.granted,
        ),
      );
      final evt = CalendarEventEntry(
        id: ids.nextId(),
        title: 'DST Study Check',
        startDate: const LocalDate(2026, 3, 8),
        endDate: const LocalDate(2026, 3, 8),
        isAllDay: false,
        startWallTime: const LocalWallTime(9, 0),
        endWallTime: const LocalWallTime(10, 0),
        ianaTimezone: 'America/New_York',
        lifecycle: LifecycleMetadata.created(dstNow),
      );
      await calRepo.saveCalendarEvent(evt);

      final sched = await service.scheduleReminder(
        title: 'Bearer secret123 confidential sync',
        category: ReminderCategory.studySession,
        triggerType: ReminderTriggerType.exactDateTime,
        targetEventUtc: targetInQuiet,
        exactScheduledUtc: targetInQuiet,
        calendarEventId: evt.id,
        nowUtc: dstNow,
      );
      final rem = sched.reminder!;
      expect(sched.decision.deferredByQuietHours, isTrue);
      expect(fakeAdapter.scheduledIds, contains(rem.id));

      final masked =
          PluginNotificationPlatformAdapter.buildSafeNotificationContent(rem);
      expect(masked.title, 'Reflection Reminder Due');
      expect(masked.title, isNot(contains('secret123')));

      // Disabling the reminder category cancels its native OS slot without dropping history
      await calRepo.savePreferences(
        ReminderPreferenceConfig(
          updatedAtUtc: dstNow.add(const Duration(minutes: 1)),
          preferredTimezone: 'America/New_York',
          permissionStatus: ReminderPermissionStatus.granted,
          enabledCategories: {ReminderCategory.general},
        ),
      );
      await service.reconcileAndRecover(dstNow.add(const Duration(minutes: 2)));
      expect(fakeAdapter.cancelledIds, contains(rem.id));

      // Re-enable category, then simulate OS permission revocation -> cancels native slot cleanly
      await calRepo.savePreferences(
        ReminderPreferenceConfig(
          updatedAtUtc: dstNow.add(const Duration(minutes: 3)),
          preferredTimezone: 'America/New_York',
          permissionStatus: ReminderPermissionStatus.denied,
        ),
      );
      fakeAdapter.cancelledIds.clear();
      await service.reconcileAndRecover(dstNow.add(const Duration(minutes: 4)));
      expect(fakeAdapter.cancelledIds, contains(rem.id));
    });
  });

  group('B04.3 Cross-OS Secure Keystore Integration (REQ-NFR-03)', () {
    test('real PluginSecureKeyStorageAdapter & UnavailableSecureKeyStorageAdapter degrade safely headless', () async {
      final realVault = PluginSecureKeyStorageAdapter();
      expect(realVault.isHardwareOrOsKeystore, isTrue);
      expect(realVault.storageBackendName, 'flutter_secure_storage');
      expect(await realVault.isAvailable(), isFalse);
      expect(await realVault.readSecret('missing'), isNull);
      await realVault.deleteSecret('missing');

      const unavailable = UnavailableSecureKeyStorageAdapter();
      expect(unavailable.isHardwareOrOsKeystore, isFalse);
      expect(await unavailable.isAvailable(), isFalse);
      await expectLater(
        () => unavailable.writeSecret('k', 'v'),
        throwsUnsupportedError,
      );
    });
    test('non-Windows vault wraps DEK, unlocks across restarts, fails closed on tamper/missing key, and recovers', () async {
      final dir = Directory.systemTemp.createTempSync('alt_b04_vault_');
      addTearDown(() {
        if (dir.existsSync()) {
          try {
            dir.deleteSync(recursive: true);
          } catch (_) {}
        }
      });
      final fakeVault = _FakeSecureKeyStorageAdapter();
      final mgr = NativeDbKeyLifecycleManager(
        osProtector: _FakeUnsupportedOsKeyProtector(),
        secureVault: fakeVault,
        ids: ids,
      );

      final init = await mgr.resolveStartupOpen(
        databaseName: 'vault_db',
        nativeDirectoryPath: dir.path,
      );
      expect(init.status, DbStartupStatus.readyEncrypted);
      expect(init.mode, DbProtectionMode.osProtected);
      expect(init.hexKey256, hasLength(64));
      expect(fakeVault.vault.keys, contains('alt_db_vault_key_${init.keyId}'));

      // Create actual sqlite3mc-encrypted DB & verify disk bytes aren't plaintext SQLite
      final opened = await openPlatformDatabase(
        databaseName: 'vault_db',
        nativeDirectoryPath: dir.path,
        hexKey256: init.hexKey256,
      );
      final db = db_schema.AppDatabase(opened.executor);
      await db.customSelect('SELECT 1').get();
      await db.close();

      final dbFile = File(p.join(dir.path, 'vault_db.sqlite'));
      expect(hasPlaintextSqliteHeader(dbFile), isFalse);

      // Restart unlock succeeds
      final reopen = await mgr.resolveStartupOpen(
        databaseName: 'vault_db',
        nativeDirectoryPath: dir.path,
      );
      expect(reopen.status, DbStartupStatus.readyEncrypted);
      expect(reopen.hexKey256, init.hexKey256);

      // Tampering MAC fails closed
      final metaFile = File(p.join(dir.path, 'vault_db.keymeta.json'));
      final originalMetaRaw = metaFile.readAsStringSync();
      final map = jsonDecode(originalMetaRaw) as Map<String, dynamic>;
      map['macB64'] = base64Encode(List<int>.filled(16, 0xAA));
      metaFile.writeAsStringSync(jsonEncode(map));
      final tampered = await mgr.resolveStartupOpen(
        databaseName: 'vault_db',
        nativeDirectoryPath: dir.path,
      );
      expect(tampered.status, DbStartupStatus.osKeyUnavailable);
      expect(tampered.hexKey256, isNull);

      // Restore valid meta then wipe OS vault secret -> fails closed, then recovers with recovery key
      metaFile.writeAsStringSync(originalMetaRaw);
      fakeVault.vault.clear();
      final missingSecret = await mgr.resolveStartupOpen(
        databaseName: 'vault_db',
        nativeDirectoryPath: dir.path,
      );
      expect(missingSecret.status, DbStartupStatus.osKeyUnavailable);

      final recovered = await mgr.resolveStartupOpen(
        databaseName: 'vault_db',
        nativeDirectoryPath: dir.path,
        recoveryHexKey256: init.hexKey256,
      );
      expect(recovered.status, DbStartupStatus.readyEncrypted);
      expect(recovered.hexKey256, init.hexKey256);
    });

    test('Windows DPAPI protector retains precedence and never downgrades to flutter_secure_storage', () async {
      final dir = Directory.systemTemp.createTempSync('alt_b04_dpapi_');
      addTearDown(() {
        if (dir.existsSync()) {
          try {
            dir.deleteSync(recursive: true);
          } catch (_) {}
        }
      });
      final fakeVault = _FakeSecureKeyStorageAdapter();
      final mgr = NativeDbKeyLifecycleManager(
        osProtector: _FakeSupportedOsKeyProtector(),
        secureVault: fakeVault,
        ids: ids,
      );
      final res = await mgr.resolveStartupOpen(
        databaseName: 'dpapi_first',
        nativeDirectoryPath: dir.path,
      );
      expect(res.status, DbStartupStatus.readyEncrypted);
      expect(fakeVault.vault, isEmpty);
      final metaJson = jsonDecode(
        File(p.join(dir.path, 'dpapi_first.keymeta.json')).readAsStringSync(),
      ) as Map<String, dynamic>;
      expect(metaJson['osProvider'], 'fake_win32_dpapi');

      final reopen = await mgr.resolveStartupOpen(
        databaseName: 'dpapi_first',
        nativeDirectoryPath: dir.path,
      );
      expect(reopen.status, DbStartupStatus.readyEncrypted);
      expect(reopen.message, contains('fake_win32_dpapi'));
      expect(reopen.hexKey256, res.hexKey256);
    });

    test('encryptPlaintextDatabase upgrades legacy SQLite using non-Windows secure vault and removes plaintext header', () async {
      final dir = Directory.systemTemp.createTempSync('alt_b04_legacy_');
      addTearDown(() {
        if (dir.existsSync()) {
          try {
            dir.deleteSync(recursive: true);
          } catch (_) {}
        }
      });
      final dbFile = File(p.join(dir.path, 'legacy.sqlite'));
      final raw = raw_sqlite.sqlite3.open(dbFile.path);
      raw.execute(
        'CREATE TABLE items (id TEXT PRIMARY KEY); INSERT INTO items VALUES (\'a1\');',
      );
      raw.close();
      expect(hasPlaintextSqliteHeader(dbFile), isTrue);

      final fakeVault = _FakeSecureKeyStorageAdapter();
      final mgr = NativeDbKeyLifecycleManager(
        osProtector: _FakeUnsupportedOsKeyProtector(),
        secureVault: fakeVault,
        ids: ids,
      );
      final hex = await mgr.encryptPlaintextDatabase(
        databaseName: 'legacy',
        targetMode: DbProtectionMode.osProtected,
        nativeDirectoryPath: dir.path,
      );
      expect(hex, hasLength(64));
      expect(hasPlaintextSqliteHeader(dbFile), isFalse);
      expect(fakeVault.vault, isNotEmpty);

      final verifyOpen = await mgr.resolveStartupOpen(
        databaseName: 'legacy',
        nativeDirectoryPath: dir.path,
      );
      expect(verifyOpen.status, DbStartupStatus.readyEncrypted);
      expect(verifyOpen.hexKey256, hex);
    });
  });

  group('B04.4 File Picker Magic-Byte Security & Encrypted Backup Round-Trip (REQ-NOT-03)', () {
    test('accepts verified signatures/basenames and rejects spoofed PDF/images, executables, and oversized files', () async {
      final pdf = PluginFilePickerAdapter.validateAndBuildPayload(
        rawFileName: '../../docs/architecture.pdf',
        reportedSizeBytes: 12,
        bytes: Uint8List.fromList(utf8.encode('%PDF-1.7\n...')),
      );
      expect(pdf.fileName, 'architecture.pdf');
      expect(pdf.mimeType, 'application/pdf');

      final png = PluginFilePickerAdapter.validateAndBuildPayload(
        rawFileName: 'diagram.png',
        reportedSizeBytes: 8,
        bytes: Uint8List.fromList([
          0x89,
          0x50,
          0x4E,
          0x47,
          0x0D,
          0x0A,
          0x1A,
          0x0A,
        ]),
      );
      expect(png.mimeType, 'image/png');

      final jpg = PluginFilePickerAdapter.validateAndBuildPayload(
        rawFileName: 'photo.jpeg',
        reportedSizeBytes: 4,
        bytes: Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0]),
      );
      expect(jpg.mimeType, 'image/jpeg');

      final webp = PluginFilePickerAdapter.validateAndBuildPayload(
        rawFileName: 'chart.webp',
        reportedSizeBytes: 12,
        bytes: Uint8List.fromList([
          0x52,
          0x49,
          0x46,
          0x46,
          0,
          0,
          0,
          0,
          0x57,
          0x45,
          0x42,
          0x50,
        ]),
      );
      expect(webp.mimeType, 'image/webp');

      // Spoofed PDF/PNG/JPEG/WEBP rejected
      for (final bad in [
        ('fake.pdf', utf8.encode('not a real pdf')),
        ('fake.png', [1, 2, 3, 4]),
        ('fake.jpg', [0x00, 0x01, 0x02, 0x03]),
        ('fake.webp', utf8.encode('RIFF1234AVI!')),
      ]) {
        expect(
          () => PluginFilePickerAdapter.validateAndBuildPayload(
            rawFileName: bad.$1,
            reportedSizeBytes: bad.$2.length,
            bytes: Uint8List.fromList(bad.$2),
          ),
          throwsA(isA<SecurityValidationException>()),
          reason: 'Expected spoof rejection for ${bad.$1}',
        );
      }

      // Executable / active-script extensions blocked
      for (final blocked in [
        'malware.exe',
        'script.ps1',
        'run.bat',
        'vec.svg',
      ]) {
        expect(
          () => PluginFilePickerAdapter.validateAndBuildPayload(
            rawFileName: blocked,
            reportedSizeBytes: 4,
            bytes: Uint8List.fromList([0x4D, 0x5A, 0x90, 0x00]),
          ),
          throwsA(isA<SecurityValidationException>()),
        );
      }

      // Size cap enforced before payload acceptance
      expect(
        () => PluginFilePickerAdapter.validateAndBuildPayload(
          rawFileName: 'huge.md',
          reportedSizeBytes: InputValidators.maxAttachmentBytes + 1,
          bytes: Uint8List.fromList(utf8.encode('# ok')),
        ),
        throwsA(isA<SecurityValidationException>()),
      );

      // Headless real PluginFilePickerAdapter degrades gracefully without platform channel
      const realPicker = PluginFilePickerAdapter();
      expect(await realPicker.pickAttachmentFiles(), isEmpty);
      expect(await realPicker.pickTextImportFile(), isNull);
      await expectLater(
        () => realPicker.pickTextImportFile(allowedExtensions: const []),
        throwsA(isA<SecurityValidationException>()),
      );
      expect(
        await realPicker.saveExportFile(
          fileName: 'out.txt',
          bytes: Uint8List.fromList(utf8.encode('ok')),
        ),
        isFalse,
      );
    });

    test('real picked PDF attachment bytes survive encrypted .altbak.enc backup and restore with matching SHA-256', () async {
      final dirA = Directory.systemTemp.createTempSync('alt_b04_attach_a_');
      final dirB = Directory.systemTemp.createTempSync('alt_b04_attach_b_');
      final backupDir = Directory.systemTemp.createTempSync('alt_b04_bak_');
      addTearDown(() {
        for (final d in [dirA, dirB, backupDir]) {
          if (d.existsSync()) {
            try {
              d.deleteSync(recursive: true);
            } catch (_) {}
          }
        }
      });

      final dbA = db_schema.AppDatabase(NativeDatabase.memory());
      final dbB = db_schema.AppDatabase(NativeDatabase.memory());
      addTearDown(dbA.close);
      addTearDown(dbB.close);

      final storageA = NativeAttachmentStorageAdapter(
        baseDirectoryPath: dirA.path,
      );
      final notesServiceA = NotesJournalService(
        tx: DriftTransactionRunner(dbA),
        ids: ids,
        notesRepo: DriftNoteJournalRepository(dbA, ids),
        activityRepo: DriftActivityRepository(dbA, ids),
        attachmentStorage: storageA,
      );
      final now = DateTime.utc(2026, 12, 20, 14);
      final note = await notesServiceA.saveNoteWithHistory(
        title: 'PDF Reference Note',
        body: 'See attached PDF spec.',
        nowUtc: now,
      );
      final picked = PluginFilePickerAdapter.validateAndBuildPayload(
        rawFileName: 'spec.pdf',
        reportedSizeBytes: 18,
        bytes: Uint8List.fromList(utf8.encode('%PDF-1.7\n%spec-ok\n')),
      );
      final attached = await notesServiceA.attachBytesToNote(
        noteId: note.id,
        rawFileName: picked.fileName,
        mimeType: picked.mimeType,
        bytes: picked.bytes,
        nowUtc: now,
      );
      final readA = await notesServiceA.readAttachmentBytesVerified(attached);
      expect(readA, equals(picked.bytes));

      final backupServiceA = createBackupRecoveryService(
        dbA,
        attachmentStorage: storageA,
        fileAdapter: NativeBackupFileAdapter(baseDirectoryPath: backupDir.path),
      );
      final bakRes = await backupServiceA.createBackup(
        kind: BackupKind.full,
        encrypt: true,
        passphrase: 'StrongBackupPassword!2026',
        triggerBrowserDownload: false,
      );
      expect(bakRes.writeOutcome.savedFilePath, endsWith('.altbak.enc'));

      final storageB = NativeAttachmentStorageAdapter(
        baseDirectoryPath: dirB.path,
      );
      final backupServiceB = createBackupRecoveryService(
        dbB,
        attachmentStorage: storageB,
        fileAdapter: NativeBackupFileAdapter(baseDirectoryPath: backupDir.path),
      );
      await backupServiceB.executeRestore(
        mode: BackupRestoreMode.replaceAll,
        rawPayload: bakRes.serializedPayload,
        passphrase: 'StrongBackupPassword!2026',
      );

      final notesServiceB = NotesJournalService(
        tx: DriftTransactionRunner(dbB),
        ids: ids,
        notesRepo: DriftNoteJournalRepository(dbB, ids),
        activityRepo: DriftActivityRepository(dbB, ids),
        attachmentStorage: storageB,
      );
      final restoredAttachments = await DriftNoteJournalRepository(
        dbB,
        ids,
      ).listAttachmentsForNote(note.id);
      expect(restoredAttachments, hasLength(1));
      expect(restoredAttachments.single.sha256Hex, attached.sha256Hex);
      final readB = await notesServiceB.readAttachmentBytesVerified(
        restoredAttachments.single,
      );
      expect(readB, equals(picked.bytes));
    });
  });

  group('B04.5 Focus Audio Chime & WAV Asset Verification (REQ-FOC-03)', () {
    test('bundled WAV chime exists cleanly with valid RIFF/WAVE header', () {
      final wav = File('assets/audio/focus_chime.wav');
      expect(wav.existsSync(), isTrue);
      final bytes = wav.readAsBytesSync();
      expect(bytes.length, greaterThan(100));
      expect(utf8.decode(bytes.sublist(0, 4)), 'RIFF');
      expect(utf8.decode(bytes.sublist(8, 12)), 'WAVE');

      final sw = File('web/offline_sw.js').readAsStringSync();
      expect(sw, contains('focus_chime.wav'));
    });

    test('real PluginFocusAudioCueAdapter handles headless MissingPlugin, 0/NaN volume, and idempotent dispose', () async {
      final realAudio = PluginFocusAudioCueAdapter();
      expect(realAudio.supportsAudioPlayback, isTrue);
      expect(await realAudio.playCompletionChime(volume: 0.0), isFalse);
      expect(await realAudio.playCompletionChime(volume: double.nan), isFalse);
      expect(await realAudio.playCompletionChime(volume: 0.5), isFalse);
      await realAudio.dispose();
      await realAudio.dispose();
      expect(await realAudio.playCompletionChime(volume: 0.5), isFalse);

      const noop = NoOpFocusAudioCueAdapter(simulatedSuccess: true);
      expect(await noop.playCompletionChime(volume: 0.0), isFalse);
      expect(await noop.playCompletionChime(volume: 0.4), isTrue);
    });

    test('FocusRoutineController plays completion chime once when enabled, zero when muted or cancelled', () async {
      final audio = _RecordingFocusAudioAdapter();

      final container = ProviderContainer(
        overrides: [
          databaseOpenerProvider.overrideWithValue(
            ({
              required String databaseName,
              String? nativeDirectoryPath,
              String? hexKey256,
            }) async => DatabaseConnectionResult(
              executor: NativeDatabase.memory(),
              backendName: 'sqlite_b04_focus_test',
              isDurable: true,
              encryptionActive: false,
            ),
          ),
          focusAudioCueAdapterProvider.overrideWithValue(audio),
        ],
      );
      addTearDown(container.dispose);

      await container.read(storageBootstrapProvider.notifier).initialize();
      final ctrl = container.read(focusRoutineControllerProvider.notifier);
      await ctrl.reload();

      // Enable sound explicitly
      await ctrl.setCompletionSoundEnabled(true);
      expect(
        container.read(focusRoutineControllerProvider).completionSoundEnabled,
        isTrue,
      );

      await ctrl.startFocusSession(
        title: 'Sprint Focus 1',
        timerMode: FocusTimerMode.countdown,
        plannedFocusMinutes: 25,
      );
      final s1 = container.read(focusRoutineControllerProvider).currentSession!;
      await ctrl.finishFocusSession(s1.id);
      expect(audio.playCount, 1);

      // Cancelled session never chimes
      await ctrl.startFocusSession(
        title: 'Cancelled Sprint',
        timerMode: FocusTimerMode.countdown,
        plannedFocusMinutes: 25,
      );
      final s2 = container.read(focusRoutineControllerProvider).currentSession!;
      await ctrl.cancelFocusSession(s2.id);
      expect(audio.playCount, 1);

      // Muted session never chimes on finish
      await ctrl.setCompletionSoundEnabled(false);
      await ctrl.startFocusSession(
        title: 'Muted Sprint',
        timerMode: FocusTimerMode.countdown,
        plannedFocusMinutes: 25,
      );
      final s3 = container.read(focusRoutineControllerProvider).currentSession!;
      await ctrl.finishFocusSession(s3.id);
      expect(audio.playCount, 1);

      // Explicit test chime plays regardless of completion mute toggle
      expect(await ctrl.playTestChime(), isTrue);
      expect(audio.playCount, 2);
    });
  });
}
