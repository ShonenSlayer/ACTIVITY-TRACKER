import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' hide Hmac;
import 'package:cryptography/cryptography.dart';

/// User-selected optional sync transport (`ADR-0012` / `REQ-ACC-01`).
/// Default is [unlinked] (100% standalone offline operation).
enum SyncTransportKind {
  unlinked('unlinked', 'Standalone Local Mode (Unlinked)'),
  localFolder('local_folder', 'User Sync Folder / WebDAV Directory'),
  customHttps('custom_https', 'Self-Hosted HTTPS Sync Endpoint'),
  lanRelay('lan_relay', 'Local Network (LAN) Sync Relay');

  const SyncTransportKind(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static SyncTransportKind parse(String? raw) {
    final clean = (raw ?? '').trim().toLowerCase();
    for (final v in values) {
      if (v.wireValue == clean || v.name.toLowerCase() == clean) return v;
    }
    return SyncTransportKind.unlinked;
  }
}

enum SyncDeltaOperation {
  upsert('upsert'),
  delete('delete');

  const SyncDeltaOperation(this.wireValue);

  final String wireValue;

  static SyncDeltaOperation parse(String? raw) {
    for (final v in values) {
      if (v.wireValue == raw) return v;
    }
    return SyncDeltaOperation.upsert;
  }
}

enum SyncConflictResolutionChoice {
  pending('pending', 'Pending Review'),
  keepLocal('keep_local', 'Keep Local Version'),
  keepRemote('keep_remote', 'Accept Remote Version'),
  keepBoth('keep_both', 'Keep Both Copies');

  const SyncConflictResolutionChoice(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static SyncConflictResolutionChoice parse(String? raw) {
    for (final v in values) {
      if (v.wireValue == raw) return v;
    }
    return SyncConflictResolutionChoice.pending;
  }
}

final class SyncProtocolException implements Exception {
  const SyncProtocolException(this.message, {this.isAuthOrTamper = false});

  final String message;
  final bool isAuthOrTamper;

  @override
  String toString() => 'SyncProtocolException: $message';
}

/// Canonical single-entity change record carried inside an E2EE sync delta packet.
final class SyncDeltaRecord {
  const SyncDeltaRecord({
    required this.tableName,
    required this.entityId,
    required this.operation,
    required this.entityVersion,
    required this.updatedAtUtcMs,
    required this.payload,
  });

  final String tableName;
  final String entityId;
  final SyncDeltaOperation operation;
  final int entityVersion;
  final int updatedAtUtcMs;
  final Map<String, dynamic> payload;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'tableName': tableName,
    'entityId': entityId,
    'operation': operation.wireValue,
    'entityVersion': entityVersion,
    'updatedAtUtcMs': updatedAtUtcMs,
    'payload': payload,
  };

  factory SyncDeltaRecord.fromJson(Map<String, dynamic> json) {
    final tableName = '${json['tableName'] ?? ''}'.trim();
    final entityId = '${json['entityId'] ?? ''}'.trim();
    if (tableName.isEmpty || entityId.isEmpty) {
      throw const SyncProtocolException(
        'Delta record missing tableName or entityId.',
      );
    }
    final rawPayload = json['payload'];
    final payloadMap = rawPayload is Map
        ? rawPayload.cast<String, dynamic>()
        : const <String, dynamic>{};
    return SyncDeltaRecord(
      tableName: tableName,
      entityId: entityId,
      operation: SyncDeltaOperation.parse(json['operation'] as String?),
      entityVersion: (json['entityVersion'] as num?)?.toInt() ?? 1,
      updatedAtUtcMs: (json['updatedAtUtcMs'] as num?)?.toInt() ?? 0,
      payload: payloadMap,
    );
  }
}

/// Unencrypted in-memory representation of a device's outbound/inbound delta batch.
final class SyncDeltaPacket {
  const SyncDeltaPacket({
    required this.formatVersion,
    required this.sourceDeviceId,
    required this.accountLabel,
    required this.sequenceNumber,
    required this.createdAtUtcMs,
    required this.records,
  });

  static const String currentFormat = 'alt-sync-delta/v1';

  final String formatVersion;
  final String sourceDeviceId;
  final String accountLabel;
  final int sequenceNumber;
  final int createdAtUtcMs;
  final List<SyncDeltaRecord> records;

  String computeCanonicalPayloadSha256() {
    final body = jsonEncode(<String, dynamic>{
      'formatVersion': formatVersion,
      'sourceDeviceId': sourceDeviceId,
      'accountLabel': accountLabel,
      'sequenceNumber': sequenceNumber,
      'createdAtUtcMs': createdAtUtcMs,
      'records': records.map((r) => r.toJson()).toList(growable: false),
    });
    return sha256.convert(utf8.encode(body)).toString();
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'formatVersion': formatVersion,
    'sourceDeviceId': sourceDeviceId,
    'accountLabel': accountLabel,
    'sequenceNumber': sequenceNumber,
    'createdAtUtcMs': createdAtUtcMs,
    'records': records.map((r) => r.toJson()).toList(growable: false),
  };

  factory SyncDeltaPacket.fromJson(Map<String, dynamic> json) {
    final format = '${json['formatVersion'] ?? ''}';
    if (format != currentFormat) {
      throw SyncProtocolException('Unsupported delta packet format "$format".');
    }
    final sourceDeviceId = '${json['sourceDeviceId'] ?? ''}'.trim();
    final seq = (json['sequenceNumber'] as num?)?.toInt() ?? 0;
    if (sourceDeviceId.isEmpty || seq <= 0) {
      throw const SyncProtocolException(
        'Invalid delta packet sourceDeviceId or non-positive sequenceNumber.',
      );
    }
    final rawRecords = json['records'];
    if (rawRecords is! List) {
      throw const SyncProtocolException('Delta packet records must be a list.');
    }
    return SyncDeltaPacket(
      formatVersion: format,
      sourceDeviceId: sourceDeviceId,
      accountLabel: '${json['accountLabel'] ?? ''}',
      sequenceNumber: seq,
      createdAtUtcMs: (json['createdAtUtcMs'] as num?)?.toInt() ?? 0,
      records: [
        for (final item in rawRecords)
          if (item is Map)
            SyncDeltaRecord.fromJson(item.cast<String, dynamic>()),
      ],
    );
  }
}

/// Pure-Dart PBKDF2-HMAC-SHA256 + AES-256-GCM E2EE delta codec (`alt-sync-e2ee/v1`).
final class SyncProtocolCodec {
  SyncProtocolCodec({Random? random}) : _random = random ?? Random.secure();

  static const String currentEnvelopeFormat = 'alt-sync-e2ee/v1';
  static const String kdfName = 'PBKDF2-HMAC-SHA256';
  static const int kdfIterations = 210000;
  static const int minPassphraseLength = 8;
  static const int _saltBytes = 16;
  static const int _nonceBytes = 12;

  static final AesGcm _aesGcm = AesGcm.with256bits();
  final Random _random;

  Future<String> sealEncryptedPacket({
    required SyncDeltaPacket packet,
    required String syncPassphrase,
  }) async {
    if (syncPassphrase.length < minPassphraseLength) {
      throw const SyncProtocolException(
        'Sync passphrase must be at least 8 characters long.',
        isAuthOrTamper: true,
      );
    }
    final salt = Uint8List.fromList(
      List<int>.generate(_saltBytes, (_) => _random.nextInt(256)),
    );
    final nonce = Uint8List.fromList(
      List<int>.generate(_nonceBytes, (_) => _random.nextInt(256)),
    );
    final key = await _deriveKey(
      passphrase: syncPassphrase,
      salt: salt,
      iterations: kdfIterations,
    );
    final clearJsonBytes = utf8.encode(jsonEncode(packet.toJson()));
    final clearSha256 = sha256.convert(clearJsonBytes).toString();
    final box = await _aesGcm.encrypt(
      clearJsonBytes,
      secretKey: key,
      nonce: nonce,
    );
    final envelope = <String, dynamic>{
      'format': currentEnvelopeFormat,
      'cipher': 'AES-256-GCM',
      'kdf': kdfName,
      'iterations': kdfIterations,
      'sourceDeviceId': packet.sourceDeviceId,
      'sequenceNumber': packet.sequenceNumber,
      'payloadSha256': clearSha256,
      'saltB64': base64Encode(salt),
      'nonceB64': base64Encode(box.nonce),
      'macB64': base64Encode(box.mac.bytes),
      'ciphertextB64': base64Encode(box.cipherText),
    };
    return jsonEncode(envelope);
  }

  Future<SyncDeltaPacket> openEncryptedPacket({
    required String rawEnvelopeJson,
    required String syncPassphrase,
    int lastReceivedSeq = 0,
  }) async {
    if (syncPassphrase.isEmpty) {
      throw const SyncProtocolException(
        'Sync passphrase is required to decrypt incoming packets.',
        isAuthOrTamper: true,
      );
    }
    final dynamic decoded;
    try {
      decoded = jsonDecode(rawEnvelopeJson);
    } catch (_) {
      throw const SyncProtocolException('Malformed sync envelope JSON.');
    }
    if (decoded is! Map) {
      throw const SyncProtocolException('Sync envelope must be a JSON object.');
    }
    final map = decoded.cast<String, dynamic>();
    if (map['format'] != currentEnvelopeFormat ||
        map['cipher'] != 'AES-256-GCM' ||
        map['kdf'] != kdfName) {
      throw const SyncProtocolException(
        'Unsupported sync encryption format or KDF.',
        isAuthOrTamper: true,
      );
    }
    final iterations = (map['iterations'] as num?)?.toInt() ?? 0;
    if (iterations < kdfIterations) {
      throw const SyncProtocolException(
        'Sync packet uses weakened KDF iterations.',
        isAuthOrTamper: true,
      );
    }

    final headerSeq = (map['sequenceNumber'] as num?)?.toInt() ?? 0;
    if (headerSeq <= lastReceivedSeq) {
      throw SyncProtocolException(
        'Rejected replayed or out-of-order sync sequence ($headerSeq <= $lastReceivedSeq).',
        isAuthOrTamper: true,
      );
    }

    final salt = _decodeB64(map['saltB64'], expectedLength: _saltBytes);
    final nonce = _decodeB64(map['nonceB64'], expectedLength: _nonceBytes);
    final mac = _decodeB64(map['macB64'], expectedLength: 16);
    final ciphertext = _decodeB64(map['ciphertextB64']);

    final key = await _deriveKey(
      passphrase: syncPassphrase,
      salt: salt,
      iterations: iterations,
    );
    final List<int> clearBytes;
    try {
      clearBytes = await _aesGcm.decrypt(
        SecretBox(ciphertext, nonce: nonce, mac: Mac(mac)),
        secretKey: key,
      );
    } catch (_) {
      throw const SyncProtocolException(
        'Sync decryption failed: wrong passphrase or tampered ciphertext.',
        isAuthOrTamper: true,
      );
    }

    final computedSha = sha256.convert(clearBytes).toString();
    if (computedSha != map['payloadSha256']) {
      throw const SyncProtocolException(
        'Sync payload SHA-256 mismatch detected.',
        isAuthOrTamper: true,
      );
    }

    final dynamic inner = jsonDecode(utf8.decode(clearBytes));
    if (inner is! Map) {
      throw const SyncProtocolException('Decrypted sync payload invalid.');
    }
    final packet = SyncDeltaPacket.fromJson(inner.cast<String, dynamic>());
    if (packet.sequenceNumber != headerSeq ||
        packet.sourceDeviceId != map['sourceDeviceId']) {
      throw const SyncProtocolException(
        'Sync envelope header does not match authenticated inner packet.',
        isAuthOrTamper: true,
      );
    }
    return packet;
  }

  Future<SecretKey> _deriveKey({
    required String passphrase,
    required Uint8List salt,
    required int iterations,
  }) {
    final kdf = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: 256,
    );
    return kdf.deriveKey(
      secretKey: SecretKey(utf8.encode(passphrase)),
      nonce: salt,
    );
  }

  Uint8List _decodeB64(dynamic raw, {int? expectedLength}) {
    if (raw is! String || raw.isEmpty) {
      throw const SyncProtocolException(
        'Missing required base64 field in sync envelope.',
        isAuthOrTamper: true,
      );
    }
    final Uint8List bytes;
    try {
      bytes = base64Decode(raw);
    } catch (_) {
      throw const SyncProtocolException(
        'Invalid base64 encoding in sync envelope.',
        isAuthOrTamper: true,
      );
    }
    if (expectedLength != null && bytes.length != expectedLength) {
      throw const SyncProtocolException(
        'Unexpected byte length in sync envelope field.',
        isAuthOrTamper: true,
      );
    }
    return bytes;
  }
}
