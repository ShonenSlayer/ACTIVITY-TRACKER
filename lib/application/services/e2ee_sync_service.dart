import 'dart:convert';

import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/validation/safe_url_policy.dart';
import 'package:activity_learning_tracker/domain/services/sync_protocol_codec.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart';

/// Replaceable transport abstraction for E2EE delta exchange (`ADR-0012`).
/// When unlinked, ZERO network operations are permitted.
abstract interface class SyncTransportClient {
  Future<void> uploadEncryptedPacket({
    required SyncTransportKind kind,
    required String endpointOrPath,
    required String packetId,
    required String encryptedEnvelopeJson,
  });

  Future<List<String>> downloadEncryptedPackets({
    required SyncTransportKind kind,
    required String endpointOrPath,
  });
}

/// Deterministic zero-network in-memory relay useful for offline testing & LAN queues.
final class InMemorySyncTransport implements SyncTransportClient {
  final List<String> packets = <String>[];

  @override
  Future<List<String>> downloadEncryptedPackets({
    required SyncTransportKind kind,
    required String endpointOrPath,
  }) async {
    return List<String>.unmodifiable(packets);
  }

  @override
  Future<void> uploadEncryptedPacket({
    required SyncTransportKind kind,
    required String endpointOrPath,
    required String packetId,
    required String encryptedEnvelopeJson,
  }) async {
    if (kind == SyncTransportKind.unlinked) {
      throw const SyncProtocolException(
        'Refusing sync upload while device is unlinked.',
      );
    }
    packets.add(encryptedEnvelopeJson);
  }
}

final class SyncMergeReport {
  const SyncMergeReport({
    required this.appliedInserts,
    required this.appliedUpdates,
    required this.skippedDuplicates,
    required this.newConflicts,
    required this.sourceDeviceId,
    required this.sequenceNumber,
  });

  final int appliedInserts;
  final int appliedUpdates;
  final int skippedDuplicates;
  final int newConflicts;
  final String sourceDeviceId;
  final int sequenceNumber;
}

/// Incremental E2EE multi-device synchronization service (`REQ-ACC-01`) kept
/// strictly separate from `.altbak` full backup/restore (`REQ-NFR-05`).
final class E2eeSyncService {
  E2eeSyncService(this._db, {IdGenerator? ids, SyncProtocolCodec? codec})
    : _ids = ids ?? const UuidV4Generator(),
      _codec = codec ?? SyncProtocolCodec();

  static const String defaultProfileId = 'default';

  /// Canonical syncable tables (`topological order` subset excluding local device sync/backup state).
  static const List<String> syncableTables = <String>[
    'categories',
    'tags',
    'learning_spaces',
    'goals',
    'projects',
    'milestones',
    'activity_definitions',
    'activity_occurrences',
    'learning_items',
    'tasks',
    'note_folders',
    'note_collections',
    'notes',
    'journal_entries',
    'flashcard_decks',
    'flashcards',
  ];

  final db_schema.AppDatabase _db;
  final IdGenerator _ids;
  final SyncProtocolCodec _codec;

  Future<db_schema.DeviceSyncProfile> getOrCreateProfile({
    DateTime? nowUtc,
  }) async {
    final existing = await (_db.select(
      _db.deviceSyncProfiles,
    )..where((t) => t.id.equals(defaultProfileId))).getSingleOrNull();
    if (existing != null) return existing;
    final utcMs = (nowUtc ?? DateTime.now().toUtc())
        .toUtc()
        .millisecondsSinceEpoch;
    final newDeviceId = _ids.nextId();
    await _db
        .into(_db.deviceSyncProfiles)
        .insert(
          db_schema.DeviceSyncProfilesCompanion.insert(
            id: defaultProfileId,
            deviceId: newDeviceId,
            updatedAtUtcMs: utcMs,
          ),
        );
    return (_db.select(
      _db.deviceSyncProfiles,
    )..where((t) => t.id.equals(defaultProfileId))).getSingle();
  }

  Future<db_schema.DeviceSyncProfile> configureProfile({
    required String accountLabel,
    required SyncTransportKind transportKind,
    required String endpointOrPath,
    required DateTime nowUtc,
    String? passphraseForFingerprint,
  }) async {
    final cleanEndpoint = endpointOrPath.trim();
    if (transportKind == SyncTransportKind.customHttps &&
        cleanEndpoint.isNotEmpty) {
      final check = SafeUrlPolicy.validateExternalUri(cleanEndpoint);
      if (!check.isAllowed ||
          check.normalizedUri?.scheme.toLowerCase() != 'https') {
        throw const SyncProtocolException(
          'Custom sync endpoint must use a valid HTTPS URL.',
        );
      }
    }
    if (transportKind == SyncTransportKind.lanRelay &&
        cleanEndpoint.isNotEmpty) {
      final uri = Uri.tryParse(cleanEndpoint);
      if (uri == null ||
          (uri.scheme != 'http' && uri.scheme != 'https') ||
          uri.host.isEmpty) {
        throw const SyncProtocolException(
          'LAN relay endpoint must use http(s)://host:port format.',
        );
      }
    }
    final current = await getOrCreateProfile(nowUtc: nowUtc);
    String? fp = current.keyFingerprintSha256;
    if (passphraseForFingerprint != null &&
        passphraseForFingerprint.isNotEmpty) {
      final kdf = Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: SyncProtocolCodec.kdfIterations,
        bits: 256,
      );
      final derived = await kdf.deriveKeyFromPassword(
        password: passphraseForFingerprint,
        nonce: utf8.encode('alt-sync-fp-v1:${current.deviceId}'),
      );
      fp = 'pbkdf2-v1:${base64UrlEncode(await derived.extractBytes())}';
    }

    await (_db.update(
      _db.deviceSyncProfiles,
    )..where((t) => t.id.equals(defaultProfileId))).write(
      db_schema.DeviceSyncProfilesCompanion(
        accountLabel: Value(accountLabel.trim()),
        transportKind: Value(transportKind.wireValue),
        endpointOrPath: Value(cleanEndpoint),
        keyFingerprintSha256: Value(fp),
        encryptionEnabled: const Value(true),
        updatedAtUtcMs: Value(nowUtc.toUtc().millisecondsSinceEpoch),
      ),
    );
    return getOrCreateProfile(nowUtc: nowUtc);
  }

  Future<db_schema.DeviceSyncProfile> unlinkProfile({
    required DateTime nowUtc,
  }) async {
    return configureProfile(
      accountLabel: '',
      transportKind: SyncTransportKind.unlinked,
      endpointOrPath: '',
      nowUtc: nowUtc,
    );
  }

  Future<List<db_schema.SyncConflictRecord>> listPendingConflicts() {
    return (_db.select(_db.syncConflictRecords)
          ..where((t) => t.resolutionChoice.equals('pending'))
          ..orderBy([(t) => OrderingTerm.desc(t.detectedAtUtcMs)]))
        .get();
  }

  /// Exports local changes since [sinceUtcMs] (or profile `lastSyncedAtUtcMs`)
  /// into an E2EE `alt-sync-e2ee/v1` packet and increments the monotonic sequence counter.
  Future<({String envelopeJson, SyncDeltaPacket packet})> exportEncryptedDelta({
    required String syncPassphrase,
    required DateTime nowUtc,
    int? sinceUtcMs,
    SyncTransportClient? transport,
  }) async {
    final profile = await getOrCreateProfile(nowUtc: nowUtc);
    final kind = SyncTransportKind.parse(profile.transportKind);
    final cutoffMs = sinceUtcMs ?? (profile.lastSyncedAtUtcMs ?? 0);
    final utcMs = nowUtc.toUtc().millisecondsSinceEpoch;
    final nextSeq = profile.lastSyncedSeq + 1;

    final records = <SyncDeltaRecord>[];
    for (final table in syncableTables) {
      final colInfo = await _db
          .customSelect('PRAGMA table_info("$table");')
          .get();
      final cols = colInfo.map((r) => r.read<String>('name')).toSet();
      if (!cols.contains('id')) continue;

      final List<QueryRow> rows;
      if (cols.contains('updated_at_utc_ms') && cutoffMs > 0) {
        rows = await _db
            .customSelect(
              'SELECT * FROM "$table" WHERE updated_at_utc_ms >= ?;',
              variables: [Variable.withInt(cutoffMs)],
            )
            .get();
      } else {
        rows = await _db.customSelect('SELECT * FROM "$table";').get();
      }
      for (final row in rows) {
        final data = Map<String, dynamic>.from(row.data);
        final id = '${data['id'] ?? ''}';
        if (id.isEmpty) continue;
        final ver = (data['version'] as num?)?.toInt() ?? 1;
        final updated = (data['updated_at_utc_ms'] as num?)?.toInt() ?? utcMs;
        final deletedAt = (data['deleted_at_utc_ms'] as num?)?.toInt();
        records.add(
          SyncDeltaRecord(
            tableName: table,
            entityId: id,
            operation: deletedAt != null
                ? SyncDeltaOperation.delete
                : SyncDeltaOperation.upsert,
            entityVersion: ver,
            updatedAtUtcMs: updated,
            payload: data,
          ),
        );
      }
    }

    final packet = SyncDeltaPacket(
      formatVersion: SyncDeltaPacket.currentFormat,
      sourceDeviceId: profile.deviceId,
      accountLabel: profile.accountLabel,
      sequenceNumber: nextSeq,
      createdAtUtcMs: utcMs,
      records: records,
    );

    final envelopeJson = await _codec.sealEncryptedPacket(
      packet: packet,
      syncPassphrase: syncPassphrase,
    );

    if (transport != null && kind != SyncTransportKind.unlinked) {
      await transport.uploadEncryptedPacket(
        kind: kind,
        endpointOrPath: profile.endpointOrPath,
        packetId: '${profile.deviceId}_$nextSeq',
        encryptedEnvelopeJson: envelopeJson,
      );
    }

    await (_db.update(
      _db.deviceSyncProfiles,
    )..where((t) => t.id.equals(defaultProfileId))).write(
      db_schema.DeviceSyncProfilesCompanion(
        lastSyncedAtUtcMs: Value(utcMs),
        lastSyncedSeq: Value(nextSeq),
        updatedAtUtcMs: Value(utcMs),
      ),
    );

    return (envelopeJson: envelopeJson, packet: packet);
  }

  /// Decrypts, anti-replay verifies, and merges an incoming E2EE delta packet inside one transaction.
  /// Divergent edits create pending [SyncConflictRecords] without silently overwriting local edits.
  Future<SyncMergeReport> importEncryptedDelta({
    required String encryptedEnvelopeJson,
    required String syncPassphrase,
    required DateTime nowUtc,
  }) async {
    final profile = await getOrCreateProfile(nowUtc: nowUtc);
    final dynamic rawMap;
    try {
      rawMap = jsonDecode(encryptedEnvelopeJson);
    } on FormatException {
      throw const SyncProtocolException('Malformed sync envelope JSON.');
    }
    final sourceDeviceId = rawMap is Map
        ? '${rawMap['sourceDeviceId'] ?? ''}'.trim()
        : '';

    final existingCursor = sourceDeviceId.isEmpty
        ? null
        : await (_db.select(_db.syncPeerCursors)
                ..where((t) => t.peerDeviceId.equals(sourceDeviceId)))
              .getSingleOrNull();

    final packet = await _codec.openEncryptedPacket(
      rawEnvelopeJson: encryptedEnvelopeJson,
      syncPassphrase: syncPassphrase,
      lastReceivedSeq: existingCursor?.lastReceivedSeq ?? 0,
    );

    if (packet.sourceDeviceId == profile.deviceId) {
      throw const SyncProtocolException(
        'Cannot import a sync packet originating from this same device.',
      );
    }

    var inserts = 0;
    var updates = 0;
    var skipped = 0;
    var conflicts = 0;
    final utcMs = nowUtc.toUtc().millisecondsSinceEpoch;
    final lastOutSyncMs = profile.lastSyncedAtUtcMs ?? 0;

    await _db.transaction(() async {
      for (final rec in packet.records) {
        if (!syncableTables.contains(rec.tableName)) {
          continue;
        }
        final colRows = await _db
            .customSelect('PRAGMA table_info("${rec.tableName}");')
            .get();
        final validCols = colRows.map((r) => r.read<String>('name')).toSet();
        if (!validCols.contains('id')) continue;

        final filteredIncoming = <String, dynamic>{};
        for (final e in rec.payload.entries) {
          if (validCols.contains(e.key)) {
            filteredIncoming[e.key] = e.value;
          }
        }
        filteredIncoming['id'] = rec.entityId;

        final existingRows = await _db
            .customSelect(
              'SELECT * FROM "${rec.tableName}" WHERE id = ?;',
              variables: [Variable.withString(rec.entityId)],
            )
            .get();

        if (existingRows.isEmpty) {
          await _insertRow(rec.tableName, filteredIncoming);
          inserts++;
          continue;
        }

        final localData = Map<String, dynamic>.from(existingRows.single.data);
        final localJsonCanonical = jsonEncode(localData);
        final incomingJsonCanonical = jsonEncode(filteredIncoming);
        if (localJsonCanonical == incomingJsonCanonical) {
          skipped++;
          continue;
        }

        final localVer = (localData['version'] as num?)?.toInt() ?? 1;
        final localUpdated =
            (localData['updated_at_utc_ms'] as num?)?.toInt() ?? 0;
        final localDirtySinceLastSync =
            lastOutSyncMs == 0 || localUpdated >= lastOutSyncMs;

        // If local modified concurrently since our last sync, preserve both versions
        // explicitly as a user-resolvable conflict rather than silently overwriting.
        if (localDirtySinceLastSync || rec.entityVersion == localVer) {
          await _db
              .into(_db.syncConflictRecords)
              .insert(
                db_schema.SyncConflictRecordsCompanion.insert(
                  id: _ids.nextId(),
                  entityTableName: rec.tableName,
                  entityId: rec.entityId,
                  localVersion: Value(localVer),
                  remoteVersion: Value(rec.entityVersion),
                  localJson: jsonEncode(localData),
                  remoteJson: jsonEncode(filteredIncoming),
                  detectedAtUtcMs: utcMs,
                ),
              );
          conflicts++;
          continue;
        }

        if (rec.entityVersion >= localVer) {
          await _upsertRow(rec.tableName, filteredIncoming);
          updates++;
        } else {
          skipped++;
        }
      }

      // Refresh notes_fts deterministically after note merges.
      await _rebuildNotesFts();

      // Advance replay-protection peer cursor monotonically.
      await _db
          .into(_db.syncPeerCursors)
          .insertOnConflictUpdate(
            db_schema.SyncPeerCursorsCompanion.insert(
              peerDeviceId: packet.sourceDeviceId,
              peerLabel: Value(packet.accountLabel),
              lastReceivedSeq: Value(packet.sequenceNumber),
              lastPacketSha256: Value(packet.computeCanonicalPayloadSha256()),
              updatedAtUtcMs: utcMs,
            ),
          );
    });

    return SyncMergeReport(
      appliedInserts: inserts,
      appliedUpdates: updates,
      skippedDuplicates: skipped,
      newConflicts: conflicts,
      sourceDeviceId: packet.sourceDeviceId,
      sequenceNumber: packet.sequenceNumber,
    );
  }

  Future<void> resolveConflict({
    required String conflictId,
    required SyncConflictResolutionChoice choice,
    required DateTime nowUtc,
  }) async {
    if (choice == SyncConflictResolutionChoice.pending) return;
    final conflict = await (_db.select(
      _db.syncConflictRecords,
    )..where((t) => t.id.equals(conflictId))).getSingleOrNull();
    if (conflict == null) return;
    final utcMs = nowUtc.toUtc().millisecondsSinceEpoch;

    await _db.transaction(() async {
      if (choice == SyncConflictResolutionChoice.keepRemote) {
        final remoteMap = (jsonDecode(conflict.remoteJson) as Map)
            .cast<String, dynamic>();
        remoteMap['updated_at_utc_ms'] = utcMs;
        await _upsertRow(conflict.entityTableName, remoteMap);
      } else if (choice == SyncConflictResolutionChoice.keepBoth) {
        final remoteMap = (jsonDecode(conflict.remoteJson) as Map)
            .cast<String, dynamic>();
        remoteMap['id'] = _ids.nextId();
        remoteMap['updated_at_utc_ms'] = utcMs;
        if (remoteMap.containsKey('title') && remoteMap['title'] is String) {
          remoteMap['title'] = '${remoteMap['title']} (Sync Copy)';
        } else if (remoteMap.containsKey('name') &&
            remoteMap['name'] is String) {
          remoteMap['name'] = '${remoteMap['name']} (Sync Copy)';
        }
        await _insertRow(conflict.entityTableName, remoteMap);
      }

      if (conflict.entityTableName == 'notes') {
        await _rebuildNotesFts();
      }

      await (_db.update(
        _db.syncConflictRecords,
      )..where((t) => t.id.equals(conflictId))).write(
        db_schema.SyncConflictRecordsCompanion(
          resolvedAtUtcMs: Value(utcMs),
          resolutionChoice: Value(choice.wireValue),
        ),
      );
    });
  }

  Future<void> _insertRow(String table, Map<String, dynamic> row) async {
    final cols = row.keys.toList(growable: false);
    final quotedCols = cols.map((c) => '"$c"').join(', ');
    final placeholders = List<String>.filled(cols.length, '?').join(', ');
    final vars = [for (final c in cols) _toVariable(row[c])];
    await _db.customStatement(
      'INSERT INTO "$table" ($quotedCols) VALUES ($placeholders);',
      vars,
    );
  }

  Future<void> _upsertRow(String table, Map<String, dynamic> row) async {
    final cols = row.keys.toList(growable: false);
    final quotedCols = cols.map((c) => '"$c"').join(', ');
    final placeholders = List<String>.filled(cols.length, '?').join(', ');
    final updateAssignments = cols
        .where((c) => c != 'id')
        .map((c) => '"$c" = excluded."$c"')
        .join(', ');
    final vars = [for (final c in cols) _toVariable(row[c])];
    await _db.customStatement(
      'INSERT INTO "$table" ($quotedCols) VALUES ($placeholders) '
      'ON CONFLICT("id") DO UPDATE SET $updateAssignments;',
      vars,
    );
  }

  Future<void> _rebuildNotesFts() async {
    await _db.customStatement('DELETE FROM notes_fts;');
    await _db.customStatement(
      'INSERT INTO notes_fts(note_id, title, body) '
      'SELECT id, title, body FROM notes WHERE deleted_at_utc_ms IS NULL;',
    );
  }

  Object? _toVariable(dynamic value) => value;
}
