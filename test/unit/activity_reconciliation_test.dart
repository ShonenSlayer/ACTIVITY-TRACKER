import 'dart:io';

import 'package:activity_learning_tracker/application/services/domain_services.dart';
import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/core/units/measurement.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/taxonomy.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/database/connection/platform_database_opener.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_activity_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_goal_project_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_learning_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_transaction_runner.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

void main() {
  group('Phase 04 schema v4 & domain reconciliation', () {
    test('migrates v3 -> v4 cleanly preserving existing activities and adding tags/custom fields', () async {
      final tempDir = Directory.systemTemp.createTempSync('alt_v3_v4_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final dbFile = File(p.join(tempDir.path, 'legacy_v3.sqlite'));
      final raw = raw_sqlite.sqlite3.open(dbFile.path);
      raw.execute('PRAGMA user_version = 3;');
      raw.execute('''
        CREATE TABLE categories (id TEXT PRIMARY KEY, name TEXT NOT NULL, parent_id TEXT, color_hex TEXT, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
        CREATE TABLE tags (id TEXT PRIMARY KEY, name TEXT UNIQUE NOT NULL, created_at_utc_ms INTEGER NOT NULL);
        CREATE TABLE recurrence_rules (id TEXT PRIMARY KEY, frequency TEXT NOT NULL, interval INTEGER NOT NULL, start_local_date TEXT NOT NULL, wall_time TEXT NOT NULL, iana_timezone TEXT NOT NULL, until_local_date TEXT, by_weekdays_json TEXT NOT NULL DEFAULT '[]', by_month_day INTEGER, by_nth_weekday_nth INTEGER, by_nth_weekday_day INTEGER, excluded_dates_json TEXT NOT NULL DEFAULT '[]');
        CREATE TABLE activity_definitions (id TEXT PRIMARY KEY, title TEXT NOT NULL, description TEXT NOT NULL DEFAULT '', kind TEXT NOT NULL, measurement_kind TEXT NOT NULL, measurement_unit TEXT NOT NULL, measurement_precision INTEGER NOT NULL DEFAULT 0, measurement_min REAL NOT NULL DEFAULT 0, measurement_max REAL, measurement_target REAL, target_direction TEXT NOT NULL, display_format TEXT NOT NULL DEFAULT '{value} {unit}', category_id TEXT, recurrence_rule_id TEXT, status TEXT NOT NULL, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
        CREATE TABLE occurrence_overrides (id TEXT PRIMARY KEY, rule_id TEXT NOT NULL, original_date TEXT NOT NULL, rescheduled_date TEXT, override_wall_time TEXT, cancelled INTEGER NOT NULL DEFAULT 0);
        CREATE TABLE activity_occurrences (id TEXT PRIMARY KEY, activity_id TEXT NOT NULL, local_date TEXT NOT NULL, scheduled_utc_ms INTEGER NOT NULL, status TEXT NOT NULL, recorded_value REAL, version INTEGER NOT NULL DEFAULT 1, created_at_utc_ms INTEGER NOT NULL, updated_at_utc_ms INTEGER NOT NULL, archived_at_utc_ms INTEGER, deleted_at_utc_ms INTEGER);
        CREATE TABLE activity_completion_events (id TEXT PRIMARY KEY, activity_id TEXT NOT NULL, occurrence_id TEXT, completed_at_utc_ms INTEGER NOT NULL, title_snapshot TEXT NOT NULL, unit_snapshot TEXT NOT NULL, numeric_value REAL);
        CREATE TABLE activity_corrections (id TEXT PRIMARY KEY, occurrence_id TEXT NOT NULL, previous_status TEXT NOT NULL, corrected_status TEXT NOT NULL, previous_value REAL, corrected_value REAL, reason TEXT NOT NULL, corrected_at_utc_ms INTEGER NOT NULL);
        CREATE TABLE activity_sessions (id TEXT PRIMARY KEY, activity_id TEXT NOT NULL, started_at_utc_ms INTEGER NOT NULL, ended_at_utc_ms INTEGER, notes_snapshot TEXT NOT NULL DEFAULT '');
        CREATE TABLE change_journal_entries (id TEXT PRIMARY KEY, entity_type TEXT NOT NULL, entity_id TEXT NOT NULL, operation TEXT NOT NULL, entity_version INTEGER NOT NULL, changed_at_utc_ms INTEGER NOT NULL);
        CREATE TABLE audit_events (id TEXT PRIMARY KEY, event_type TEXT NOT NULL, entity_type TEXT NOT NULL, entity_id TEXT NOT NULL, summary TEXT NOT NULL, occurred_at_utc_ms INTEGER NOT NULL);
        INSERT INTO activity_definitions(id, title, kind, measurement_kind, measurement_unit, target_direction, status, created_at_utc_ms, updated_at_utc_ms)
        VALUES ('11111111-1111-4111-8111-111111111111', 'Legacy v3 Habit', 'habit', 'boolean', 'done', 'atLeast', 'planned', 1000, 1000);
      ''');
      raw.close();

      final conn = await openPlatformDatabase(
        databaseName: 'legacy_v3',
        nativeDirectoryPath: tempDir.path,
      );
      final db = db_schema.AppDatabase(conn.executor);
      addTearDown(db.close);

      final repo = DriftActivityRepository(db, const UuidV4Generator());
      final loaded = await repo.findActivityById(
        '11111111-1111-4111-8111-111111111111',
      );
      expect(loaded?.title, 'Legacy v3 Habit');
      expect(loaded?.isTemplate, isFalse);

      final nowUtc = DateTime.utc(2026, 12, 13, 10);
      final tag = Tag(
        id: '22222222-2222-4222-8222-222222222222',
        name: 'deep-work',
        createdAtUtc: nowUtc,
      );
      await repo.saveTag(tag);
      await repo.setActivityTags(
        activityId: loaded!.id,
        tagIds: [tag.id],
        nowUtc: nowUtc,
      );
      expect(
        (await repo.listTagsForActivity(loaded.id)).single.name,
        'deep-work',
      );
    });

    test('executes templates, taxonomy, sessions, unit-safe reconciliation, trash, and purge', () async {
      final db = db_schema.AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      const ids = UuidV4Generator();
      final repo = DriftActivityRepository(db, ids);
      final service = DomainFoundationService(
        tx: DriftTransactionRunner(db),
        ids: ids,
        activities: repo,
        learning: DriftLearningRepository(db, ids),
        planning: DriftGoalProjectRepository(db),
      );

      final nowUtc = DateTime.utc(2026, 12, 13, 9, 0);
      const today = LocalDate(2026, 12, 13);

      // 1. Hierarchical category & custom field
      final parentCat = Category(
        id: ids.nextId(),
        name: 'Health',
        lifecycle: LifecycleMetadata.created(nowUtc),
      );
      final subCat = Category(
        id: ids.nextId(),
        name: 'Running',
        parentId: parentCat.id,
        lifecycle: LifecycleMetadata.created(nowUtc),
      );
      await repo.saveCategory(parentCat);
      await repo.saveCategory(subCat);
      final tag = Tag(id: ids.nextId(), name: 'cardio', createdAtUtc: nowUtc);
      await repo.saveTag(tag);
      final cf = CustomFieldDefinition(
        id: ids.nextId(),
        name: 'Location',
        fieldType: CustomFieldType.text,
        lifecycle: LifecycleMetadata.created(nowUtc),
      );
      await repo.saveCustomFieldDefinition(cf);

      // 2. Save template + instantiate live habit
      final templateRule = RecurrenceRule(
        id: ids.nextId(),
        frequency: RecurrenceFrequency.daily,
        interval: 1,
        startLocalDate: today,
        wallTime: const LocalWallTime(7, 30),
        ianaTimezone: 'UTC',
      );
      final template = ActivityDefinition(
        id: ids.nextId(),
        title: '5km Run Template',
        kind: ActivityKind.habit,
        measurement: const MeasurementDefinition(
          kind: MeasurementKind.distance,
          unit: 'km',
          precision: 1,
          targetValue: 5.0,
        ),
        categoryId: subCat.id,
        recurrenceRuleId: templateRule.id,
        isTemplate: true,
        lifecycle: LifecycleMetadata.created(nowUtc),
      );
      await service.saveActivityBundle(
        activity: template,
        recurrenceRule: templateRule,
        tagIds: [tag.id],
        nowUtc: nowUtc,
      );

      final clonedRun = await service.instantiateActivityFromTemplate(
        templateId: template.id,
        nowUtc: nowUtc,
        titleOverride: 'Morning 5km Run',
      );
      expect(clonedRun.isTemplate, isFalse);
      expect(
        (await repo.listTagsForActivity(clonedRun.id)).single.name,
        'cardio',
      );

      // 3. Create duration habit + timer session preventing duplicate active start
      final reading = ActivityDefinition(
        id: ids.nextId(),
        title: 'Evening Reading',
        kind: ActivityKind.habit,
        measurement: const MeasurementDefinition(
          kind: MeasurementKind.duration,
          unit: 'min',
          targetValue: 30,
        ),
        lifecycle: LifecycleMetadata.created(nowUtc),
      );
      await repo.saveActivity(reading);

      final session = await service.startActivitySession(
        activityId: reading.id,
        nowUtc: nowUtc,
      );
      await expectLater(
        () => service.startActivitySession(
          activityId: reading.id,
          nowUtc: nowUtc,
        ),
        throwsA(isA<InvalidStateTransitionException>()),
      );
      await service.stopActivitySession(
        sessionId: session.id,
        nowUtc: nowUtc.add(const Duration(minutes: 20)),
        completeOccurrence: true,
        localDate: today,
      );

      // Complete distance habit as well -> incompatible units stay separated in summary
      await service.completeActivityForDate(
        activityId: clonedRun.id,
        localDate: today,
        nowUtc: nowUtc,
        value: 4.5,
      );

      final summary = await service.computeActivityReconciliation(today: today);
      expect(summary.activeCount, 2);
      expect(summary.habitCount, 2);
      expect(summary.templateCount, 1);
      expect(summary.completedTodayCount, 2);
      expect(summary.totalCompletionEvents, 2);
      expect(summary.activeTimerCount, 0);
      expect(summary.totalTrackedSessionDuration, const Duration(minutes: 20));
      expect(summary.unitTotals['distance (km)'], 4.5);
      expect(summary.unitTotals['duration (min)'], 20.0);

      // 4. Trash, restore, archive, and permanent purge
      await service.setActivityTrashed(
        activityId: clonedRun.id,
        trashed: true,
        nowUtc: nowUtc.add(const Duration(minutes: 25)),
      );
      expect(
        (await repo.listActivities()).map((a) => a.id),
        isNot(contains(clonedRun.id)),
      );
      await service.setActivityTrashed(
        activityId: clonedRun.id,
        trashed: false,
        nowUtc: nowUtc.add(const Duration(minutes: 26)),
      );
      expect(
        (await repo.listActivities()).map((a) => a.id),
        contains(clonedRun.id),
      );

      await repo.purgeActivityPermanently(clonedRun.id);
      expect(await repo.findActivityById(clonedRun.id), isNull);
    });
  });
}
