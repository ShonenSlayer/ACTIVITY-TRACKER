import 'dart:convert';

import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:drift/drift.dart';

final class AppearancePreferencesRecord {
  const AppearancePreferencesRecord({
    this.themePreference = AppThemePreference.system,
    this.density = AppDensityMode.comfortable,
    this.accent = AppAccentPreset.tealSlate,
    this.textScale = 1.0,
    this.reduceMotion = false,
    this.localePreference = AppLocalePreference.system,
  });

  final AppThemePreference themePreference;
  final AppDensityMode density;
  final AppAccentPreset accent;
  final double textScale;
  final bool reduceMotion;
  final AppLocalePreference localePreference;
}

final class DashboardPreferencesRecord {
  const DashboardPreferencesRecord({
    required this.widgetOrder,
    required this.hiddenWidgetIds,
    required this.wideWidgetIds,
    required this.showSamplePreview,
    required this.recentSearches,
    this.widgetSizes = const {},
  });

  final List<String> widgetOrder;
  final Set<String> hiddenWidgetIds;
  final Set<String> wideWidgetIds;
  final Map<String, String> widgetSizes;
  final bool showSamplePreview;
  final List<String> recentSearches;
}

/// Persists non-sensitive Dashboard customization and capped recent search strings.
final class DriftPreferencesRepository {
  const DriftPreferencesRepository(this.db);

  static const String defaultId = 'default';
  static const int maxRecentSearches = 10;

  final db_schema.AppDatabase db;

  Future<DashboardPreferencesRecord?> loadDashboardPreferences() async {
    final row = await (db.select(
      db.dashboardPreferences,
    )..where((t) => t.id.equals(defaultId))).getSingleOrNull();
    if (row == null) return null;
    return DashboardPreferencesRecord(
      widgetOrder: _decodeStringList(row.widgetOrderJson),
      hiddenWidgetIds: _decodeStringList(row.hiddenWidgetIdsJson).toSet(),
      wideWidgetIds: _decodeStringList(row.wideWidgetIdsJson).toSet(),
      widgetSizes: _decodeStringMap(row.widgetSizesJson),
      showSamplePreview: row.showSamplePreview,
      recentSearches: _decodeStringList(row.recentSearchesJson),
    );
  }

  Future<void> saveDashboardLayout({
    required List<String> widgetOrder,
    required Set<String> hiddenWidgetIds,
    required Set<String> wideWidgetIds,
    required bool showSamplePreview,
    required DateTime nowUtc,
    Map<String, String>? widgetSizes,
  }) async {
    await db.transaction(() async {
      final existing = await loadDashboardPreferences();
      await db
          .into(db.dashboardPreferences)
          .insertOnConflictUpdate(
            db_schema.DashboardPreferencesCompanion.insert(
              id: defaultId,
              widgetOrderJson: Value(jsonEncode(widgetOrder)),
              hiddenWidgetIdsJson: Value(jsonEncode(hiddenWidgetIds.toList())),
              wideWidgetIdsJson: Value(jsonEncode(wideWidgetIds.toList())),
              widgetSizesJson: Value(
                jsonEncode(
                  widgetSizes ??
                      existing?.widgetSizes ??
                      const <String, String>{},
                ),
              ),
              showSamplePreview: Value(showSamplePreview),
              recentSearchesJson: Value(
                jsonEncode(existing?.recentSearches ?? const <String>[]),
              ),
              updatedAtUtcMs: nowUtc.toUtc().millisecondsSinceEpoch,
            ),
          );
    });
  }

  Future<List<String>> recordRecentSearch(
    String query, {
    required DateTime nowUtc,
  }) async {
    final clean = query.trim();
    if (clean.isEmpty) {
      final existing = await loadDashboardPreferences();
      return existing?.recentSearches ?? const <String>[];
    }
    return db.transaction(() async {
      final existing = await loadDashboardPreferences();
      final next = <String>[
        clean,
        for (final prev in existing?.recentSearches ?? const <String>[])
          if (prev.toLowerCase() != clean.toLowerCase()) prev,
      ].take(maxRecentSearches).toList();
      await db
          .into(db.dashboardPreferences)
          .insertOnConflictUpdate(
            db_schema.DashboardPreferencesCompanion.insert(
              id: defaultId,
              widgetOrderJson: Value(
                jsonEncode(existing?.widgetOrder ?? const <String>[]),
              ),
              hiddenWidgetIdsJson: Value(
                jsonEncode(
                  existing?.hiddenWidgetIds.toList() ?? const <String>[],
                ),
              ),
              wideWidgetIdsJson: Value(
                jsonEncode(
                  existing?.wideWidgetIds.toList() ?? const <String>[],
                ),
              ),
              showSamplePreview: Value(existing?.showSamplePreview ?? false),
              recentSearchesJson: Value(jsonEncode(next)),
              updatedAtUtcMs: nowUtc.toUtc().millisecondsSinceEpoch,
            ),
          );
      return next;
    });
  }

  Future<void> clearRecentSearches({required DateTime nowUtc}) async {
    await db.transaction(() async {
      final existing = await loadDashboardPreferences();
      if (existing == null) return;
      await db
          .into(db.dashboardPreferences)
          .insertOnConflictUpdate(
            db_schema.DashboardPreferencesCompanion.insert(
              id: defaultId,
              widgetOrderJson: Value(jsonEncode(existing.widgetOrder)),
              hiddenWidgetIdsJson: Value(
                jsonEncode(existing.hiddenWidgetIds.toList()),
              ),
              wideWidgetIdsJson: Value(
                jsonEncode(existing.wideWidgetIds.toList()),
              ),
              showSamplePreview: Value(existing.showSamplePreview),
              recentSearchesJson: const Value('[]'),
              updatedAtUtcMs: nowUtc.toUtc().millisecondsSinceEpoch,
            ),
          );
    });
  }

  Future<void> resetDashboardLayout({required DateTime nowUtc}) async {
    await db.transaction(() async {
      final existing = await loadDashboardPreferences();
      await db
          .into(db.dashboardPreferences)
          .insertOnConflictUpdate(
            db_schema.DashboardPreferencesCompanion.insert(
              id: defaultId,
              widgetOrderJson: const Value('[]'),
              hiddenWidgetIdsJson: const Value('[]'),
              wideWidgetIdsJson: const Value('[]'),
              widgetSizesJson: const Value('{}'),
              showSamplePreview: const Value(false),
              recentSearchesJson: Value(
                jsonEncode(existing?.recentSearches ?? const <String>[]),
              ),
              updatedAtUtcMs: nowUtc.toUtc().millisecondsSinceEpoch,
            ),
          );
    });
  }

  List<String> _decodeStringList(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.map((e) => e.toString()).toList();
      }
    } catch (_) {}
    return const <String>[];
  }

  Map<String, String> _decodeStringMap(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return {
          for (final entry in decoded.entries)
            entry.key.toString(): entry.value.toString(),
        };
      }
    } catch (_) {}
    return const <String, String>{};
  }

  /// Loads persisted appearance and accessibility preferences safely, falling back
  /// to accessible defaults if missing, malformed, or out-of-range.
  Future<AppearancePreferencesRecord?> loadAppearancePreferences() async {
    try {
      final row = await (db.select(
        db.appearancePreferences,
      )..where((t) => t.id.equals(defaultId))).getSingleOrNull();
      if (row == null) return null;
      return AppearancePreferencesRecord(
        themePreference: _parseEnum(
          AppThemePreference.values,
          row.themePreference,
          AppThemePreference.system,
        ),
        density: _parseEnum(
          AppDensityMode.values,
          row.densityMode,
          AppDensityMode.comfortable,
        ),
        accent: _parseEnum(
          AppAccentPreset.values,
          row.accentPreset,
          AppAccentPreset.tealSlate,
        ),
        textScale: _sanitizeTextScale(row.textScale),
        reduceMotion: row.reduceMotion,
        localePreference: AppLocalePreference.parse(row.localeCode),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveAppearancePreferences({
    required AppThemePreference themePreference,
    required AppDensityMode density,
    required AppAccentPreset accent,
    required double textScale,
    required bool reduceMotion,
    required DateTime nowUtc,
    AppLocalePreference localePreference = AppLocalePreference.system,
  }) async {
    final safeScale = _sanitizeTextScale(textScale);
    await db.transaction(() async {
      await db
          .into(db.appearancePreferences)
          .insertOnConflictUpdate(
            db_schema.AppearancePreferencesCompanion.insert(
              id: defaultId,
              themePreference: Value(themePreference.name),
              densityMode: Value(density.name),
              accentPreset: Value(accent.name),
              textScale: Value(safeScale),
              reduceMotion: Value(reduceMotion),
              localeCode: Value(localePreference.code),
              updatedAtUtcMs: nowUtc.toUtc().millisecondsSinceEpoch,
            ),
          );
    });
  }

  Future<void> resetAppearancePreferences({required DateTime nowUtc}) async {
    await saveAppearancePreferences(
      themePreference: AppThemePreference.system,
      density: AppDensityMode.comfortable,
      accent: AppAccentPreset.tealSlate,
      textScale: 1.0,
      reduceMotion: false,
      localePreference: AppLocalePreference.system,
      nowUtc: nowUtc,
    );
  }

  T _parseEnum<T extends Enum>(List<T> values, String raw, T fallback) {
    final trimmed = raw.trim();
    for (final v in values) {
      if (v.name == trimmed) return v;
    }
    return fallback;
  }

  double _sanitizeTextScale(double raw) {
    if (!raw.isFinite) return 1.0;
    return raw.clamp(0.85, 2.0);
  }
}
