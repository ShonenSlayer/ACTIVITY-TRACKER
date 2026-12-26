import 'dart:io';

import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/app/design_system/app_components.dart';
import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:activity_learning_tracker/app/theme/app_theme.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/units/measurement.dart';
import 'package:activity_learning_tracker/domain/entities/activity.dart';
import 'package:activity_learning_tracker/domain/entities/learning.dart';
import 'package:activity_learning_tracker/domain/entities/note.dart';
import 'package:activity_learning_tracker/features/activities/activities_screen.dart';
import 'package:activity_learning_tracker/features/dashboard/dashboard_screen.dart';
import 'package:activity_learning_tracker/features/focus/focus_screen.dart';
import 'package:activity_learning_tracker/features/learning/learning_pro_controller.dart';
import 'package:activity_learning_tracker/features/learning/learning_screen.dart';
import 'package:activity_learning_tracker/features/notes/notes_screen.dart';
import 'package:activity_learning_tracker/features/settings/settings_shell_screen.dart';
import 'package:activity_learning_tracker/infrastructure/database/connection/platform_database_opener.dart';
import 'package:activity_learning_tracker/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'B05 Theme & Flashcard A11y: FilledButton high-contrast focus side, Flashcard single focus node + Space flip, & compound textScale clamp',
    (WidgetTester tester) async {
      final hcLight = AppThemeFactory.build(
        brightness: Brightness.light,
        accent: AppAccentPreset.tealSlate,
        density: AppDensityMode.comfortable,
        highContrast: true,
      );
      final focusedSide = hcLight.filledButtonTheme.style?.side?.resolve({
        WidgetState.focused,
      });
      expect(focusedSide, isNotNull);
      expect(focusedSide!.color, hcLight.colorScheme.onPrimary);
      expect(focusedSide.color, isNot(hcLight.colorScheme.primary));

      final tempDir = Directory.systemTemp.createTempSync('alt_b05_fc_');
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
        final osTextScale = ValueNotifier<double>(1.0);
        addTearDown(osTextScale.dispose);
        await tester.pumpWidget(
          ValueListenableBuilder<double>(
            valueListenable: osTextScale,
            builder: (context, scale, child) {
              return MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: child!,
              );
            },
            child: ProviderScope(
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
              child: Consumer(
                builder: (context, ref, _) {
                  container = ProviderScope.containerOf(context);
                  return const ActivityLearningTrackerApp();
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Compound textScale clamped safely at <= 3.0 even under extreme OS + app scale.
        osTextScale.value = 2.0;
        container.read(themeSettingsProvider.notifier).setTextScale(2.0);
        await tester.pumpAndSettle();
        final ctx = tester.element(find.byType(Scaffold).first);
        expect(MediaQuery.textScalerOf(ctx).scale(1.0), lessThanOrEqualTo(3.0));
        osTextScale.value = 1.0;
        container.read(themeSettingsProvider.notifier).setTextScale(1.0);
        await tester.pumpAndSettle();

        // Seed a flashcard deck & card to verify C2 single focus node & Space flip.
        final learningPro = container.read(
          learningProControllerProvider.notifier,
        );
        await container
            .read(storageBootstrapProvider.notifier)
            .refreshMetrics();
        await tester.tap(find.text('Learning').first);
        await tester.pumpAndSettle();

        final deck = await learningPro.createDeck(
          title: 'B05 SRS Deck',
          description: 'A11y check',
        );
        expect(deck, isNotNull);
        await learningPro.createCard(
          deckId: deck!.id,
          frontMarkdown: 'What triggers card flip?',
          backMarkdown: 'Pressing Space when focused',
        );

        await tester.tap(find.text('Flashcards & SRS'));
        await tester.pumpAndSettle();

        final showBtn = find.widgetWithText(FilledButton, 'Show Answer');
        expect(showBtn, findsOneWidget);
        final filledWidget = tester.widget<FilledButton>(showBtn);
        expect(filledWidget.focusNode, isNotNull);
        filledWidget.focusNode!.requestFocus();
        await tester.pumpAndSettle();

        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pumpAndSettle();
        expect(find.text('Pressing Space when focused'), findsOneWidget);
        expect(
          find.widgetWithText(OutlinedButton, 'Again (1)'),
          findsOneWidget,
        );
      } finally {
        semanticsHandle.dispose();
      }
    },
  );

  testWidgets(
    'B05 Navigation, Field Validation, Notes Shortcuts, & High-Contrast 2.0x WCAG Guidelines across core screens',
    (WidgetTester tester) async {
      final tempDir = Directory.systemTemp.createTempSync('alt_b05_wcag_');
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

        final db = container.read(storageBootstrapProvider).database!;
        final foundation = createDomainFoundationService(db);
        final notesService = createNotesJournalService(db);
        const ids = UuidV4Generator();
        final now = DateTime.now().toUtc();

        await foundation.saveActivityBundle(
          activity: ActivityDefinition(
            id: ids.nextId(),
            title: 'B05 Seed Habit',
            kind: ActivityKind.habit,
            measurement: const MeasurementDefinition(
              kind: MeasurementKind.boolean,
              unit: 'done',
            ),
            lifecycle: LifecycleMetadata.created(now),
          ),
          nowUtc: now,
        );
        await foundation.learning.saveLearningItem(
          LearningItem(
            id: ids.nextId(),
            title: 'B05 Seed Course',
            kind: LearningItemKind.course,
            lifecycle: LifecycleMetadata.created(now),
          ),
        );
        await notesService.saveNoteWithHistory(
          title: 'B05 Seed Note',
          body: 'Body content',
          nowUtc: now,
          contentFormat: NoteContentFormat.markdown,
        );
        await container
            .read(storageBootstrapProvider.notifier)
            .refreshMetrics();
        await tester.pumpAndSettle();

        // H1 + M6: Route announcements + Alt+B collapse/expand announcements.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel('Sidebar collapsed'), findsOneWidget);

        await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel('Sidebar expanded'), findsOneWidget);

        await tester.tap(find.text('Activities & Habits').first);
        await tester.pumpAndSettle();
        expect(find.byType(ActivitiesScreen), findsOneWidget);
        expect(
          find.bySemanticsLabel('Navigated to Activities & Habits'),
          findsOneWidget,
        );

        // H2: Quick Create assigns invalid target error directly to Target field.
        await tester.enterText(
          find.widgetWithText(TextField, 'Activity Title *'),
          'Reading Check',
        );
        await tester.tap(find.text('boolean'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('duration').last);
        await tester.pumpAndSettle();
        await tester.enterText(find.widgetWithText(TextField, 'Target'), '-5');
        await tester.tap(find.text('Quick Add'));
        await tester.pumpAndSettle();
        expect(
          find.text('Target must be a non-negative number.'),
          findsOneWidget,
        );

        // M5: Notes Ctrl+B while Title focused does NOT insert ** into body.
        await tester.tap(find.text('Notes & Journal').first);
        await tester.pumpAndSettle();
        expect(find.byType(NotesScreen), findsOneWidget);
        await tester.tap(find.widgetWithText(TextField, 'Note title'));
        await tester.pumpAndSettle();
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
        final bodyField = tester.widget<TextField>(
          find.widgetWithText(
            TextField,
            'Markdown content (supports [[noteId]] wiki-links & - [ ] checklists)',
          ),
        );
        expect(bodyField.controller!.text, 'Body content');

        // M1: DataManagement cards use headingLevel 2 (only one h1 on page).
        await tester.tap(find.text('Settings').first);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Open Data Management & Backups'),
          250,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(find.text('Open Data Management & Backups'));
        await tester.pumpAndSettle();
        final dmHeaders = tester
            .widgetList<AppSectionHeader>(find.byType(AppSectionHeader))
            .toList();
        expect(dmHeaders.where((h) => h.headingLevel == 1).length, 1);
        expect(
          dmHeaders.where((h) => h.headingLevel == 2).length,
          greaterThanOrEqualTo(2),
        );
        await tester.drag(find.byType(ListView).last, const Offset(0, -900));
        await tester.pumpAndSettle();
        final lowerDmHeaders = tester
            .widgetList<AppSectionHeader>(find.byType(AppSectionHeader))
            .toList();
        expect(lowerDmHeaders.where((h) => h.headingLevel == 1), isEmpty);
        expect(lowerDmHeaders.where((h) => h.headingLevel == 2), isNotEmpty);

        // Reset Settings branch from /settings/data back to /settings.
        await tester.tap(
          find.descendant(
            of: find.byType(ListView).first,
            matching: find.text('Settings'),
          ),
        );
        await tester.pumpAndSettle();

        // L4: High Contrast + 2.0x textScale WCAG guidelines across core screens.
        final theme = container.read(themeSettingsProvider.notifier);
        theme.setThemePreference(AppThemePreference.highContrast);
        theme.setTextScale(2.0);
        await tester.pumpAndSettle();

        for (final entry in <(String, Type)>[
          ('Home', DashboardScreen),
          ('Activities & Habits', ActivitiesScreen),
          ('Learning', LearningScreen),
          ('Focus', FocusScreen),
          ('Notes & Journal', NotesScreen),
          ('Settings', SettingsShellScreen),
        ]) {
          final navFinder = find.descendant(
            of: find.byType(ListView).first,
            matching: find.text(entry.$1),
          );
          if (navFinder.evaluate().isEmpty) {
            await tester.scrollUntilVisible(
              navFinder,
              150,
              scrollable: find.byType(Scrollable).first,
            );
          }
          await tester.tap(navFinder.first);
          await tester.pumpAndSettle();
          expect(find.byType(entry.$2), findsOneWidget);
          expect(tester.takeException(), isNull);
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        }
      } finally {
        semanticsHandle.dispose();
      }
    },
  );
}
