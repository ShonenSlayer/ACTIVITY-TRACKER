@TestOn('vm')
library;

import 'dart:io';

import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/routing/app_router.dart';
import 'package:activity_learning_tracker/features/settings/sync_engine_screen.dart';
import 'package:activity_learning_tracker/infrastructure/database/connection/platform_database_opener.dart';
import 'package:activity_learning_tracker/main.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets(
    'B07 Optional E2EE Sync screen configures transport, exports encrypted delta, & passes WCAG',
    (WidgetTester tester) async {
      final tempDir = Directory.systemTemp.createTempSync('alt_b07_ui_');
      addTearDown(() async {
        try {
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        } catch (_) {}
      });

      final semanticsHandle = tester.ensureSemantics();
      try {
        tester.view.physicalSize = const Size(1280, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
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
              appRouterProvider.overrideWith(
                (ref) => createAppRouter(initialLocation: '/settings'),
              ),
            ],
            child: const ActivityLearningTrackerApp(),
          ),
        );
        await tester.pumpAndSettle();

        final settingsScroll = find.byType(Scrollable).last;
        await tester.scrollUntilVisible(
          find.text('Open E2EE Sync & Conflicts'),
          250,
          scrollable: settingsScroll,
        );
        await tester.ensureVisible(find.text('Open E2EE Sync & Conflicts'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open E2EE Sync & Conflicts'));
        await tester.pumpAndSettle();

        expect(find.byType(SyncEngineScreen), findsOneWidget);
        expect(
          find.textContaining('Standalone Local Mode Active'),
          findsOneWidget,
        );

        await tester.enterText(
          find.widgetWithText(TextField, 'Optional Account / Device Label'),
          'Workstation',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'E2EE Sync Passphrase (min 8 chars)'),
          'StrongSyncPass!9',
        );

        await tester.tap(find.text('Save Sync Configuration'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Saved sync profile'), findsOneWidget);

        final syncScroll = find
            .descendant(
              of: find.byType(SyncEngineScreen),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('Export Encrypted Delta'),
          250,
          scrollable: syncScroll,
        );
        await tester.tap(find.text('Export Encrypted Delta'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Sealed E2EE delta #1'), findsOneWidget);

        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      } finally {
        semanticsHandle.dispose();
      }
    },
  );
}
