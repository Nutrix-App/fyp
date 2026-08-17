import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/main.dart';

void main() {
  testWidgets('App boots and shows the splash screen', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const NutriXApp());

    expect(find.text('NutriX'), findsOneWidget);
    expect(find.text('AI NUTRITION ANALYZER'), findsOneWidget);
  });
}
