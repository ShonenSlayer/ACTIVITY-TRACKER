import 'dart:convert';

import 'package:activity_learning_tracker/infrastructure/database/app_database.dart'
    as db_schema;
import 'package:drift/drift.dart';

final class DashboardPreferencesRecord {
  const DashboardPreferencesRecord({
    required this.widgetOrder,
    required this.hiddenWidgetIds,
    required this.wideWidgetIds,
    required this.showSamplePreview,
    required this.recentSearches,
  });

  final List<String> widgetOrder;
  final Set<String> hiddenWidgetIds;
  final Set<String> wideWidgetIds;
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
}
