import 'dart:io';

import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/features/assistant/ai_automation_screen.dart';
import 'package:activity_learning_tracker/infrastructure/database/connection/platform_database_opener.dart';
import 'package:activity_learning_tracker/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'Phase 13 E2E: Settings -> AI & Automation Studio (disabled by default, AI-independent Automation Rule + Dry Run + Manual Run + Undo, Offline Helper draft Review & Apply, Secret RAM-only, & WCAG)',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final tempDir = Directory.systemTemp.createTempSync('alt_p13_e2e_');
      addTearDown(() async {
        try {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        } catch (_) {}
      });

      late ProviderContainer container;
      final semanticsHandle = tester.ensureSemantics();
      try {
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
            child: Consumer(
              builder: (context, ref, child) {
                container = ProviderScope.containerOf(context);
                return const ActivityLearningTrackerApp();
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Navigate from Settings -> Open AI & Automation Studio.
        await tester.tap(find.text('Settings').first);
        await tester.pumpAndSettle();
        final settingsList = find.byType(Scrollable).last;
        await tester.scrollUntilVisible(
          find.text('Open AI & Automation Studio'),
          200,
          scrollable: settingsList,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open AI & Automation Studio'));
        await tester.pumpAndSettle();
        expect(find.byType(AiAutomationScreen), findsOneWidget);

        // AI must start disabled cleanly.
        expect(
          find.text('AI Disabled — Full App Functional Offline'),
          findsOneWidget,
        );

        // 2. Open Automation Center while AI is STILL disabled -> create rule, Dry Run, Run Now, Undo!
        await tester.tap(find.text('Automation Center (Offline)'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('New Automation Rule'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Rule Name'),
          'E2E Follow-Up Rule',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Action Message / Draft Title'),
          'Automated E2E Follow-Up Task',
        );
        await tester.tap(find.text('Save Rule'));
        await tester.pumpAndSettle();
        expect(find.text('E2E Follow-Up Rule'), findsOneWidget);

        // Dry run preview.
        await tester.tap(find.text('Test Dry-Run'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Dry-run test:'), findsOneWidget);

        // Manual run executes & creates real Task!
        await tester.tap(find.text('Run Now'));
        await tester.pumpAndSettle();
        final db = container.read(storageBootstrapProvider).database!;
        final planning = createDomainFoundationService(db).planning;
        expect(
          (await planning.listTasks()).any(
            (t) => t.title == 'Automated E2E Follow-Up Task',
          ),
          isTrue,
        );

        // Undo moves automated task to Trash cleanly.
        final pageScroll = find.descendant(
          of: find.byType(AiAutomationScreen),
          matching: find.byType(Scrollable),
        );
        await tester.scrollUntilVisible(
          find.text('Undo / Rollback'),
          200,
          scrollable: pageScroll.first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Undo / Rollback'));
        await tester.pumpAndSettle();
        expect((await planning.listTasks()), isEmpty);

        // 3. Configure AI & Privacy Settings -> enable Offline Deterministic Helper, verify security lock!
        await tester.scrollUntilVisible(
          find.text('AI & Privacy Settings'),
          -200,
          scrollable: pageScroll.first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('AI & Privacy Settings'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Enable Optional Intelligent Assistant'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Credentials, keys & security settings (Never shared)'),
          200,
          scrollable: pageScroll.first,
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Permanently excluded (Hard Security Boundary)'),
          findsOneWidget,
        );

        // 4. Switch to Intelligent Assistant -> draft a Task and Review & Apply!
        await tester.scrollUntilVisible(
          find.text('Intelligent Assistant'),
          -200,
          scrollable: pageScroll.first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Intelligent Assistant'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Ask Assistant or Draft Entry'),
          'task: Finish Phase 13 verification tomorrow 30m',
        );
        await tester.scrollUntilVisible(
          find.text('Send Request'),
          200,
          scrollable: pageScroll.first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Send Request'));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Review & Apply Draft'),
          200,
          scrollable: pageScroll.first,
        );
        await tester.pumpAndSettle();
        expect(find.text('Review & Apply Draft'), findsOneWidget);
        // Must NOT mutate DB before clicking Review & Apply Draft!
        expect((await planning.listTasks()), isEmpty);

        await tester.tap(find.text('Review & Apply Draft'));
        await tester.pumpAndSettle();
        expect(find.text('Applied to Tracker'), findsOneWidget);
        expect(
          (await planning.listTasks()).any(
            (t) => t.title.contains('Finish Phase 13 verification'),
          ),
          isTrue,
        );

        // 5. Accessibility & WCAG guideline audit across AI & Automation Studio.
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      } finally {
        semanticsHandle.dispose();
      }
    },
  );
}
