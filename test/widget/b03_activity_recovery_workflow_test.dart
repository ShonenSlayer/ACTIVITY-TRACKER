import 'dart:io';

import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/units/measurement.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/database/connection/db_connection.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_activity_repository.dart';
import 'package:activity_learning_tracker/main.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

Future<void> _seedCrashedSession(File dbFile) async {
  final db = db_schema.AppDatabase(NativeDatabase(dbFile));
  const ids = UuidV4Generator();
  final repo = DriftActivityRepository(db, ids);
  final started = DateTime.now().toUtc().subtract(const Duration(minutes: 40));
  final heartbeat = DateTime.now().toUtc().subtract(
    const Duration(minutes: 25),
  );
  final act = ActivityDefinition(
    id: ids.nextId(),
    title: 'Deep Study',
    kind: ActivityKind.habit,
    measurement: const MeasurementDefinition(
      kind: MeasurementKind.duration,
      unit: 'min',
      targetValue: 30,
    ),
    lifecycle: LifecycleMetadata.created(started),
  );
  await repo.saveActivity(act);
  final session = ActivitySession(
    id: ids.nextId(),
    activityId: act.id,
    titleSnapshot: act.title,
    unitSnapshot: act.measurement.unit,
    plannedDurationMinutes: 30,
    startedAtUtc: started,
    status: ActivitySessionStatus.active,
    accumulatedActiveSeconds: 15 * 60,
    lastResumedAtUtc: started,
    lastHeartbeatUtc: heartbeat,
    timezoneName: 'UTC',
    updatedAtUtc: heartbeat,
  );
  await repo.saveActivitySession(session);
  await repo.appendSessionTransition(
    ActivitySessionTransition(
      id: ids.nextId(),
      sessionId: session.id,
      kind: ActivitySessionTransitionKind.started,
      occurredAtUtc: started,
    ),
  );
  await repo.appendSessionTransition(
    ActivitySessionTransition(
      id: ids.nextId(),
      sessionId: session.id,
      kind: ActivitySessionTransitionKind.heartbeat,
      occurredAtUtc: heartbeat,
    ),
  );
  await db.close();
}

void main() {
  testWidgets(
    'B03 ActivitySession Crash Recovery workflow across Dashboard, Focus Center, Activities UI + Pause/Resume/Correct + WCAG at 2.0x scale',
    (WidgetTester tester) async {
      final tempDir = Directory.systemTemp.createTempSync('alt_b03_widget_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          try {
            tempDir.deleteSync(recursive: true);
          } catch (_) {}
        }
      });
      final dbFile = File(p.join(tempDir.path, 'b03_recovery_ui.sqlite'));
      await _seedCrashedSession(dbFile);

      tester.view.physicalSize = const Size(1440, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final semanticsHandle = tester.ensureSemantics();
      try {
        final container = ProviderContainer(
          overrides: [
            databaseOpenerProvider.overrideWithValue(({
              required String databaseName,
              String? nativeDirectoryPath,
              String? hexKey256,
            }) async {
              return DatabaseConnectionResult(
                executor: NativeDatabase(dbFile),
                backendName: 'sqlite_b03_widget_test',
                isDurable: true,
                encryptionActive: false,
              );
            }),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const ActivityLearningTrackerApp(),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Dashboard surfaces interrupted activity timer recovery without silence
        expect(
          find.textContaining('Interrupted activity timer recovery waiting'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Needs recovery: 1 interrupted timer(s)'),
          findsOneWidget,
        );
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));

        // 2. Navigate to Focus Center and verify Activity recovery card + WCAG
        await tester.tap(find.text('Focus').first);
        await tester.pumpAndSettle();
        expect(
          find.text('Interrupted Activity Timer Recovery Required'),
          findsOneWidget,
        );
        expect(find.textContaining('Deep Study'), findsWidgets);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));

        // 3. Navigate to Activities & Habits and verify recovery banner + actions
        await tester.tap(find.text('Activities & Habits').first);
        await tester.pumpAndSettle();
        expect(
          find.text('Interrupted Activity Timer Recovery (1)'),
          findsOneWidget,
        );
        expect(find.text('Finish (Verified Time)'), findsOneWidget);
        expect(find.text('Resume (Discard Gap)'), findsWidgets);
        expect(find.text('Confirm Gap & Finish'), findsOneWidget);

        // Resume discarding gap -> enters live active running state
        await tester.tap(find.text('Resume (Discard Gap)').first);
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('Pause Timer'), findsOneWidget);

        // Pause -> stops active tick & preserves verified seconds
        await tester.tap(find.text('Pause Timer'));
        await tester.pumpAndSettle();
        expect(find.text('Resume Timer'), findsOneWidget);

        // Resume & Finish -> completes session & removes recovery banner
        await tester.tap(find.text('Resume Timer'));
        await tester.pump(const Duration(milliseconds: 250));
        await tester.tap(find.text('Stop Timer & Complete'));
        await tester.pumpAndSettle();
        expect(
          find.text('Interrupted Activity Timer Recovery (1)'),
          findsNothing,
        );

        // Open Details & History and apply manual audited session duration correction
        await tester.ensureVisible(find.text('Details & History'));
        await tester.tap(find.text('Details & History'));
        await tester.pumpAndSettle();

        final detailScroll = find.byType(Scrollable).last;
        await tester.scrollUntilVisible(
          find.text('Correct Session'),
          140,
          scrollable: detailScroll,
        );
        await tester.ensureVisible(find.text('Correct Session'));
        await tester.tap(find.text('Correct Session'));
        await tester.pumpAndSettle();

        // Empty reason and invalid negative minutes report per-field errors cleanly
        await tester.enterText(
          find.widgetWithText(TextField, 'Corrected Active Minutes'),
          '-5',
        );
        await tester.tap(find.text('Apply Session Correction'));
        await tester.pumpAndSettle();
        expect(
          find.text('Enter valid non-negative minutes (0–1440).'),
          findsWidgets,
        );
        expect(find.text('Reason is required for audit trail.'), findsWidgets);

        await tester.enterText(
          find.widgetWithText(TextField, 'Corrected Active Minutes'),
          '22',
        );
        await tester.enterText(
          find.widgetWithText(
            TextField,
            'Correction Reason (required for audit)',
          ),
          'Verified handwritten log',
        );
        await tester.tap(find.text('Apply Session Correction'));
        await tester.pumpAndSettle();

        final corrAudit = find.textContaining(
          'Reason: Verified handwritten log',
        );
        await tester.scrollUntilVisible(
          corrAudit,
          140,
          scrollable: detailScroll,
        );
        expect(corrAudit, findsOneWidget);

        // High contrast + 2.0x text scale WCAG validation on Desktop & Compact Mobile
        final themeNotifier = container.read(themeSettingsProvider.notifier);
        themeNotifier.setThemePreference(AppThemePreference.highContrast);
        themeNotifier.setTextScale(2.0);
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));

        tester.view.physicalSize = const Size(390, 844);
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      } finally {
        semanticsHandle.dispose();
      }
    },
  );
}
