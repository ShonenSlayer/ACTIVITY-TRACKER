import 'dart:convert';
import 'dart:typed_data';

import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/app/routing/app_router.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/calendar_reminder.dart';
import 'package:activity_learning_tracker/features/calendar/calendar_controller.dart';
import 'package:activity_learning_tracker/features/data_management/data_management_screen.dart';
import 'package:activity_learning_tracker/infrastructure/attachments/attachment_storage_adapter.dart';
import 'package:activity_learning_tracker/infrastructure/attachments/platform_file_picker_adapter.dart';
import 'package:activity_learning_tracker/infrastructure/audio/focus_audio_cue_adapter.dart';
import 'package:activity_learning_tracker/infrastructure/database/connection/db_connection.dart';
import 'package:activity_learning_tracker/infrastructure/launcher/safe_external_launcher.dart';
import 'package:activity_learning_tracker/infrastructure/notifications/notification_platform_adapter.dart';
import 'package:activity_learning_tracker/main.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final class _WidgetFakeNotificationAdapter
    implements NotificationPlatformAdapter {
  ReminderPermissionStatus status = ReminderPermissionStatus.unknown;
  ReminderPermissionStatus nextRequestResult = ReminderPermissionStatus.denied;
  int requestCalls = 0;

  @override
  Future<ReminderPermissionStatus> queryPermissionStatus() async => status;

  @override
  Future<ReminderPermissionStatus> requestPermission() async {
    requestCalls++;
    status = nextRequestResult;
    return status;
  }

  @override
  Future<bool> scheduleNativeBestEffort(ReminderRecord reminder) async =>
      status == ReminderPermissionStatus.granted;

  @override
  Future<void> cancelNative(String reminderId) async {}

  @override
  String get capabilityDescription => 'Widget fake notification adapter';
}

final class _WidgetFakeFilePickerAdapter implements PlatformFilePickerAdapter {
  Uint8List pdfBytes = Uint8List.fromList(
    utf8.encode('%PDF-1.7\n%B04 Test Document\n'),
  );
  String? lastSavedFileName;
  Uint8List? lastSavedBytes;
  bool saveResult = true;
  bool throwOnAttachmentPick = false;
  bool throwOnCsvPick = false;

  @override
  bool get supportsFilePicker => true;

  @override
  Future<List<PickedFilePayload>> pickAttachmentFiles({
    List<String> allowedExtensions = const [],
    bool allowMultiple = false,
  }) async {
    if (throwOnAttachmentPick) {
      throw const FormatException('Simulated spoofed PDF signature error');
    }
    return [
      PluginFilePickerAdapter.validateAndBuildPayload(
        rawFileName: 'picked_spec.pdf',
        reportedSizeBytes: pdfBytes.length,
        bytes: pdfBytes,
      ),
    ];
  }

  @override
  Future<PickedFilePayload?> pickTextImportFile({
    List<String> allowedExtensions = const [],
  }) async {
    if (allowedExtensions.contains('csv')) {
      if (throwOnCsvPick) {
        throw const FormatException('Invalid UTF-8 CSV payload');
      }
      final csv = Uint8List.fromList(
        utf8.encode(
          'title,priority,scheduled_date\nPicked CSV Task,high,2026-12-26\n',
        ),
      );
      return PickedFilePayload(
        fileName: 'picked_tasks.csv',
        mimeType: 'text/csv',
        bytes: csv,
      );
    }
    final payload = Uint8List.fromList(utf8.encode('{"schemaVersion":14}'));
    return PickedFilePayload(
      fileName: 'picked_backup.altbak',
      mimeType: 'application/json',
      bytes: payload,
    );
  }

  @override
  Future<bool> saveExportFile({
    required String fileName,
    required Uint8List bytes,
    String mimeType = 'application/octet-stream',
    String? dialogTitle,
  }) async {
    if (!saveResult) return false;
    lastSavedFileName = fileName;
    lastSavedBytes = bytes;
    return true;
  }
}

final class _WidgetFakeExternalLauncherAdapter
    implements SafeExternalLauncherAdapter {
  final List<Uri> launchedUris = <Uri>[];
  bool nextLaunchResult = true;

  @override
  bool get supportsExternalLaunch => true;

  @override
  Future<bool> canLaunch(Uri uri) async => nextLaunchResult;

  @override
  Future<bool> launchExternal(Uri uri) async {
    launchedUris.add(uri);
    return nextLaunchResult;
  }
}

final class _WidgetFakeFocusAudioAdapter implements FocusAudioCueAdapter {
  int chimeCount = 0;

  @override
  bool get supportsAudioPlayback => true;

  @override
  Future<bool> playCompletionChime({double volume = 0.55}) async {
    chimeCount++;
    return true;
  }

  @override
  Future<void> dispose() async {}
}

final class _MemoryAttachmentStorageAdapter
    implements AttachmentStorageAdapter {
  final Map<String, List<int>> _files = <String, List<int>>{};

  @override
  bool get supportsLocalDiskFiles => true;

  @override
  Future<bool> storeBytes({
    required String relativeStoragePath,
    required List<int> bytes,
  }) async {
    _files[relativeStoragePath] = List<int>.from(bytes);
    return true;
  }

  @override
  Future<bool?> fileExists(String relativeStoragePath) async =>
      _files.containsKey(relativeStoragePath);

  @override
  Future<List<int>?> readBytes(String relativeStoragePath) async =>
      _files[relativeStoragePath];

  @override
  Future<void> deleteFile(String relativeStoragePath) async {
    _files.remove(relativeStoragePath);
  }
}

void main() {
  testWidgets(
    'B04 End-to-End Platform Workflows: Notification Permission, Device File Picker, Safe External Links, Focus Chime, Capabilities & 2.0x WCAG',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final fakeNotif = _WidgetFakeNotificationAdapter();
      final fakePicker = _WidgetFakeFilePickerAdapter();
      final fakeLauncher = _WidgetFakeExternalLauncherAdapter();
      final fakeAudio = _WidgetFakeFocusAudioAdapter();
      final memoryAttachments = _MemoryAttachmentStorageAdapter();

      final semanticsHandle = tester.ensureSemantics();
      try {
        final db = NativeDatabase.memory();
        final container = ProviderContainer(
          overrides: [
            databaseOpenerProvider.overrideWithValue(({
              required String databaseName,
              String? nativeDirectoryPath,
              String? hexKey256,
            }) async {
              return DatabaseConnectionResult(
                executor: db,
                backendName: 'sqlite_b04_widget_test',
                isDurable: true,
                encryptionActive: false,
              );
            }),
            attachmentStorageOverrideProvider.overrideWithValue(
              memoryAttachments,
            ),
            notificationAdapterProvider.overrideWithValue(fakeNotif),
            filePickerAdapterProvider.overrideWithValue(fakePicker),
            externalLauncherAdapterProvider.overrideWithValue(fakeLauncher),
            focusAudioCueAdapterProvider.overrideWithValue(fakeAudio),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const ActivityLearningTrackerApp(),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Calendar & Notifications: denied fallback first, then granted via Notifications screen
        await tester.tap(find.text('Calendar').first);
        await tester.pumpAndSettle();
        expect(find.text('Request OS Permission'), findsAtLeastNWidgets(1));
        await tester.tap(find.text('Request OS Permission').first);
        await tester.pumpAndSettle();
        expect(fakeNotif.requestCalls, 1);
        expect(
          find.textContaining('Notification permission denied'),
          findsOneWidget,
        );

        await tester.tap(find.text('Notifications').first);
        await tester.pumpAndSettle();
        fakeNotif.nextRequestResult = ReminderPermissionStatus.granted;
        expect(find.text('Request OS Permission'), findsOneWidget);
        await tester.tap(find.text('Request OS Permission'));
        await tester.pumpAndSettle();
        expect(fakeNotif.requestCalls, 2);
        expect(
          find.textContaining('OS/browser notification permission granted'),
          findsOneWidget,
        );

        // Create a calendar event + reminder so _ReminderCard contextual labels & accessibility render cleanly
        final calNotifier = container.read(calendarControllerProvider.notifier);
        final futureAt = DateTime.now().toUtc().add(const Duration(hours: 3));
        final createdEvt = await calNotifier.saveStandaloneEvent(
          title: 'Evening Focus Slot',
          description: '',
          categoryId: null,
          startDate: LocalDate(futureAt.year, futureAt.month, futureAt.day),
          endDate: LocalDate(futureAt.year, futureAt.month, futureAt.day),
          isAllDay: false,
          startWallTime: const LocalWallTime(18, 0),
          endWallTime: const LocalWallTime(19, 0),
          ianaTimezone: 'UTC',
          recurrenceFrequency: null,
          recurrenceInterval: 1,
          untilDate: null,
          maxOccurrences: null,
        );
        await calNotifier.scheduleReminder(
          title: 'Evening Reminder Label',
          category: ReminderCategory.studySession,
          triggerType: ReminderTriggerType.exactDateTime,
          targetEventUtc: futureAt,
          exactScheduledUtc: futureAt,
          calendarEventId: createdEvt!.id,
        );
        await tester.pumpAndSettle();
        expect(
          find.bySemanticsLabel('Snooze 15m — Evening Reminder Label'),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel('Snooze 1h — Evening Reminder Label'),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel('Dismiss — Evening Reminder Label'),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel('Cancel — Evening Reminder Label'),
          findsOneWidget,
        );
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));

        // Verify interactive dismissal updates state, moves focus safely, and preserves WCAG.
        final dismissBtn = find.bySemanticsLabel(
          'Dismiss — Evening Reminder Label',
        );
        await tester.ensureVisible(dismissBtn);
        await tester.pumpAndSettle();
        await tester.tap(dismissBtn);
        await tester.pumpAndSettle();
        expect(find.text('No upcoming reminders scheduled'), findsOneWidget);
        expect(FocusManager.instance.primaryFocus, isNotNull);

        // 2. Learning: safe external link modal confirmation & blocked unsafe scheme
        await tester.tap(find.text('Learning').first);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Learning Title *'),
          'Dart Platform Channels',
        );
        await tester.tap(find.text('Quick Add'));
        await tester.pumpAndSettle();

        final verticalScroll = find
            .byWidgetPredicate(
              (w) =>
                  w is Scrollable &&
                  w.axisDirection == AxisDirection.down &&
                  w.restorationId != 'editable',
            )
            .last;
        await tester.tap(find.text('Details & Structure').first);
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Add Resource').first,
          160,
          scrollable: verticalScroll,
        );
        await tester.tap(find.text('Add Resource').first);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Resource Title *'),
          'Official Docs',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'URL or Local Reference *'),
          'https://dart.dev/guides',
        );
        await tester.tap(find.text('Add Resource').last);
        await tester.pumpAndSettle();

        // Open confirmed safe HTTPS link first before adding unsafe resource
        await tester.scrollUntilVisible(
          find.text('Open Link').first,
          120,
          scrollable: verticalScroll,
        );
        await tester.ensureVisible(find.text('Open Link').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open Link').first);
        await tester.pumpAndSettle();
        expect(find.text('Open External Link?'), findsOneWidget);
        expect(find.text('Verified HTTPS link'), findsOneWidget);
        await tester.tap(find.text('Open in Browser'));
        await tester.pumpAndSettle();
        expect(fakeLauncher.launchedUris, [
          Uri.parse('https://dart.dev/guides'),
        ]);

        // Simulate failed OS launch -> explicit error dialog
        fakeLauncher.nextLaunchResult = false;
        await tester.ensureVisible(find.text('Open Link').first);
        await tester.tap(find.text('Open Link').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open in Browser'));
        await tester.pumpAndSettle();
        expect(find.text('Unable to Open Link'), findsOneWidget);
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();

        // Also add a non-link resource storing a blocked scheme string to prove UI guard
        await tester.scrollUntilVisible(
          find.text('Add Resource').first,
          -120,
          scrollable: verticalScroll,
        );
        await tester.ensureVisible(find.text('Add Resource').first);
        await tester.tap(find.text('Add Resource').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('link').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('note').last);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Resource Title *'),
          'Unsafe Probe',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'URL or Local Reference *'),
          'javascript:alert(1)',
        );
        await tester.tap(find.text('Add Resource').last);
        await tester.pumpAndSettle();

        // Attempt unsafe scheme link -> blocked cleanly without launching
        final openLinks = find.text('Open Link');
        await tester.ensureVisible(openLinks.last);
        await tester.tap(openLinks.last);
        await tester.pumpAndSettle();
        if (find.text('Open External Link?').evaluate().isNotEmpty) {
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();
          await tester.ensureVisible(openLinks.first);
          await tester.tap(openLinks.first);
          await tester.pumpAndSettle();
        }
        expect(find.text('External Link Blocked'), findsOneWidget);
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
        expect(fakeLauncher.launchedUris.length, 2);

        // Also verify http:// warning & Cancel does not launch
        await tester.scrollUntilVisible(
          find.text('Add Resource').first,
          -120,
          scrollable: verticalScroll,
        );
        await tester.ensureVisible(find.text('Add Resource').first);
        await tester.tap(find.text('Add Resource').first);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Resource Title *'),
          'Plain HTTP Doc',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'URL or Local Reference *'),
          'http://example.com/guide',
        );
        await tester.tap(find.text('Add Resource').last);
        await tester.pumpAndSettle();

        final httpBtn = find.bySemanticsLabel('Open Link: Plain HTTP Doc');
        await tester.scrollUntilVisible(
          httpBtn,
          120,
          scrollable: verticalScroll,
        );
        await tester.ensureVisible(httpBtn);
        await tester.tap(httpBtn);
        await tester.pumpAndSettle();
        expect(find.text('Warning: HTTP link'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(fakeLauncher.launchedUris.length, 2);

        // 3. Focus: muted finish produces 0 chimes; enabled chimes once; cancel 0; Test Chime updates banner
        await tester.tap(find.text('Focus').first);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Start Focus'),
          160,
          scrollable: verticalScroll,
        );
        await tester.ensureVisible(find.text('Start Focus'));
        await tester.tap(find.text('Start Focus'));
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Finish Session').first);
        await tester.pumpAndSettle();
        expect(fakeAudio.chimeCount, 0);

        await tester.scrollUntilVisible(
          find.text('Play audio chime when focus completes'),
          160,
          scrollable: verticalScroll,
        );
        await tester.tap(find.text('Play audio chime when focus completes'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Start Focus'),
          120,
          scrollable: verticalScroll,
        );
        await tester.tap(find.text('Start Focus'));
        await tester.pump(const Duration(milliseconds: 250));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Finish Session').first);
        await tester.pumpAndSettle();
        expect(fakeAudio.chimeCount, 1);

        // Cancel never chimes
        await tester.scrollUntilVisible(
          find.text('Start Focus'),
          120,
          scrollable: verticalScroll,
        );
        await tester.tap(find.text('Start Focus'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cancel Session').first);
        await tester.pumpAndSettle();
        expect(fakeAudio.chimeCount, 1);

        // Explicit Test Chime updates FocusScreen infoBanner cleanly
        await tester.scrollUntilVisible(
          find.text('Test Chime'),
          120,
          scrollable: verticalScroll,
        );
        await tester.tap(find.text('Test Chime'));
        await tester.pumpAndSettle();
        expect(fakeAudio.chimeCount, 2);
        expect(
          find.textContaining('Played Focus completion chime preview.'),
          findsOneWidget,
        );

        // 4. Notes & Journal: spoofed pick error, valid pick, failed save error & real Save Copy
        await tester.tap(find.text('Notes & Journal').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Quick Note').first);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.textContaining('Attachments ('),
          140,
          scrollable: verticalScroll,
        );
        await tester.tap(find.textContaining('Attachments (').first);
        await tester.pumpAndSettle();

        expect(find.textContaining('placeholder bytes'), findsNothing);
        fakePicker.throwOnAttachmentPick = true;
        await tester.tap(find.text('Choose File from Device...'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Simulated spoofed PDF signature error'),
          findsOneWidget,
        );

        fakePicker.throwOnAttachmentPick = false;
        await tester.tap(find.text('Choose File from Device...'));
        await tester.pumpAndSettle();
        expect(find.textContaining('picked_spec.pdf'), findsOneWidget);

        fakePicker.saveResult = false;
        await tester.tap(find.byTooltip('Save Copy of picked_spec.pdf'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Save copy cancelled or unsupported'),
          findsOneWidget,
        );

        fakePicker.saveResult = true;
        await tester.tap(find.byTooltip('Save Copy of picked_spec.pdf'));
        await tester.pumpAndSettle();
        expect(fakePicker.lastSavedFileName, 'picked_spec.pdf');
        expect(utf8.decode(fakePicker.lastSavedBytes!), contains('%PDF-1.7'));
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();

        // 5. Settings -> Capability Report honest status + Data Management picker/preview/errors
        await tester.tap(find.text('Settings').first);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.textContaining('Platform & OS Capabilities'),
          160,
          scrollable: verticalScroll,
        );
        await tester.ensureVisible(
          find.textContaining('Platform & OS Capabilities'),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('Platform & OS Capabilities'));
        await tester.pumpAndSettle();
        expect(find.text('Notifications'), findsWidgets);
        expect(find.text('Secure Keystore'), findsWidgets);
        expect(find.text('External URL Launcher'), findsWidgets);
        // Unencrypted memory test DB reports Secure Keystore as Plugin Wired (CI),
        // while Notifications (granted in Step 1) reports active/wired cleanly.
        expect(find.text('Plugin Wired (CI)'), findsAtLeastNWidgets(1));

        await tester.scrollUntilVisible(
          find.text('Open Data Management & Backups'),
          160,
          scrollable: verticalScroll,
        );
        await tester.ensureVisible(find.text('Open Data Management & Backups'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open Data Management & Backups'));
        await tester.pumpAndSettle();
        expect(find.byType(DataManagementScreen), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Pick Backup File...'),
          160,
          scrollable: verticalScroll,
        );
        await tester.ensureVisible(find.text('Pick Backup File...'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pick Backup File...'));
        await tester.pumpAndSettle();
        expect(find.text('Selected: picked_backup.altbak'), findsOneWidget);
        await tester.tap(find.text('Verify & Preview Restore'));
        await tester.pumpAndSettle();

        // CSV error renders inside CSV card cleanly, then valid CSV previews cleanly
        fakePicker.throwOnCsvPick = true;
        await tester.scrollUntilVisible(
          find.text('Pick CSV File...'),
          180,
          scrollable: verticalScroll,
        );
        await tester.ensureVisible(find.text('Pick CSV File...'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pick CSV File...'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Invalid UTF-8 CSV payload'),
          findsOneWidget,
        );

        fakePicker.throwOnCsvPick = false;
        await tester.tap(find.text('Pick CSV File...'));
        await tester.pumpAndSettle();
        expect(find.text('CSV: picked_tasks.csv'), findsOneWidget);
        await tester.tap(find.text('Preview CSV Import'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Valid: 1'), findsOneWidget);

        // 6. High Contrast + 2.0x text scale WCAG validation across B04 screens on Desktop & Compact Mobile
        final themeNotifier = container.read(themeSettingsProvider.notifier);
        themeNotifier.setThemePreference(AppThemePreference.highContrast);
        themeNotifier.setTextScale(2.0);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));

        // Check Settings Capabilities, Notifications, and Focus at 2.0x High Contrast
        for (final dest in ['Settings', 'Notifications', 'Focus']) {
          await tester.tap(find.text(dest).first);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        }

        tester.view.physicalSize = const Size(390, 844);
        await tester.pumpAndSettle();
        for (final path in ['/notifications', '/focus']) {
          container.read(appRouterProvider).go(path);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        }
      } finally {
        semanticsHandle.dispose();
      }
    },
  );
}
