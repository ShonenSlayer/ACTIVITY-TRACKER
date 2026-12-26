import 'package:activity_learning_tracker/app/app_identity.dart';
import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/app/routing/app_router.dart';
import 'package:activity_learning_tracker/app/theme/app_theme.dart';
import 'package:activity_learning_tracker/infrastructure/database/connection/platform_database_opener.dart';
import 'package:activity_learning_tracker/l10n/app_localizations.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SemanticsBinding.instance.ensureSemantics();
  runApp(
    ProviderScope(
      overrides: [
        databaseOpenerProvider.overrideWithValue(openPlatformDatabase),
      ],
      child: const ActivityLearningTrackerApp(),
    ),
  );
}

/// Root application widget configured with Riverpod, GoRouter, and design themes.
class ActivityLearningTrackerApp extends ConsumerStatefulWidget {
  /// Creates the root application widget.
  const ActivityLearningTrackerApp({
    this.identity = AppIdentityConfig.defaultConfig,
    super.key,
  });

  /// Configurable application identity metadata.
  final AppIdentityConfig identity;

  @override
  ConsumerState<ActivityLearningTrackerApp> createState() =>
      _ActivityLearningTrackerAppState();
}

class _ActivityLearningTrackerAppState
    extends ConsumerState<ActivityLearningTrackerApp> {
  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(storageBootstrapProvider.notifier).initialize(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeSettings = ref.watch(themeSettingsProvider);
    final router = ref.watch(appRouterProvider);
    final isHighContrast =
        themeSettings.themePreference == AppThemePreference.highContrast;

    final themeMode = switch (themeSettings.themePreference) {
      AppThemePreference.system ||
      AppThemePreference.highContrast => ThemeMode.system,
      AppThemePreference.light => ThemeMode.light,
      AppThemePreference.dark => ThemeMode.dark,
    };

    return MaterialApp.router(
      title: widget.identity.applicationName,
      onGenerateTitle: (context) =>
          AppLocalizations.of(context)?.appTitle ??
          widget.identity.applicationName,
      locale: themeSettings.localePreference.toLocale,
      localizationsDelegates: [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
      themeMode: themeMode,
      theme: AppThemeFactory.build(
        brightness: Brightness.light,
        accent: themeSettings.accent,
        density: themeSettings.density,
        highContrast: isHighContrast,
        reduceMotion: themeSettings.reduceMotion,
      ),
      darkTheme: AppThemeFactory.build(
        brightness: Brightness.dark,
        accent: themeSettings.accent,
        density: themeSettings.density,
        highContrast: isHighContrast,
        reduceMotion: themeSettings.reduceMotion,
      ),
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final composedScale =
            (media.textScaler.scale(1.0) * themeSettings.textScale)
                .clamp(0.85, 3.0)
                .toDouble();
        return MediaQuery(
          data: media.copyWith(
            textScaler: TextScaler.linear(composedScale),
            disableAnimations:
                media.disableAnimations || themeSettings.reduceMotion,
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
