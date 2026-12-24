import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrix/widgets/expanding_search_field.dart';

void main() {
  late TextEditingController controller;
  final changes = <String>[];

  setUp(() {
    controller = TextEditingController();
    changes.clear();
  });

  Widget host({bool startExpanded = false}) => MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                ExpandingSearchField(
                  controller: controller,
                  hint: 'Search food',
                  title: const Text('What did you eat?'),
                  startExpanded: startExpanded,
                  onChanged: changes.add,
                ),
              ],
            ),
          ),
        ),
      );

  double boxWidth(WidgetTester tester) =>
      tester.getSize(find.ancestor(of: find.byType(Row), matching: find.byType(DecoratedBox)).first).width;

  testWidgets('starts as a round button beside the title', (tester) async {
    await tester.pumpWidget(host());
    expect(find.text('What did you eat?'), findsOneWidget);
    expect(boxWidth(tester), 52);
    expect(find.byKey(const Key('search-close-button')), findsNothing);
  });

  testWidgets('tapping the button grows it into a full search box, then close folds it back', (tester) async {
    await tester.pumpWidget(host());
    await tester.tap(find.byKey(const Key('search-expand-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    final mid = boxWidth(tester);
    expect(mid, greaterThan(52));
    expect(mid, lessThan(760));
    await tester.pumpAndSettle();
    expect(boxWidth(tester), 760);
    expect(find.byKey(const Key('search-close-button')), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), 'biryani');
    expect(changes.last, 'biryani');

    await tester.tap(find.byKey(const Key('search-close-button')));
    await tester.pumpAndSettle();
    expect(controller.text, isEmpty);
    expect(changes.last, '');
    expect(boxWidth(tester), 52);
  });

  testWidgets('typing (focus) opens it too', (tester) async {
    await tester.pumpWidget(host());
    await tester.enterText(find.byType(TextFormField), 'dal');
    await tester.pumpAndSettle();
    expect(boxWidth(tester), 760);
  });

  testWidgets('startExpanded opens at full width', (tester) async {
    await tester.pumpWidget(host(startExpanded: true));
    await tester.pumpAndSettle();
    expect(boxWidth(tester), 760);
  });
}
