import 'dart:io';

import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/features/data_management/data_management_controller.dart';
import 'package:activity_learning_tracker/features/data_management/data_management_screen.dart';
import 'package:activity_learning_tracker/infrastructure/backup/backup_file_native.dart';
import 'package:activity_learning_tracker/infrastructure/database/connection/platform_database_opener.dart';
import 'package:activity_learning_tracker/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

void main() {
  testWidgets(
    'Phase 11 E2E: Settings/Banner -> DataManagementScreen encrypted backup, preview, safety restore, CSV import, diagnostics & WCAG',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final tempDir = Directory.systemTemp.createTempSync('alt_p11_e2e_');
      addTearDown(() async {
        try {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        } catch (_) {}
      });

      final adapter = NativeBackupFileAdapter(
        baseDirectoryPath: p.join(tempDir.path, 'backups'),
      );

      final verticalListFinder = find
          .byWidgetPredicate(
            (w) =>
                w is Scrollable &&
                w.axisDirection == AxisDirection.down &&
                w.restorationId != 'editable',
          )
          .last;

      Future<void> waitForIdle() async {
        await tester.pump();
        for (var i = 0; i < 80; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump();
          if (find.byType(LinearProgressIndicator).evaluate().isEmpty) {
            break;
          }
        }
        await tester.pumpAndSettle();
      }

      Future<void> scrollAndTap(Finder finder, {double delta = 180}) async {
        if (finder.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            finder,
            delta,
            scrollable: verticalListFinder,
          );
        }
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await waitForIdle();
      }

      Future<void> scrollTo(Finder finder, {double delta = 180}) async {
        if (finder.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            finder,
            delta,
            scrollable: verticalListFinder,
          );
        }
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
      }

      final semanticsHandle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              backupFileAdapterOverrideProvider.overrideWithValue(adapter),
              databaseOpenerProvider.overrideWithValue(({
                required String databaseName,
                String? nativeDirectoryPath,
                String? hexKey256,
              }) {
                return openPlatformDatabase(
                  databaseName: databaseName,
                  nativeDirectoryPath: tempDir.path,
                  hexKey256: hexKey256,
                );
              }),
            ],
            child: const ActivityLearningTrackerApp(),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Navigate to Settings and verify Data Management card launches /settings/data
        await tester.tap(find.text('Settings').first);
        await tester.pumpAndSettle();
        await scrollAndTap(find.text('Open Data Management & Backups'));
        expect(find.byType(DataManagementScreen), findsOneWidget);

        // 2. Import a CSV task row via UI preview + commit
        final csvFieldFinder = find.widgetWithText(
          TextField,
          'Paste CSV Content (requires "title" column)',
        );
        await scrollTo(csvFieldFinder);
        await tester.enterText(
          csvFieldFinder,
          'title,priority,scheduled_date\nUI Backup Task,high,2026-12-23\n',
        );
        await scrollAndTap(find.text('Preview CSV Import'));
        expect(find.textContaining('Valid: 1'), findsOneWidget);
        await scrollAndTap(find.text('Commit Valid CSV Rows'));
        await scrollTo(
          find.textContaining('Imported 1 task record'),
          delta: -250,
        );
        expect(find.textContaining('Imported 1 task record'), findsOneWidget);

        // 3. Scroll back up, enable encryption, and create encrypted full backup
        await scrollAndTap(
          find.text('Encrypt backup with password (AES-256-GCM)'),
          delta: -220,
        );
        final pwField = find.widgetWithText(
          TextField,
          'Backup Encryption Password (min 8 chars)',
        );
        await scrollTo(pwField);
        await tester.enterText(pwField, 'WidgetPass!2026');
        await tester.enterText(
          find.widgetWithText(TextField, 'Confirm Encryption Password'),
          'WidgetPass!2026',
        );
        await scrollAndTap(find.text('Create Verified Backup'));
        expect(find.textContaining('.altbak.enc'), findsWidgets);

        // 4. Verify & Preview Restore with wrong password -> error, then right password -> pass
        final decPwField = find.widgetWithText(
          TextField,
          'Decryption Password (required for .altbak.enc)',
        );
        await scrollTo(decPwField);
        await tester.enterText(decPwField, 'WrongWidgetPass!');
        await scrollAndTap(find.text('Verify & Preview Restore'));
        await scrollTo(find.text('Verification Failed'));
        expect(find.text('Verification Failed'), findsOneWidget);

        await scrollTo(decPwField, delta: -120);
        await tester.enterText(decPwField, 'WidgetPass!2026');
        await scrollAndTap(find.text('Verify & Preview Restore'));
        await scrollTo(find.text('Verification Passed'));
        expect(find.text('Verification Passed'), findsOneWidget);

        // 5. Execute Restore with safety snapshot confirmation dialog
        await scrollAndTap(
          find.text('Execute Restore (Creates Safety Snapshot First)'),
        );
        await tester.tap(find.text('Create Safety Snapshot & Restore'));
        await waitForIdle();
        await scrollTo(find.textContaining('Restore completed'), delta: -300);
        expect(find.textContaining('Restore completed'), findsOneWidget);

        // 6. Run DB integrity & FK diagnostics
        await scrollAndTap(find.text('Run Integrity & FK Check'));
        await scrollTo(find.textContaining('Integrity: OK | FK Violations: 0'));
        expect(
          find.textContaining('Integrity: OK | FK Violations: 0'),
          findsOneWidget,
        );

        // 7. Also verify Non-Durable Banner "Export Recovery" button navigates to /settings/data
        await scrollAndTap(find.text('Back to Settings'), delta: -300);
        await scrollAndTap(
          find.text('Simulate Non-Durable Storage Warning'),
          delta: -250,
        );
        expect(find.text('Export Recovery'), findsOneWidget);
        await tester.tap(find.text('Export Recovery'));
        await tester.pumpAndSettle();
        expect(find.byType(DataManagementScreen), findsOneWidget);

        // 8. Verify WCAG tap target & labeled tap target guidelines cleanly
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      } finally {
        semanticsHandle.dispose();
      }
    },
  );
}
