import 'dart:convert';

import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/validation/input_validators.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show Uint8List, kIsWeb;
import 'package:flutter/services.dart'
    show MissingPluginException, PlatformException;
import 'package:path/path.dart' as p;

/// Validated file payload returned by [PlatformFilePickerAdapter].
final class PickedFilePayload {
  const PickedFilePayload({
    required this.fileName,
    required this.mimeType,
    required this.bytes,
  });

  final String fileName;
  final String mimeType;
  final Uint8List bytes;

  int get sizeBytes => bytes.length;
}

/// Replaceable OS file dialog contract keeping untrusted file validation strict.
abstract interface class PlatformFilePickerAdapter {
  bool get supportsFilePicker;

  Future<List<PickedFilePayload>> pickAttachmentFiles({
    List<String> allowedExtensions = const [],
    bool allowMultiple = false,
  });

  Future<PickedFilePayload?> pickTextImportFile({
    List<String> allowedExtensions = const [
      'csv',
      'ics',
      'json',
      'altbak',
      'enc',
      'txt',
      'md',
    ],
  });

  Future<bool> saveExportFile({
    required String fileName,
    required Uint8List bytes,
    String mimeType = 'application/octet-stream',
    String? dialogTitle,
  });
}

/// Permitted non-executable attachment extensions supported out of the box.
const List<String> kDefaultSafeAttachmentExtensions = <String>[
  'pdf',
  'md',
  'txt',
  'json',
  'csv',
  'ics',
  'png',
  'jpg',
  'jpeg',
  'webp',
];

/// OS native & Web file picker backed by `file_picker` (`v13.6.3`) enforcing
/// pre-read size bounds and executable-header blocking.
final class PluginFilePickerAdapter implements PlatformFilePickerAdapter {
  const PluginFilePickerAdapter();

  @override
  bool get supportsFilePicker => true;

  @override
  Future<List<PickedFilePayload>> pickAttachmentFiles({
    List<String> allowedExtensions = kDefaultSafeAttachmentExtensions,
    bool allowMultiple = false,
  }) async {
    try {
      final List<PlatformFile> selected;
      if (allowMultiple) {
        selected = await FilePicker.pickFiles(
          type: allowedExtensions.isEmpty ? FileType.any : FileType.custom,
          allowedExtensions: allowedExtensions.isEmpty
              ? null
              : allowedExtensions,
          dialogTitle: 'Select Safe Attachments',
        );
      } else {
        final single = await FilePicker.pickFile(
          type: allowedExtensions.isEmpty ? FileType.any : FileType.custom,
          allowedExtensions: allowedExtensions.isEmpty
              ? null
              : allowedExtensions,
          dialogTitle: 'Select Safe Attachment',
        );
        selected = single == null ? const [] : <PlatformFile>[single];
      }
      if (selected.isEmpty) {
        return const [];
      }
      final out = <PickedFilePayload>[];
      for (final file in selected) {
        final reportedSize = file.lengthSync() ?? await file.length() ?? 0;
        if (reportedSize > InputValidators.maxAttachmentBytes) {
          throw SecurityValidationException(
            'Selected file "${file.name}" exceeds the ${InputValidators.maxAttachmentBytes ~/ (1024 * 1024)} MiB safety cap.',
          );
        }
        final bytes = await file.readAsBytes();
        out.add(
          validateAndBuildPayload(
            rawFileName: file.name,
            reportedSizeBytes: reportedSize,
            bytes: bytes,
          ),
        );
      }
      return out;
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    } on UnimplementedError {
      return const [];
    }
  }

  @override
  Future<PickedFilePayload?> pickTextImportFile({
    List<String> allowedExtensions = const [
      'csv',
      'ics',
      'json',
      'altbak',
      'enc',
      'txt',
      'md',
    ],
  }) async {
    if (allowedExtensions.isEmpty) {
      throw const SecurityValidationException(
        'Import file extension allowlist cannot be empty.',
      );
    }
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: allowedExtensions,
        dialogTitle: 'Select File to Import',
      );
      if (file == null) return null;
      // Bounded at 64 MiB for signed/encrypted backups & CSV imports.
      const maxImportBytes = 64 * 1024 * 1024;
      final reportedSize = file.lengthSync() ?? await file.length() ?? 0;
      if (reportedSize > maxImportBytes) {
        throw const SecurityValidationException(
          'Selected import file exceeds the 64 MiB limit.',
        );
      }
      final bytes = await file.readAsBytes();
      return validateAndBuildPayload(
        rawFileName: file.name,
        reportedSizeBytes: reportedSize,
        bytes: bytes,
        maxBytes: maxImportBytes,
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } on UnimplementedError {
      return null;
    }
  }

  @override
  Future<bool> saveExportFile({
    required String fileName,
    required Uint8List bytes,
    String mimeType = 'application/octet-stream',
    String? dialogTitle,
  }) async {
    try {
      final uri = await FilePicker.saveFile(
        fileName: _sanitizePickedFileName(fileName),
        bytes: bytes,
        mimeType: mimeType,
        dialogTitle: dialogTitle ?? 'Save Exported File',
      );
      if (kIsWeb) {
        // Browser Blob download returns null in file_picker_web default mode
        // even when the download succeeded without error.
        return true;
      }
      return uri != null;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } on UnimplementedError {
      return false;
    }
  }

  /// Validates filename, pre-read size cap, dangerous extension/header rules,
  /// and magic-byte signatures before producing a [PickedFilePayload].
  static PickedFilePayload validateAndBuildPayload({
    required String rawFileName,
    required int reportedSizeBytes,
    required Uint8List bytes,
    int maxBytes = InputValidators.maxAttachmentBytes,
  }) {
    if (reportedSizeBytes > maxBytes || bytes.length > maxBytes) {
      throw SecurityValidationException(
        'Selected file "$rawFileName" exceeds the ${maxBytes ~/ (1024 * 1024)} MiB safety cap.',
      );
    }
    final cleanName = _sanitizePickedFileName(rawFileName);
    InputValidators.validateAttachmentUpload(
      fileName: cleanName,
      bytes: bytes,
      maxBytes: maxBytes,
    );
    final mime = _inferVerifiedMime(cleanName, bytes);
    return PickedFilePayload(fileName: cleanName, mimeType: mime, bytes: bytes);
  }

  static String _sanitizePickedFileName(String raw) {
    final base = p.basename(raw.replaceAll('\\', '/')).trim();
    if (base.isEmpty || base == '.' || base == '..') {
      throw const SecurityValidationException('Selected filename is invalid.');
    }
    return base.length > 255 ? base.substring(0, 255) : base;
  }

  static String _inferVerifiedMime(String fileName, Uint8List bytes) {
    final ext = p.extension(fileName).toLowerCase();
    // Lightweight magic verification for PDF & raster images rather than trusting extension alone.
    if (ext == '.pdf') {
      final isPdfMagic =
          bytes.length >= 4 &&
          utf8.decode(bytes.sublist(0, 4), allowMalformed: true) == '%PDF';
      if (!isPdfMagic) {
        throw const SecurityValidationException(
          'File extension ".pdf" does not match %PDF file header.',
        );
      }
      return 'application/pdf';
    }
    if (ext == '.png') {
      final isPng =
          bytes.length >= 4 &&
          bytes[0] == 0x89 &&
          bytes[1] == 0x50 &&
          bytes[2] == 0x4E &&
          bytes[3] == 0x47;
      if (!isPng) {
        throw const SecurityValidationException(
          'File extension ".png" does not match PNG file signature.',
        );
      }
      return 'image/png';
    }
    if (ext == '.jpg' || ext == '.jpeg') {
      final isJpg =
          bytes.length >= 3 &&
          bytes[0] == 0xFF &&
          bytes[1] == 0xD8 &&
          bytes[2] == 0xFF;
      if (!isJpg) {
        throw SecurityValidationException(
          'File extension "$ext" does not match JPEG file signature.',
        );
      }
      return 'image/jpeg';
    }
    if (ext == '.webp') {
      final isWebp =
          bytes.length >= 12 &&
          utf8.decode(bytes.sublist(0, 4), allowMalformed: true) == 'RIFF' &&
          utf8.decode(bytes.sublist(8, 12), allowMalformed: true) == 'WEBP';
      if (!isWebp) {
        throw const SecurityValidationException(
          'File extension ".webp" does not match WEBP container signature.',
        );
      }
      return 'image/webp';
    }
    return switch (ext) {
      '.md' => 'text/markdown',
      '.txt' => 'text/plain',
      '.json' || '.altbak' || '.enc' => 'application/json',
      '.csv' => 'text/csv',
      '.ics' => 'text/calendar',
      '.html' => 'text/html',
      _ => 'application/octet-stream',
    };
  }
}

/// Unavailable / test stub picker returning cancellation safely.
final class UnsupportedFilePickerAdapter implements PlatformFilePickerAdapter {
  const UnsupportedFilePickerAdapter();

  @override
  bool get supportsFilePicker => false;

  @override
  Future<List<PickedFilePayload>> pickAttachmentFiles({
    List<String> allowedExtensions = const [],
    bool allowMultiple = false,
  }) async => const [];

  @override
  Future<PickedFilePayload?> pickTextImportFile({
    List<String> allowedExtensions = const [],
  }) async => null;

  @override
  Future<bool> saveExportFile({
    required String fileName,
    required Uint8List bytes,
    String mimeType = 'application/octet-stream',
    String? dialogTitle,
  }) async => false;
}
