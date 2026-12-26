import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/features/dashboard/dashboard_screen.dart';
import 'package:activity_learning_tracker/features/notes/notes_screen.dart';
import 'package:activity_learning_tracker/infrastructure/database/connection/db_connection.dart';
import 'package:activity_learning_tracker/main.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'Complete Notes & Journal journey: Folder/Collection, Quick Note, Debounced Autosave, Version History Restore, Multi-Entry Daily Journal, Search/Trash/Restore, Import Preview, Dashboard Live Data + WCAG',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 960);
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
                  backendName: 'sqlite_phase09_test',
                  isDurable: true,
                  encryptionActive: false,
                );
              }),
            ],
            child: const ActivityLearningTrackerApp(),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Navigate to Notes & Journal
        await tester.tap(find.text('Notes & Journal').first);
        await tester.pumpAndSettle();
        expect(find.byType(NotesScreen), findsOneWidget);
        expect(find.text('Quick Note'), findsAtLeastNWidgets(1));

        // 2. Create Folder & Collection
        await tester.tap(find.text('New Folder'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Folder name'),
          'Architecture',
        );
        await tester.tap(find.text('Save Folder'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Saved folder "Architecture"'),
          findsOneWidget,
        );

        await tester.tap(find.text('New Collection'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Collection / notebook name'),
          'Study Notebook',
        );
        await tester.tap(find.text('Save Collection'));
        await tester.pumpAndSettle();

        // 3. Quick Note + debounced autosave
        await tester.tap(find.text('Quick Note').first);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Note title'),
          'Phase 09 Integration Note',
        );
        await tester.enterText(
          find.widgetWithText(
            TextField,
            'Markdown content (supports [[noteId]] wiki-links & - [ ] checklists)',
          ),
          '# Heading\nFirst study point.\n- [ ] Verify checklists',
        );
        // Trigger debounce flush (800ms+)
        await tester.pump(const Duration(milliseconds: 950));
        await tester.pumpAndSettle();
        expect(find.text('Saved Locally'), findsOneWidget);

        // 4. Save explicit snapshot, edit, then restore earlier revision
        await tester.enterText(
          find.widgetWithText(
            TextField,
            'Markdown content (supports [[noteId]] wiki-links & - [ ] checklists)',
          ),
          '# Heading\nSecond edited body.',
        );
        final saveSnapBtn = find.text('Save Snapshot');
        await Scrollable.ensureVisible(
          tester.element(saveSnapBtn),
          alignment: 0.5,
        );
        await tester.pumpAndSettle();
        await tester.tap(saveSnapBtn);
        await tester.pumpAndSettle();

        final historyBtn = find.textContaining('History (').first;
        await Scrollable.ensureVisible(
          tester.element(historyBtn),
          alignment: 0.5,
        );
        await tester.pumpAndSettle();
        await tester.tap(historyBtn);
        await tester.pumpAndSettle();
        expect(find.textContaining('Version History'), findsOneWidget);

        // Select the earlier snapshot row (last in newest-first list) and restore it
        final oldSnapshotTile = find
            .textContaining('Phase 09 Integration Note')
            .last;
        await tester.ensureVisible(oldSnapshotTile);
        await tester.tap(oldSnapshotTile);
        await tester.pumpAndSettle();

        final restoreBtn = find.textContaining('Restore v').first;
        await tester.ensureVisible(restoreBtn);
        await tester.tap(restoreBtn);
        await tester.pumpAndSettle();
        expect(
          find.textContaining('First study point'),
          findsAtLeastNWidgets(1),
        );
        final listView = find
            .descendant(
              of: find.byType(NotesScreen),
              matching: find.byType(ListView),
            )
            .first;
        final scrollable = find
            .descendant(of: listView, matching: find.byType(Scrollable))
            .first;
        tester.state<ScrollableState>(scrollable).position.jumpTo(0);
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Restored version snapshot'),
          findsOneWidget,
        );

        // 5. Daily Journal: multiple entries on same day + zero streaks
        await tester.tap(find.text('Daily Journal').first);
        await tester.pumpAndSettle();
        expect(
          find.textContaining('no streaks or mandatory prompts'),
          findsOneWidget,
        );

        await tester.tap(find.text('Journal Entry').first);
        await tester.pumpAndSettle();
        final newOnDay = find.textContaining('New Entry on ').first;
        await Scrollable.ensureVisible(
          tester.element(newOnDay),
          alignment: 0.5,
        );
        await tester.pumpAndSettle();
        await tester.tap(newOnDay);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Daily Journal (2)'),
          200,
          scrollable: scrollable,
        );
        await tester.pumpAndSettle();
        expect(find.text('Daily Journal (2)'), findsOneWidget);

        // 6. Notes tab + FTS5 Search + Move to Trash + Restore
        tester.state<ScrollableState>(scrollable).position.jumpTo(0);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Notes').first);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Search notes (FTS5)'),
          'Phase 09 Integration Note',
        );
        await tester.pumpAndSettle();
        expect(find.text('Notes (1)'), findsOneWidget);

        await tester.tap(
          find.byTooltip('Move Phase 09 Integration Note to Trash').first,
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Reset Filters'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Trash').first);
        await tester.pumpAndSettle();
        final trashNote = find.text('Phase 09 Integration Note').first;
        await tester.scrollUntilVisible(trashNote, 200, scrollable: scrollable);
        await tester.pumpAndSettle();
        expect(find.text('Phase 09 Integration Note'), findsAtLeastNWidgets(1));

        final restoreBtn2 = find.text('Restore').first;
        await Scrollable.ensureVisible(
          tester.element(restoreBtn2),
          alignment: 0.5,
        );
        await tester.pumpAndSettle();
        await tester.tap(restoreBtn2);
        await tester.pumpAndSettle();

        // 7. Import Preview & Commit without overwriting existing notes
        tester.state<ScrollableState>(scrollable).position.jumpTo(0);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Export / Import'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Import Preview'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(
            TextField,
            'Paste JSON (alt-notes-export/v1), Markdown, or Plain Text',
          ),
          '# Imported Reference\nClean verified import body.',
        );
        await tester.tap(find.text('Preview & Validate Import'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Detected 1 candidate'), findsOneWidget);
        await tester.tap(find.text('Commit Import'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();

        // 8. WCAG tap-target and semantic label audit on NotesScreen
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        // 9. Verify Home Dashboard Live Data reconciliation
        await tester.tap(find.text('Home').first);
        await tester.pumpAndSettle();
        expect(find.byType(DashboardScreen), findsOneWidget);
        expect(find.textContaining('Journal: 2 entries'), findsOneWidget);
      } finally {
        semanticsHandle.dispose();
      }
    },
  );
}
