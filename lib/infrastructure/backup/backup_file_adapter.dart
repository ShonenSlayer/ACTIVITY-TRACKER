import '../database/app_database.dart';
import 'backup_file_stub.dart'
    if (dart.library.io) 'backup_file_native.dart'
    if (dart.library.js_interop) 'backup_file_web.dart'
    as impl;

/// Outcome returned after persisting or downloading a backup/export artifact.
class BackupWriteOutcome {
  const BackupWriteOutcome({
    required this.fileName,
    required this.sizeBytes,
    this.savedFilePath,
    this.browserDownloaded = false,
    this.inMemoryCacheKey,
  });

  final String fileName;
  final int sizeBytes;
  final String? savedFilePath;
  final bool browserDownloaded;
  final String? inMemoryCacheKey;
}

/// Describes a deleted old auto-backup entry pruned by retention rules.
class BackupRetentionDeletion {
  const BackupRetentionDeletion({required this.path, required this.deleted});

  final String path;
  final bool deleted;
}

/// Platform abstraction for safe atomic backup file writes, snapshot creation,
/// browser download triggers, and local auto-backup retention cleanup.
abstract class BackupFileAdapter {
  bool get supportsLocalBackupDirectory;
  bool get supportsDatabaseSnapshot;
  bool get supportsBrowserDownload;
  String get platformDescription;
  String get defaultDirectoryPath;

  Future<BackupWriteOutcome> writeBackupText({
    required String fileName,
    required String content,
    String? targetDirectory,
    bool triggerDownload = true,
    String mimeType = 'application/json',
  });

  Future<String> readBackupText(String filePathOrToken);

  Future<BackupWriteOutcome> writeSqliteSnapshot({
    required AppDatabase db,
    required String fileName,
    String? targetDirectory,
    String? hexKey256,
    bool requireEncryptedOutput = false,
  });

  Future<List<BackupRetentionDeletion>> enforceAutoBackupRetention({
    required List<String> autoBackupPathsOrderedNewestFirst,
    required int keepCount,
    required Set<String> protectedPaths,
  });

  Future<bool> fileExists(String path);
  Future<int?> fileSizeBytes(String path);
}

BackupFileAdapter createBackupFileAdapter({String? baseDirectoryPath}) =>
    impl.createPlatformBackupFileAdapter(baseDirectoryPath: baseDirectoryPath);
