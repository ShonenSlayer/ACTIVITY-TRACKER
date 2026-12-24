import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import '../database/app_database.dart';
import 'backup_file_adapter.dart';

@JS('Blob')
extension type _JsBlob._(JSObject _) implements JSObject {
  external factory _JsBlob(JSArray<JSAny> parts, _BlobPropertyBag options);
}

extension type _BlobPropertyBag._(JSObject _) implements JSObject {
  external factory _BlobPropertyBag({String type});
}

@JS('URL.createObjectURL')
external String _createObjectUrl(_JsBlob blob);

@JS('URL.revokeObjectURL')
external void _revokeObjectUrl(String url);

@JS('document.createElement')
external _HtmlElement _createElement(String tag);

@JS('document.body')
external _HtmlElement? get _documentBody;

extension type _HtmlElement._(JSObject _) implements JSObject {
  external void setAttribute(String name, String value);
  external void appendChild(_HtmlElement child);
  external void click();
  external void remove();
}

/// Web/PWA implementation that triggers browser file downloads via Blob URLs
/// and caches created backup strings inside the active session for immediate
/// verification or copy-out recovery.
class WebBackupFileAdapter implements BackupFileAdapter {
  final Map<String, String> _sessionCache = <String, String>{};

  @override
  bool get supportsLocalBackupDirectory => false;

  @override
  bool get supportsDatabaseSnapshot => false;

  @override
  bool get supportsBrowserDownload => true;

  @override
  String get platformDescription =>
      'Web browser (Blob download & paste/upload)';

  @override
  String get defaultDirectoryPath => 'Browser Downloads';

  @override
  Future<BackupWriteOutcome> writeBackupText({
    required String fileName,
    required String content,
    String? targetDirectory,
    bool triggerDownload = true,
    String mimeType = 'application/json',
  }) async {
    final safeName = _sanitizeName(fileName);
    final bytes = Uint8List.fromList(utf8.encode(content));
    final cacheKey = 'web://$safeName';
    _sessionCache[cacheKey] = content;

    var downloaded = false;
    if (triggerDownload) {
      downloaded = _triggerBrowserDownload(
        fileName: safeName,
        bytes: bytes,
        mimeType: mimeType,
      );
    }

    return BackupWriteOutcome(
      fileName: safeName,
      sizeBytes: bytes.length,
      browserDownloaded: downloaded,
      inMemoryCacheKey: cacheKey,
    );
  }

  @override
  Future<String> readBackupText(String filePathOrToken) async {
    final cached = _sessionCache[filePathOrToken];
    if (cached != null) {
      return cached;
    }
    throw UnsupportedError(
      'Direct filesystem path reads are unavailable in Web browsers. '
      'Paste or upload the backup file content directly.',
    );
  }

  @override
  Future<BackupWriteOutcome> writeSqliteSnapshot({
    required AppDatabase db,
    required String fileName,
    String? targetDirectory,
    String? hexKey256,
    bool requireEncryptedOutput = false,
  }) async {
    throw UnsupportedError(
      'Raw SQLite VACUUM INTO file snapshots are only available on native desktop/mobile builds. '
      'Use Full Application Backup (.altbak) on Web.',
    );
  }

  @override
  Future<List<BackupRetentionDeletion>> enforceAutoBackupRetention({
    required List<String> autoBackupPathsOrderedNewestFirst,
    required int keepCount,
    required Set<String> protectedPaths,
  }) async => const <BackupRetentionDeletion>[];

  @override
  Future<bool> fileExists(String path) async => _sessionCache.containsKey(path);

  @override
  Future<int?> fileSizeBytes(String path) async {
    final content = _sessionCache[path];
    if (content == null) {
      return null;
    }
    return utf8.encode(content).length;
  }

  bool _triggerBrowserDownload({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  }) {
    try {
      final blob = _JsBlob(
        <JSAny>[bytes.toJS].toJS,
        _BlobPropertyBag(type: mimeType),
      );
      final url = _createObjectUrl(blob);
      final anchor = _createElement('a');
      anchor.setAttribute('href', url);
      anchor.setAttribute('download', fileName);
      anchor.setAttribute('style', 'display:none');
      _documentBody?.appendChild(anchor);
      anchor.click();
      anchor.remove();
      _revokeObjectUrl(url);
      return true;
    } catch (_) {
      return false;
    }
  }

  String _sanitizeName(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty ||
        trimmed.contains('..') ||
        trimmed.contains('/') ||
        trimmed.contains('\\') ||
        trimmed.contains('\u0000')) {
      throw ArgumentError.value(raw, 'fileName', 'Unsafe download file name.');
    }
    return trimmed;
  }
}

BackupFileAdapter createPlatformBackupFileAdapter({
  String? baseDirectoryPath,
}) => WebBackupFileAdapter();
