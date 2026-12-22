import 'package:activity_learning_tracker/infrastructure/attachments/attachment_storage_stub.dart'
    if (dart.library.io) 'package:activity_learning_tracker/infrastructure/attachments/attachment_storage_native.dart';

/// Platform-neutral attachment file store interface (native filesystem vs Web metadata fallback).
abstract interface class AttachmentStorageAdapter {
  bool get supportsLocalDiskFiles;

  /// Persists raw validated bytes under an internal sanitized relative path inside the
  /// app-private attachment root, returning `true` when written to local disk.
  Future<bool> storeBytes({
    required String relativeStoragePath,
    required List<int> bytes,
  });

  /// Verifies whether the backing file still exists on local disk (`null` when disk storage unavailable).
  Future<bool?> fileExists(String relativeStoragePath);

  /// Reads raw bytes safely from local disk if available and size-bounded (`null` if missing/unsupported).
  Future<List<int>?> readBytes(String relativeStoragePath);

  /// Deletes a stored attachment file cleanly without affecting unrelated files.
  Future<void> deleteFile(String relativeStoragePath);
}

AttachmentStorageAdapter createAttachmentStorageAdapter({
  String? nativeBaseDirectory,
}) => createPlatformAttachmentStorage(nativeBaseDirectory: nativeBaseDirectory);
