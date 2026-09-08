import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/data/dummy_food_data.dart';
import 'package:nutrix/screens/manual_log_screen.dart';
import 'package:nutrix/theme/app_colors.dart';
import 'package:nutrix/widgets/added_item_card.dart';
import 'package:nutrix/widgets/meal_type_chip.dart';

void main() {
  Future<void> pump(WidgetTester tester, {String? mealType}) async {
    tester.view.physicalSize = const Size(500, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: ManualLogScreen(mealType: mealType)));
    await tester.pumpAndSettle();
  }

  /// Narrow the grid to a single dish, then tap its grid card into the cart.
  Future<void> addDish(WidgetTester tester, String name) async {
    // If we're in the cart state, get back to browse first.
    if (find.text('Add Another Item').evaluate().isNotEmpty) {
      await tester.tap(find.text('Add Another Item'));
      await tester.pumpAndSettle();
    }
    await tester.enterText(find.byType(TextFormField).first, name);
    await tester.pumpAndSettle();
    final card = find.descendant(of: find.byType(GridView), matching: find.text(name));
    expect(card, findsOneWidget, reason: 'grid card for "$name"');
    await tester.tap(card);
    await tester.pumpAndSettle();
  }

  Color chipColor(WidgetTester tester, String label) {
    final container = tester.widget<Container>(
      find.ancestor(of: find.text(label), matching: find.byType(Container)).first,
    );
    return (container.decoration as BoxDecoration).color!;
  }

  String totalKcalText(WidgetTester tester) {
    final totalColumn =
        find.ancestor(of: find.text('Meal Total'), matching: find.byType(Column)).first;
    final kcal = find.descendant(
      of: totalColumn,
      matching: find.textContaining(RegExp(r'\d+ kcal')),
    );
    return tester.widget<Text>(kcal.first).data!;
  }

  group('browse state', () {
    testWidgets('renders search, quick-add rows, time suggestion, categories and a grid', (
      tester,
    ) async {
      await pump(tester);

      expect(find.text('Khana ka naam likhein...'), findsOneWidget);
      expect(find.text('RECENTLY LOGGED'), findsOneWidget);
      expect(find.text('FREQUENTLY USED'), findsOneWidget);
      expect(find.textContaining('SUGGESTED FOR '), findsOneWidget);
      expect(find.text('CATEGORIES'), findsOneWidget);
      // Category chips live in a horizontal list — check a couple near the
      // start (later ones may be laid out off-screen in the test viewport).
      expect(find.text('Curries'), findsOneWidget);
      expect(find.text('Sweets'), findsWidgets);
      // A dish that only appears in the grid (not in any quick list).
      expect(find.descendant(of: find.byType(GridView), matching: find.text('Aloo Mutter')),
          findsOneWidget);
    });

    testWidgets('typing filters the grid and hides the discovery rows', (tester) async {
      await pump(tester);

      await tester.enterText(find.byType(TextFormField).first, 'gulab');
      await tester.pumpAndSettle();

      expect(find.text('Gulab Jamun'), findsOneWidget);
      expect(find.text('Aloo Mutter'), findsNothing);
      expect(find.text('RECENTLY LOGGED'), findsNothing); // discovery collapsed
    });

    testWidgets('a category chip filters the grid to that category', (tester) async {
      await pump(tester);

      await tester.tap(find.text('Sweets').first);
      await tester.pumpAndSettle();

      expect(find.text('SWEETS'), findsOneWidget); // section header
      expect(find.text('Gulab Jamun'), findsOneWidget);
      expect(find.text('Rasgulla'), findsOneWidget);
      expect(find.text('Chicken Biryani'), findsNothing);
      expect(find.text('RECENTLY LOGGED'), findsNothing);

      // Tapping the selected category again clears it.
      await tester.tap(find.text('Sweets').first);
      await tester.pumpAndSettle();
      expect(find.text('Chicken Biryani'), findsWidgets);
    });

    testWidgets('"Suggested for <meal>" follows the mealType argument', (tester) async {
      await pump(tester, mealType: 'breakfast');
      expect(find.text('SUGGESTED FOR BREAKFAST'), findsOneWidget);
    });
  });

  group('cart state', () {
    testWidgets('picking a dish opens "Confirm Your Meal" with one item and its total', (
      tester,
    ) async {
      await pump(tester);
      await addDish(tester, 'Aloo Mutter'); // 110 kcal/100g, 150g katori -> 165

      expect(find.text('Confirm Your Meal'), findsOneWidget);
      expect(find.text('1 item'), findsOneWidget);
      expect(find.text('ADDED ITEMS'), findsOneWidget);
      expect(find.byType(AddedItemCard), findsOneWidget);
      expect(find.text('Meal Total'), findsOneWidget);
      expect(totalKcalText(tester), '165 kcal');
      expect(find.text('1 katori'), findsOneWidget); // stepper unit
    });

    testWidgets('the quantity stepper updates the item and the running total', (tester) async {
      await pump(tester);
      await addDish(tester, 'Aloo Mutter'); // 165 per katori

      final plus = find.descendant(
        of: find.byType(AddedItemCard),
        matching: find.byIcon(Icons.add_rounded),
      );
      await tester.tap(plus);
      await tester.pumpAndSettle();
      expect(find.text('2 katori'), findsOneWidget);
      expect(totalKcalText(tester), '330 kcal');

      final minus = find.descendant(
        of: find.byType(AddedItemCard),
        matching: find.byIcon(Icons.remove_rounded),
      );
      await tester.tap(minus);
      await tester.pumpAndSettle();
      expect(find.text('1 katori'), findsOneWidget);
      expect(totalKcalText(tester), '165 kcal');
    });

    testWidgets('stepper minus at qty 1 removes the item and returns to browse', (tester) async {
      await pump(tester);
      await addDish(tester, 'Aloo Mutter');

      await tester.tap(
        find.descendant(
          of: find.byType(AddedItemCard),
          matching: find.byIcon(Icons.remove_rounded),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AddedItemCard), findsNothing);
      expect(find.text('Khana ka naam likhein...'), findsOneWidget); // back on browse
    });

    testWidgets('multiple items sum into the running total; removing one updates it', (
      tester,
    ) async {
      await pump(tester);
      await addDish(tester, 'Aloo Mutter'); // 165
      await addDish(tester, 'Rasgulla'); // 190 kcal/100g, 45g piece -> 86

      expect(find.byType(AddedItemCard), findsNWidgets(2));
      expect(find.text('2 items'), findsOneWidget);
      expect(totalKcalText(tester), '${165 + 86} kcal'); // 251 kcal

      await tester.tap(find.byIcon(Icons.close_rounded).first); // remove first card
      await tester.pumpAndSettle();

      expect(find.byType(AddedItemCard), findsOneWidget);
      expect(totalKcalText(tester), '86 kcal');
    });

    testWidgets('picking the same dish twice bumps its quantity, not a new row', (tester) async {
      await pump(tester);
      await addDish(tester, 'Aloo Mutter');
      await addDish(tester, 'Aloo Mutter');

      expect(find.byType(AddedItemCard), findsOneWidget);
      expect(find.text('2 katori'), findsOneWidget);
      expect(totalKcalText(tester), '330 kcal');
    });

    testWidgets('"Add Another Item" returns to browse without losing the cart', (tester) async {
      await pump(tester);
      await addDish(tester, 'Aloo Mutter');
      expect(find.text('Confirm Your Meal'), findsOneWidget);

      await tester.tap(find.text('Add Another Item'));
      await tester.pumpAndSettle();
      expect(find.text('Khana ka naam likhein...'), findsOneWidget);

      // add a second, distinct dish
      await tester.enterText(find.byType(TextFormField).first, 'rasgulla');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rasgulla'));
      await tester.pumpAndSettle();

      expect(find.byType(AddedItemCard), findsNWidgets(2));
    });

    testWidgets('meal type is pre-selected from the mealType argument', (tester) async {
      await pump(tester, mealType: 'lunch');
      await addDish(tester, 'Aloo Mutter');

      expect(chipColor(tester, 'Lunch'), AppColors.primary);
      expect(chipColor(tester, 'Dinner'), AppColors.surface);
    });

    testWidgets('with no argument the meal type follows the clock', (tester) async {
      await pump(tester);
      await addDish(tester, 'Aloo Mutter');

      final expected = kMealTypeLabels[suggestedMealSlot(DateTime.now())]!;
      expect(chipColor(tester, expected), AppColors.primary);
    });

    testWidgets('tapping a different meal-type chip changes the selection', (tester) async {
      await pump(tester, mealType: 'lunch');
      await addDish(tester, 'Aloo Mutter');

      await tester.tap(find.text('Snack'));
      await tester.pumpAndSettle();
      expect(chipColor(tester, 'Snack'), AppColors.primary);
      expect(chipColor(tester, 'Lunch'), AppColors.surface);
    });

    testWidgets('"Log This Meal" shows the not-yet-wired snackbar and stays put', (tester) async {
      await pump(tester);
      await addDish(tester, 'Aloo Mutter');

      await tester.ensureVisible(find.text('Log This Meal'));
      await tester.tap(find.text('Log This Meal'));
      await tester.pump();

      expect(find.textContaining('Backend integration baad mein hoga'), findsOneWidget);
      expect(find.text('Confirm Your Meal'), findsOneWidget);
    });
  });

  testWidgets('quick-add chip ("Recently Logged") adds straight to the cart', (tester) async {
    await pump(tester);

    // "Samosa" appears as a Recently-Logged chip, (maybe) a suggestion card,
    // and a grid card. The chip is rendered first (top of the scroll view).
    await tester.tap(find.text('Samosa').first);
    await tester.pumpAndSettle();

    expect(find.text('Confirm Your Meal'), findsOneWidget);
    expect(find.byType(AddedItemCard), findsOneWidget);
  });

  testWidgets('the Back arrow pops the screen', (tester) async {
    tester.view.physicalSize = const Size(500, 2600);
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
