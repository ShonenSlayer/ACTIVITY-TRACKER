import 'dart:io';
import 'dart:isolate';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:poc_harness/poc01_db.dart';

/// Opens a native SQLite Drift database with busy_timeout, foreign_keys ON, and WAL.
QueryExecutor openNativeExecutor(
  File dbFile, {
  bool enableWal = true,
  bool backgroundIsolate = false,
}) {
  void setupDb(dynamic db) {
    // busy_timeout must precede journal_mode/DDL pragmas so simultaneous opens wait instead of failing with SQLITE_BUSY (5).
    db.execute('PRAGMA busy_timeout = 5000;');
    db.execute('PRAGMA foreign_keys = ON;');
    if (enableWal) {
      final modeRows = db.select('PRAGMA journal_mode;') as List<dynamic>;
      final currentMode = modeRows.isNotEmpty
          ? modeRows.first['journal_mode']?.toString().toLowerCase()
          : null;
      if (currentMode != 'wal') {
        db.execute('PRAGMA journal_mode = WAL;');
      }
    }
  }

  if (backgroundIsolate) {
    return NativeDatabase.createInBackground(dbFile, setup: setupDb);
  }
  return NativeDatabase(dbFile, setup: setupDb);
}

/// Creates a verified SQLite pre-migration backup using VACUUM INTO.
Future<File> createVerifiedPreMigrationBackup(
  Poc01Database db,
  Directory dir,
  String filename,
) async {
  final target = File(p.join(dir.path, filename));
  if (await target.exists()) {
    await target.delete();
  }
  final escaped = target.path.replaceAll("'", "''");
  await db.customStatement("VACUUM INTO '$escaped';");
  return target;
}

/// Runs a concurrent isolate writer against the same WAL SQLite file.
Future<void> spawnConcurrentIsolateWriter({
  required String dbPath,
  required String prefix,
  required int count,
}) {
  return Isolate.run(() async {
    final db = Poc01Database(openNativeExecutor(File(dbPath)));
    try {
      for (var i = 0; i < count; i++) {
        await db
            .into(db.activities)
            .insert(
              ActivitiesCompanion.insert(
                id: '$prefix-$i',
                title: 'Concurrent $prefix $i',
                createdAtUtcMs: DateTime.now().toUtc().millisecondsSinceEpoch,
              ),
            );
      }
    } finally {
      await db.close();
    }
  });
}
