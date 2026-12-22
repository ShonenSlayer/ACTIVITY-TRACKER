import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:poc_harness/poc01_db.dart';
import 'package:poc_harness/poc01_native_executor.dart';
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('poc01_db_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('enforces foreign keys and transaction rollback on failure', () async {
    final dbFile = File(p.join(tempDir.path, 'fk_tx.sqlite'));
    final db = Poc01Database(openNativeExecutor(dbFile));
    addTearDown(() async => db.close());

    // Attempting to insert an occurrence for a missing activity must fail FK check.
    await expectLater(
      () => db
          .into(db.activityOccurrences)
          .insert(
            ActivityOccurrencesCompanion.insert(
              id: 'occ-1',
              activityId: 'missing-activity',
              occurrenceDate: '2026-12-13',
            ),
          ),
      throwsA(isA<SqliteException>()),
    );

    // Transaction rollback: insert valid activity then throw -> zero rows committed.
    await expectLater(
      () => db.transaction(() async {
        await db
            .into(db.activities)
            .insert(
              ActivitiesCompanion.insert(
                id: 'act-1',
                title: 'Should Roll Back',
                createdAtUtcMs: 1000,
              ),
            );
        throw StateError('Simulated failure mid-transaction');
      }),
      throwsStateError,
    );

    final activitiesRows = await db.select(db.activities).get();
    expect(activitiesRows, isEmpty);
  });

  test(
    'preserves notes independently when linked activity is deleted',
    () async {
      final dbFile = File(p.join(tempDir.path, 'notes_link.sqlite'));
      final db = Poc01Database(openNativeExecutor(dbFile));
      addTearDown(() async => db.close());

      await db
          .into(db.activities)
          .insert(
            ActivitiesCompanion.insert(
              id: 'act-1',
              title: 'Algorithms Practice',
              createdAtUtcMs: 1000,
            ),
          );
      await db.upsertNoteWithIndex(
        id: 'note-1',
        title: 'Binary Search Notes',
        body: 'Invariants for lower_bound and upper_bound.',
        updatedAtUtcMs: 1000,
      );
      await db
          .into(db.noteActivityLinks)
          .insert(
            NoteActivityLinksCompanion.insert(
              noteId: 'note-1',
              activityId: 'act-1',
            ),
          );

      // Delete the activity -> link cascades, note remains intact.
      await (db.delete(db.activities)..where((a) => a.id.equals('act-1'))).go();

      final remainingNotes = await db.select(db.notes).get();
      final remainingLinks = await db.select(db.noteActivityLinks).get();
      expect(remainingNotes.map((n) => n.id), ['note-1']);
      expect(remainingLinks, isEmpty);
    },
  );

  test(
    'persists across close/reopen and supports rebuildable FTS5 index',
    () async {
      final dbFile = File(p.join(tempDir.path, 'fts_persist.sqlite'));
      var db = Poc01Database(openNativeExecutor(dbFile));
      await db.upsertNoteWithIndex(
        id: 'n1',
        title: 'Spaced Repetition',
        body: 'Review intervals for calculus and linear algebra.',
        updatedAtUtcMs: 2000,
      );
      await db.close();

      // Reopen fresh instance.
      db = Poc01Database(openNativeExecutor(dbFile));
      addTearDown(() async => db.close());

      expect(await db.searchNoteIds('calculus'), ['n1']);

      // Wipe FTS table and verify rebuild from canonical notes table.
      await db.customStatement('DELETE FROM notes_fts;');
      expect(await db.searchNoteIds('calculus'), isEmpty);

      await db.rebuildNotesFtsIndex();
      expect(await db.searchNoteIds('calculus'), ['n1']);
    },
  );

  test(
    'handles concurrent WAL isolate writers without database lock failure',
    () async {
      final dbFile = File(p.join(tempDir.path, 'wal_concurrent.sqlite'));
      final setupDb = Poc01Database(openNativeExecutor(dbFile));
      await setupDb.select(setupDb.activities).get();
      await setupDb.close();

      await Future.wait([
        spawnConcurrentIsolateWriter(
          dbPath: dbFile.path,
          prefix: 'isoA',
          count: 50,
        ),
        spawnConcurrentIsolateWriter(
          dbPath: dbFile.path,
          prefix: 'isoB',
          count: 50,
        ),
      ]);

      final verifyDb = Poc01Database(openNativeExecutor(dbFile));
      addTearDown(() async => verifyDb.close());
      final allRows = await verifyDb.select(verifyDb.activities).get();
      expect(allRows.length, 100);
    },
  );

  test('migrates v1 -> v3 cleanly and recovers via pre-migration backup on failure', () async {
    final dbFile = File(p.join(tempDir.path, 'migrate.sqlite'));

    // Create genuine v1 schema database directly using sqlite3.
    final raw = raw_sqlite.sqlite3.open(dbFile.path);
    raw.execute('PRAGMA user_version = 1;');
    raw.execute('''
      CREATE TABLE activities (
        id TEXT NOT NULL PRIMARY KEY,
        title TEXT NOT NULL,
        version INTEGER NOT NULL DEFAULT 1,
        created_at_utc_ms INTEGER NOT NULL,
        archived_at_utc_ms INTEGER
      );
    ''');
    raw.execute('''
      CREATE TABLE activity_occurrences (
        id TEXT NOT NULL PRIMARY KEY,
        activity_id TEXT NOT NULL REFERENCES activities(id) ON DELETE CASCADE,
        occurrence_date TEXT NOT NULL,
        completed_at_utc_ms INTEGER
      );
    ''');
    raw.execute('''
      CREATE TABLE notes (
        id TEXT NOT NULL PRIMARY KEY,
        title TEXT NOT NULL,
        body TEXT NOT NULL,
        updated_at_utc_ms INTEGER NOT NULL
      );
    ''');
    raw.execute('''
      CREATE TABLE note_activity_links (
        note_id TEXT NOT NULL REFERENCES notes(id) ON DELETE CASCADE,
        activity_id TEXT NOT NULL REFERENCES activities(id) ON DELETE CASCADE,
        PRIMARY KEY (note_id, activity_id)
      );
    ''');
    raw.execute(
      "INSERT INTO activities(id, title, created_at_utc_ms) VALUES ('a1', 'Legacy v1 Activity', 500);",
    );
    raw.close();

    // Simulate failed v1 -> v3 migration with pre-migration backup copy.
    final preBackup = File(p.join(tempDir.path, 'migrate.v1.bak.sqlite'));
    await dbFile.copy(preBackup.path);

    final failingDb = Poc01Database(
      openNativeExecutor(dbFile),
      simulateFailOnMigrationToV3: true,
    );
    await expectLater(
      () => failingDb.select(failingDb.activities).get(),
      throwsStateError,
    );
    await failingDb.close();

    // Restore from pre-migration backup and run clean v1 -> v3 upgrade.
    await preBackup.copy(dbFile.path);
    final migratedDb = Poc01Database(openNativeExecutor(dbFile));
    addTearDown(() async => migratedDb.close());

    final rows = await migratedDb.select(migratedDb.activities).get();
    expect(rows.length, 1);
    expect(rows.first.title, 'Legacy v1 Activity');
    expect(rows.first.priority, 0);
    expect(rows.first.metadataJson, '{}');
  });

  test('benchmarks 5,000 occurrences and indexed query + FTS5 search', () async {
    final dbFile = File(p.join(tempDir.path, 'bench.sqlite'));
    final db = Poc01Database(openNativeExecutor(dbFile));
    addTearDown(() async => db.close());

    final swInsert = Stopwatch()..start();
    await db.transaction(() async {
      await db.batch((b) {
        b.insertAll(
          db.activities,
          List.generate(
            100,
            (i) => ActivitiesCompanion.insert(
              id: 'act-$i',
              title: 'Activity $i',
              createdAtUtcMs: 1000 + i,
            ),
          ),
        );
        b.insertAll(
          db.activityOccurrences,
          List.generate(
            5000,
            (i) => ActivityOccurrencesCompanion.insert(
              id: 'occ-$i',
              activityId: 'act-${i % 100}',
              occurrenceDate:
                  '2026-12-${((i % 28) + 1).toString().padLeft(2, '0')}',
              completedAtUtcMs: Value(i.isEven ? 5000 + i : null),
            ),
          ),
        );
      });
    });
    swInsert.stop();

    for (var i = 0; i < 200; i++) {
      await db.upsertNoteWithIndex(
        id: 'n-$i',
        title: 'Study Note $i',
        body: i == 150
            ? 'Quantum cryptography lattice notes'
            : 'Routine study entry $i',
        updatedAtUtcMs: 2000 + i,
      );
    }

    final swQuery = Stopwatch()..start();
    final occRows = await (db.select(
      db.activityOccurrences,
    )..where((o) => o.activityId.equals('act-42'))).get();
    final ftsHits = await db.searchNoteIds('cryptography');
    swQuery.stop();

    final backupFile = await createVerifiedPreMigrationBackup(
      db,
      tempDir,
      'verified_backup.sqlite',
    );
    expect(await backupFile.exists(), isTrue);
    expect(occRows.length, 50);
    expect(ftsHits, ['n-150']);

    // Sanity budget check on realistic dataset.
    expect(swInsert.elapsedMilliseconds, lessThan(5000));
    expect(swQuery.elapsedMilliseconds, lessThan(500));
    // Print measured timings for PoC evidence log.
    // ignore: avoid_print
    print(
      'BENCHMARK_POC01: insert_5100_rows=${swInsert.elapsedMilliseconds}ms, '
      'indexed_query_and_fts=${swQuery.elapsedMilliseconds}ms, '
      'db_bytes=${await dbFile.length()}, backup_bytes=${await backupFile.length()}',
    );
  });
}
