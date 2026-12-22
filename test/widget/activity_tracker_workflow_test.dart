import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/infrastructure/database/connection/db_connection.dart';
import 'package:activity_learning_tracker/main.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'Complete Activity journey: Quick Create -> Complete -> Correct -> Dashboard Reconciliation -> Archive/Trash/Purge + WCAG',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final semanticsHandle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseOpenerProvider.overrideWithValue(({
                required String databaseName,
                String? nativeDirectoryPath,
                String? hexKey256,
              }) async {
                return DatabaseConnectionResult(
                  executor: NativeDatabase.memory(),
                  backendName: 'sqlite_phase04_test',
                  isDurable: true,
                  encryptionActive: false,
                );
              }),
            ],
            child: const ActivityLearningTrackerApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Navigate to Activities & Habits
        await tester.tap(find.text('Activities & Habits').first);
        await tester.pumpAndSettle();
        expect(find.text('Active: 0'), findsOneWidget);

        // Quick Create with duration measurement
        await tester.enterText(
          find.widgetWithText(TextField, 'Activity Title *'),
          'Evening Reading',
        );
        // Switch Tracking dropdown to duration
        await tester.tap(find.text('boolean'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('duration').last);
        await tester.pumpAndSettle();

        await tester.enterText(find.widgetWithText(TextField, 'Target'), '30');
        await tester.tap(find.text('Quick Add'));
        await tester.pumpAndSettle();

        expect(find.text('Evening Reading'), findsOneWidget);
        expect(find.text('Active: 1'), findsOneWidget);

        // Complete with measured value (25 min)
        await tester.tap(find.text('Log & Complete'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Value (min)'),
          '25',
        );
        await tester.tap(find.text('Complete & Save'));
        await tester.pumpAndSettle();

        expect(find.text('Today: completed (25.0 min)'), findsOneWidget);
        expect(find.text('Completed Today: 1'), findsOneWidget);
        expect(find.text('duration (min): 25.0'), findsOneWidget);

        // Open Details & History and apply audited correction (25 -> 30)
        await tester.ensureVisible(find.text('Details & History'));
        await tester.tap(find.text('Details & History'));
        await tester.pumpAndSettle();
        final detailScrollable = find.byType(Scrollable).last;
        await tester.scrollUntilVisible(
          find.text('Correct'),
          120,
          scrollable: detailScrollable,
        );
        await tester.ensureVisible(find.text('Correct'));
        await tester.tap(find.text('Correct'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Corrected Value (min, optional)'),
          '30',
        );
        await tester.enterText(
          find.widgetWithText(
            TextField,
            'Correction Reason (required for audit)',
          ),
          'Finished extra 5 minutes',
        );
        await tester.tap(find.text('Apply Correction'));
        await tester.pumpAndSettle();

        final auditFinder = find.textContaining(
          'Reason: Finished extra 5 minutes',
        );
        await tester.scrollUntilVisible(
          auditFinder,
          120,
          scrollable: detailScrollable,
        );
        expect(auditFinder, findsOneWidget);

        // Return to list view and verify updated reconciliation metrics
        if (find.text('Back to Activities').evaluate().isNotEmpty) {
          await tester.scrollUntilVisible(
            find.text('Back to Activities'),
            -120,
            scrollable: detailScrollable,
          );
          await tester.tap(find.text('Back to Activities'));
          await tester.pumpAndSettle();
        }
        expect(find.text('duration (min): 30.0'), findsOneWidget);

        // Verify WCAG guidelines on live populated Activities workspace
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));

        // Navigate back to Home Dashboard and confirm metrics reconcile cleanly
        await tester.tap(find.text('Home').first);
        await tester.pumpAndSettle();
        expect(find.text('Live Data'), findsWidgets);
        expect(find.textContaining('Completed today: 1'), findsWidgets);
        expect(find.textContaining('duration (min): 30.0'), findsOneWidget);
        final dashScrollable = find.byType(Scrollable).last;
        await tester.scrollUntilVisible(
          find.textContaining('Active habits: 1'),
          120,
          scrollable: dashScrollable,
        );
        expect(find.textContaining('Active habits: 1'), findsOneWidget);

        // Return to Activities -> Archive -> Restore -> Trash -> Purge Permanently
        await tester.tap(find.text('Activities & Habits').first);
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Archive').last);
        await tester.tap(find.text('Archive').last);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Archive').first);
        await tester.tap(find.text('Archive').first);
        await tester.pumpAndSettle();
        expect(find.text('Evening Reading'), findsOneWidget);
        await tester.ensureVisible(find.text('Restore'));
        await tester.tap(find.text('Restore'));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Active'));
        await tester.tap(find.text('Active'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Move to Trash'));
        await tester.tap(find.text('Move to Trash'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Trash'));
        await tester.tap(find.text('Trash'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Purge Permanently'));
        await tester.tap(find.text('Purge Permanently'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Purge Forever'));
        await tester.pumpAndSettle();

        expect(find.text('No matching records'), findsOneWidget);
      } finally {
        semanticsHandle.dispose();
      }
    },
  );
}
