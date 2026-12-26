@TestOn('vm')
library;

import 'dart:io';

import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/app/routing/app_router.dart';
import 'package:activity_learning_tracker/features/settings/settings_shell_screen.dart';
import 'package:activity_learning_tracker/features/settings/support_diagnostics_screen.dart';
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
    'B06 i18n, RTL Layout Direction (Arabic + 2.0x textScale) across destinations, & Support Diagnostics screen pass WCAG',
    (WidgetTester tester) async {
      final tempDir = Directory.systemTemp.createTempSync('alt_b06_i18n_');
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

        late ProviderContainer container;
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
            child: Consumer(
              builder: (context, ref, _) {
                container = ProviderScope.containerOf(context);
                return const ActivityLearningTrackerApp();
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Verify Language & Region card and switch to Arabic (RTL).
        final listViewScroll = find.byType(Scrollable).last;
        await tester.scrollUntilVisible(
          find.text('Language & Region'),
          250,
          scrollable: listViewScroll,
        );
        expect(find.text('Language & Region'), findsOneWidget);
        await tester.tap(find.text('العربية (RTL)'));
        await tester.pumpAndSettle();

        final ctxAfterAr = tester.element(find.byType(Scaffold).first);
        expect(Directionality.of(ctxAfterAr), TextDirection.rtl);
        expect(
          container.read(themeSettingsProvider).localePreference,
          AppLocalePreference.ar,
        );
        expect(find.text('اللغة والمنطقة'), findsOneWidget);

        // Increase textScale to 2.0x in RTL and verify core destinations have zero RenderFlex overflow.
        container.read(themeSettingsProvider.notifier).setTextScale(2.0);
        await tester.pumpAndSettle();
        for (final localizedNav in <String>[
          'الرئيسية',
          'الأنشطة والعادات',
          'التعلم',
          'التركيز',
          'الملاحظات واليوميات',
          'الإعدادات',
        ]) {
          final sidebarFinder = find.descendant(
            of: find.byType(ListView).first,
            matching: find.text(localizedNav),
          );
          if (sidebarFinder.evaluate().isEmpty) {
            await tester.scrollUntilVisible(
              sidebarFinder,
              150,
              scrollable: find.byType(Scrollable).first,
            );
          }
          await tester.tap(sidebarFinder.first);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        }

        // Open Help & Redacted Diagnostics (/settings/support) cleanly under English LTR.
        await tester.scrollUntilVisible(
          find.text('English (LTR)'),
          250,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.ensureVisible(find.text('English (LTR)'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('English (LTR)'));
        await tester.pumpAndSettle();
        expect(
          Directionality.of(tester.element(find.byType(Scaffold).first)),
          TextDirection.ltr,
        );

        await tester.scrollUntilVisible(
          find.text('Open Help & Diagnostics'),
          250,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.ensureVisible(find.text('Open Help & Diagnostics'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open Help & Diagnostics'));
        await tester.pumpAndSettle();
        expect(find.byType(SupportDiagnosticsScreen), findsOneWidget);
        final supportListScroll = find
            .descendant(
              of: find.byType(SupportDiagnosticsScreen),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('Refresh Redacted Diagnostics'),
          250,
          scrollable: supportListScroll,
        );
        await tester.ensureVisible(find.text('Refresh Redacted Diagnostics'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Refresh Redacted Diagnostics'));
        await tester.pumpAndSettle();
        expect(
          find.text('Refreshed redacted support diagnostic bundle.'),
          findsOneWidget,
        );
        final preview = tester.widget<SelectableText>(
          find.byType(SelectableText).first,
        );
        expect(preview.data, contains('alt-support-diagnostics/v1'));

        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        // Return cleanly to Settings.
        await tester.scrollUntilVisible(
          find.text('Back to Settings'),
          -250,
          scrollable: supportListScroll,
        );
        await tester.ensureVisible(find.text('Back to Settings'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Back to Settings'));
        await tester.pumpAndSettle();
        expect(find.byType(SettingsShellScreen), findsOneWidget);
      } finally {
        semanticsHandle.dispose();
      }
    },
  );
}
