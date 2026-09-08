import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/screens/manual_log_screen.dart';
import 'package:nutrix/theme/app_colors.dart';
import 'package:nutrix/widgets/meal_type_chip.dart';

void main() {
  Future<void> pumpTall(WidgetTester tester, {String? mealType}) async {
    tester.view.physicalSize = const Size(420, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: ManualLogScreen(mealType: mealType)));
    await tester.pumpAndSettle();
  }

  Color chipColor(WidgetTester tester, String label) {
    final container = tester.widget<Container>(
      find
          .ancestor(of: find.text(label), matching: find.byType(Container))
          .first,
    );
    return (container.decoration as BoxDecoration).color!;
  }

  testWidgets('opens on the search state with the dummy dish list', (tester) async {
    await pumpTall(tester);

    expect(find.text('Log Manually'), findsOneWidget); // header
    expect(find.text('Khana ka naam likhein...'), findsOneWidget);
    // A few known dummy dishes are listed up-front.
    expect(find.text('Chicken Biryani'), findsOneWidget);
    expect(find.text('Haleem'), findsOneWidget);
    expect(find.textContaining('kcal / 100g'), findsWidgets);
  });

  testWidgets('typing filters the list (typeahead)', (tester) async {
    await pumpTall(tester);

    await tester.enterText(find.byType(TextFormField).first, 'gul');
    await tester.pumpAndSettle();

    expect(find.text('Gulab Jamun'), findsOneWidget);
    expect(find.text('Chicken Biryani'), findsNothing);
  });

  testWidgets('no match shows an empty-state message', (tester) async {
    await pumpTall(tester);

    await tester.enterText(find.byType(TextFormField).first, 'zzzzz');
    await tester.pumpAndSettle();

    expect(find.textContaining('No dishes match'), findsOneWidget);
  });

  testWidgets('selecting a dish reveals quantity, nutrition preview and meal type', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.text('Chicken Biryani'));
    await tester.pumpAndSettle();

    // Search list gone, detail view shown.
    expect(find.text('Khana ka naam likhein...'), findsNothing);
    expect(find.text('QUANTITY'), findsOneWidget);
    expect(find.text('Grams'), findsOneWidget);
    expect(find.text('Estimated Nutrition'), findsOneWidget);
    expect(find.text('MEAL TYPE'), findsOneWidget);
    expect(find.text('Log This Meal'), findsOneWidget);

    // Default 200g of biryani (165 kcal/100g) -> 330 kcal.
    expect(find.text('330 kcal'), findsOneWidget);
  });

  testWidgets('changing the quantity recomputes the preview', (tester) async {
    await pumpTall(tester);
    await tester.tap(find.text('Chicken Biryani'));
    await tester.pumpAndSettle();

    // Small preset = 100g -> 165 kcal.
    await tester.tap(find.text('Small'));
    await tester.pumpAndSettle();
    expect(find.text('165 kcal'), findsOneWidget);

    // Custom grams via the field (the only text field in the detail view):
    // 300g -> 495 kcal.
    await tester.enterText(find.byType(TextFormField), '300');
    await tester.pumpAndSettle();
    expect(find.text('495 kcal'), findsOneWidget);
  });

  testWidgets('"Change" goes back to the search list', (tester) async {
    await pumpTall(tester);
    await tester.tap(find.text('Aloo Gobi'));
    await tester.pumpAndSettle();
    expect(find.text('QUANTITY'), findsOneWidget);

    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    expect(find.text('Khana ka naam likhein...'), findsOneWidget);
  });

  testWidgets('meal type is pre-selected from the mealType argument', (tester) async {
    await pumpTall(tester, mealType: 'lunch');
    await tester.tap(find.text('Chicken Biryani'));
    await tester.pumpAndSettle();

    expect(chipColor(tester, 'Lunch'), AppColors.primary);
    expect(chipColor(tester, 'Dinner'), AppColors.surface);
  });

  testWidgets('with no mealType argument it defaults to Dinner', (tester) async {
    await pumpTall(tester);
    await tester.tap(find.text('Chicken Biryani'));
    await tester.pumpAndSettle();

    expect(chipColor(tester, 'Dinner'), AppColors.primary);
  });

  testWidgets('tapping a meal-type chip changes the selection', (tester) async {
    await pumpTall(tester);
    await tester.tap(find.text('Chicken Biryani'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Breakfast'));
    await tester.pumpAndSettle();

    expect(chipColor(tester, 'Breakfast'), AppColors.primary);
    expect(chipColor(tester, 'Dinner'), AppColors.surface);
    // Uses the shared widget.
    expect(find.byType(MealTypeChip), findsWidgets);
  });

  testWidgets('"Log This Meal" shows the not-yet-wired snackbar, no navigation', (tester) async {
    await pumpTall(tester);
    await tester.tap(find.text('Chicken Biryani'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Log This Meal'));
    await tester.tap(find.text('Log This Meal'));
    await tester.pump();

    expect(find.textContaining('Backend integration baad mein hoga'), findsOneWidget);
    expect(find.text('MEAL TYPE'), findsOneWidget); // still on the same screen
  });

  testWidgets('the Back arrow pops the screen', (tester) async {
    tester.view.physicalSize = const Size(420, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ManualLogScreen()),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Khana ka naam likhein...'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
  });
}
