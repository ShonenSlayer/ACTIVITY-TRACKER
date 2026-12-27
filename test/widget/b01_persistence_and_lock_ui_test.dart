@TestOn('vm')
library;

import 'dart:async' show unawaited;
import 'dart:io';

import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/app/routing/app_router.dart';
import 'package:activity_learning_tracker/app/states/database_unlock_view.dart';
import 'package:activity_learning_tracker/domain/services/db_key_envelope_codec.dart';
import 'package:activity_learning_tracker/infrastructure/database/connection/platform_database_opener.dart';
import 'package:activity_learning_tracker/main.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void _tryDeleteTempDir(Directory dir) {
  try {
    if (dir.existsSync()) {
      dir.deleteSync(recursive: true);
    }
  } catch (_) {}
}

Future<void> _ensureReady(
  WidgetTester tester,
  ProviderContainer container, {
  String passphrase = 'UiUnlockPassword!88',
}) async {
  Future<void> waitSettledPhase() async {
    for (var i = 0; i < 160; i++) {
      final phase = container.read(storageBootstrapProvider).phase;
      if (phase != StorageInitPhase.loading && phase != StorageInitPhase.idle) {
        break;
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
  }

  await waitSettledPhase();
  if (container.read(storageBootstrapProvider).phase ==
      StorageInitPhase.locked) {
    unawaited(
      container
          .read(storageBootstrapProvider.notifier)
          .initialize(passphrase: passphrase),
    );
    await tester.pump();
    await waitSettledPhase();
  }
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets(
    'Persists theme, density, accent, and reduce motion across app restarts cleanly',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final tempDir = Directory.systemTemp.createTempSync('alt_ui_b01_');
      addTearDown(() => _tryDeleteTempDir(tempDir));

      final container1 = ProviderContainer(
        overrides: [
          databaseOpenerProvider.overrideWithValue(openPlatformDatabase),
          nativeDirectoryOverrideProvider.overrideWithValue(tempDir.path),
          appRouterProvider.overrideWith(
            (ref) => createAppRouter(initialLocation: '/settings'),
          ),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container1,
          child: const ActivityLearningTrackerApp(),
        ),
      );
      await _ensureReady(tester, container1);

      // Switch appearance settings cleanly in UI.
      await tester.tap(find.text('High Contrast'));
      await tester.tap(find.text('Compact'));
      await tester.tap(find.text('Indigo Ink'));
      final scroll = find.byType(Scrollable).last;
      await tester.scrollUntilVisible(
        find.text('Reduce Motion'),
        120,
        scrollable: scroll,
      );
      await tester.tap(find.text('Reduce Motion'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 120)),
      );
      await tester.pumpAndSettle();

      final db1 = container1.read(storageBootstrapProvider).database;
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      if (db1 != null) {
        await tester.runAsync(() => db1.close());
      }
      container1.dispose();

      // Restart with fresh ProviderContainer against same directory.
      final container2 = ProviderContainer(
        overrides: [
          databaseOpenerProvider.overrideWithValue(openPlatformDatabase),
          nativeDirectoryOverrideProvider.overrideWithValue(tempDir.path),
          appRouterProvider.overrideWith(
            (ref) => createAppRouter(initialLocation: '/settings'),
          ),
        ],
      );
      addTearDown(container2.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container2,
          child: const ActivityLearningTrackerApp(),
        ),
      );
      await _ensureReady(tester, container2);

      final restored = container2.read(themeSettingsProvider);
      expect(restored.themePreference, AppThemePreference.highContrast);
      expect(restored.density, AppDensityMode.compact);
      expect(restored.accent, AppAccentPreset.indigoInk);
      expect(restored.reduceMotion, isTrue);

      final db2 = container2.read(storageBootstrapProvider).database;
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      if (db2 != null) {
        await tester.runAsync(() => db2.close());
      }
    },
  );

  testWidgets(
    'Locking encrypted workspace shows DatabaseUnlockView, rejects wrong passphrase, and unlocks cleanly',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final tempDir = Directory.systemTemp.createTempSync('alt_ui_lock_');
      addTearDown(() => _tryDeleteTempDir(tempDir));

      final container = ProviderContainer(
        overrides: [
          databaseOpenerProvider.overrideWithValue(openPlatformDatabase),
          nativeDirectoryOverrideProvider.overrideWithValue(tempDir.path),
          appRouterProvider.overrideWith(
            (ref) => createAppRouter(initialLocation: '/settings'),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const ActivityLearningTrackerApp(),
        ),
      );
      await _ensureReady(tester, container);

      final storage = container.read(storageBootstrapProvider);
      expect(storage.securitySummary.encryptionActive, isTrue);

      // Switch to passphrase mode cleanly & lock.
      await tester.runAsync(() async {
        final notifier = container.read(storageBootstrapProvider.notifier);
        if (storage.securitySummary.mode != DbProtectionMode.passphrase) {
          await notifier.switchEncryptionProtection(
            targetMode: DbProtectionMode.passphrase,
            newPassphrase: 'UiUnlockPassword!88',
          );
        }
      });
      await tester.runAsync(
        () => container.read(storageBootstrapProvider.notifier).lockDatabase(),
      );
      await tester.pumpAndSettle();

      expect(find.byType(DatabaseUnlockView), findsOneWidget);
      expect(find.text('Unlock Encrypted Workspace'), findsOneWidget);

      // Verify accessibility guidelines on lock screen across unlock, error, and recovery modes.
      final semanticsHandle = tester.ensureSemantics();
      try {
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        // Toggle recovery mode and verify guidelines + visibility toggle.
        await tester.tap(find.text('Use Recovery Key'));
        await tester.pumpAndSettle();
        expect(find.text('Show recovery key'), findsNothing);
        expect(find.byTooltip('Show recovery key'), findsOneWidget);
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        // Return to passphrase mode for wrong/right passphrase test.
        await tester.tap(find.text('Use Passphrase Instead'));
        await tester.pumpAndSettle();

        // Wrong passphrase stays locked with inline banner AND InputDecoration.errorText.
        await tester.enterText(
          find.byType(TextField).first,
          'WrongPassword!11',
        );
        await tester.tap(find.text('Unlock Database'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)),
        );
        await tester.pumpAndSettle();
        expect(find.byType(DatabaseUnlockView), findsOneWidget);
        expect(find.text('Blocked'), findsOneWidget);
        final field = tester.widget<TextField>(find.byType(TextField).first);
        expect(field.decoration?.errorText, isNotNull);
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        // Correct passphrase unlocks workspace seamlessly.
        await tester.enterText(
          find.byType(TextField).first,
          'UiUnlockPassword!88',
        );
        await tester.tap(find.text('Unlock Database'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 350)),
        );
        await tester.pumpAndSettle();

        // Verify DatabaseSecurityCard + Change Passphrase dialog accessibility.
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        final switchFinder = find.text('Change Passphrase / Unlock Mode');
        await tester.scrollUntilVisible(
          switchFinder,
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.ensureVisible(switchFinder.first);
        await tester.pumpAndSettle();
        await tester.tap(switchFinder.first);
        await tester.pumpAndSettle();
        if (find.byTooltip('Show new passphrase').evaluate().isEmpty) {
          await tester.tap(
            find.byType(DropdownButtonFormField<DbProtectionMode>),
          );
          await tester.pumpAndSettle();
          await tester.tap(
            find.text('Custom Passphrase Lock (PBKDF2 + GCM)').last,
          );
          await tester.pumpAndSettle();
        }
        expect(find.byTooltip('Show new passphrase'), findsOneWidget);
        await tester.tap(find.text('Save Protection Mode'));
        await tester.pumpAndSettle();
        expect(
          find.text('Error: Passphrase must be at least 8 characters.'),
          findsOneWidget,
        );
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
      } finally {
        semanticsHandle.dispose();
      }

      expect(find.byType(DatabaseUnlockView), findsNothing);
      expect(
        container.read(storageBootstrapProvider).phase,
        StorageInitPhase.ready,
      );
      expect(
        container
            .read(storageBootstrapProvider)
            .securitySummary
            .encryptionActive,
        isTrue,
      );

      final db = container.read(storageBootstrapProvider).database;
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      if (db != null) {
        await tester.runAsync(() => db.close());
      }
    },
  );
}
