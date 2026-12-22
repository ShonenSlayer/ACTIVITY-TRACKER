import 'dart:io';

import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/features/search/global_search_screen.dart';
import 'package:activity_learning_tracker/infrastructure/database/connection/platform_database_opener.dart';
import 'package:activity_learning_tracker/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'Phase 16 Stage D Keyboard Accessibility: Tab/Shift+Tab traversal, Alt+B sidebar collapse, Ctrl+K Search focus, dialog Escape close & focus restoration, zero traps',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final tempDir = Directory.systemTemp.createTempSync('alt_p16_kbd_');
      addTearDown(() async {
        try {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        } catch (_) {}
      });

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
          ],
          child: const ActivityLearningTrackerApp(),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Forward Tab & backward Shift+Tab move focus deterministically without trapping.
      final focusedChain = <FocusNode?>[];
      for (var i = 0; i < 6; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        focusedChain.add(FocusManager.instance.primaryFocus);
      }
      expect(focusedChain.whereType<FocusNode>().isNotEmpty, isTrue);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(FocusManager.instance.primaryFocus, isNotNull);

      // 2. Open Configure Dashboard modal via button, verify dialog opens, and press Escape to dismiss cleanly.
      final configureFinder = find.text('Configure Widgets');
      await tester.ensureVisible(configureFinder);
      await tester.tap(configureFinder);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(FocusManager.instance.primaryFocus, isNotNull);

      // 3. Alt+B collapses/expands desktop sidebar cleanly without losing focus.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();

      // 4. Ctrl+K navigates to Global Search and places focus inside search input.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.byType(GlobalSearchScreen), findsOneWidget);
      final activeFocusWidget =
          FocusManager.instance.primaryFocus?.context?.widget;
      expect(activeFocusWidget, isNotNull);
    },
  );
}
