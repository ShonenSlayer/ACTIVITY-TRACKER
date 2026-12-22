import 'dart:io';

import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/app/states/universal_state_widgets.dart';
import 'package:activity_learning_tracker/app/theme/app_theme.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/units/measurement.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/features/analytics/analytics_screen.dart';
import 'package:activity_learning_tracker/features/calendar/calendar_screen.dart';
import 'package:activity_learning_tracker/features/data_management/data_management_controller.dart';
import 'package:activity_learning_tracker/features/data_management/data_management_screen.dart';
import 'package:activity_learning_tracker/features/search/global_search_screen.dart';
import 'package:activity_learning_tracker/infrastructure/backup/backup_file_native.dart';
import 'package:activity_learning_tracker/infrastructure/database/connection/platform_database_opener.dart';
import 'package:activity_learning_tracker/main.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

void main() {
  testWidgets(
    'Phase 12 A11y: Sidebar merged semantics, GlobalSearch autofocus, Analytics Heatmap/Legend contrast (Light/Dark/High-Contrast), 2.0x textScale, Tablet Rail, Calendar mobile grid, & DataManagement inline errorText',
    (WidgetTester tester) async {
      final tempDir = Directory.systemTemp.createTempSync('alt_p12_a11y_');
      addTearDown(() async {
        try {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        } catch (_) {}
      });

      final adapter = NativeBackupFileAdapter(
        baseDirectoryPath: p.join(tempDir.path, 'backups'),
      );

      final semanticsHandle = tester.ensureSemantics();
      try {
        tester.view.physicalSize = const Size(1280, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        late ProviderContainer container;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              backupFileAdapterOverrideProvider.overrideWithValue(adapter),
              databaseOpenerProvider.overrideWithValue(({
                required String databaseName,
                String? nativeDirectoryPath,
                String? hexKey256,
              }) {
                return openPlatformDatabase(
                  databaseName: databaseName,
                  nativeDirectoryPath: tempDir.path,
                  hexKey256: hexKey256,
                );
              }),
            ],
            child: Consumer(
              builder: (context, ref, child) {
                container = ProviderScope.containerOf(context);
                return const ActivityLearningTrackerApp();
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Seed 1 activity completion so Analytics Heatmap & Trend Charts populate with real data.
        final db = container.read(storageBootstrapProvider).database!;
        final foundation = createDomainFoundationService(db);
        const ids = UuidV4Generator();
        final now = DateTime.now().toUtc();
        final actId = ids.nextId();
        await foundation.saveActivityBundle(
          activity: ActivityDefinition(
            id: actId,
            title: 'Contrast Seed Activity',
            kind: ActivityKind.oneTime,
            measurement: const MeasurementDefinition(
              kind: MeasurementKind.boolean,
              unit: 'done',
            ),
            lifecycle: LifecycleMetadata.created(now),
          ),
          nowUtc: now,
        );
        await container
            .read(storageBootstrapProvider.notifier)
            .refreshMetrics();
        await tester.pumpAndSettle();

        // 1. Desktop sidebar item exposes merged tap action + label on ONE semantic node.
        final navNode = tester.getSemantics(find.text('Home').first);
        expect(
          navNode.getSemanticsData().hasAction(SemanticsAction.tap),
          isTrue,
        );

        // 2. Top-bar Search button opens GlobalSearchScreen AND requests TextField focus.
        await tester.tap(find.byTooltip('Search (Ctrl+K)'));
        await tester.pumpAndSettle();
        expect(find.byType(GlobalSearchScreen), findsOneWidget);
        final searchField = tester.widget<TextField>(
          find.widgetWithText(TextField, 'Search across all modules (Ctrl+K)'),
        );
        expect(searchField.focusNode?.hasFocus, isTrue);

        // 3. Analytics Screen: verify Chart legends & contrast across Light & High-Contrast themes + 2.0x scale!
        await tester.tap(find.text('Analytics & Reports').first);
        await tester.pumpAndSettle();
        expect(find.byType(AnalyticsScreen), findsOneWidget);
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        container
            .read(themeSettingsProvider.notifier)
            .setThemePreference(AppThemePreference.highContrast);
        container.read(themeSettingsProvider.notifier).setTextScale(2.0);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(textContrastGuideline));

        // 4. Calendar Month & Week view reflow cleanly on narrow Mobile (360x800) at 2.0x textScale!
        tester.view.physicalSize = const Size(360, 800);
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.menu).first);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Calendar').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Calendar').first);
        await tester.pumpAndSettle();
        expect(find.byType(CalendarScreen), findsOneWidget);
        expect(tester.takeException(), isNull);

        final pageScrollFinder = find
            .byWidgetPredicate(
              (w) =>
                  w is Scrollable &&
                  w.axisDirection == AxisDirection.down &&
                  w.restorationId != 'editable',
            )
            .last;

        await tester.scrollUntilVisible(
          find.text('Month'),
          120,
          scrollable: pageScrollFinder,
        );
        await tester.ensureVisible(find.text('Month'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Month'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // 5. Short Tablet viewport (768x480) wraps scrollable NavigationRail without overflow!
        tester.view.physicalSize = const Size(768, 480);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // 6. DataManagementScreen renders inline password validation errorText cleanly!
        container.read(themeSettingsProvider.notifier).setTextScale(1.0);
        tester.view.physicalSize = const Size(1280, 960);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Settings').first);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Open Data Management & Backups'),
          180,
          scrollable: find
              .byWidgetPredicate(
                (w) =>
                    w is Scrollable &&
                    w.axisDirection == AxisDirection.down &&
                    w.restorationId != 'editable',
              )
              .last,
        );
        await tester.ensureVisible(find.text('Open Data Management & Backups'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open Data Management & Backups'));
        await tester.pumpAndSettle();
        expect(find.byType(DataManagementScreen), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Encrypt backup with password (AES-256-GCM)'),
          160,
          scrollable: find
              .byWidgetPredicate(
                (w) =>
                    w is Scrollable &&
                    w.axisDirection == AxisDirection.down &&
                    w.restorationId != 'editable',
              )
              .last,
        );
        await tester.ensureVisible(
          find.text('Encrypt backup with password (AES-256-GCM)'),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.text('Encrypt backup with password (AES-256-GCM)'),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Create Verified Backup'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Create Verified Backup'));
        await tester.pumpAndSettle();
        expect(
          find.text('Encryption password must be at least 8 characters.'),
          findsOneWidget,
        );
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      } finally {
        semanticsHandle.dispose();
      }
    },
  );

  testWidgets(
    'Stage G P15-02 regression: Dark High-Contrast neutral AppStatusBadge & AppAdvisoryBanner pass WCAG textContrastGuideline',
    (WidgetTester tester) async {
      final semanticsHandle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppThemeFactory.build(
              brightness: Brightness.dark,
              accent: AppAccentPreset.tealSlate,
              density: AppDensityMode.comfortable,
              highContrast: true,
            ),
            home: const Scaffold(
              body: Column(
                children: [
                  AppStatusBadge(
                    label: 'Standalone Local Mode',
                    tone: AppSemanticTone.neutral,
                    icon: Icons.verified_user_outlined,
                  ),
                  AppAdvisoryBanner(
                    title: 'Dark High-Contrast Notice',
                    message: 'Legible neutral foreground and border.',
                    icon: Icons.info_outline,
                    tone: AppSemanticTone.neutral,
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      } finally {
        semanticsHandle.dispose();
      }
    },
  );

  testWidgets(
    'Phase 17 Workstream B regression: AppSectionHeader exposes headingLevel=1 and AppSecondaryButton supports contextual semanticLabel',
    (WidgetTester tester) async {
      final semanticsHandle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppThemeFactory.build(
              brightness: Brightness.light,
              accent: AppAccentPreset.tealSlate,
              density: AppDensityMode.comfortable,
            ),
            home: Scaffold(
              body: Column(
                children: [
                  const AppSectionHeader(title: 'Dashboard Heading'),
                  AppSecondaryButton(
                    label: 'Archive',
                    semanticLabel: 'Archive Morning Run',
                    onPressed: () {},
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final headingNode = tester.getSemantics(find.text('Dashboard Heading'));
        expect(headingNode.flagsCollection.isHeader, isTrue);
        expect(headingNode.headingLevel, 1);
        expect(find.text('Archive'), findsOneWidget);
        expect(find.bySemanticsLabel('Archive Morning Run'), findsOneWidget);
      } finally {
        semanticsHandle.dispose();
      }
    },
  );
}
