import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/features/learning/learning_screen.dart';
import 'package:activity_learning_tracker/infrastructure/database/connection/db_connection.dart';
import 'package:activity_learning_tracker/main.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

Widget _buildTestApp() {
  return ProviderScope(
    overrides: [
      databaseOpenerProvider.overrideWithValue(({
        required String databaseName,
        String? nativeDirectoryPath,
        String? hexKey256,
      }) async {
        return DatabaseConnectionResult(
          executor: NativeDatabase.memory(),
          backendName: 'sqlite_b02_widget_test',
          isDurable: true,
          encryptionActive: false,
        );
      }),
    ],
    child: const ActivityLearningTrackerApp(),
  );
}

Future<void> _tapVisible(
  WidgetTester tester,
  Finder finder, {
  Finder? scrollable,
  double delta = 240,
}) async {
  if (scrollable != null) {
    await tester.scrollUntilVisible(finder, delta, scrollable: scrollable);
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'B02 complete user workflows: Flashcards & SM-2 player, Skills Rubric Matrix, and Optional Achievements Opt-Out + WCAG audit at 2.0x text scale',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final semanticsHandle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(_buildTestApp());
        await tester.pumpAndSettle();

        // Navigate to Learning Center -> verify existing Items & Paths stays default
        await tester.tap(find.text('Learning').first);
        await tester.pumpAndSettle();
        expect(find.text('Learning Center'), findsOneWidget);
        expect(find.text('Flashcards & SRS'), findsOneWidget);
        expect(find.text('Skills & Rubrics'), findsOneWidget);

        // Create a Skill Learning Item first so we can verify Skills Matrix + Deck link
        await tester.enterText(
          find.widgetWithText(TextField, 'Learning Title *'),
          'Linear Algebra Competency',
        );
        await tester.tap(find.text('lesson'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('skill').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Quick Add'));
        await tester.pumpAndSettle();
        expect(find.text('Linear Algebra Competency'), findsWidgets);

        // ------------------------------------------------------------------
        // B02.1: Flashcards & SM-2 Review Player
        // ------------------------------------------------------------------
        await tester.tap(find.text('Flashcards & SRS'));
        await tester.pumpAndSettle();
        expect(
          find.text('Flashcards & Spaced Repetition (SM-2 v1)'),
          findsOneWidget,
        );

        await tester.tap(find.text('New Deck'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Deck Title *'),
          'Eigenvalues Deck',
        );
        await tester.tap(find.text('Create Deck'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Eigenvalues Deck'), findsWidgets);

        // Add flashcard
        await tester.tap(find.text('Add Flashcard'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Front Prompt *'),
          'What satisfies A*v = lambda*v?',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Back Answer *'),
          'Non-zero eigenvector v and scalar eigenvalue lambda',
        );
        await tester.tap(find.text('Add Card').last);
        await tester.pumpAndSettle();
        expect(find.text('What satisfies A*v = lambda*v?'), findsOneWidget);

        // Review Player: reveal answer, rate Good, inspect SM-2 formula audit
        await _tapVisible(tester, find.text('Show Answer'));
        expect(
          find.text('Non-zero eigenvector v and scalar eigenvalue lambda'),
          findsOneWidget,
        );
        await _tapVisible(tester, find.text('Good (3)'));

        // Toggle SM-2 Formula & Audit History inspection
        await _tapVisible(tester, find.text('Inspect Audit'));
        expect(find.textContaining('Deterministic SM-2 v1:'), findsOneWidget);
        expect(find.textContaining('sm2-v1'), findsWidgets);

        // Queue filtering: verify card appears under Learning & New filter
        await _tapVisible(tester, find.text('Learning & New'));
        expect(find.text('What satisfies A*v = lambda*v?'), findsOneWidget);

        // ------------------------------------------------------------------
        // B02.2: Skills Competency Matrix & Explicit Rubrics
        // ------------------------------------------------------------------
        final learningScrollable = find
            .descendant(
              of: find.byType(LearningScreen),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('Skills & Rubrics'),
          -300,
          scrollable: learningScrollable,
        );
        await _tapVisible(tester, find.text('Skills & Rubrics'));
        expect(find.text('Skills Competency Matrix & Rubrics'), findsOneWidget);
        expect(
          find.textContaining('Mastery Verification Rule'),
          findsOneWidget,
        );
        expect(find.text('Linear Algebra Competency'), findsWidgets);

        // Add rubric criterion & evaluate
        await _tapVisible(
          tester,
          find.text('Add Rubric Criterion'),
          scrollable: learningScrollable,
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Criterion Title *'),
          'Characteristic polynomial derivation',
        );
        await tester.tap(find.text('Add Criterion').last);
        await tester.pumpAndSettle();

        await _tapVisible(
          tester,
          find.text('Evaluate Rubric'),
          scrollable: learningScrollable,
        );
        await tester.tap(find.text('Record Evaluation'));
        await tester.pumpAndSettle();
        expect(find.text('Proficient'), findsWidgets);

        // Toggle DataTable mode
        await _tapVisible(
          tester,
          find.text('Table View'),
          scrollable: learningScrollable,
          delta: -240,
        );
        expect(find.byType(DataTable), findsOneWidget);
        await _tapVisible(
          tester,
          find.text('Card View'),
          scrollable: learningScrollable,
          delta: -240,
        );

        // ------------------------------------------------------------------
        // B02.3: Positive Achievements & Settings Opt-Out Without History Loss
        // ------------------------------------------------------------------
        await tester.tap(find.text('Home').first);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.textContaining('Positive Milestones'),
          300,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.textContaining('Positive Milestones'), findsOneWidget);
        expect(find.text('Verified Skill Milestone'), findsWidgets);

        // Opt-out in Settings -> Dashboard hides Achievements, History count remains intact
        await tester.tap(find.text('Settings').first);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Enable Positive Achievements'),
          240,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(find.text('Enable Positive Achievements'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('preserving your 1 unlocked'),
          findsOneWidget,
        );

        await tester.tap(find.text('Home').first);
        await tester.pumpAndSettle();
        expect(find.textContaining('Positive Milestones'), findsNothing);

        // Re-enable in Settings -> Preserved unlock returns immediately
        await tester.tap(find.text('Settings').first);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Enable Positive Achievements'),
          240,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(find.text('Enable Positive Achievements'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Home').first);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.textContaining('Positive Milestones'),
          300,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.textContaining('Positive Milestones'), findsOneWidget);

        // ------------------------------------------------------------------
        // Accessibility checks on B02 screens (2.0x scale + High Contrast & Mobile viewport)
        // ------------------------------------------------------------------
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));

        // Mobile viewport + High Contrast theme + 2.0x text scale on Dashboard, Flashcards & Skills DataTable
        await tester.tap(find.text('Settings').first);
        await tester.pumpAndSettle();
        await _tapVisible(
          tester,
          find.text('High Contrast'),
          scrollable: find.byType(Scrollable).last,
          delta: -240,
        );
        await tester.tap(find.text('Home').first);
        await tester.pumpAndSettle();

        tester.view.physicalSize = const Size(390, 844);
        tester.platformDispatcher.textScaleFactorTestValue = 2.0;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));

        // Navigate cleanly to Learning Center on Mobile 390x844 @ 2.0x High Contrast
        final navContext = tester.element(find.byType(Scaffold).first);
        GoRouter.of(navContext).go('/learning');
        await tester.pumpAndSettle();
        await _tapVisible(
          tester,
          find.text('Flashcards & SRS'),
          scrollable: find
              .descendant(
                of: find.byType(LearningScreen),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));

        await _tapVisible(
          tester,
          find.text('Skills & Rubrics'),
          scrollable: find
              .descendant(
                of: find.byType(LearningScreen),
                matching: find.byType(Scrollable),
              )
              .first,
          delta: -200,
        );
        await _tapVisible(
          tester,
          find.text('Table View'),
          scrollable: find
              .descendant(
                of: find.byType(LearningScreen),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      } finally {
        semanticsHandle.dispose();
      }
    },
  );
}
