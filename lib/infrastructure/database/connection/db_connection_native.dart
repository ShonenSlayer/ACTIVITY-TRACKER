import 'dart:io';

import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart';
import 'package:activity_learning_tracker/infrastructure/database/connection/db_connection.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;

/// Restricts permissions on private DB/key/backup paths to owner-only on POSIX hosts.
void restrictPrivatePathPermissions(
  FileSystemEntity entity, {
  bool isDirectory = false,
}) {
  if (Platform.isWindows || !entity.existsSync()) {
    return;
  }
  try {
    Process.runSync('chmod', <String>[
      isDirectory ? '700' : '600',
      entity.path,
    ]);
  } catch (_) {}
}

/// Overwrites file bytes with zeroes and removes optional `-wal`/`-shm` sidecars
/// before unlinking sensitive plaintext staging or rollback files.
void secureDeleteFile(File file) {
  final wal = File('${file.path}-wal');
  final shm = File('${file.path}-shm');
  for (final sidecar in <File>[wal, shm]) {
    if (sidecar.existsSync()) {
      _overwriteAndUnlink(sidecar);
    }
  }
  if (file.existsSync()) {
    _overwriteAndUnlink(file);
  }
}

void _overwriteAndUnlink(File file) {
  try {
    final len = file.lengthSync();
    if (len > 0) {
      final raf = file.openSync(mode: FileMode.write);
      try {
        raf.setPositionSync(0);
        const chunkSize = 65536;
        final zeroChunk = List<int>.filled(chunkSize, 0);
        var remaining = len;
        while (remaining > 0) {
          final toWrite = remaining > chunkSize ? chunkSize : remaining;
          raf.writeFromSync(
            toWrite == chunkSize ? zeroChunk : List<int>.filled(toWrite, 0),
          );
          remaining -= toWrite;
        }
        raf.flushSync();
      } finally {
        raf.closeSync();
      }
    }
  } catch (_) {}
  if (file.existsSync()) {
    file.deleteSync();
  }
}

/// Resolves a durable, OS-standard local user application data directory without
/// requiring Flutter C++ plugins (never falls back to volatile OS temp directories).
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
                    : null));
    if (base == null) {
      throw const PersistenceFailureException(
        'Unable to resolve a durable Windows local data directory from environment variables; refusing temp fallback.',
      );
    }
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
  throw const PersistenceFailureException(
    'Unable to resolve a durable local application data directory from environment variables; refusing temp fallback.',
  );
}

/// Opens a native SQLite (or SQLite3MultipleCiphers) database with strict PRAGMA ordering.
Future<DatabaseConnectionResult> openPlatformDatabase({
  required String databaseName,
  String? nativeDirectoryPath,
  String? hexKey256,
  bool requireEncryption = false,
}) async {
  final dirPath = nativeDirectoryPath ?? resolveDefaultNativeDataDirectory();
  final dbFile = File(p.join(dirPath, '$databaseName.sqlite'));
  final metaFile = File(p.join(dirPath, '$databaseName.keymeta.json'));
  if (!dbFile.parent.existsSync()) {
    dbFile.parent.createSync(recursive: true);
  }
  restrictPrivatePathPermissions(dbFile.parent, isDirectory: true);

  if (requireEncryption && (hexKey256 == null || hexKey256.isEmpty)) {
    throw const PersistenceFailureException(
      'Database encryption key is required; refusing unencrypted fallback.',
    );
  }
  if (hexKey256 == null && metaFile.existsSync()) {
    throw const PersistenceFailureException(
      'Encrypted key metadata exists; refusing unencrypted database open.',
    );
  }
  if (hexKey256 == null &&
      dbFile.existsSync() &&
      dbFile.lengthSync() > 0 &&
      !hasPlaintextSqliteHeader(dbFile)) {
    throw const PersistenceFailureException(
      'Existing database is encrypted or non-plaintext; refusing keyless open.',
    );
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

/// Creates a verified native SQLite backup file via `VACUUM INTO`, encrypting
/// the snapshot cleanly with `sqlite3mc` whenever [hexKey256] or
/// [requireEncryptedOutput] is active and failing closed on plaintext leakage.
Future<File> createNativePreMigrationBackup(
  AppDatabase db,
  File destination, {
  String? hexKey256,
  bool requireEncryptedOutput = false,
}) async {
  if (destination.path.contains('\u0000')) {
    throw ArgumentError(
      'Backup destination path contains invalid control chars.',
    );
  }
  if (requireEncryptedOutput &&
      (hexKey256 == null ||
          !RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(hexKey256))) {
    throw const PersistenceFailureException(
      'Encrypted database snapshot requires a valid 256-bit hex key; refusing plaintext fallback.',
    );
  }
  if (hexKey256 != null && !RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(hexKey256)) {
    throw const PersistenceFailureException(
      'Database snapshot encryption key must be a 64-character hex string.',
    );
  }
  if (destination.existsSync()) {
    secureDeleteFile(destination);
  }
  if (!destination.parent.existsSync()) {
    destination.parent.createSync(recursive: true);
  }
  restrictPrivatePathPermissions(destination.parent, isDirectory: true);

  if (hexKey256 != null) {
    // Attempt VACUUM INTO on encrypted handle and strictly verify whether
    // sqlite3mc wrote encrypted bytes (not a plaintext SQLite header).
    final escaped = destination.path.replaceAll("'", "''");
    await db.customStatement("VACUUM INTO '$escaped';");
    if (!destination.existsSync() || destination.lengthSync() == 0) {
      throw const PersistenceFailureException(
        'Encrypted VACUUM INTO snapshot did not produce an output file.',
      );
    }
    if (hasPlaintextSqliteHeader(destination)) {
      // VACUUM INTO wrote unencrypted pages; immediately overwrite/delete and fail closed
      // unless rekey is applied — never retain plaintext snapshot on encrypted workspace.
      secureDeleteFile(destination);
      throw const PersistenceFailureException(
        'VACUUM INTO emitted a plaintext SQLite header; deleted unsafe snapshot and aborted.',
      );
    }
    restrictPrivatePathPermissions(destination);
    return destination;
  }

  final escaped = destination.path.replaceAll("'", "''");
  await db.customStatement("VACUUM INTO '$escaped';");
  restrictPrivatePathPermissions(destination);
  return destination;
}

/// Returns `true` if [file] starts with standard unencrypted `SQLite format 3\0` header bytes.
bool hasPlaintextSqliteHeader(File file) {
  if (!file.existsSync() || file.lengthSync() < 16) return false;
  const header = <int>[
    0x53, 0x51, 0x4C, 0x69, 0x74, 0x65, 0x20, 0x66, //
    0x6F, 0x72, 0x6D, 0x61, 0x74, 0x20, 0x33, 0x00,
  ];
  final raf = file.openSync(mode: FileMode.read);
  try {
    final bytes = raf.readSync(header.length);
    if (bytes.length < header.length) return false;
    for (var i = 0; i < header.length; i++) {
      if (bytes[i] != header[i]) return false;
    }
    return true;
  } finally {
    raf.closeSync();
  }
}
