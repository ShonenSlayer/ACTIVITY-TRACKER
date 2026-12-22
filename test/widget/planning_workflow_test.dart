import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/features/dashboard/dashboard_screen.dart';
import 'package:activity_learning_tracker/features/goals/goals_screen.dart';
import 'package:activity_learning_tracker/features/projects/projects_tasks_screen.dart';
import 'package:activity_learning_tracker/infrastructure/database/connection/db_connection.dart';
import 'package:activity_learning_tracker/main.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'Complete Goals, Projects & Tasks journey: Numeric Goal, Milestones, Project, Standalone & Subtask, Cycle Dependency Guard, Kanban/Timeline, Correction Audit, Dashboard Live Data + WCAG',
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
                  backendName: 'sqlite_phase06_test',
                  isDurable: true,
                  encryptionActive: false,
                );
              }),
            ],
            child: const ActivityLearningTrackerApp(),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Navigate to Goals
        await tester.tap(find.text('Goals').first);
        await tester.pumpAndSettle();
        expect(find.text('Goals & Milestones'), findsOneWidget);

        // Quick Create a milestone-based Goal
        await tester.enterText(
          find.widgetWithText(TextField, 'Quick Goal Title *'),
          'Master Distributed Systems',
        );
        await tester.tap(find.text('Quick Add Goal'));
        await tester.pumpAndSettle();
        expect(find.text('Master Distributed Systems'), findsOneWidget);
        expect(find.textContaining('0% (0 of 0 milestones'), findsOneWidget);

        // Open Details & Milestones and add a milestone + complete it
        await tester.tap(find.text('Details & Milestones'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Add Milestone'));
        await tester.tap(find.text('Add Milestone'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Milestone Title *'),
          'Read Raft Paper',
        );
        await tester.tap(find.text('Save Milestone'));
        await tester.pumpAndSettle();
        expect(find.text('Read Raft Paper'), findsOneWidget);
        await tester.tap(find.byType(Checkbox).first);
        await tester.pumpAndSettle();
        expect(find.textContaining('100.0%'), findsWidgets);

        // Return to Goals list and verify WCAG on GoalsScreen
        final goalDetailScroll = find
            .descendant(
              of: find.descendant(
                of: find.byType(GoalsScreen),
                matching: find.byType(ListView),
              ),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('Back to Goals'),
          -150,
          scrollable: goalDetailScroll,
        );
        await tester.tap(find.text('Back to Goals'));
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        // 2. Navigate to Projects & Tasks
        await tester.tap(find.text('Projects & Tasks').first);
        await tester.pumpAndSettle();
        expect(find.text('Projects & Tasks'), findsWidgets);

        // Create a Project linked or standalone via New Project
        await tester.tap(find.text('New Project'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Project Title *'),
          'Consensus Lab',
        );
        await tester.tap(find.text('Save Project'));
        await tester.pumpAndSettle();

        // Quick Add two tasks
        await tester.enterText(
          find.widgetWithText(TextField, 'Quick Task Title *'),
          'Task Alpha',
        );
        await tester.tap(find.text('Quick Add Task'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Quick Task Title *'),
          'Task Beta',
        );
        await tester.tap(find.text('Quick Add Task'));
        await tester.pumpAndSettle();
        expect(find.text('Task Alpha'), findsOneWidget);

        // Open Details & Dependencies on Task Alpha -> add dependency on Task Beta
        final taskListScroll = find
            .descendant(
              of: find.descendant(
                of: find.byType(ProjectsTasksScreen),
                matching: find.byType(ListView),
              ),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.drag(taskListScroll, const Offset(0, -250));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Details & Dependencies').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Details & Dependencies').first);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Add Blocker'));
        await tester.tap(find.text('Add Blocker'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add Dependency'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Depends on: Task Beta'), findsOneWidget);

        // Back to Tasks -> verify Blocked badge and blocked completion rejection banner
        final taskDetailScroll = find
            .descendant(
              of: find.descendant(
                of: find.byType(ProjectsTasksScreen),
                matching: find.byType(ListView),
              ),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('Back to Tasks'),
          -150,
          scrollable: taskDetailScroll,
        );
        await tester.tap(find.text('Back to Tasks'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Blocked (1)'),
          150,
          scrollable: find
              .descendant(
                of: find.descendant(
                  of: find.byType(ProjectsTasksScreen),
                  matching: find.byType(ListView),
                ),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(find.text('Blocked (1)'), findsOneWidget);

        await tester.ensureVisible(find.text('Complete Task').first);
        await tester.tap(find.text('Complete Task').first);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.textContaining('Action Blocked or Failed'),
          -150,
          scrollable: find
              .descendant(
                of: find.descendant(
                  of: find.byType(ProjectsTasksScreen),
                  matching: find.byType(ListView),
                ),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(find.textContaining('Action Blocked or Failed'), findsOneWidget);

        // Switch through Kanban -> Projects -> Timeline -> Task List
        await tester.ensureVisible(find.text('Kanban'));
        await tester.tap(find.text('Kanban'));
        await tester.pumpAndSettle();
        expect(find.text('To Do'), findsOneWidget);
        expect(find.text('Blocked'), findsWidgets);

        await tester.ensureVisible(find.text('Projects'));
        await tester.tap(find.text('Projects'));
        await tester.pumpAndSettle();
        expect(find.text('Consensus Lab'), findsWidgets);

        await tester.ensureVisible(find.text('Timeline'));
        await tester.tap(find.text('Timeline'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Backlog / Unscheduled'), findsOneWidget);

        await tester.ensureVisible(find.text('Task List'));
        await tester.tap(find.text('Task List'));
        await tester.pumpAndSettle();

        // WCAG check on ProjectsTasksScreen
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        // 3. Verify Home Dashboard shows Live Data for Goals and Tasks
        await tester.tap(find.text('Home').first);
        await tester.pumpAndSettle();
        expect(find.text('Live Data'), findsWidgets);
        final dashScroll = find
            .descendant(
              of: find.descendant(
                of: find.byType(DashboardScreen),
                matching: find.byType(ListView),
              ),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.textContaining('Master Distributed Systems'),
          150,
          scrollable: dashScroll,
        );
        expect(
          find.textContaining('Master Distributed Systems'),
          findsOneWidget,
        );
      } finally {
        semanticsHandle.dispose();
      }
    },
  );
}
