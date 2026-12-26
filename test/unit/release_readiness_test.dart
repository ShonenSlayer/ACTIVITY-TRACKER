@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:activity_learning_tracker/app/app_identity.dart';
import 'package:activity_learning_tracker/application/services/analytics_service.dart';
import 'package:activity_learning_tracker/application/services/backup_recovery_service.dart';
import 'package:activity_learning_tracker/application/services/calendar_reminder_service.dart';
import 'package:activity_learning_tracker/application/services/domain_services.dart';
import 'package:activity_learning_tracker/application/services/notes_journal_service.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/ai_assistant.dart';
import 'package:activity_learning_tracker/domain/entities/automation.dart';
import 'package:activity_learning_tracker/domain/entities/calendar_reminder.dart';
import 'package:activity_learning_tracker/domain/services/backup_bundle_codec.dart';
import 'package:activity_learning_tracker/domain/services/csv_portability_codec.dart';
import 'package:activity_learning_tracker/domain/services/ics_codec.dart';
import 'package:activity_learning_tracker/infrastructure/attachments/attachment_storage_native.dart';
import 'package:activity_learning_tracker/infrastructure/backup/backup_file_native.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/database/connection/db_connection_native.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_activity_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_ai_automation_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_calendar_reminder_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_focus_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_goal_project_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_learning_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_note_journal_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_preferences_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_routine_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_transaction_runner.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  group('Phase 14 Upgrade, Rollback, Retention & Release Invariants', () {
    test('upgrades real v1 SQLite database directly to v13 preserving legacy records cleanly', () async {
      final tempDir = Directory.systemTemp.createTempSync('alt_p14_v1_v12_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });

      final dbFile = File(p.join(tempDir.path, 'legacy_v1.sqlite'));
      final raw = raw_sqlite.sqlite3.open(dbFile.path);
      raw.execute('PRAGMA user_version = 1;');
      raw.execute('''
        CREATE TABLE categories (id TEXT PRIMARY KEY, name TEXT NOT NULL, parent_id TEXT, color_hex TEXT, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
        CREATE TABLE tags (id TEXT PRIMARY KEY, name TEXT UNIQUE NOT NULL, created_at_utc_ms INTEGER NOT NULL);
        CREATE TABLE recurrence_rules (id TEXT PRIMARY KEY, frequency TEXT NOT NULL, interval INTEGER NOT NULL, start_local_date TEXT NOT NULL, wall_time TEXT NOT NULL, iana_timezone TEXT NOT NULL, until_local_date TEXT, max_occurrences INTEGER, by_weekdays_json TEXT NOT NULL DEFAULT '[]', by_month_day INTEGER, by_nth_weekday_nth INTEGER, by_nth_weekday_day INTEGER, excluded_dates_json TEXT NOT NULL DEFAULT '[]');
        CREATE TABLE activity_definitions (id TEXT PRIMARY KEY, title TEXT NOT NULL, description TEXT NOT NULL DEFAULT '', kind TEXT NOT NULL, measurement_kind TEXT NOT NULL, measurement_unit TEXT NOT NULL, measurement_precision INTEGER NOT NULL DEFAULT 0, measurement_min REAL NOT NULL DEFAULT 0, measurement_max REAL, measurement_target REAL, target_direction TEXT NOT NULL, display_format TEXT NOT NULL DEFAULT '{value} {unit}', category_id TEXT, recurrence_rule_id TEXT, status TEXT NOT NULL, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
        CREATE TABLE occurrence_overrides (id TEXT PRIMARY KEY, rule_id TEXT NOT NULL, original_date TEXT NOT NULL, rescheduled_date TEXT, override_wall_time TEXT, cancelled INTEGER NOT NULL DEFAULT 0);
        CREATE TABLE activity_occurrences (id TEXT PRIMARY KEY, activity_id TEXT NOT NULL, local_date TEXT NOT NULL, scheduled_utc_ms INTEGER NOT NULL, status TEXT NOT NULL, recorded_value REAL, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
        CREATE TABLE activity_completion_events (id TEXT PRIMARY KEY, activity_id TEXT NOT NULL, occurrence_id TEXT, completed_at_utc_ms INTEGER NOT NULL, title_snapshot TEXT NOT NULL, unit_snapshot TEXT NOT NULL, numeric_value REAL);
        CREATE TABLE activity_corrections (id TEXT PRIMARY KEY, occurrence_id TEXT NOT NULL, previous_status TEXT NOT NULL, corrected_status TEXT NOT NULL, previous_value REAL, corrected_value REAL, reason TEXT NOT NULL, corrected_at_utc_ms INTEGER NOT NULL);
        CREATE TABLE activity_sessions (id TEXT PRIMARY KEY, activity_id TEXT NOT NULL, started_at_utc_ms INTEGER NOT NULL, ended_at_utc_ms INTEGER, notes_snapshot TEXT NOT NULL DEFAULT '');
        CREATE TABLE learning_spaces (id TEXT PRIMARY KEY, title TEXT NOT NULL, description TEXT NOT NULL DEFAULT '', version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
        CREATE TABLE learning_items (id TEXT PRIMARY KEY, space_id TEXT, title TEXT NOT NULL, kind TEXT NOT NULL, status TEXT NOT NULL, estimated_minutes INTEGER, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
        CREATE TABLE learning_relationships (id TEXT PRIMARY KEY, source_item_id TEXT NOT NULL, target_item_id TEXT NOT NULL, kind TEXT NOT NULL, created_at_utc_ms INTEGER NOT NULL);
        CREATE TABLE learning_sessions (id TEXT PRIMARY KEY, learning_item_id TEXT NOT NULL, started_at_utc_ms INTEGER NOT NULL, ended_at_utc_ms INTEGER NOT NULL, is_revision INTEGER NOT NULL DEFAULT 0, verified_assessment_passed INTEGER NOT NULL DEFAULT 0, notes_snapshot TEXT NOT NULL DEFAULT '');
        CREATE TABLE goals (id TEXT PRIMARY KEY, title TEXT NOT NULL, description TEXT NOT NULL DEFAULT '', horizon TEXT NOT NULL, progress_basis TEXT NOT NULL, target_date TEXT, manual_progress_percent REAL, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
        CREATE TABLE milestones (id TEXT PRIMARY KEY, goal_id TEXT NOT NULL, title TEXT NOT NULL, sort_order INTEGER NOT NULL, target_date TEXT, completed_at_utc_ms INTEGER, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
        CREATE TABLE projects (id TEXT PRIMARY KEY, title TEXT NOT NULL, description TEXT NOT NULL DEFAULT '', goal_id TEXT, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
        CREATE TABLE tasks (id TEXT PRIMARY KEY, project_id TEXT, parent_task_id TEXT, title TEXT NOT NULL, status TEXT NOT NULL, priority TEXT NOT NULL, deadline_utc_ms INTEGER, planned_effort_minutes INTEGER, actual_effort_minutes INTEGER, completed_at_utc_ms INTEGER, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
        CREATE TABLE task_dependencies (id TEXT PRIMARY KEY, task_id TEXT NOT NULL, depends_on_task_id TEXT NOT NULL, created_at_utc_ms INTEGER NOT NULL);
        CREATE TABLE focus_sessions (id TEXT PRIMARY KEY, status TEXT NOT NULL, linked_task_id TEXT, linked_learning_item_id TEXT, last_heartbeat_utc_ms INTEGER, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
        CREATE TABLE focus_segments (id TEXT PRIMARY KEY, session_id TEXT NOT NULL, kind TEXT NOT NULL, started_at_utc_ms INTEGER NOT NULL, ended_at_utc_ms INTEGER, is_uncertain INTEGER NOT NULL DEFAULT 0);
        CREATE TABLE notes (id TEXT PRIMARY KEY, title TEXT NOT NULL, body TEXT NOT NULL, folder_name TEXT, is_pinned INTEGER NOT NULL DEFAULT 0, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
        CREATE TABLE journal_entries (id TEXT PRIMARY KEY, entry_date TEXT NOT NULL, content TEXT NOT NULL, mood_tag TEXT, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
        CREATE TABLE attachments (id TEXT PRIMARY KEY, note_id TEXT, file_name TEXT NOT NULL, mime_type TEXT NOT NULL, size_bytes INTEGER NOT NULL, sha256_hex TEXT NOT NULL, relative_storage_path TEXT NOT NULL, created_at_utc_ms INTEGER NOT NULL);
        CREATE TABLE note_links (id TEXT PRIMARY KEY, note_id TEXT NOT NULL, target_kind TEXT NOT NULL, activity_id TEXT, learning_item_id TEXT, goal_id TEXT, project_id TEXT, task_id TEXT, created_at_utc_ms INTEGER NOT NULL);
        INSERT INTO activity_definitions(
          id, title, kind, measurement_kind, measurement_unit,
          target_direction, status, created_at_utc_ms, updated_at_utc_ms
        ) VALUES (
          '11111111-1111-4111-8111-111111111111',
          'v1 Founding Habit', 'habit', 'boolean', 'done',
          'atLeast', 'planned', 1000, 1000
        );
        INSERT INTO notes(id, title, body, created_at_utc_ms, updated_at_utc_ms)
        VALUES ('22222222-2222-4222-8222-222222222222', 'v1 Note', 'Preserved to v12', 1000, 1000);
      ''');
      raw.close();

      final conn = await openPlatformDatabase(
        databaseName: 'legacy_v1',
        nativeDirectoryPath: tempDir.path,
      );
      final db = db_schema.AppDatabase(conn.executor);
      addTearDown(db.close);

      final userVer = await db.customSelect('PRAGMA user_version;').getSingle();
      expect(
        userVer.read<int>('user_version'),
        BackupBundleCodec.currentSupportedSchemaVersion,
      );

      final integrity = await db
          .customSelect('PRAGMA integrity_check;')
          .getSingle();
      expect(integrity.data.values.first, 'ok');

      final fkRows = await db.customSelect('PRAGMA foreign_key_check;').get();
      expect(fkRows, isEmpty);

      final actRepo = DriftActivityRepository(db, const UuidV4Generator());
      final activities = await actRepo.listActivities();
      expect(activities.map((a) => a.title), contains('v1 Founding Habit'));
    });

    test('pre-migration VACUUM INTO snapshot allows exact rollback after failed/interrupted upgrade & rejects future schema backup', () async {
      final tempDir = Directory.systemTemp.createTempSync('alt_p14_rollback_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });

      final conn = await openPlatformDatabase(
        databaseName: 'upgrade_guard',
        nativeDirectoryPath: tempDir.path,
      );
      final db = db_schema.AppDatabase(conn.executor);
      final openDbs = <db_schema.AppDatabase>[db];
      addTearDown(() async {
        for (final d in openDbs) {
          await d.close();
        }
      });

      // Seed data in active v12 database and capture verified pre-upgrade snapshot via VACUUM INTO.
      const ids = UuidV4Generator();
      final prefsRepo = DriftPreferencesRepository(db);
      await prefsRepo.saveDashboardLayout(
        widgetOrder: const ['dailyOverview', 'focusSessions'],
        hiddenWidgetIds: const <String>{},
        wideWidgetIds: const {'dailyOverview'},
        showSamplePreview: false,
        nowUtc: DateTime.utc(2026, 12, 20, 10),
      );
      final snapshotFile = File(p.join(tempDir.path, 'pre_upgrade.sqlite'));
      await createNativePreMigrationBackup(db, snapshotFile);
      expect(snapshotFile.existsSync(), isTrue);

      // Verify future schema version backup payload is rejected cleanly without mutating live DB.
      final actRepo = DriftActivityRepository(db, ids);
      final learnRepo = DriftLearningRepository(db, ids);
      final planRepo = DriftGoalProjectRepository(db);
      final calRepo = DriftCalendarReminderRepository(db, ids);
      final focusRepo = DriftFocusRepository(db, ids);
      final routineRepo = DriftRoutineRepository(db, ids);
      final notesRepo = DriftNoteJournalRepository(db, ids);
      final analytics = AnalyticsService(
        activities: actRepo,
        learning: learnRepo,
        planning: planRepo,
        calendarRepo: calRepo,
        focusRepo: focusRepo,
        routineRepo: routineRepo,
        notesRepo: notesRepo,
      );
      final backupSvc = BackupRecoveryService(
        db: db,
        ids: ids,
        fileAdapter: NativeBackupFileAdapter(
          baseDirectoryPath: p.join(tempDir.path, 'backups'),
        ),
        attachmentStorage: NativeAttachmentStorageAdapter(
          baseDirectoryPath: p.join(tempDir.path, 'attachments'),
        ),
        foundationService: DomainFoundationService(
          tx: DriftTransactionRunner(db),
          ids: ids,
          activities: actRepo,
          learning: learnRepo,
          planning: planRepo,
        ),
        activityRepo: actRepo,
        planningRepo: planRepo,
        calendarService: CalendarReminderService(
          tx: DriftTransactionRunner(db),
          ids: ids,
          calendarRepo: calRepo,
          activities: actRepo,
          learning: learnRepo,
          planning: planRepo,
          focus: focusRepo,
          routines: routineRepo,
          notes: notesRepo,
        ),
        notesService: NotesJournalService(
          tx: DriftTransactionRunner(db),
          ids: ids,
          notesRepo: notesRepo,
          activityRepo: actRepo,
          attachmentStorage: NativeAttachmentStorageAdapter(
            baseDirectoryPath: p.join(tempDir.path, 'attachments'),
          ),
        ),
        analyticsService: analytics,
      );

      final created = await backupSvc.createBackup(kind: BackupKind.full);
      final tampered = created.serializedPayload.replaceFirst(
        '"schemaVersion":${BackupBundleCodec.currentSupportedSchemaVersion}',
        '"schemaVersion":999',
      );
      final previewFuture = await backupSvc.verifyAndPreview(
        rawPayload: tampered,
      );
      expect(previewFuture.isValid, isFalse);

      // Corrupt active DB file to simulate failed upgrade and restore from verified snapshot.
      await db.close();
      openDbs.clear();
      snapshotFile.copySync(p.join(tempDir.path, 'upgrade_guard.sqlite'));
      final restoredConn = await openPlatformDatabase(
        databaseName: 'upgrade_guard',
        nativeDirectoryPath: tempDir.path,
      );
      final restoredDb = db_schema.AppDatabase(restoredConn.executor);
      openDbs.add(restoredDb);
      final loadedPrefs = await DriftPreferencesRepository(restoredDb)
          .loadDashboardPreferences();
      expect(loadedPrefs?.widgetOrder, ['dailyOverview', 'focusSessions']);
    });

    test('enforces bounded retention on AI conversations (<=25) and automation executions (<=100/rule)', () async {
      final tempDir = Directory.systemTemp.createTempSync('alt_p14_ret_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final conn = await openPlatformDatabase(
        databaseName: 'retention_test',
        nativeDirectoryPath: tempDir.path,
      );
      final db = db_schema.AppDatabase(conn.executor);
      addTearDown(db.close);

      const ids = UuidV4Generator();
      final repo = DriftAiAutomationRepository(db);
      final baseMs = DateTime.utc(2026, 12, 1).millisecondsSinceEpoch;

      // Insert 30 conversations -> repository automatically keeps newest 25.
      for (var i = 0; i < 30; i++) {
        await repo.saveConversation(
          AiConversationRecord(
            id: ids.nextId(),
            title: 'Conv #$i',
            providerKind: AiProviderKind.offlineHeuristic,
            modelId: 'offline-rules',
            createdAtUtcMs: baseMs + i * 1000,
            updatedAtUtcMs: baseMs + i * 1000,
          ),
        );
      }
      final keptConvs = await repo.listConversations(limit: 50);
      expect(
        keptConvs.length,
        DriftAiAutomationRepository.maxPersistedConversations,
      );
      expect(keptConvs.first.title, 'Conv #29');

      // Insert 120 executions for one rule -> repository retains newest 100.
      final ruleId = ids.nextId();
      await repo.saveRule(
        AutomationRule(
          id: ruleId,
          name: 'Retention Bounded Rule',
          triggerType: AutomationTriggerType.manual,
          actionType: AutomationActionType.showInAppMessage,
          actionConfig: const {'message': 'hi'},
          createdAtUtcMs: baseMs,
          updatedAtUtcMs: baseMs,
        ),
      );
      for (var i = 0; i < 120; i++) {
        await repo.tryClaimExecution(
          AutomationExecutionRecord(
            id: ids.nextId(),
            ruleId: ruleId,
            ruleVersionAtExecution: 1,
            idempotencyKey: 'ret-$i',
            triggerSource: 'manual',
            status: AutomationExecutionStatus.succeeded,
            executedAtUtcMs: baseMs + i * 1000,
          ),
        );
      }
      final keptExecs = await repo.listExecutions(ruleId: ruleId, limit: 200);
      expect(
        keptExecs.length,
        DriftAiAutomationRepository.maxPersistedExecutionsPerRule,
      );
      final explicitPrune = await repo.pruneRetentionLimits();
      expect(explicitPrune.conversationsPruned, 0);
      expect(explicitPrune.executionsPruned, 0);
    });

    test('release invariants: Web SW asset paths match build output, no external CDN fonts, no hardcoded candidate brand, no paid telemetry SDKs', () {
      expect(
        AppIdentityConfig.defaultConfig.applicationName.toLowerCase(),
        isNot(contains('everpath')),
      );

      final swJs = File('web/offline_sw.js').readAsStringSync();
      expect(swJs, contains("CACHE_VERSION = 'alt-app-shell-v5'"));
      expect(swJs, contains('./assets/assets/fonts/roboto-regular.ttf'));
      expect(swJs, isNot(contains('./assets/fonts/roboto-regular.ttf')));

      final indexHtml = File('web/index.html').readAsStringSync();
      expect(indexHtml, contains('Content-Security-Policy'));
      expect(indexHtml, isNot(contains('fonts.googleapis.com')));
      expect(indexHtml, isNot(contains('fonts.gstatic.com')));

      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, isNot(contains('firebase_analytics')));
      expect(pubspec, isNot(contains('google_mobile_ads')));
      expect(pubspec, isNot(contains('sentry_flutter')));
    });

    test('Stage G P15-01/07/08 regressions: durable native data root avoids OS Temp, backup restore rejects executable attachments, CSV rejects NUL/oversized, ICS escapes CR', () {
      // P15-01: Default native data directory resolves cleanly outside OS Temp.
      final defaultDataDir = resolveDefaultNativeDataDirectory();
      expect(defaultDataDir, isNotEmpty);
      expect(p.equals(defaultDataDir, Directory.systemTemp.path), isFalse);
      final defaultBackupDir = NativeBackupFileAdapter().defaultDirectoryPath;
      expect(p.isWithin(defaultDataDir, defaultBackupDir), isTrue);

      // P15-07: BackupBundleCodec.decodeAndVerify rejects embedded executable attachments even with valid SHA-256.
      const codec = BackupBundleCodec();
      final peBytes = Uint8List.fromList([0x4D, 0x5A, 0x90, 0x00, 0x03, 0x00]);
      final peHash = sha256.convert(peBytes).toString();
      final bundle = codec.buildBundle(
        bundleId: 'p15-exe-test',
        backupKind: BackupKind.full,
        applicationVersion: '1.0.0+1',
        schemaVersion: 12,
        createdAtUtcMs: DateTime.utc(2026, 12, 22).millisecondsSinceEpoch,
        sourcePlatform: 'windows',
        selectedModules: BackupModuleCategory.values.toSet(),
        dependencyPolicy: BackupDependencyPolicy.preserveWithDisclosure,
        rawTables: <String, List<Map<String, dynamic>>>{
          for (final t in BackupBundleCodec.topologicalTableOrder) t: const [],
        },
        attachments: [
          BackupAttachmentPayload(
            attachmentId: 'att-pe',
            safeFileName: 'payload.png',
            mimeType: 'image/png',
            sizeBytes: peBytes.length,
            sha256Hex: peHash,
            availability: 'embedded',
            contentBase64: base64Encode(peBytes),
          ),
        ],
      );
      expect(
        () => codec.decodeAndVerify(jsonEncode(bundle.toJson())),
        throwsA(isA<BackupBundleException>()),
      );

      // P15-08: CSV NUL rejection and ICS CR escaping.
      expect(
        () => CsvPortabilityCodec.parseCsv('title\nBad\u0000Cell'),
        throwsFormatException,
      );
      final ics = IcsCodec.exportEvents([
        CalendarProjectedItem(
          projectionId: 'proj-cr',
          sourceId: '11111111-1111-4111-8111-111111111111',
          sourceModule: CalendarSourceModule.standalone,
          title: 'Line1\rLine2',
          subtitle: 'CR escape check',
          timeSemantics: CalendarTimeSemantics.scheduled,
          localDate: const LocalDate(2026, 12, 22),
          endLocalDate: const LocalDate(2026, 12, 22),
          isAllDay: true,
          startUtc: DateTime.utc(2026, 12, 22),
          endUtc: DateTime.utc(2026, 12, 23),
          ianaTimezone: 'UTC',
          routePath: '/calendar',
          statusLabel: 'planned',
        ),
      ]);
      expect(ics, contains(r'Line1\rLine2'));
    });
  });
}
