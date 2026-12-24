import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/services/backup_bundle_codec.dart';
import '../database/app_database.dart';

/// Persisted user backup history entry mapped cleanly from `backup_records`.
class BackupRecordEntry {
  const BackupRecordEntry({
    required this.id,
    required this.backupKind,
    required this.fileName,
    required this.isEncrypted,
    required this.isAutoBackup,
    required this.schemaVersionAtCreation,
    required this.bundleFormatVersion,
    required this.sizeBytes,
    required this.recordCount,
    required this.attachmentCount,
    required this.includedModules,
    required this.manifestSha256,
    required this.status,
    required this.notes,
    required this.createdAtUtcMs,
    this.filePath,
    this.failureReason,
    this.verifiedAtUtcMs,
  });

  final String id;
  final String backupKind;
  final String fileName;
  final String? filePath;
  final bool isEncrypted;
  final bool isAutoBackup;
  final int schemaVersionAtCreation;
  final String bundleFormatVersion;
  final int sizeBytes;
  final int recordCount;
  final int attachmentCount;
  final List<String> includedModules;
  final String manifestSha256;
  final String status;
  final String? failureReason;
  final String notes;
  final int createdAtUtcMs;
  final int? verifiedAtUtcMs;
}

/// Persisted opt-in auto-backup and retention configuration.
class BackupPreferencesEntry {
  const BackupPreferencesEntry({
    required this.id,
    required this.autoBackupEnabled,
    required this.autoBackupIntervalHours,
    required this.retentionCount,
    required this.defaultEncrypt,
    required this.updatedAtUtcMs,
    this.customDestinationDir,
    this.lastAutoBackupAtUtcMs,
    this.lastSuccessfulBackupAtUtcMs,
    this.lastBackupError,
  });

  factory BackupPreferencesEntry.defaults(int nowUtcMs) =>
      BackupPreferencesEntry(
        id: 'default',
        autoBackupEnabled: false,
        autoBackupIntervalHours: 24,
        retentionCount: 5,
        defaultEncrypt: false,
        updatedAtUtcMs: nowUtcMs,
      );

  final String id;
  final bool autoBackupEnabled;
  final int autoBackupIntervalHours;
  final int retentionCount;
  final String? customDestinationDir;
  final bool defaultEncrypt;
  final int? lastAutoBackupAtUtcMs;
  final int? lastSuccessfulBackupAtUtcMs;
  final String? lastBackupError;
  final int updatedAtUtcMs;

  BackupPreferencesEntry copyWith({
    bool? autoBackupEnabled,
    int? autoBackupIntervalHours,
    int? retentionCount,
    String? customDestinationDir,
    bool clearCustomDestinationDir = false,
    bool? defaultEncrypt,
    int? lastAutoBackupAtUtcMs,
    int? lastSuccessfulBackupAtUtcMs,
    String? lastBackupError,
    bool clearLastBackupError = false,
    int? updatedAtUtcMs,
  }) {
    return BackupPreferencesEntry(
      id: id,
      autoBackupEnabled: autoBackupEnabled ?? this.autoBackupEnabled,
      autoBackupIntervalHours:
          autoBackupIntervalHours ?? this.autoBackupIntervalHours,
      retentionCount: retentionCount ?? this.retentionCount,
      customDestinationDir: clearCustomDestinationDir
          ? null
          : (customDestinationDir ?? this.customDestinationDir),
      defaultEncrypt: defaultEncrypt ?? this.defaultEncrypt,
      lastAutoBackupAtUtcMs:
          lastAutoBackupAtUtcMs ?? this.lastAutoBackupAtUtcMs,
      lastSuccessfulBackupAtUtcMs:
          lastSuccessfulBackupAtUtcMs ?? this.lastSuccessfulBackupAtUtcMs,
      lastBackupError: clearLastBackupError
          ? null
          : (lastBackupError ?? this.lastBackupError),
      updatedAtUtcMs: updatedAtUtcMs ?? this.updatedAtUtcMs,
    );
  }
}

/// Summary returned by SQLite integrity & foreign key diagnostics.
class DatabaseDiagnosticsSummary {
  const DatabaseDiagnosticsSummary({
    required this.integrityPassed,
    required this.integrityMessages,
    required this.foreignKeyViolationCount,
    required this.schemaVersion,
    required this.tableCounts,
    required this.missingAttachmentIds,
  });

  final bool integrityPassed;
  final List<String> integrityMessages;
  final int foreignKeyViolationCount;
  final int schemaVersion;
  final Map<String, int> tableCounts;
  final List<String> missingAttachmentIds;
}

/// Outcome returned after applying a validated backup restore transaction.
class AppliedRestoreSummary {
  const AppliedRestoreSummary({
    required this.insertedCount,
    required this.updatedCount,
    required this.skippedCount,
  });

  final int insertedCount;
  final int updatedCount;
  final int skippedCount;
}

/// Drift persistence adapter coordinating consistent snapshot reads, backup
/// history/preferences, conflict previews, atomic staged restores, and DB health
/// diagnostics.
class DriftBackupRepository {
  DriftBackupRepository(this._db);

  final AppDatabase _db;

  Future<BackupPreferencesEntry> getPreferences() async {
    final row = await (_db.select(
      _db.backupPreferences,
    )..where((t) => t.id.equals('default'))).getSingleOrNull();
    if (row == null) {
      return BackupPreferencesEntry.defaults(
        DateTime.now().toUtc().millisecondsSinceEpoch,
      );
    }
    return BackupPreferencesEntry(
      id: row.id,
      autoBackupEnabled: row.autoBackupEnabled,
      autoBackupIntervalHours: row.autoBackupIntervalHours,
      retentionCount: row.retentionCount,
      customDestinationDir: row.customDestinationDir,
      defaultEncrypt: row.defaultEncrypt,
      lastAutoBackupAtUtcMs: row.lastAutoBackupAtUtcMs,
      lastSuccessfulBackupAtUtcMs: row.lastSuccessfulBackupAtUtcMs,
      lastBackupError: row.lastBackupError,
      updatedAtUtcMs: row.updatedAtUtcMs,
    );
  }

  Future<void> savePreferences(BackupPreferencesEntry prefs) async {
    await _db
        .into(_db.backupPreferences)
        .insertOnConflictUpdate(
          BackupPreferencesCompanion.insert(
            id: prefs.id,
            autoBackupEnabled: Value(prefs.autoBackupEnabled),
            autoBackupIntervalHours: Value(prefs.autoBackupIntervalHours),
            retentionCount: Value(prefs.retentionCount),
            customDestinationDir: Value(prefs.customDestinationDir),
            defaultEncrypt: Value(prefs.defaultEncrypt),
            lastAutoBackupAtUtcMs: Value(prefs.lastAutoBackupAtUtcMs),
            lastSuccessfulBackupAtUtcMs: Value(
              prefs.lastSuccessfulBackupAtUtcMs,
            ),
            lastBackupError: Value(prefs.lastBackupError),
            updatedAtUtcMs: prefs.updatedAtUtcMs,
          ),
        );
  }

  Future<void> recordBackupHistory(BackupRecordEntry entry) async {
    await _db
        .into(_db.backupRecords)
        .insertOnConflictUpdate(
          BackupRecordsCompanion.insert(
            id: entry.id,
            backupKind: entry.backupKind,
            fileName: entry.fileName,
            filePath: Value(entry.filePath),
            isEncrypted: Value(entry.isEncrypted),
            isAutoBackup: Value(entry.isAutoBackup),
            schemaVersionAtCreation: entry.schemaVersionAtCreation,
            bundleFormatVersion: Value(entry.bundleFormatVersion),
            sizeBytes: Value(entry.sizeBytes),
            recordCount: Value(entry.recordCount),
            attachmentCount: Value(entry.attachmentCount),
            includedModulesJson: Value(jsonEncode(entry.includedModules)),
            manifestSha256: Value(entry.manifestSha256),
            status: Value(entry.status),
            failureReason: Value(entry.failureReason),
            notes: Value(entry.notes),
            createdAtUtcMs: entry.createdAtUtcMs,
            verifiedAtUtcMs: Value(entry.verifiedAtUtcMs),
          ),
        );
  }

  Future<List<BackupRecordEntry>> listBackupHistory({int limit = 50}) async {
    final rows =
        await (_db.select(_db.backupRecords)
              ..orderBy([
                (t) => OrderingTerm(
                  expression: t.createdAtUtcMs,
                  mode: OrderingMode.desc,
                ),
              ])
              ..limit(limit))
            .get();
    return rows.map(_mapRecordRow).toList(growable: false);
  }

  Future<List<BackupRecordEntry>> listAutoBackupsNewestFirst() async {
    final rows =
        await (_db.select(_db.backupRecords)
              ..where(
                (t) =>
                    t.isAutoBackup.equals(true) &
                    t.filePath.isNotNull() &
                    t.status.isNotValue('failed'),
              )
              ..orderBy([
                (t) => OrderingTerm(
                  expression: t.createdAtUtcMs,
                  mode: OrderingMode.desc,
                ),
              ]))
            .get();
    return rows.map(_mapRecordRow).toList(growable: false);
  }

  /// Captures a consistent read-only snapshot of all tables in [tableNames]
  /// inside one SQLite/Wasm transaction.
  Future<Map<String, List<Map<String, dynamic>>>> exportTablesSnapshot({
    required Set<String> tableNames,
  }) async {
    return _db.transaction(() async {
      final result = <String, List<Map<String, dynamic>>>{};
      for (final table in BackupBundleCodec.topologicalTableOrder) {
        if (!tableNames.contains(table)) {
          continue;
        }
        final exists = await _tableExists(table);
        if (!exists) {
          result[table] = const <Map<String, dynamic>>[];
          continue;
        }
        final rows = await _db.customSelect('SELECT * FROM "$table";').get();
        result[table] = rows
            .map((r) => Map<String, dynamic>.from(r.data))
            .toList(growable: false);
      }
      return result;
    });
  }

  /// Inspects how many bundle rows match existing live records by primary key
  /// without modifying the database.
  Future<({int existingConflicts, int newRecords})> inspectRestoreConflicts(
    BackupBundle bundle, {
    Set<BackupModuleCategory>? selectiveModules,
  }) async {
    return _db.transaction(() async {
      var conflicts = 0;
      var newRecords = 0;

      for (final table in BackupBundleCodec.topologicalTableOrder) {
        final owner = BackupBundleCodec.tableToModule[table]!;
        if (selectiveModules != null && !selectiveModules.contains(owner)) {
          continue;
        }
        final rows = bundle.tables[table];
        if (rows == null || rows.isEmpty) {
          continue;
        }
        if (!await _tableExists(table)) {
          newRecords += rows.length;
          continue;
        }

        final existingKeys = await _loadExistingKeySet(table);
        for (final row in rows) {
          final key = _extractCanonicalKey(table, row);
          if (key != null && existingKeys.contains(key)) {
            conflicts++;
          } else {
            newRecords++;
          }
        }
      }
      return (existingConflicts: conflicts, newRecords: newRecords);
    });
  }

  /// Applies a verified [bundle] atomically inside a single database
  /// transaction. Throws if any constraint, foreign key, or integrity check
  /// fails so SQLite rolls back automatically without leaving partial writes.
  Future<AppliedRestoreSummary> applyRestore({
    required BackupBundle bundle,
    required BackupRestoreMode mode,
    Set<BackupModuleCategory>? selectiveModules,
  }) async {
    return _db.transaction(() async {
      var inserted = 0;
      var updated = 0;
      var skipped = 0;

      final targetModules =
          selectiveModules ?? bundle.manifest.includedModules.toSet();

      if (mode == BackupRestoreMode.replaceAll) {
        // Delete in strict reverse topological order so child rows are removed
        // before parent rows cleanly under PRAGMA foreign_keys = ON.
        for (final table in BackupBundleCodec.topologicalTableOrder.reversed) {
          if (await _tableExists(table)) {
            await _db.customStatement('DELETE FROM "$table";');
          }
        }
      }

      for (final table in BackupBundleCodec.topologicalTableOrder) {
        final owner = BackupBundleCodec.tableToModule[table]!;
        if (mode == BackupRestoreMode.selectiveModules &&
            !targetModules.contains(owner)) {
          continue;
        }
        final rawRows = bundle.tables[table];
        if (rawRows == null || rawRows.isEmpty) {
          continue;
        }
        if (!await _tableExists(table)) {
          continue;
        }

        final validColumns = await _loadColumnNames(table);
        final orderedRows = BackupBundleCodec.orderRowsForForeignKeys(
          table,
          rawRows,
        );

        final existingTimestamps = mode == BackupRestoreMode.mergeUpdateNewer
            ? await _loadExistingUpdatedAtMap(table, validColumns)
            : const <String, int>{};
        final existingKeys = mode == BackupRestoreMode.replaceAll
            ? const <String>{}
            : await _loadExistingKeySet(table);

        for (final row in orderedRows) {
          for (final col in row.keys) {
            if (!validColumns.contains(col)) {
              throw BackupBundleException(
                'Row in "$table" contains unsupported column "$col".',
                failedComponent: 'restore.$table',
              );
            }
          }

          if (mode != BackupRestoreMode.replaceAll) {
            final key = _extractCanonicalKey(table, row);
            if (key != null && existingKeys.contains(key)) {
              if (mode == BackupRestoreMode.mergePreserveExisting) {
                skipped++;
                continue;
              }
              if (mode == BackupRestoreMode.selectiveModules) {
                if (table == 'calendar_preferences' ||
                    table == 'dashboard_preferences' ||
                    table == 'appearance_preferences' ||
                    table == 'achievement_preferences') {
                  await _upsertRow(table, row, validColumns);
                  updated++;
                } else {
                  skipped++;
                }
                continue;
              }
              if (mode == BackupRestoreMode.mergeUpdateNewer) {
                final incomingUpdated = (row['updated_at_utc_ms'] as num?)
                    ?.toInt();
                final currentUpdated = existingTimestamps[key];
                if (incomingUpdated == null ||
                    currentUpdated == null ||
                    incomingUpdated <= currentUpdated) {
                  skipped++;
                  continue;
                }
                await _upsertRow(table, row, validColumns);
                updated++;
                continue;
              }
            }
          }

          await _insertRow(table, row, validColumns);
          inserted++;
        }
      }

      // Rebuild FTS5 index deterministically from restored canonical `notes`.
      if (await _tableExists('notes') && await _tableExists('notes_fts')) {
        await _db.customStatement('DELETE FROM notes_fts;');
        await _db.customStatement(
          'INSERT INTO notes_fts(note_id, title, body) '
          'SELECT id, title, body FROM notes WHERE deleted_at_utc_ms IS NULL;',
        );
      }

      // Validate referential integrity and SQLite B-tree health before commit.
      final fkViolations = await _db
          .customSelect('PRAGMA foreign_key_check;')
          .get();
      if (fkViolations.isNotEmpty) {
        throw BackupBundleException(
          'Restored data failed foreign-key verification '
          '(${fkViolations.length} violation(s)). Transaction rolled back.',
          failedComponent: 'restore.foreign_key_check',
        );
      }

      final integrityRows = await _db
          .customSelect('PRAGMA integrity_check;')
          .get();
      final messages = integrityRows
          .map((r) => r.data.values.first?.toString() ?? '')
          .toList();
      final ok = messages.length == 1 && messages.first.toLowerCase() == 'ok';
      if (!ok) {
        throw BackupBundleException(
          'Database integrity check failed after staging restore: '
          '${messages.join('; ')}',
          failedComponent: 'restore.integrity_check',
        );
      }

      return AppliedRestoreSummary(
        insertedCount: inserted,
        updatedCount: updated,
        skippedCount: skipped,
      );
    });
  }

  /// Read-only database health & foreign-key diagnostic check.
  Future<DatabaseDiagnosticsSummary> runIntegrityDiagnostics({
    required Future<bool> Function(String storagePath) attachmentFileExists,
  }) async {
    final integrityRows = await _db
        .customSelect('PRAGMA integrity_check;')
        .get();
    final integrityMessages = integrityRows
        .map((r) => r.data.values.first?.toString() ?? '')
        .toList(growable: false);
    final integrityPassed =
        integrityMessages.length == 1 &&
        integrityMessages.first.toLowerCase() == 'ok';

    final fkRows = await _db.customSelect('PRAGMA foreign_key_check;').get();

    final counts = <String, int>{};
    for (final table in BackupBundleCodec.topologicalTableOrder) {
      if (!await _tableExists(table)) {
        continue;
      }
      final countRow = await _db
          .customSelect('SELECT COUNT(*) AS cnt FROM "$table";')
          .getSingle();
      counts[table] = countRow.read<int>('cnt');
    }

    final missingAttachments = <String>[];
    if (await _tableExists('attachments')) {
      final attachmentRows = await _db
          .customSelect('SELECT id, relative_storage_path FROM attachments;')
          .get();
      for (final row in attachmentRows) {
        final id = row.read<String>('id');
        final path = row.readNullable<String>('relative_storage_path');
        if (path != null &&
            path.isNotEmpty &&
            !path.startsWith('web://') &&
            !await attachmentFileExists(path)) {
          missingAttachments.add(id);
        }
      }
    }

    return DatabaseDiagnosticsSummary(
      integrityPassed: integrityPassed,
      integrityMessages: integrityMessages,
      foreignKeyViolationCount: fkRows.length,
      schemaVersion: _db.schemaVersion,
      tableCounts: counts,
      missingAttachmentIds: missingAttachments,
    );
  }

  void _assertAllowedTable(String tableName) {
    if (!BackupBundleCodec.allowedTableNames.contains(tableName)) {
      throw BackupBundleException(
        'Rejected unauthorized SQL table identifier "$tableName".',
        failedComponent: 'sql.allowlist',
      );
    }
  }

  Future<bool> _tableExists(String tableName) async {
    final rows = await _db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
          variables: [Variable.withString(tableName)],
        )
        .get();
    return rows.isNotEmpty;
  }

  Future<Set<String>> _loadColumnNames(String tableName) async {
    _assertAllowedTable(tableName);
    final rows = await _db
        .customSelect('PRAGMA table_info("$tableName");')
        .get();
    return rows.map((r) => r.read<String>('name')).toSet();
  }

  Future<Set<String>> _loadExistingKeySet(String tableName) async {
    _assertAllowedTable(tableName);
    final selectCols = switch (tableName) {
      'note_tags' => 'note_id, tag_id',
      'achievement_unlock_events' => 'achievement_key',
      _ => 'id',
    };
    final rows = await _db
        .customSelect('SELECT $selectCols FROM "$tableName";')
        .get();
    final keys = <String>{};
    for (final r in rows) {
      final k = _extractCanonicalKey(tableName, r.data);
      if (k != null) {
        keys.add(k);
      }
    }
    return keys;
  }

  Future<Map<String, int>> _loadExistingUpdatedAtMap(
    String tableName,
    Set<String> validColumns,
  ) async {
    _assertAllowedTable(tableName);
    if (!validColumns.contains('updated_at_utc_ms')) {
      return const <String, int>{};
    }
    final selectCols = switch (tableName) {
      'note_tags' => 'note_id, tag_id, updated_at_utc_ms',
      'achievement_unlock_events' => 'achievement_key, updated_at_utc_ms',
      _ => 'id, updated_at_utc_ms',
    };
    final rows = await _db
        .customSelect('SELECT $selectCols FROM "$tableName";')
        .get();
    final map = <String, int>{};
    for (final r in rows) {
      final k = _extractCanonicalKey(tableName, r.data);
      final ts = (r.data['updated_at_utc_ms'] as num?)?.toInt();
      if (k != null && ts != null) {
        map[k] = ts;
      }
    }
    return map;
  }

  String? _extractCanonicalKey(String tableName, Map<String, dynamic> row) {
    if (tableName == 'note_tags') {
      final noteId = row['note_id']?.toString();
      final tagId = row['tag_id']?.toString();
      if (noteId == null || tagId == null) {
        return null;
      }
      return '$noteId::$tagId';
    }
    if (tableName == 'achievement_unlock_events') {
      return row['achievement_key']?.toString();
    }
    return row['id']?.toString();
  }

  Future<void> _insertRow(
    String tableName,
    Map<String, dynamic> row,
    Set<String> validColumns,
  ) async {
    _assertAllowedTable(tableName);
    final cols = row.keys.where(validColumns.contains).toList(growable: false);
    if (cols.isEmpty) {
      return;
    }
    final colList = cols.map((c) => '"$c"').join(', ');
    final placeholders = List<String>.filled(cols.length, '?').join(', ');
    final args = cols.map((c) => _toSqlArg(row[c])).toList(growable: false);
    await _db.customStatement(
      'INSERT INTO "$tableName" ($colList) VALUES ($placeholders);',
      args,
    );
  }

  Future<void> _upsertRow(
    String tableName,
    Map<String, dynamic> row,
    Set<String> validColumns,
  ) async {
    _assertAllowedTable(tableName);
    final cols = row.keys.where(validColumns.contains).toList(growable: false);
    if (cols.isEmpty) {
      return;
    }
    final colList = cols.map((c) => '"$c"').join(', ');
    final placeholders = List<String>.filled(cols.length, '?').join(', ');
    final args = cols.map((c) => _toSqlArg(row[c])).toList(growable: false);
    await _db.customStatement(
      'INSERT OR REPLACE INTO "$tableName" ($colList) VALUES ($placeholders);',
      args,
    );
  }

  Object? _toSqlArg(Object? value) {
    if (value == null) {
      return null;
    }
    if (value is bool) {
      return value ? 1 : 0;
    }
    if (value is String || value is int || value is num || value is List<int>) {
      return value;
    }
    return value.toString();
  }

  BackupRecordEntry _mapRecordRow(BackupRecord row) {
    List<String> modules = const <String>[];
    try {
      final decoded = jsonDecode(row.includedModulesJson);
      if (decoded is List) {
        modules = decoded.map((e) => e.toString()).toList(growable: false);
      }
    } catch (_) {}
    return BackupRecordEntry(
      id: row.id,
      backupKind: row.backupKind,
      fileName: row.fileName,
      filePath: row.filePath,
      isEncrypted: row.isEncrypted,
      isAutoBackup: row.isAutoBackup,
      schemaVersionAtCreation: row.schemaVersionAtCreation,
      bundleFormatVersion: row.bundleFormatVersion,
      sizeBytes: row.sizeBytes,
      recordCount: row.recordCount,
      attachmentCount: row.attachmentCount,
      includedModules: modules,
      manifestSha256: row.manifestSha256,
      status: row.status,
      failureReason: row.failureReason,
      notes: row.notes,
      createdAtUtcMs: row.createdAtUtcMs,
      verifiedAtUtcMs: row.verifiedAtUtcMs,
    );
  }
}
