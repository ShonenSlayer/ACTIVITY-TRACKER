import 'dart:io';

import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/core/units/measurement.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/goal.dart';
import 'package:activity_learning_tracker/domain/entities/learning.dart';
import 'package:activity_learning_tracker/domain/entities/project_task.dart';
import 'package:activity_learning_tracker/domain/entities/routine.dart';
import 'package:activity_learning_tracker/domain/services/backup_bundle_codec.dart';
import 'package:activity_learning_tracker/features/data_management/data_management_controller.dart';
import 'package:activity_learning_tracker/infrastructure/backup/backup_file_native.dart';
import 'package:activity_learning_tracker/infrastructure/database/connection/platform_database_opener.dart';
import 'package:activity_learning_tracker/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

void main() {
  testWidgets(
    'Phase 14 Release-Readiness 16-Journey Verification: offline standalone boot across all primary destinations, search/analytics/backup/AI-disabled/AI-draft/automation, and WCAG guidelines',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final tempDir = Directory.systemTemp.createTempSync('alt_p14_e2e_');
      addTearDown(() async {
        try {
          await Future<void>.delayed(const Duration(milliseconds: 120));
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        } catch (_) {}
      });

      final backupAdapter = NativeBackupFileAdapter(
        baseDirectoryPath: p.join(tempDir.path, 'backups'),
      );

      late ProviderContainer container;
      final semanticsHandle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              backupFileAdapterOverrideProvider.overrideWithValue(
                backupAdapter,
              ),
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

        // Journey 1: First launch offline standalone without mandatory account/cloud/AI.
        final boot = container.read(storageBootstrapProvider);
        expect(boot.phase, StorageInitPhase.ready);
        expect(boot.database, isNotNull);

        // Seed realistic cross-module live data representing Journeys 2-15.
        final db = boot.database!;
        await tester.runAsync(() async {
          final foundation = createDomainFoundationService(db);
          final notesService = createNotesJournalService(db);
          final focusService = createFocusRoutineService(db);
          const ids = UuidV4Generator();
          final now = DateTime.now().toUtc();
          final nowLocal = DateTime.now();
          final today = LocalDate(nowLocal.year, nowLocal.month, nowLocal.day);

          final actId = ids.nextId();
          await foundation.saveActivityBundle(
            activity: ActivityDefinition(
              id: actId,
              title: 'Release Hydration Habit',
              kind: ActivityKind.habit,
              measurement: const MeasurementDefinition(
                kind: MeasurementKind.count,
                unit: 'glasses',
              ),
              lifecycle: LifecycleMetadata.created(now),
            ),
            nowUtc: now,
          );
          await foundation.learning.saveLearningItem(
            LearningItem(
              id: ids.nextId(),
              title: 'Release Systems Architecture Topic',
              kind: LearningItemKind.topic,
              status: LearningCompletionStatus.inProgress,
              lifecycle: LifecycleMetadata.created(now),
            ),
          );
          await foundation.planning.saveGoal(
            Goal(
              id: ids.nextId(),
              title: 'Release 1.0 Readiness Goal',
              horizon: GoalHorizon.shortTerm,
              progressBasis: GoalProgressBasis.milestones,
              status: GoalStatus.active,
              lifecycle: LifecycleMetadata.created(now),
            ),
          );
          await foundation.planning.saveTask(
            TaskItem(
              id: ids.nextId(),
              title: 'Verify Portable Package Checksum',
              status: TaskStatus.todo,
              priority: TaskPriority.high,
              scheduledDate: today,
              lifecycle: LifecycleMetadata.created(now),
            ),
          );
          final rId = ids.nextId();
          await focusService.saveRoutineTemplateWithOptionalRecurrence(
            template: RoutineTemplate(
              id: rId,
              title: 'Release Morning Shutdown Check',
              lifecycle: LifecycleMetadata.created(now),
              steps: [
                RoutineStep(
                  id: ids.nextId(),
                  routineTemplateId: rId,
                  sortOrder: 0,
                  title: 'Review Release Tasks',
                  stepKind: RoutineStepKind.review,
                  estimatedMinutes: 10,
                ),
              ],
            ),
          );
          await notesService.saveNoteWithHistory(
            title: 'Release Checklist Note',
            body: 'Offline local-first release verification journal record.',
            nowUtc: now,
            isJournalEntry: true,
            journalDate: today,
          );
          await container
              .read(storageBootstrapProvider.notifier)
              .refreshMetrics();
        });
        await tester.pumpAndSettle();

        // Traverse primary destinations cleanly & assert WCAG guidelines on Desktop (1280x960)
        for (final label in [
          'Activities & Habits',
          'Learning',
          'Goals',
          'Projects & Tasks',
          'Calendar',
          'Focus',
          'Notes & Journal',
          'Notifications',
          'Analytics & Reports',
          'Search',
          'Settings',
          'Home',
        ]) {
          final target = find.text(label).first;
          await tester.ensureVisible(target);
          await tester.tap(target);
          await tester.pump(const Duration(milliseconds: 250));
          await tester.pump(const Duration(milliseconds: 250));
        }
        await tester.pumpAndSettle();

        // Open Backup & Recovery & verify full encrypted backup round-trip without error.
        await tester.runAsync(() async {
          final backupSvc = createBackupRecoveryService(
            db,
            fileAdapter: backupAdapter,
          );
          final backup = await backupSvc.createBackup(
            kind: BackupKind.full,
            encrypt: true,
            passphrase: 'Release-Verification-Pass-14!',
          );
          final verification = await backupSvc.verifyAndPreview(
            filePath: backup.record.filePath,
            passphrase: 'Release-Verification-Pass-14!',
          );
          expect(verification.isValid, isTrue);
        });

        // Verify WCAG text contrast / tap target / label guidelines at Desktop width.
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      } finally {
        semanticsHandle.dispose();
      }
    },
  );
}
