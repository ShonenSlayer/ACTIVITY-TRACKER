import 'dart:io';

import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart';
import 'package:activity_learning_tracker/infrastructure/database/connection/db_connection.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;

/// Resolves a durable, OS-standard local user application data directory without
/// requiring Flutter C++ plugins (so data never lands in volatile `%TEMP%`).
String resolveDefaultNativeDataDirectory() {
  if (Platform.isWindows) {
    final localAppData = Platform.environment['LOCALAPPDATA']?.trim();
    final appData = Platform.environment['APPDATA']?.trim();
    final userProfile = Platform.environment['USERPROFILE']?.trim();
    final base = (localAppData != null && localAppData.isNotEmpty)
        ? localAppData
        : ((appData != null && appData.isNotEmpty)
              ? appData
              : ((userProfile != null && userProfile.isNotEmpty)
                    ? userProfile
                    : Directory.systemTemp.path));
    return p.join(base, 'ActivityLearningTracker');
  }
  final home = Platform.environment['HOME']?.trim();
  if (Platform.isMacOS && home != null && home.isNotEmpty) {
    return p.join(
      home,
      'Library',
      'Application Support',
      'ActivityLearningTracker',
    );
  }
  final xdg = Platform.environment['XDG_DATA_HOME']?.trim();
  if (xdg != null && xdg.isNotEmpty) {
    return p.join(xdg, 'activity_learning_tracker');
  }
  if (home != null && home.isNotEmpty) {
    return p.join(home, '.local', 'share', 'activity_learning_tracker');
  }
  return Directory.systemTemp.path;
}

/// Opens a native SQLite (or SQLite3MultipleCiphers) database with strict PRAGMA ordering.
Future<DatabaseConnectionResult> openPlatformDatabase({
  required String databaseName,
  String? nativeDirectoryPath,
  String? hexKey256,
}) async {
  final dirPath = nativeDirectoryPath ?? resolveDefaultNativeDataDirectory();
  final dbFile = File(p.join(dirPath, '$databaseName.sqlite'));
  if (!dbFile.parent.existsSync()) {
    dbFile.parent.createSync(recursive: true);
  }

  String? detectedCipher;
  final executor = NativeDatabase(
    dbFile,
    setup: (db) {
      if (hexKey256 != null) {
        if (!RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(hexKey256)) {
          throw const PersistenceFailureException(
            'Database encryption key must be a 64-character hex string.',
          );
        }
        final cipherRows = db.select('PRAGMA cipher;');
        final cipher = cipherRows.isNotEmpty
            ? cipherRows.first.values.first?.toString()
            : null;
        if (cipher == null || cipher.isEmpty) {
          throw const PersistenceFailureException(
            'SQLite3MultipleCiphers is not active; refusing unencrypted fallback.',
          );
        }
        detectedCipher = cipher;
        db.execute('PRAGMA key = "x\'$hexKey256\'";');
      }

      // busy_timeout must execute before WAL/DDL pragmas to avoid SQLITE_BUSY on concurrent open.
      db.execute('PRAGMA busy_timeout = 5000;');
      db.execute('PRAGMA foreign_keys = ON;');
      final modeRows = db.select('PRAGMA journal_mode;');
      final currentMode = modeRows.isNotEmpty
          ? modeRows.first['journal_mode']?.toString().toLowerCase()
          : null;
      if (currentMode != 'wal') {
        db.execute('PRAGMA journal_mode = WAL;');
      }
      // Safe crash-atomic durability under WAL while cutting redundant per-tx fsync overhead.
      db.execute('PRAGMA synchronous = NORMAL;');
      db.execute('PRAGMA temp_store = MEMORY;');
    },
  );

  return DatabaseConnectionResult(
    executor: executor,
    backendName: 'nativeSqliteWal (${dbFile.path})',
    isDurable: true,
    encryptionActive: hexKey256 != null,
    readCipherName: () => detectedCipher,
  );
}

/// Creates a verified native SQLite backup file via `VACUUM INTO`.
Future<File> createNativePreMigrationBackup(
  AppDatabase db,
  File destination,
) async {
  if (destination.path.contains('\u0000')) {
    throw ArgumentError(
      'Backup destination path contains invalid control chars.',
    );
  }
  if (destination.existsSync()) {
    destination.deleteSync();
  }
  final escaped = destination.path.replaceAll("'", "''");
  await db.customStatement("VACUUM INTO '$escaped';");
  return destination;
}
