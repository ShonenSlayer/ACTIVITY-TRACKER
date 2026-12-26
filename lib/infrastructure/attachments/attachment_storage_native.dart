import 'dart:io';

import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/validation/input_validators.dart';
import 'package:activity_learning_tracker/infrastructure/attachments/attachment_storage_adapter.dart';
import 'package:activity_learning_tracker/infrastructure/database/connection/db_connection_native.dart';
import 'package:path/path.dart' as p;

AttachmentStorageAdapter createPlatformAttachmentStorage({
  String? nativeBaseDirectory,
}) => NativeAttachmentStorageAdapter(baseDirectoryPath: nativeBaseDirectory);

/// Native filesystem attachment store enforcing canonical root-path containment
/// against traversal and keeping large reads capped.
final class NativeAttachmentStorageAdapter implements AttachmentStorageAdapter {
  NativeAttachmentStorageAdapter({String? baseDirectoryPath})
    : _baseDirPath = p.normalize(
        baseDirectoryPath ??
            p.join(resolveDefaultNativeDataDirectory(), 'alt_attachments'),
      );

  final String _baseDirPath;

  @override
  bool get supportsLocalDiskFiles => true;

  File _resolveSafeFile(String relativeStoragePath) {
    final safeRel = InputValidators.validateSafeRelativeStoragePath(
      relativeStoragePath,
    );
    final root = p.canonicalize(_baseDirPath);
    final candidate = p.canonicalize(p.join(root, safeRel));
    if (!p.isWithin(root, candidate)) {
      throw const SecurityValidationException(
        'Resolved attachment path escapes local attachment root.',
      );
    }
    return File(candidate);
  }

  @override
  Future<bool> storeBytes({
    required String relativeStoragePath,
    required List<int> bytes,
  }) async {
    if (bytes.length > InputValidators.maxAttachmentBytes) {
      throw const SecurityValidationException(
        'Attachment exceeds 25 MiB size limit.',
      );
    }
    final file = _resolveSafeFile(relativeStoragePath);
    await file.parent.create(recursive: true);
    restrictPrivatePathPermissions(file.parent, isDirectory: true);
    await file.writeAsBytes(bytes, flush: true);
    restrictPrivatePathPermissions(file);
    return true;
  }

  @override
  Future<bool?> fileExists(String relativeStoragePath) async {
    final file = _resolveSafeFile(relativeStoragePath);
    return file.existsSync();
  }

  @override
  Future<List<int>?> readBytes(String relativeStoragePath) async {
    final file = _resolveSafeFile(relativeStoragePath);
    if (!file.existsSync()) {
      return null;
    }
    final len = file.lengthSync();
    if (len > InputValidators.maxAttachmentBytes) {
      throw const SecurityValidationException(
        'Attachment exceeds safe in-memory read cap (25 MiB).',
      );
    }
    return file.readAsBytes();
  }

  @override
  Future<void> deleteFile(String relativeStoragePath) async {
    final file = _resolveSafeFile(relativeStoragePath);
    if (file.existsSync()) {
      file.deleteSync();
    }
  }
}
