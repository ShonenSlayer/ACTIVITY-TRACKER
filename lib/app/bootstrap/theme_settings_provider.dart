import 'dart:async' show unawaited;

import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart';
import 'package:activity_learning_tracker/infrastructure/repositories/drift_preferences_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Immutable UI appearance and accessibility preferences.
final class ThemeSettingsState {
  const ThemeSettingsState({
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

  ThemeSettingsState copyWith({
    AppThemePreference? themePreference,
    AppDensityMode? density,
    AppAccentPreset? accent,
    double? textScale,
    bool? reduceMotion,
    AppLocalePreference? localePreference,
  }) {
    return ThemeSettingsState(
      themePreference: themePreference ?? this.themePreference,
      density: density ?? this.density,
      accent: accent ?? this.accent,
      textScale: textScale ?? this.textScale,
      reduceMotion: reduceMotion ?? this.reduceMotion,
      localePreference: localePreference ?? this.localePreference,
    );
  }
}

/// Manages UI theme & accessibility settings backed by [AppearancePreferences]
/// inside [AppDatabase] with corruption-safe accessible defaults.
final class ThemeSettingsNotifier extends Notifier<ThemeSettingsState> {
  AppDatabase? _loadedForDb;
  bool _dirtyBeforeHydrate = false;

  @override
  ThemeSettingsState build() {
    ref.listen<AppearancePreferencesRecord?>(
      storageBootstrapProvider.select((s) => s.hydratedAppearance),
      (prev, next) {
        if (next != null && !_dirtyBeforeHydrate) {
          _applyRecord(next);
        }
      },
    );
    ref.listen<AppDatabase?>(
      storageBootstrapProvider.select((s) => s.database),
      (prev, next) {
        if (next != null && !identical(next, _loadedForDb)) {
          _loadedForDb = next;
          unawaited(hydrateFromDatabase(next));
        }
      },
    );
    final bootstrap = ref.read(storageBootstrapProvider);
    if (bootstrap.database != null) {
      _loadedForDb = bootstrap.database;
    }
    if (bootstrap.hydratedAppearance != null && !_dirtyBeforeHydrate) {
      final rec = bootstrap.hydratedAppearance!;
      return ThemeSettingsState(
        themePreference: rec.themePreference,
        density: rec.density,
        accent: rec.accent,
        textScale: rec.textScale,
        reduceMotion: rec.reduceMotion,
        localePreference: rec.localePreference,
      );
    }
    return const ThemeSettingsState();
  }

  void _applyRecord(AppearancePreferencesRecord rec) {
    state = ThemeSettingsState(
      themePreference: rec.themePreference,
      density: rec.density,
      accent: rec.accent,
      textScale: rec.textScale,
      reduceMotion: rec.reduceMotion,
      localePreference: rec.localePreference,
    );
  }

  /// Hydrates persisted preferences from [db] cleanly before shell reveal,
  /// honoring in-session user changes made prior to load completion.
  Future<void> hydrateFromDatabase(AppDatabase db) async {
    _loadedForDb = db;
    final rec = await DriftPreferencesRepository(db)
        .loadAppearancePreferences();
    if (!ref.mounted || rec == null) return;
    if (_dirtyBeforeHydrate) return;
    state = ThemeSettingsState(
      themePreference: rec.themePreference,
      density: rec.density,
      accent: rec.accent,
      textScale: rec.textScale,
      reduceMotion: rec.reduceMotion,
      localePreference: rec.localePreference,
    );
  }

  void _persist(ThemeSettingsState next) {
    final db = ref.read(storageBootstrapProvider).database;
    if (db == null) return;
    unawaited(
      DriftPreferencesRepository(db).saveAppearancePreferences(
        themePreference: next.themePreference,
        density: next.density,
        accent: next.accent,
        textScale: next.textScale,
        reduceMotion: next.reduceMotion,
        localePreference: next.localePreference,
        nowUtc: DateTime.now().toUtc(),
      ),
    );
  }

  void setLocalePreference(AppLocalePreference value) {
    _dirtyBeforeHydrate = true;
    final next = state.copyWith(localePreference: value);
    state = next;
    _persist(next);
  }

  void setThemePreference(AppThemePreference value) {
    _dirtyBeforeHydrate = true;
    final next = state.copyWith(themePreference: value);
    state = next;
    _persist(next);
  }

  void setDensity(AppDensityMode value) {
    _dirtyBeforeHydrate = true;
    final next = state.copyWith(density: value);
    state = next;
    _persist(next);
  }

  void setAccent(AppAccentPreset value) {
    _dirtyBeforeHydrate = true;
    final next = state.copyWith(accent: value);
    state = next;
    _persist(next);
  }

  void setTextScale(double value) {
    _dirtyBeforeHydrate = true;
    final safe = value.isFinite ? value.clamp(0.85, 2.0) : 1.0;
    final next = state.copyWith(textScale: safe);
    state = next;
    _persist(next);
  }

  void setReduceMotion(bool value) {
    _dirtyBeforeHydrate = true;
    final next = state.copyWith(reduceMotion: value);
    state = next;
    _persist(next);
  }

  void applyState(ThemeSettingsState nextState) {
    _dirtyBeforeHydrate = true;
    final safeScale = nextState.textScale.isFinite
        ? nextState.textScale.clamp(0.85, 2.0)
        : 1.0;
    final next = nextState.copyWith(textScale: safeScale);
    state = next;
    _persist(next);
  }

  void resetDefaults() {
    _dirtyBeforeHydrate = true;
    const next = ThemeSettingsState();
    state = next;
    final db = ref.read(storageBootstrapProvider).database;
    if (db != null) {
      unawaited(
        DriftPreferencesRepository(db)
            .resetAppearancePreferences(nowUtc: DateTime.now().toUtc()),
      );
    }
  }
}

final themeSettingsProvider =
    NotifierProvider<ThemeSettingsNotifier, ThemeSettingsState>(
      ThemeSettingsNotifier.new,
    );
