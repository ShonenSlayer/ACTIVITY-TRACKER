import 'dart:io';

import 'package:path/path.dart' as p;

import '../../domain/services/backup_bundle_codec.dart';
import '../database/app_database.dart';
import '../database/connection/db_connection_native.dart';
import 'backup_file_adapter.dart';

/// Native filesystem implementation using temporary output + flush + atomic
/// rename (`File.renameSync`), traversal validation, and `VACUUM INTO` snapshots.
class NativeBackupFileAdapter implements BackupFileAdapter {
  NativeBackupFileAdapter({String? baseDirectoryPath})
    : _defaultDir = p.normalize(
        baseDirectoryPath ??
            p.join(resolveDefaultNativeDataDirectory(), 'alt_backups'),
      );

  final String _defaultDir;

  @override
  bool get supportsLocalBackupDirectory => true;

  @override
  bool get supportsDatabaseSnapshot => true;

  @override
  bool get supportsBrowserDownload => false;

  @override
  String get platformDescription =>
      'Native local filesystem (${Platform.operatingSystem})';

  @override
  String get defaultDirectoryPath => _defaultDir;

  @override
  Future<BackupWriteOutcome> writeBackupText({
    required String fileName,
    required String content,
    String? targetDirectory,
    bool triggerDownload = true,
    String mimeType = 'application/json',
  }) async {
    final safeName = _sanitizeFileName(fileName);
    final dirPath = _resolveDirectory(targetDirectory);
    final dir = Directory(dirPath);
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    restrictPrivatePathPermissions(dir, isDirectory: true);

    final finalPath = _containedPath(dirPath, safeName);
    final tempPath =
        '$finalPath.part.$pid.${DateTime.now().microsecondsSinceEpoch}';
    final tempFile = File(tempPath);

    try {
      tempFile.writeAsStringSync(content, flush: true);
      restrictPrivatePathPermissions(tempFile);

      final writtenBytes = tempFile.lengthSync();
      if (writtenBytes == 0 && content.isNotEmpty) {
        throw const FileSystemException(
          'Backup write produced an empty temporary file.',
        );
      }

      final targetFile = File(finalPath);
      if (targetFile.existsSync()) {
        targetFile.deleteSync();
      }
      tempFile.renameSync(finalPath);
      restrictPrivatePathPermissions(File(finalPath));

      return BackupWriteOutcome(
        fileName: safeName,
        sizeBytes: writtenBytes,
        savedFilePath: finalPath,
      );
    } catch (_) {
      if (tempFile.existsSync()) {
        try {
          tempFile.deleteSync();
        } catch (_) {}
      }
      rethrow;
    }
  }

  @override
  Future<String> readBackupText(String filePathOrToken) async {
    final normalized = p.normalize(filePathOrToken.trim());
    if (normalized.isEmpty || normalized.contains('\u0000')) {
      throw const FileSystemException(
        'Backup file path cannot be empty or invalid.',
      );
    }
    final file = File(normalized);
    if (!file.existsSync()) {
      throw FileSystemException('Backup file not found', normalized);
    }
    final len = file.lengthSync();
    if (len > BackupBundleCodec.maxBundleBytes) {
      throw FileSystemException(
        'Backup file exceeds 64 MB maximum safe read limit ($len bytes).',
      );
    }
    return file.readAsString();
  }

  @override
  Future<BackupWriteOutcome> writeSqliteSnapshot({
    required AppDatabase db,
    required String fileName,
    String? targetDirectory,
    String? hexKey256,
    bool requireEncryptedOutput = false,
  }) async {
    final safeName = _sanitizeFileName(fileName);
    final dirPath = _resolveDirectory(targetDirectory);
    final dir = Directory(dirPath);
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    restrictPrivatePathPermissions(dir, isDirectory: true);

    final finalPath = _containedPath(dirPath, safeName);
    final tempPath =
        '$finalPath.part.$pid.${DateTime.now().microsecondsSinceEpoch}';
    final tempFile = File(tempPath);

    try {
      await createNativePreMigrationBackup(
        db,
        tempFile,
        hexKey256: hexKey256,
        requireEncryptedOutput: requireEncryptedOutput,
      );
      if (!tempFile.existsSync()) {
        throw FileSystemException(
          'SQLite snapshot did not produce an output file.',
          tempPath,
        );
      }
      final bytes = tempFile.lengthSync();
      if (bytes <= 0) {
        throw FileSystemException('SQLite snapshot is empty.', tempPath);
      }
      final targetFile = File(finalPath);
      if (targetFile.existsSync()) {
        secureDeleteFile(targetFile);
      }
      tempFile.renameSync(finalPath);
      restrictPrivatePathPermissions(File(finalPath));
      return BackupWriteOutcome(
        fileName: safeName,
        sizeBytes: bytes,
        savedFilePath: finalPath,
      );
    } catch (_) {
      if (tempFile.existsSync()) {
        try {
          secureDeleteFile(tempFile);
        } catch (_) {}
      }
      rethrow;
    }
  }

  @override
  Future<List<BackupRetentionDeletion>> enforceAutoBackupRetention({
    required List<String> autoBackupPathsOrderedNewestFirst,
    required int keepCount,
    required Set<String> protectedPaths,
  }) async {
    final normalizedKeep = keepCount < 1 ? 1 : keepCount;
    if (autoBackupPathsOrderedNewestFirst.length <= normalizedKeep) {
      return const <BackupRetentionDeletion>[];
    }

    final results = <BackupRetentionDeletion>[];
    // Index 0 is the most recent auto backup and is never removed even if
    // keepCount is 1.
    for (
      var i = normalizedKeep;
      i < autoBackupPathsOrderedNewestFirst.length;
      i++
    ) {
      final candidate = p.normalize(autoBackupPathsOrderedNewestFirst[i]);
      if (protectedPaths.contains(candidate)) {
        continue;
      }
      final file = File(candidate);
      if (file.existsSync()) {
        try {
          file.deleteSync();
          results.add(BackupRetentionDeletion(path: candidate, deleted: true));
        } catch (_) {
          results.add(BackupRetentionDeletion(path: candidate, deleted: false));
        }
      }
    }
    return results;
  }

  @override
  Future<bool> fileExists(String path) async {
    if (path.trim().isEmpty) {
      return false;
    }
    return File(p.normalize(path)).existsSync();
  }

  @override
  Future<int?> fileSizeBytes(String path) async {
    if (path.trim().isEmpty) {
      return null;
    }
    final file = File(p.normalize(path));
    if (!file.existsSync()) {
      return null;
    }
    return file.lengthSync();
  }

  String _resolveDirectory(String? targetDirectory) {
    final trimmed = targetDirectory?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return _defaultDir;
    }
    return p.normalize(trimmed);
  }

  String _sanitizeFileName(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty ||
        trimmed.contains('..') ||
        trimmed.contains('/') ||
        trimmed.contains('\\') ||
        trimmed.contains(':') ||
        trimmed.contains('\u0000')) {
      throw ArgumentError.value(raw, 'fileName', 'Unsafe backup file name.');
    }
    return trimmed;
  }

  String _containedPath(String baseDir, String fileName) {
    final canonicalBase = p.canonicalize(baseDir);
    final candidate = p.canonicalize(p.join(canonicalBase, fileName));
    if (!p.isWithin(canonicalBase, candidate)) {
      throw StateError('Resolved backup path escapes destination directory.');
    }
    return candidate;
  }
}

BackupFileAdapter createPlatformBackupFileAdapter({
  String? baseDirectoryPath,
}) => NativeBackupFileAdapter(baseDirectoryPath: baseDirectoryPath);
