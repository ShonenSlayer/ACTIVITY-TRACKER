@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/application/services/support_diagnostics_builder.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:activity_learning_tracker/infrastructure/repositories/drift_preferences_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

void main() {
  test(
    'B06 Schema v15 -> v16 migration adds locale_code safely & preserves data',
    () async {
      final tempDir = Directory.systemTemp.createTempSync('alt_migr_v16_');
      addTearDown(() async {
        try {
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        } catch (_) {}
      });

      final dbFile = File(
        '${tempDir.path}${Platform.pathSeparator}migr.sqlite',
      );
      final v15Db = raw_sqlite.sqlite3.open(dbFile.path);
      v15Db.execute('''
      CREATE TABLE appearance_preferences (
        id TEXT PRIMARY KEY NOT NULL,
        theme_preference TEXT NOT NULL DEFAULT 'system',
        density_mode TEXT NOT NULL DEFAULT 'comfortable',
        accent_preset TEXT NOT NULL DEFAULT 'tealSlate',
        text_scale REAL NOT NULL DEFAULT 1.0,
        reduce_motion INTEGER NOT NULL DEFAULT 0,
        updated_at_utc_ms INTEGER NOT NULL
      );
      INSERT INTO appearance_preferences(id, theme_preference, density_mode, accent_preset, text_scale, reduce_motion, updated_at_utc_ms)
      VALUES ('default', 'dark', 'compact', 'indigoInk', 1.25, 1, 1700000000000);
      PRAGMA user_version = 15;
    ''');
      v15Db.close();

      final upgraded = db_schema.AppDatabase(NativeDatabase(dbFile));
      addTearDown(upgraded.close);

      expect(upgraded.schemaVersion, greaterThanOrEqualTo(16));
      final prefsRepo = DriftPreferencesRepository(upgraded);
      final loaded = await prefsRepo.loadAppearancePreferences();
      expect(loaded, isNotNull);
      expect(loaded!.themePreference, AppThemePreference.dark);
      expect(loaded.density, AppDensityMode.compact);
      expect(loaded.localePreference, AppLocalePreference.system);

      await prefsRepo.saveAppearancePreferences(
        themePreference: loaded.themePreference,
        density: loaded.density,
        accent: loaded.accent,
        textScale: loaded.textScale,
        reduceMotion: loaded.reduceMotion,
        localePreference: AppLocalePreference.ar,
        nowUtc: DateTime.utc(2026, 12, 26),
      );
      final updated = await prefsRepo.loadAppearancePreferences();
      expect(updated!.localePreference, AppLocalePreference.ar);

      // Invalid locale string falls back safely to AppLocalePreference.system.
      await upgraded.customStatement(
        "UPDATE appearance_preferences SET locale_code = 'zz_INVALID' WHERE id = 'default';",
      );
      final fallback = await prefsRepo.loadAppearancePreferences();
      expect(fallback!.localePreference, AppLocalePreference.system);

      final fkCheck = await upgraded
          .customSelect('PRAGMA foreign_key_check;')
          .get();
      expect(fkCheck, isEmpty);
      final integrity = await upgraded
          .customSelect('PRAGMA integrity_check;')
          .get();
      expect(integrity.single.data.values.first, 'ok');
    },
  );

  test('SupportDiagnosticsBuilder strictly redacts paths, passphrases, and hex keys', () {
    final jsonText = SupportDiagnosticsBuilder.buildPrettyJson(
      applicationName: 'Activity & Learning Tracker',
      version: '1.0.0+1',
      schemaVersion: 16,
      storageBackend: 'native_sqlite3mc',
      isDurable: true,
      encryptionMode: 'passphrase',
      encryptionActive: true,
      localeCode: 'ar',
      themeMode: 'highContrast',
      density: 'comfortable',
      textScale: 1.5,
      reduceMotion: true,
      aggregateCounts: const {'activities': 4, 'learning': 2, 'notes': 3},
      platformCapabilities: const [
        'Local Keystore:ready',
        'Error path C:\\Users\\alice\\secret\\vault.sqlite',
      ],
      recentStatusMessage:
          'Failed opening /home/bob/notes passphrase=MyTopSecret!1 key=${"a" * 64}',
      generatedAtUtc: DateTime.utc(2026, 12, 26, 12),
    );

    final decoded = jsonDecode(jsonText) as Map<String, dynamic>;
    expect(decoded['format'], 'alt-support-diagnostics/v1');
    expect(jsonText, isNot(contains('alice')));
    expect(jsonText, isNot(contains('bob')));
    expect(jsonText, isNot(contains('MyTopSecret!1')));
    expect(jsonText, isNot(contains('a' * 64)));
    expect(jsonText, contains('<local-user>'));
    expect(jsonText, contains('passphrase=<redacted>'));
    expect(jsonText, contains('<redacted-hex>'));
    expect(decoded['aggregateCounts'], {
      'activities': 4,
      'learning': 2,
      'notes': 3,
    });
  });
}
