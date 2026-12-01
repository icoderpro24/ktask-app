// Basic smoke test for the Kiran Task Manager app.
import 'package:flutter_test/flutter_test.dart';
import 'package:ktask/main.dart';

void main() {
  testWidgets('App builds', (WidgetTester tester) async {
    await tester.pumpWidget(const KTaskApp());
    expect(find.byType(KTaskApp), findsOneWidget);
  });
}
