import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/app/routing/app_destinations.dart';
import 'package:activity_learning_tracker/app/routing/app_router.dart';
import 'package:activity_learning_tracker/app/theme/app_theme.dart';
import 'package:activity_learning_tracker/features/analytics/analytics_screen.dart';
import 'package:activity_learning_tracker/features/dashboard/dashboard_screen.dart';
import 'package:activity_learning_tracker/features/search/global_search_screen.dart';
import 'package:activity_learning_tracker/infrastructure/database/connection/db_connection.dart';
import 'package:activity_learning_tracker/main.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('Design tokens & theme system', () {
    test('Breakpoints and scaled spacing follow density modes cleanly', () {
      expect(AppBreakpoints.isMobile(390), isTrue);
      expect(AppBreakpoints.isTablet(390), isFalse);
      expect(AppBreakpoints.isTablet(800), isTrue);
      expect(AppBreakpoints.isDesktop(800), isFalse);
      expect(AppBreakpoints.isDesktop(1280), isTrue);

      expect(
        AppSpacing.scaled(AppSpacing.md, AppDensityMode.compact),
        lessThan(AppSpacing.scaled(AppSpacing.md, AppDensityMode.comfortable)),
      );
      expect(
        AppSpacing.scaled(AppSpacing.md, AppDensityMode.spacious),
        greaterThan(
          AppSpacing.scaled(AppSpacing.md, AppDensityMode.comfortable),
        ),
      );
    });

    test('Theme factory produces light, dark, and high-contrast themes', () {
      final lightTheme = AppThemeFactory.build(
        brightness: Brightness.light,
        density: AppDensityMode.comfortable,
        accent: AppAccentPreset.tealSlate,
      );
      final darkTheme = AppThemeFactory.build(
        brightness: Brightness.dark,
        density: AppDensityMode.compact,
        accent: AppAccentPreset.indigoInk,
      );
      final highContrastTheme = AppThemeFactory.build(
        brightness: Brightness.light,
        density: AppDensityMode.spacious,
        accent: AppAccentPreset.tealSlate,
        highContrast: true,
        reduceMotion: true,
      );

      expect(lightTheme.brightness, Brightness.light);
      expect(darkTheme.brightness, Brightness.dark);
      expect(highContrastTheme.brightness, Brightness.light);
      expect(highContrastTheme.colorScheme.primary, const Color(0xFF0A3D3B));
      expect(
        highContrastTheme.extension<AppSemanticColors>(),
        equals(AppSemanticColors.highContrast),
      );
    });

    testWidgets('AppMotion respects reduced-motion preference', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              final normal = AppMotion.resolve(
                context,
                AppMotion.normal,
                forceReduced: false,
              );
              final reduced = AppMotion.resolve(
                context,
                AppMotion.normal,
                forceReduced: true,
              );
              return Text('${normal.inMilliseconds}:${reduced.inMilliseconds}');
            },
          ),
        ),
      );

      expect(find.text('220:0'), findsOneWidget);
    });
  });

  group('Adaptive navigation shell & deep routing', () {
    testWidgets('Desktop 1280x800 renders sidebar and all 12 destinations', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        const ProviderScope(child: ActivityLearningTrackerApp()),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NavigationRail), findsNothing);
      expect(find.byType(NavigationBar), findsNothing);
      for (final dest in AppDestination.values) {
        expect(find.text(dest.label), findsWidgets);
      }

      // Keyboard shortcuts: Ctrl+K -> Global Search, Alt+2 -> Activities & Habits
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.byType(GlobalSearchScreen), findsOneWidget);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.digit2);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.digit2);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();
      expect(find.text('Local database not connected'), findsOneWidget);

      // Alt+B collapses sidebar labels; Alt+B expands again
      expect(find.byTooltip('Collapse sidebar (Alt+B)'), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyB);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyB);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Expand sidebar (Alt+B)'), findsOneWidget);
    });

    testWidgets('Tablet 800x900 renders NavigationRail and opens drawer', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(800, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        const ProviderScope(child: ActivityLearningTrackerApp()),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);

      await tester.tap(find.byTooltip('All destinations'));
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsOneWidget);
      expect(find.text('Analytics & Reports'), findsOneWidget);
    });

    testWidgets('Mobile 390x844 renders bottom NavigationBar and More drawer', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        const ProviderScope(child: ActivityLearningTrackerApp()),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);

      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsOneWidget);

      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Settings & Diagnostics'), findsOneWidget);
    });

    testWidgets(
      'Supports deep link initial location and accessible chart toggle',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appRouterProvider.overrideWith(
                (ref) => createAppRouter(initialLocation: '/analytics'),
              ),
            ],
            child: const ActivityLearningTrackerApp(),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(AnalyticsScreen), findsOneWidget);

        // Accessible Bar View <-> Table View switch on AppAccessibleChartPlaceholder pattern
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: AppAccessibleChartPlaceholder(
                    title: 'Weekly Focus Pattern (Accessible Chart Pattern)',
                    isSampleData: true,
                    rows: [
                      (label: 'Mon', value: 45, unit: 'min'),
                      (label: 'Tue', value: 60, unit: 'min'),
                      (label: 'Wed', value: 30, unit: 'min'),
                      (label: 'Thu', value: 75, unit: 'min'),
                      (label: 'Fri', value: 50, unit: 'min'),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Weekly Focus Pattern (Accessible Chart Pattern)'),
          findsOneWidget,
        );

        await tester.tap(find.text('Table View'));
        await tester.pumpAndSettle();
        expect(find.byType(DataTable), findsOneWidget);
        expect(find.text('Bar View'), findsOneWidget);
      },
    );
  });

  group('Dashboard foundation & universal states', () {
    testWidgets(
      'Dashboard lists all 10 widgets and distinguishes sample vs DB',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseOpenerProvider.overrideWithValue(({
                required String databaseName,
                String? nativeDirectoryPath,
                String? hexKey256,
              }) async {
                return DatabaseConnectionResult(
                  executor: NativeDatabase.memory(),
                  backendName: 'sqlite_test_memory',
                  isDurable: true,
                  encryptionActive: false,
                );
              }),
            ],
            child: const ActivityLearningTrackerApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Activities: 0'), findsOneWidget);
        expect(find.text('Empty / Shell'), findsWidgets);

        // Verify all 10 widget headings are reachable by scrolling.
        final contentScrollable = find.byType(Scrollable).last;
        for (final widgetId in DashboardWidgetId.values) {
          final finder = find.descendant(
            of: find.byType(DashboardScreen),
            matching: find.text(widgetId.title),
          );
          await tester.scrollUntilVisible(
            finder,
            120,
            scrollable: contentScrollable,
          );
          expect(finder, findsOneWidget);
        }

        // Toggle Sample Preview on
        await tester.scrollUntilVisible(
          find.text('Sample Preview'),
          -120,
          scrollable: contentScrollable,
        );
        await tester.tap(find.text('Sample Preview'));
        await tester.pumpAndSettle();
        expect(find.text('Sample Data'), findsWidgets);

        // Configure Widgets: hide one widget and restore defaults
        await tester.tap(find.text('Configure Widgets'));
        await tester.pumpAndSettle();
        expect(find.text('Configure Dashboard Widgets'), findsOneWidget);
        await tester.tap(find.byType(Checkbox).first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Restore Defaults'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        expect(find.text('Daily overview'), findsOneWidget);
      },
    );

    testWidgets(
      'Settings drives theme, non-durable warning, offline, save states, confirm + undo',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appRouterProvider.overrideWith(
                (ref) => createAppRouter(initialLocation: '/settings'),
              ),
            ],
            child: const ActivityLearningTrackerApp(),
          ),
        );
        await tester.pumpAndSettle();

        // High contrast + Compact density
        await tester.tap(find.text('High Contrast'));
        await tester.tap(find.text('Compact'));
        await tester.pumpAndSettle();

        // Simulate offline, non-durable storage warning, permission denied
        final settingsScrollable = find.byType(Scrollable).last;
        await tester.scrollUntilVisible(
          find.text('Simulate Offline Banner'),
          120,
          scrollable: settingsScrollable,
        );
        await tester.tap(find.text('Simulate Offline Banner'));
        await tester.tap(find.text('Simulate Non-Durable Storage Warning'));
        await tester.tap(find.text('Simulate Permission Denied Banner'));
        await tester.pumpAndSettle();

        expect(find.text('Offline (Local-First)'), findsOneWidget);
        expect(
          find.textContaining('Durable storage unavailable'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Optional Permission Declined'),
          findsOneWidget,
        );

        // Saving / Saved / Failed honest persistence statuses
        await tester.scrollUntilVisible(
          find.text('Show Saving'),
          120,
          scrollable: settingsScrollable,
        );
        await tester.ensureVisible(find.text('Show Saving'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Show Saving'));
        await tester.pumpAndSettle();
        expect(find.text('Saving...'), findsOneWidget);

        await tester.ensureVisible(find.text('Show Saved'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Show Saved'));
        await tester.pumpAndSettle();
        expect(find.text('Saved Locally'), findsOneWidget);

        await tester.ensureVisible(find.text('Show Save Failure'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Show Save Failure'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Save Failed'), findsOneWidget);

        // Confirm dialog + Undo flow on Reset Appearance Defaults
        await tester.scrollUntilVisible(
          find.text('Reset Appearance Defaults'),
          -120,
          scrollable: settingsScrollable,
        );
        await tester.ensureVisible(find.text('Reset Appearance Defaults'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Reset Appearance Defaults'));
        await tester.pumpAndSettle();
        expect(find.text('Reset appearance settings?'), findsOneWidget);
        await tester.tap(find.text('Reset'));
        await tester.pumpAndSettle();
        expect(find.text('Appearance settings reset.'), findsOneWidget);
        expect(find.text('Undo'), findsOneWidget);
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
      },
    );

    testWidgets('Shows Storage Unavailable error view and recovers on retry', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      var attempts = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseOpenerProvider.overrideWithValue(({
              required String databaseName,
              String? nativeDirectoryPath,
              String? hexKey256,
            }) async {
              attempts++;
              if (attempts == 1) {
                throw StateError('Simulated storage lock failure');
              }
              return DatabaseConnectionResult(
                executor: NativeDatabase.memory(),
                backendName: 'sqlite_recovered',
                isDurable: true,
                encryptionActive: false,
              );
            }),
          ],
          child: const ActivityLearningTrackerApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Storage Unavailable'), findsOneWidget);
      expect(
        find.textContaining('Simulated storage lock failure'),
        findsOneWidget,
      );

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('Storage Unavailable'), findsNothing);
      expect(find.textContaining('sqlite_recovered'), findsOneWidget);
    });

    testWidgets('Exposes explicit Semantics labels for headers and badges', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final semanticsHandle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          const ProviderScope(child: ActivityLearningTrackerApp()),
        );
        await tester.pumpAndSettle();

        expect(find.bySemanticsLabel(RegExp('Home')), findsWidgets);
        final searchFinder = find.byTooltip('Search (Ctrl+K)');
        expect(searchFinder, findsAtLeastNWidgets(1));
        expect(
          tester.getSemantics(searchFinder.first).tooltip,
          'Search (Ctrl+K)',
        );
        expect(find.text('Standalone Local Mode'), findsOneWidget);
      } finally {
        semanticsHandle.dispose();
      }
    });

    testWidgets(
      'Meets WCAG tap target, label, and text contrast guidelines and 2.0x text scaling',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        for (final pref in [
          AppThemePreference.light,
          AppThemePreference.dark,
          AppThemePreference.highContrast,
        ]) {
          final container = ProviderContainer();
          addTearDown(container.dispose);
          container.read(themeSettingsProvider.notifier)
            ..setThemePreference(pref)
            ..setTextScale(pref == AppThemePreference.highContrast ? 2.0 : 1.0);

          final semanticsHandle = tester.ensureSemantics();
          try {
            await tester.pumpWidget(
              UncontrolledProviderScope(
                key: ValueKey(pref),
                container: container,
                child: ActivityLearningTrackerApp(key: ValueKey(pref)),
              ),
            );
            await tester.pumpAndSettle();

            await expectLater(
              tester,
              meetsGuideline(androidTapTargetGuideline),
              reason: 'androidTapTargetGuideline for $pref',
            );
            await expectLater(
              tester,
              meetsGuideline(iOSTapTargetGuideline),
              reason: 'iOSTapTargetGuideline for $pref',
            );
            await expectLater(
              tester,
              meetsGuideline(labeledTapTargetGuideline),
              reason: 'labeledTapTargetGuideline for $pref',
            );
            await expectLater(
              tester,
              meetsGuideline(textContrastGuideline),
              reason: 'textContrastGuideline for $pref',
            );
          } finally {
            semanticsHandle.dispose();
          }
        }
      },
    );
  });
}
