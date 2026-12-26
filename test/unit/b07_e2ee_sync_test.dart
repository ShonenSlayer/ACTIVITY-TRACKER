@TestOn('vm')
library;

import 'dart:io';

import 'package:activity_learning_tracker/application/services/e2ee_sync_service.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/units/measurement.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/note.dart';
import 'package:activity_learning_tracker/domain/services/backup_bundle_codec.dart';
import 'package:activity_learning_tracker/domain/services/sync_protocol_codec.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/repositories/drift_activity_repository.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_note_journal_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

void main() {
  test('B07 Schema v16 -> v17 migration creates sync & saved report tables cleanly', () async {
    final tempDir = Directory.systemTemp.createTempSync('alt_migr_v17_');
    addTearDown(() async {
      try {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      } catch (_) {}
    });
    final dbFile = File('${tempDir.path}${Platform.pathSeparator}v16.sqlite');
    final raw = raw_sqlite.sqlite3.open(dbFile.path);
    raw.execute('''
      CREATE TABLE dashboard_preferences (
        id TEXT PRIMARY KEY NOT NULL,
        widget_order_json TEXT NOT NULL DEFAULT '[]',
        hidden_widget_ids_json TEXT NOT NULL DEFAULT '[]',
        wide_widget_ids_json TEXT NOT NULL DEFAULT '[]',
        show_sample_preview INTEGER NOT NULL DEFAULT 0,
        recent_searches_json TEXT NOT NULL DEFAULT '[]',
        updated_at_utc_ms INTEGER NOT NULL
      );
      INSERT INTO dashboard_preferences(id, updated_at_utc_ms) VALUES ('default', 1700000000000);
      PRAGMA user_version = 16;
    ''');
    raw.close();

    final upgraded = db_schema.AppDatabase(NativeDatabase(dbFile));
    addTearDown(upgraded.close);

    expect(upgraded.schemaVersion, 17);
    final tables = await upgraded
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type='table' AND name IN "
          "('device_sync_profiles', 'sync_peer_cursors', 'sync_conflict_records', 'saved_analytics_reports');",
        )
        .get();
    expect(tables.length, 4);
    final cols = await upgraded
        .customSelect('PRAGMA table_info("dashboard_preferences");')
        .get();
    expect(
      cols.any((r) => r.read<String>('name') == 'widget_sizes_json'),
      isTrue,
    );
  });

  test('B07 E2EE Sync converges two offline DBs, blocks wrong passphrase/replay/tampering, & resolves conflicts without loss', () async {
    final dbA = db_schema.AppDatabase(NativeDatabase.memory());
    final dbB = db_schema.AppDatabase(NativeDatabase.memory());
    addTearDown(dbA.close);
    addTearDown(dbB.close);

    const ids = UuidV4Generator();
    final t0 = DateTime.utc(2026, 12, 26, 10);
    final syncA = E2eeSyncService(dbA, ids: ids);
    final syncB = E2eeSyncService(dbB, ids: ids);

    // Unlinked transport rejects outbound network sync.
    await expectLater(
      () => InMemorySyncTransport().uploadEncryptedPacket(
        kind: SyncTransportKind.unlinked,
        endpointOrPath: '',
        packetId: 'p1',
        encryptedEnvelopeJson: '{}',
      ),
      throwsA(isA<SyncProtocolException>()),
    );

    final actRepoA = DriftActivityRepository(dbA, ids);
    final noteRepoA = DriftNoteJournalRepository(dbA, ids);
    final actId = ids.nextId();
    await actRepoA.saveActivity(
      ActivityDefinition(
        id: actId,
        title: 'Morning Walk',
        kind: ActivityKind.habit,
        measurement: const MeasurementDefinition(
          kind: MeasurementKind.duration,
          unit: 'min',
        ),
        lifecycle: LifecycleMetadata.created(t0),
      ),
    );
    await noteRepoA.saveNote(
      Note(
        id: ids.nextId(),
        title: 'Sync Note A',
        body: 'Encrypted synchronization body',
        contentFormat: NoteContentFormat.markdown,
        lifecycle: LifecycleMetadata.created(t0),
      ),
    );

    await syncA.configureProfile(
      accountLabel: 'Laptop A',
      transportKind: SyncTransportKind.localFolder,
      endpointOrPath: '/sync/shared',
      passphraseForFingerprint: 'SyncSecret!2026',
      nowUtc: t0,
    );

    final outA1 = await syncA.exportEncryptedDelta(
      syncPassphrase: 'SyncSecret!2026',
      nowUtc: t0,
    );
    expect(outA1.envelopeJson, isNot(contains('Morning Walk')));
    expect(
      outA1.envelopeJson,
      isNot(contains('Encrypted synchronization body')),
    );

    // Wrong passphrase rejected fail-closed.
    await expectLater(
      () => syncB.importEncryptedDelta(
        encryptedEnvelopeJson: outA1.envelopeJson,
        syncPassphrase: 'WrongPassphrase!1',
        nowUtc: t0.add(const Duration(seconds: 5)),
      ),
      throwsA(isA<SyncProtocolException>()),
    );

    // Tampered payload rejected fail-closed.
    final tampered = outA1.envelopeJson.replaceFirst(
      '"ciphertextB64":"',
      '"ciphertextB64":"AAAA',
    );
    await expectLater(
      () => syncB.importEncryptedDelta(
        encryptedEnvelopeJson: tampered,
        syncPassphrase: 'SyncSecret!2026',
        nowUtc: t0.add(const Duration(seconds: 6)),
      ),
      throwsA(isA<SyncProtocolException>()),
    );

    // Valid import on B applies records and updates notes_fts.
    final mergeB = await syncB.importEncryptedDelta(
      encryptedEnvelopeJson: outA1.envelopeJson,
      syncPassphrase: 'SyncSecret!2026',
      nowUtc: t0.add(const Duration(minutes: 1)),
    );
    expect(mergeB.appliedInserts, 2);
    expect(mergeB.newConflicts, 0);

    final actOnB = await DriftActivityRepository(
      dbB,
      ids,
    ).findActivityById(actId);
    expect(actOnB?.title, 'Morning Walk');
    final ftsB = await dbB
        .customSelect(
          "SELECT note_id FROM notes_fts WHERE notes_fts MATCH 'Encrypted';",
        )
        .get();
    expect(ftsB.length, 1);

    // Replay of same sequence #1 is rejected deterministically.
    await expectLater(
      () => syncB.importEncryptedDelta(
        encryptedEnvelopeJson: outA1.envelopeJson,
        syncPassphrase: 'SyncSecret!2026',
        nowUtc: t0.add(const Duration(minutes: 2)),
      ),
      throwsA(isA<SyncProtocolException>()),
    );

    // Concurrent offline divergence on both devices creates explicit conflict without silent overwrite.
    final t1 = t0.add(const Duration(minutes: 5));
    await DriftActivityRepository(dbB, ids).saveActivity(
      actOnB!.copyWith(
        title: 'Evening Walk (Edited on B)',
        lifecycle: actOnB.lifecycle.touch(t1),
      ),
    );
    final actOnA = (await actRepoA.findActivityById(actId))!;
    await actRepoA.saveActivity(
      actOnA.copyWith(
        title: 'Noon Walk (Edited on A)',
        lifecycle: actOnA.lifecycle.touch(t1),
      ),
    );

    final outB1 = await syncB.exportEncryptedDelta(
      syncPassphrase: 'SyncSecret!2026',
      nowUtc: t1,
    );
    final conflictReport = await syncA.importEncryptedDelta(
      encryptedEnvelopeJson: outB1.envelopeJson,
      syncPassphrase: 'SyncSecret!2026',
      nowUtc: t1.add(const Duration(seconds: 10)),
    );
    expect(conflictReport.newConflicts, 1);

    // Local title preserved cleanly until resolved.
    expect(
      (await actRepoA.findActivityById(actId))!.title,
      'Noon Walk (Edited on A)',
    );
    final pending = await syncA.listPendingConflicts();
    expect(pending.length, 1);

    await syncA.resolveConflict(
      conflictId: pending.single.id,
      choice: SyncConflictResolutionChoice.keepBoth,
      nowUtc: t1.add(const Duration(seconds: 20)),
    );
    expect(await syncA.listPendingConflicts(), isEmpty);
    final allActsA = await actRepoA.listActivities();
    expect(allActsA.length, 2);
    expect(
      allActsA.any((a) => a.title == 'Evening Walk (Edited on B) (Sync Copy)'),
      isTrue,
    );

    // Backup separation (REQ-NFR-05): device sync metadata is never in backup tables.
    expect(
      BackupBundleCodec.topologicalTableOrder.contains('device_sync_profiles'),
      isFalse,
    );
    expect(
      BackupBundleCodec.topologicalTableOrder.contains('sync_peer_cursors'),
      isFalse,
    );
    expect(
      BackupBundleCodec.topologicalTableOrder.contains(
        'saved_analytics_reports',
      ),
      isTrue,
    );
  });
}
