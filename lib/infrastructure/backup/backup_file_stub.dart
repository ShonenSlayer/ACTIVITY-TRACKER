import 'dart:convert';

import '../database/app_database.dart';
import 'backup_file_adapter.dart';

/// Fallback in-memory adapter used only when neither `dart:io` nor
/// `dart:js_interop` is available.
class StubBackupFileAdapter implements BackupFileAdapter {
  final Map<String, String> _files = <String, String>{};

  @override
  bool get supportsLocalBackupDirectory => false;

  @override
  bool get supportsDatabaseSnapshot => false;

  @override
  bool get supportsBrowserDownload => false;

  @override
  String get platformDescription => 'In-memory stub';

  @override
  String get defaultDirectoryPath => 'memory://backups';

  @override
  Future<BackupWriteOutcome> writeBackupText({
    required String fileName,
    required String content,
    String? targetDirectory,
    bool triggerDownload = true,
    String mimeType = 'application/json',
  }) async {
    final key = 'memory://$fileName';
    _files[key] = content;
    return BackupWriteOutcome(
      fileName: fileName,
      sizeBytes: utf8.encode(content).length,
      savedFilePath: key,
      inMemoryCacheKey: key,
    );
  }

  @override
  Future<String> readBackupText(String filePathOrToken) async {
    final data = _files[filePathOrToken];
    if (data == null) {
      throw StateError(
        'Backup "$filePathOrToken" not found in memory adapter.',
      );
    }
    return data;
  }

  @override
  Future<BackupWriteOutcome> writeSqliteSnapshot({
    required AppDatabase db,
    required String fileName,
    String? targetDirectory,
    String? hexKey256,
    bool requireEncryptedOutput = false,
  }) async {
    throw UnsupportedError('Database snapshot is unavailable in stub mode.');
  }

  @override
  Future<List<BackupRetentionDeletion>> enforceAutoBackupRetention({
    required List<String> autoBackupPathsOrderedNewestFirst,
    required int keepCount,
    required Set<String> protectedPaths,
  }) async => const <BackupRetentionDeletion>[];

  @override
  Future<bool> fileExists(String path) async => _files.containsKey(path);

  @override
  Future<int?> fileSizeBytes(String path) async =>
      _files[path] == null ? null : utf8.encode(_files[path]!).length;
}

BackupFileAdapter createPlatformBackupFileAdapter({
  String? baseDirectoryPath,
}) => StubBackupFileAdapter();
