import 'package:flutter_test/flutter_test.dart';
import 'package:poc_harness/main.dart';

void main() {
  testWidgets('PoC harness builds adaptive shell', (WidgetTester tester) async {
    await tester.pumpWidget(const PocHarnessApp());
    expect(find.text('Phase 01 PoC — Storage & Offline'), findsOneWidget);
  });
}
