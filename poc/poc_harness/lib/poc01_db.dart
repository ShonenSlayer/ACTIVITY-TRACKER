import 'package:drift/drift.dart';

part 'poc01_db.g.dart';

/// Activities table (v1+).
class Activities extends Table {
  TextColumn get id => text()();
  TextColumn get title => text().withLength(min: 1, max: 200)();
  IntColumn get priority => integer().withDefault(const Constant(0))();
  TextColumn get metadataJson => text().withDefault(const Constant('{}'))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get createdAtUtcMs => integer()();
  IntColumn get archivedAtUtcMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Activity occurrences with strict FK to Activities.
class ActivityOccurrences extends Table {
  TextColumn get id => text()();
  TextColumn get activityId =>
      text().references(Activities, #id, onDelete: KeyAction.cascade)();
  TextColumn get occurrenceDate => text()();
  IntColumn get completedAtUtcMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Independent Notes table.
class Notes extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get body => text()();
  IntColumn get updatedAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Typed junction table preserving Note independence when Activity is deleted.
class NoteActivityLinks extends Table {
  TextColumn get noteId =>
      text().references(Notes, #id, onDelete: KeyAction.cascade)();
  TextColumn get activityId =>
      text().references(Activities, #id, onDelete: KeyAction.cascade)();

  @override
  Set<Column<Object>> get primaryKey => {noteId, activityId};
}

@DriftDatabase(
  tables: [Activities, ActivityOccurrences, Notes, NoteActivityLinks],
)
class Poc01Database extends _$Poc01Database {
  Poc01Database(super.e, {this.simulateFailOnMigrationToV3 = false});

  final bool simulateFailOnMigrationToV3;

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
      await customStatement(
        'CREATE VIRTUAL TABLE IF NOT EXISTS notes_fts '
        'USING fts5(note_id UNINDEXED, title, body);',
      );
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_occ_activity_date '
        'ON activity_occurrences(activity_id, occurrence_date);',
      );
    },
    onUpgrade: (Migrator m, int from, int to) async {
      if (from < 2) {
        await m.addColumn(activities, activities.priority);
        await customStatement(
          'CREATE VIRTUAL TABLE IF NOT EXISTS notes_fts '
          'USING fts5(note_id UNINDEXED, title, body);',
        );
      }
      if (from < 3) {
        if (simulateFailOnMigrationToV3) {
          throw StateError('Simulated mid-migration failure at v3');
        }
        await m.addColumn(activities, activities.metadataJson);
        await customStatement(
          'CREATE INDEX IF NOT EXISTS idx_occ_activity_date '
          'ON activity_occurrences(activity_id, occurrence_date);',
        );
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON;');
    },
  );

  /// Inserts or updates a note and keeps FTS5 index synchronized inside a transaction.
  Future<void> upsertNoteWithIndex({
    required String id,
    required String title,
    required String body,
    required int updatedAtUtcMs,
  }) async {
    await transaction(() async {
      await into(notes).insertOnConflictUpdate(
        NotesCompanion.insert(
          id: id,
          title: title,
          body: body,
          updatedAtUtcMs: updatedAtUtcMs,
        ),
      );
      await customStatement('DELETE FROM notes_fts WHERE note_id = ?;', [id]);
      await customStatement(
        'INSERT INTO notes_fts(note_id, title, body) VALUES (?, ?, ?);',
        [id, title, body],
      );
    });
  }

  /// Drops and rebuilds notes_fts entirely from canonical notes table.
  Future<void> rebuildNotesFtsIndex() async {
    await transaction(() async {
      await customStatement('DELETE FROM notes_fts;');
      await customStatement(
        'INSERT INTO notes_fts(note_id, title, body) '
        'SELECT id, title, body FROM notes;',
      );
    });
  }

  /// Searches notes via FTS5 with pagination.
  Future<List<String>> searchNoteIds(
    String query, {
    int limit = 20,
    int offset = 0,
  }) async {
    final rows = await customSelect(
      'SELECT note_id FROM notes_fts WHERE notes_fts MATCH ? '
      'LIMIT ? OFFSET ?;',
      variables: [
        Variable.withString(query),
        Variable.withInt(limit),
        Variable.withInt(offset),
      ],
      readsFrom: {notes},
    ).get();
    return rows.map((r) => r.read<String>('note_id')).toList();
  }
}
