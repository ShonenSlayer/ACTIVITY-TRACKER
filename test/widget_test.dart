import 'package:activity_learning_tracker/app/app_identity.dart';
import 'package:activity_learning_tracker/app/bootstrap/app_state_providers.dart';
import 'package:activity_learning_tracker/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Renders configurable application identity title', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    const customIdentity = AppIdentityConfig(
      applicationName: 'Custom Tracker Name',
      shortName: 'Custom',
      packageId: 'org.example.custom',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appIdentityProvider.overrideWithValue(customIdentity)],
        child: const ActivityLearningTrackerApp(identity: customIdentity),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Custom Tracker Name'), findsOneWidget);
  });
}
