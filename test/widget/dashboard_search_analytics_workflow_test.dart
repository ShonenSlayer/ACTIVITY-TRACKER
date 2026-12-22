import 'dart:io';

import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/features/analytics/analytics_screen.dart';
import 'package:activity_learning_tracker/features/dashboard/dashboard_screen.dart';
import 'package:activity_learning_tracker/features/search/global_search_screen.dart';
import 'package:activity_learning_tracker/infrastructure/database/connection/platform_database_opener.dart';
import 'package:activity_learning_tracker/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'Phase 10 E2E: Persisted Dashboard customization across restart, Quick Actions, Global Search + Trash isolation, Analytics Table toggles & Export + WCAG',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final tempDir = Directory.systemTemp.createTempSync('alt_p10_e2e_');
      addTearDown(() async {
        try {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        } catch (_) {}
      });

      Future<void> pumpAppWithDiskDb() async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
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
      }

      final semanticsHandle = tester.ensureSemantics();
      try {
        await pumpAppWithDiskDb();
        expect(find.byType(DashboardScreen), findsOneWidget);

        // 1. Customize Dashboard widgets (hide Habits) & verify persistence across restart
        await tester.tap(find.text('Configure Widgets'));
        await tester.pumpAndSettle();
        final dialogList = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(Scrollable),
        );
        await tester.scrollUntilVisible(
          find.bySemanticsLabel('Show Habits widget'),
          120,
          scrollable: dialogList.first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('Show Habits widget'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        expect(find.text('Habits'), findsNothing);

        // Restart app against SAME disk SQLite database
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await pumpAppWithDiskDb();
        expect(find.text('Habits'), findsNothing);

        // Restore defaults cleanly
        await tester.tap(find.text('Configure Widgets'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Restore Defaults'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        expect(find.text('Habits'), findsAtLeastNWidgets(1));

        // 2. Create real Note & Activity so Dashboard, Search & Analytics have live data
        await tester.tap(find.text('Notes & Journal').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Quick Note').first);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Note title'),
          'Phase 10 Searchable Insight',
        );
        await tester.pump(const Duration(milliseconds: 950));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Journal Entry').first);
        await tester.pumpAndSettle();

        // 3. Global Search via Quick Actions / Sidebar -> search, verify hit, Trash isolation
        await tester.tap(find.text('Search').first);
        await tester.pumpAndSettle();
        expect(find.byType(GlobalSearchScreen), findsOneWidget);

        await tester.enterText(
          find.widgetWithText(TextField, 'Search across all modules (Ctrl+K)'),
          'Searchable Insight',
        );
        await tester.tap(find.text('Search').last);
        await tester.pumpAndSettle();
        expect(find.textContaining('Notes (1)'), findsAtLeastNWidgets(1));
        expect(
          find.textContaining('Searchable Insight'),
          findsAtLeastNWidgets(1),
        );

        // Verify Trash banner toggles cleanly
        await tester.tap(find.text('Include Trash'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Trash Included'), findsOneWidget);
        await tester.tap(find.text('Include Trash'));
        await tester.pumpAndSettle();

        // WCAG check on GlobalSearchScreen
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        // 4. Analytics & Reports: presets, comparison, Chart <-> Table view, Metric Definitions & Export
        await tester.tap(find.text('Analytics & Reports').first);
        await tester.pumpAndSettle();
        expect(find.byType(AnalyticsScreen), findsOneWidget);

        await tester.tap(find.text('Today'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Compare Previous Period'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Period Comparison'), findsOneWidget);

        final analyticsScroll = find
            .descendant(
              of: find.descendant(
                of: find.byType(AnalyticsScreen),
                matching: find.byType(ListView),
              ),
              matching: find.byType(Scrollable),
            )
            .first;

        // Switch Chart -> Table View cleanly
        final tableToggle = find.text('Table View').first;
        await tester.scrollUntilVisible(
          tableToggle,
          150,
          scrollable: analyticsScroll,
        );
        await tester.pumpAndSettle();
        await Scrollable.ensureVisible(
          tester.element(tableToggle),
          alignment: 0.5,
        );
        await tester.pumpAndSettle();
        await tester.tap(tableToggle);
        await tester.pumpAndSettle();
        expect(find.byType(DataTable), findsAtLeastNWidgets(1));

        // Open Metric Definitions & Export Report dialog
        final defsBtn = find.text('Show Definitions');
        await tester.scrollUntilVisible(
          defsBtn,
          200,
          scrollable: analyticsScroll,
        );
        await tester.pumpAndSettle();
        await Scrollable.ensureVisible(tester.element(defsBtn), alignment: 0.5);
        await tester.pumpAndSettle();
        await tester.tap(defsBtn);
        await tester.pumpAndSettle();
        expect(find.textContaining('Activity Completion Rate'), findsOneWidget);

        tester.state<ScrollableState>(analyticsScroll).position.jumpTo(0);
        await tester.pumpAndSettle();
        final exportBtn = find.text('Export Report');
        await tester.tap(exportBtn);
        await tester.pumpAndSettle();
        expect(find.text('Export Analytics Report'), findsOneWidget);
        expect(
          find.textContaining(
            'private note and journal body text are never exported',
          ),
          findsOneWidget,
        );
        await tester.tap(find.text('JSON (.json)'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('"schema": "alt-analytics-report/v1"'),
          findsOneWidget,
        );
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();

        // WCAG check on AnalyticsScreen
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        semanticsHandle.dispose();
      }
    },
  );
}
