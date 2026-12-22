import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/features/dashboard/dashboard_screen.dart';
import 'package:activity_learning_tracker/features/learning/learning_screen.dart';
import 'package:activity_learning_tracker/infrastructure/database/connection/db_connection.dart';
import 'package:activity_learning_tracker/main.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'Complete Learning Center journey: Spaces, Paths & Standalone Items, Start/Pause/Resume/Complete Sessions, Assessments, Resources, Dashboard Live Data, Lifecycle + WCAG',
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
                  backendName: 'sqlite_phase05_test',
                  isDurable: true,
                  encryptionActive: false,
                );
              }),
            ],
            child: const ActivityLearningTrackerApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Navigate to Learning Center
        await tester.tap(find.text('Learning').first);
        await tester.pumpAndSettle();
        expect(find.text('Learning Center'), findsOneWidget);
        expect(find.text('No learning items match this view'), findsOneWidget);

        // 1. Create a Learning Space
        await tester.tap(find.text('New Space'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Space Title *'),
          'Computer Science',
        );
        await tester.tap(find.text('Create Space'));
        await tester.pumpAndSettle();
        expect(find.text('Computer Science'), findsWidgets);

        // 2. Quick Add a Standalone Lesson without forcing a rigid hierarchy
        await tester.enterText(
          find.widgetWithText(TextField, 'Learning Title *'),
          'Graph Traversal Basics',
        );
        await tester.tap(find.text('Quick Add'));
        await tester.pumpAndSettle();
        expect(find.text('Graph Traversal Basics'), findsWidgets);
        expect(find.text('No Mastery Proof Yet'), findsOneWidget);

        // 3. Advanced Create a Learning Path via New Learning Item dialog
        await tester.tap(find.text('New Learning Item'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Title *'),
          'Algorithms Mastery Track',
        );
        await tester.tap(find.text('Save Item'));
        await tester.pumpAndSettle();
        final mainListScrollable = find
            .descendant(
              of: find.descendant(
                of: find.byType(LearningScreen),
                matching: find.byType(ListView),
              ),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('Algorithms Mastery Track'),
          150,
          scrollable: mainListScrollable,
        );
        expect(find.text('Algorithms Mastery Track'), findsWidgets);

        // Scroll back up to Graph Traversal Basics
        await tester.scrollUntilVisible(
          find.text('Graph Traversal Basics'),
          -150,
          scrollable: mainListScrollable,
        );

        // 4. Start -> Pause -> Resume -> Complete Study Session on Graph Traversal Basics
        await tester.ensureVisible(find.text('Start Study').first);
        await tester.tap(find.text('Start Study').first);
        await tester.pumpAndSettle();
        expect(find.text('Pause Session'), findsOneWidget);

        await tester.tap(find.text('Pause Session'));
        await tester.pumpAndSettle();
        expect(find.text('Resume Session'), findsOneWidget);

        await tester.tap(find.text('Resume Session'));
        await tester.pumpAndSettle();
        expect(find.text('Complete Session'), findsOneWidget);

        await tester.tap(find.text('Complete Session'));
        await tester.pumpAndSettle();
        expect(find.text('Start Study'), findsWidgets);

        // Study time alone must NEVER mark mastery automatically
        expect(find.text('Mastery Verified (1)'), findsNothing);
        expect(find.text('No Mastery Proof Yet'), findsWidgets);

        // 5. Open Details & Structure and record a passed Assessment + manual session + resource
        await tester.tap(find.text('Details & Structure').first);
        await tester.pumpAndSettle();

        // Save personal explanation notes
        await tester.ensureVisible(
          find.widgetWithText(TextField, 'Personal Explanations & Summary'),
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Personal Explanations & Summary'),
          'BFS discovers shortest unweighted paths cleanly.',
        );
        await tester.tap(find.text('Save Explanation'));
        await tester.pumpAndSettle();

        // Record passed assessment -> increments mastery evidence
        await tester.ensureVisible(find.text('Record Assessment'));
        await tester.tap(find.text('Record Assessment'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Assessment / Check Title *'),
          'BFS & DFS Quiz',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Score % (0..100, optional)'),
          '95',
        );
        await tester.tap(find.text('Save Assessment'));
        await tester.pumpAndSettle();
        expect(find.textContaining('PASSED (Mastery +1)'), findsOneWidget);

        // Add Resource: reject invalid javascript: URL keeping input, then save valid https URL
        await tester.ensureVisible(find.text('Add Resource'));
        await tester.tap(find.text('Add Resource'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Resource Title *'),
          'CLRS Notes',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'URL or Local Reference *'),
          'javascript:alert(1)',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Add Resource'));
        await tester.pumpAndSettle();
        expect(find.textContaining('http:// or https://'), findsOneWidget);
        // Preserved input check: title still in controller
        expect(find.text('CLRS Notes'), findsOneWidget);

        await tester.enterText(
          find.widgetWithText(TextField, 'URL or Local Reference *'),
          'https://dart.dev/guides',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Add Resource'));
        await tester.pumpAndSettle();
        expect(find.textContaining('https://dart.dev/guides'), findsOneWidget);

        // Log Manual Revision Session (25m)
        await tester.ensureVisible(find.text('Log Manual Session'));
        await tester.tap(find.text('Log Manual Session'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Duration (minutes) *'),
          '25',
        );
        await tester.tap(find.text('Revision / Review Session'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Log Session'));
        await tester.pumpAndSettle();

        // Return to list view and verify card shows Mastery Verified (1) + Revision: 25m
        final detailScrollable = find
            .descendant(
              of: find.descendant(
                of: find.byType(LearningScreen),
                matching: find.byType(ListView),
              ),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('Back to Learning'),
          -150,
          scrollable: detailScrollable,
        );
        await tester.tap(find.text('Back to Learning'));
        await tester.pumpAndSettle();
        expect(find.text('Revision: 25m'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Mastery Verified (1)'),
          150,
          scrollable: find
              .descendant(
                of: find.descendant(
                  of: find.byType(LearningScreen),
                  matching: find.byType(ListView),
                ),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(find.text('Mastery Verified (1)'), findsOneWidget);

        // 6. WCAG accessibility audit on Learning Screen with active domain data
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));

        // 7. Navigate back to Home Dashboard and confirm Live Data from Learning Center
        await tester.tap(find.text('Home').first);
        await tester.pumpAndSettle();
        expect(find.text('Live Data'), findsWidgets);
        expect(find.textContaining('Learning: 2'), findsOneWidget);
        final dashScrollable = find
            .descendant(
              of: find.descendant(
                of: find.byType(DashboardScreen),
                matching: find.byType(ListView),
              ),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.textContaining('Mastery verified: 1 item(s)'),
          150,
          scrollable: dashScrollable,
        );
        expect(
          find.textContaining('Mastery verified: 1 item(s)'),
          findsOneWidget,
        );

        // 8. Return to Learning Center -> Trash & Restore an item cleanly
        await tester.tap(find.text('Learning').first);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Move to Trash').first);
        await tester.tap(find.text('Move to Trash').first);
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Trash'));
        await tester.tap(find.text('Trash'));
        await tester.pumpAndSettle();
        expect(find.text('Restore'), findsOneWidget);
        await tester.tap(find.text('Restore'));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('All'));
        await tester.tap(find.text('All'));
        await tester.pumpAndSettle();
        expect(find.text('Graph Traversal Basics'), findsWidgets);
        await tester.scrollUntilVisible(
          find.text('Algorithms Mastery Track'),
          150,
          scrollable: find
              .descendant(
                of: find.descendant(
                  of: find.byType(LearningScreen),
                  matching: find.byType(ListView),
                ),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(find.text('Algorithms Mastery Track'), findsWidgets);
      } finally {
        semanticsHandle.dispose();
      }
    },
  );
}
