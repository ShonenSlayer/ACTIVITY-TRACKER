@TestOn('vm')
library;

import 'dart:io';

import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/calendar_reminder.dart';
import 'package:activity_learning_tracker/domain/entities/project_task.dart';
import 'package:activity_learning_tracker/features/analytics/analytics_screen.dart';
import 'package:activity_learning_tracker/features/calendar/calendar_screen.dart';
import 'package:activity_learning_tracker/features/dashboard/dashboard_screen.dart';
import 'package:activity_learning_tracker/features/projects/projects_tasks_screen.dart';
import 'package:activity_learning_tracker/features/search/global_search_screen.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/database/connection/platform_database_opener.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_calendar_reminder_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_goal_project_repository.dart';
import 'package:activity_learning_tracker/main.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets(
    'B08 Dashboard multi-sizing, Kanban DnD, Calendar DnD, Search Cancel & Analytics Preset/PDF UI pass WCAG',
    (WidgetTester tester) async {
      final tempDir = Directory.systemTemp.createTempSync('alt_b08_ui_');
      addTearDown(() async {
        try {
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        } catch (_) {}
      });

      final nowUtc = DateTime.now().toUtc();
      final db = db_schema.AppDatabase(
        NativeDatabase(File('${tempDir.path}/b08_test.sqlite')),
      );
      const ids = UuidV4Generator();
      final planRepo = DriftGoalProjectRepository(db, ids);
      final calRepo = DriftCalendarReminderRepository(db);

      await planRepo.saveTask(
        TaskItem(
          id: 't_b08_drag',
          title: 'Draggable Kanban Task',
          status: TaskStatus.todo,
          priority: TaskPriority.high,
          lifecycle: LifecycleMetadata.created(nowUtc),
        ),
      );
      final baseDate = LocalDate(nowUtc.year, nowUtc.month, 10);
      await calRepo.saveCalendarEvent(
        CalendarEventEntry(
          id: 'ev_b08_drag',
          title: 'Draggable Event',
          startDate: baseDate,
          endDate: baseDate,
          isAllDay: true,
          ianaTimezone: 'UTC',
          lifecycle: LifecycleMetadata.created(nowUtc),
        ),
      );
      await db.close();

      final semanticsHandle = tester.ensureSemantics();
      try {
        tester.view.physicalSize = const Size(1280, 1440);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseOpenerProvider.overrideWithValue(({
                required String databaseName,
                String? nativeDirectoryPath,
                String? hexKey256,
              }) {
                return openPlatformDatabase(
                  databaseName: 'b08_test',
                  nativeDirectoryPath: tempDir.path,
                  hexKey256: hexKey256,
                );
              }),
            ],
            child: const ActivityLearningTrackerApp(),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Dashboard multi-size presets + open dialog WCAG check
        expect(find.byType(DashboardScreen), findsOneWidget);
        await tester.tap(find.text('Configure Widgets'));
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await tester.tap(find.text('Compact').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();

        // 2. Projects Kanban pointer drag-and-drop
        await tester.tap(find.text('Projects & Tasks').first);
        await tester.pumpAndSettle();
        expect(find.byType(ProjectsTasksScreen), findsOneWidget);
        await tester.tap(find.text('Kanban'));
        await tester.pumpAndSettle();
        expect(find.text('Draggable Kanban Task'), findsOneWidget);

        await tester.drag(
          find.text('Draggable Kanban Task'),
          const Offset(270, 0),
        );
        await tester.pumpAndSettle();
        expect(find.text('Draggable Kanban Task'), findsOneWidget);

        // 3. Calendar month view pointer drag-and-drop onto day 12
        await tester.tap(find.text('Calendar').first);
        await tester.pumpAndSettle();
        expect(find.byType(CalendarScreen), findsOneWidget);
        await tester.tap(find.text('Month').first);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('10').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('10').first);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Draggable Event'));
        await tester.pumpAndSettle();
        expect(find.text('Draggable Event'), findsOneWidget);

        await tester.drag(
          find.text('Draggable Event'),
          tester.getCenter(find.text('12').first) -
              tester.getCenter(find.text('Draggable Event')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('12').first);
        await tester.pumpAndSettle();
        expect(find.text('Draggable Event'), findsOneWidget);

        // 4. Global Search cancel action
        await tester.tap(find.text('Search').first);
        await tester.pumpAndSettle();
        expect(find.byType(GlobalSearchScreen), findsOneWidget);
        await tester.enterText(
          find.widgetWithText(TextField, 'Search across all modules (Ctrl+K)'),
          'Draggable',
        );
        await tester.pumpAndSettle();
        expect(find.text('Cancel Search'), findsOneWidget);
        await tester.tap(find.text('Cancel Search'));
        await tester.pumpAndSettle();

        // 5. Analytics Saved Preset + PDF/XLSX export
        await tester.tap(find.text('Analytics & Reports').first);
        await tester.pumpAndSettle();
        expect(find.byType(AnalyticsScreen), findsOneWidget);
        await tester.tap(find.text('Export Report'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('PDF'));
        await tester.pumpAndSettle();
        expect(find.textContaining('PDF 1.4 Report Ready'), findsOneWidget);
        await tester.tap(find.text('XLSX'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('OOXML XLSX Workbook Ready'),
          findsOneWidget,
        );
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();

        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      } finally {
        semanticsHandle.dispose();
      }
    },
  );
}
