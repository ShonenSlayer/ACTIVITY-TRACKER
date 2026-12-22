import 'package:activity_learning_tracker/infrastructure/attachments/attachment_storage_adapter.dart';

AttachmentStorageAdapter createPlatformAttachmentStorage({
  String? nativeBaseDirectory,
}) => const _WebMetadataOnlyAttachmentStorage();

final class _WebMetadataOnlyAttachmentStorage
    implements AttachmentStorageAdapter {
  const _WebMetadataOnlyAttachmentStorage();

  @override
  bool get supportsLocalDiskFiles => false;

  @override
  Future<bool> storeBytes({
    required String relativeStoragePath,
    required List<int> bytes,
  }) async => false;

  @override
  Future<bool?> fileExists(String relativeStoragePath) async => null;

  @override
  Future<List<int>?> readBytes(String relativeStoragePath) async => null;

  @override
  Future<void> deleteFile(String relativeStoragePath) async {}
}
