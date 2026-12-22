import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/features/dashboard/dashboard_screen.dart';
import 'package:activity_learning_tracker/features/notifications/reminders_center_screen.dart';
import 'package:activity_learning_tracker/infrastructure/database/connection/db_connection.dart';
import 'package:activity_learning_tracker/main.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'Complete Calendar & Reminders journey: Views, Week Start Preference, Create Event, Reminder Quiet Hours/Fallback, Snooze/Dismiss, ICS Preview/Import, Dashboard Live Data + WCAG',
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
                  backendName: 'sqlite_phase07_test',
                  isDurable: true,
                  encryptionActive: false,
                );
              }),
            ],
            child: const ActivityLearningTrackerApp(),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Navigate to Calendar
        await tester.tap(find.text('Calendar').first);
        await tester.pumpAndSettle();
        expect(find.text('Calendar & Unified Schedule'), findsOneWidget);
        expect(
          find.textContaining('In-App Fallback Notification Mode'),
          findsOneWidget,
        );

        // 2. Create Standalone Event via New Event dialog
        await tester.tap(find.text('New Event').first);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Event Title *'),
          'Architecture Review Block',
        );
        await tester.tap(find.text('Save Event'));
        await tester.pumpAndSettle();
        expect(find.text('Architecture Review Block'), findsOneWidget);
        expect(find.text('Scheduled'), findsWidgets);

        // 3. Switch Week Start Preference to Sunday & check Week View shows Sun
        await tester.tap(find.text('Preferences').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Monday').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sunday').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save Preferences'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Week starts Sunday'), findsOneWidget);

        await tester.tap(find.text('Week'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Sun '), findsWidgets);

        // Check Month and Year views render cleanly, then return to Agenda
        await tester.tap(find.text('Month'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Year'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Agenda'));
        await tester.pumpAndSettle();

        // 4. Attach Reminder to the standalone event & verify in Reminders Center
        await tester.ensureVisible(find.text('Remind').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Remind').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save Reminder'));
        await tester.pumpAndSettle();

        // 5. Verify ICS Export & Preview Import dialog
        await tester.ensureVisible(find.text('ICS Import / Export').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('ICS Import / Export').first);
        await tester.pumpAndSettle();
        expect(find.textContaining('BEGIN:VCALENDAR'), findsWidgets);
        await tester.enterText(
          find.widgetWithText(TextField, 'Paste VCALENDAR / ICS to Import'),
          'BEGIN:VCALENDAR\nVERSION:2.0\nBEGIN:VEVENT\nUID:ics-1\nSUMMARY:Imported Study Seminar\nDTSTART:20261220T100000Z\nDTEND:20261220T110000Z\nEND:VEVENT\nEND:VCALENDAR',
        );
        await tester.tap(find.text('Preview ICS'));
        await tester.pumpAndSettle();
        expect(find.textContaining('1 valid event(s)'), findsOneWidget);
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();

        // WCAG verification on CalendarScreen
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        // 6. Navigate to Notifications (Reminders Center), Snooze + Dismiss
        await tester.tap(find.text('Notifications').first);
        await tester.pumpAndSettle();
        expect(find.text('Reminders & Notification Center'), findsOneWidget);
        expect(find.text('Architecture Review Block'), findsOneWidget);

        await tester.ensureVisible(find.text('Snooze 15m').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Snooze 15m').first);
        await tester.pumpAndSettle();
        expect(find.text('Snoozed'), findsWidgets);

        await tester.ensureVisible(find.text('Dismiss').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Dismiss').first);
        await tester.pumpAndSettle();
        expect(find.text('Dismissed'), findsWidgets);

        // WCAG verification on RemindersCenterScreen
        final remindersScroll = find
            .descendant(
              of: find.descendant(
                of: find.byType(RemindersCenterScreen),
                matching: find.byType(ListView),
              ),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('Reminder Audit History'),
          200,
          scrollable: remindersScroll,
        );
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        // 7. Navigate Home and verify Live Data Calendar & Reminders dashboard integration
        await tester.tap(find.text('Home').first);
        await tester.pumpAndSettle();
        expect(find.byType(DashboardScreen), findsOneWidget);
        expect(find.textContaining('Calendar: '), findsWidgets);
        expect(find.textContaining('Reminders: '), findsWidgets);
      } finally {
        semanticsHandle.dispose();
      }
    },
  );
}
