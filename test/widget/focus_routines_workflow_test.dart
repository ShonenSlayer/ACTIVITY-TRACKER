import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/features/dashboard/dashboard_screen.dart';
import 'package:activity_learning_tracker/features/focus/focus_screen.dart';
import 'package:activity_learning_tracker/infrastructure/database/connection/db_connection.dart';
import 'package:activity_learning_tracker/main.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'Complete Focus & Routines journey: Focus Start/Pause/Break/Resume/Distraction-Free/Finish, Manual Correction, Presets, Routine Creation/Run/Step Skip/Complete, Dashboard Live Data + WCAG',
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
                  backendName: 'sqlite_phase08_test',
                  isDurable: true,
                  encryptionActive: false,
                );
              }),
            ],
            child: const ActivityLearningTrackerApp(),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Navigate to Focus
        await tester.tap(find.text('Focus').first);
        await tester.pumpAndSettle();
        expect(find.text('Focus & Routines'), findsOneWidget);
        expect(find.text('Start Focus Session'), findsOneWidget);

        // 2. Start Focus Session, Pause, Take Break, Resume, Toggle Distraction-Free, Finish
        await tester.enterText(
          find.widgetWithText(TextField, 'Session Label *'),
          'Phase 08 Test Sprint',
        );
        await tester.ensureVisible(find.text('Start Focus'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Start Focus'));
        await tester.pump(const Duration(milliseconds: 200));

        await tester.ensureVisible(find.text('Distraction-Free View'));
        await tester.pump();
        await tester.tap(find.text('Distraction-Free View'));
        await tester.pump();
        expect(find.text('Distraction-Minimized Focus'), findsOneWidget);

        await tester.tap(find.text('Exit Focus View'));
        await tester.pump();
        expect(find.text('Phase 08 Test Sprint'), findsWidgets);

        await tester.ensureVisible(find.text('Take Break'));
        await tester.pump();
        await tester.tap(find.text('Take Break'));
        await tester.pumpAndSettle();
        expect(find.text('On Break'), findsOneWidget);

        await tester.tap(find.text('Resume Focus'));
        await tester.pump(const Duration(milliseconds: 100));

        await tester.tap(find.text('Finish Session'));
        await tester.pumpAndSettle();
        expect(find.text('Start Focus Session'), findsOneWidget);

        // 3. Insights & History -> Manual Correction + Archive/Restore
        await tester.tap(find.text('Insights & History'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Recorded Fact Basis'), findsOneWidget);
        await tester.ensureVisible(find.text('Correct Duration').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Correct Duration').first);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(
            TextField,
            'Corrected Active Duration (minutes) *',
          ),
          '35',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Correction Reason *'),
          'Recovered unlogged ramp',
        );
        await tester.tap(find.text('Apply Correction'));
        await tester.pumpAndSettle();
        expect(find.textContaining('35m verified'), findsWidgets);
        expect(find.textContaining('Recovered unlogged ramp'), findsOneWidget);

        // 4. Presets tab -> create custom preset
        await tester.ensureVisible(find.text('Presets'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Presets'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Create Focus Preset'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Preset Name *'),
          'Calm 40 / 8',
        );
        await tester.tap(find.text('Save Preset'));
        await tester.pumpAndSettle();
        expect(find.text('Calm 40 / 8'), findsOneWidget);

        // 5. Routines tab -> Create Routine (2 steps, 1 optional), Run, Complete Step 1, Skip Step 2, Complete Run
        await tester.ensureVisible(find.text('Routines'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Routines'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Create Routine').first);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Routine Title *'),
          'Evening Study Shutdown',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Step Title *'),
          'Log daily notes',
        );
        await tester.ensureVisible(find.text('Add Step').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add Step').last);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Step Title *'),
          'Optional stretch',
        );
        await tester.ensureVisible(find.text('Optional step (skippable)'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Optional step (skippable)'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Add Step').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add Step').last);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Save Routine'));
        await tester.pumpAndSettle();
        expect(find.text('Evening Study Shutdown'), findsOneWidget);

        await tester.tap(find.text('Run Routine').first);
        await tester.pump(const Duration(milliseconds: 150));
        expect(
          find.text('Active Routine Run: Evening Study Shutdown'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Independent Completion Policy'),
          findsOneWidget,
        );

        await tester.ensureVisible(find.text('Complete Step').first);
        await tester.tap(find.text('Complete Step').first);
        await tester.pump(const Duration(milliseconds: 100));

        await tester.ensureVisible(find.text('Skip Step').first);
        await tester.tap(find.text('Skip Step').first);
        await tester.pump(const Duration(milliseconds: 100));

        await tester.ensureVisible(find.text('Complete Run'));
        await tester.tap(find.text('Complete Run'));
        await tester.pumpAndSettle();

        // WCAG check on FocusScreen
        final focusScroll = find
            .descendant(
              of: find.descendant(
                of: find.byType(FocusScreen),
                matching: find.byType(ListView),
              ),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('Evening Study Shutdown'),
          150,
          scrollable: focusScroll,
        );
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        // 6. Navigate Home and verify Live Data Focus & Routines reconciliation
        await tester.tap(find.text('Home').first);
        await tester.pumpAndSettle();
        expect(find.byType(DashboardScreen), findsOneWidget);
        expect(
          find.textContaining('Verified focus today: 35m'),
          findsOneWidget,
        );
        expect(find.textContaining('1 runs completed'), findsOneWidget);
      } finally {
        semanticsHandle.dispose();
      }
    },
  );
}
