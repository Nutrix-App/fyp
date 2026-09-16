import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/data/dummy_food_data.dart';
import 'package:nutrix/screens/manual_log_screen.dart';
import 'package:nutrix/theme/app_colors.dart';
import 'package:nutrix/widgets/added_item_card.dart';
import 'package:nutrix/widgets/meal_type_chip.dart';

void main() {
  final alooMutter = foodByName('Aloo Mutter'); // 110/100g, medium 150g katori
  // sizes: small 90 / medium 150 / large 240 ; largeMax 330
  final rasgulla = foodByName('Rasgulla'); // 190/100g, medium 45g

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

  String gramsFieldText(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField).first).controller!.text;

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

      expect(find.text('Search food...'), findsOneWidget);
      expect(find.text('RECENTLY LOGGED'), findsOneWidget);
      expect(find.text('FREQUENTLY USED'), findsOneWidget);
      expect(find.textContaining('SUGGESTED FOR '), findsOneWidget);
      expect(find.text('CATEGORIES'), findsOneWidget);
      expect(find.text('Curries'), findsOneWidget);
      expect(find.text('Sweets'), findsWidgets);
      expect(
        find.descendant(of: find.byType(GridView), matching: find.text('Aloo Mutter')),
        findsOneWidget,
      );
    });

    testWidgets('typing filters the grid and hides the discovery rows', (tester) async {
      await pump(tester);
      await tester.enterText(find.byType(TextFormField).first, 'gulab');
      await tester.pumpAndSettle();

      expect(find.text('Gulab Jamun'), findsOneWidget);
      expect(find.text('Aloo Mutter'), findsNothing);
      expect(find.text('RECENTLY LOGGED'), findsNothing);
    });

    testWidgets('a category chip filters the grid to that category (and toggles off)', (
      tester,
    ) async {
      await pump(tester);

      await tester.tap(find.text('Sweets').first);
      await tester.pumpAndSettle();
      expect(find.text('SWEETS'), findsOneWidget);
      expect(find.text('Gulab Jamun'), findsOneWidget);
      expect(find.text('Rasgulla'), findsOneWidget);
      expect(find.text('Chicken Biryani'), findsNothing);
      expect(find.text('RECENTLY LOGGED'), findsNothing);

      await tester.tap(find.text('Sweets').first);
      await tester.pumpAndSettle();
      expect(find.text('Chicken Biryani'), findsWidgets);
    });

    testWidgets('"Suggested for <meal>" follows the mealType argument', (tester) async {
      await pump(tester, mealType: 'breakfast');
      expect(find.text('SUGGESTED FOR BREAKFAST'), findsOneWidget);
    });
  });

  group('cart — plate size + grams', () {
    testWidgets('picking a dish opens Confirm Your Meal at Medium with that weight', (
      tester,
    ) async {
      await pump(tester);
      await addDish(tester, 'Aloo Mutter');

      expect(find.text('Confirm Your Meal'), findsOneWidget);
      expect(find.text('1 item'), findsOneWidget);
      expect(find.byType(AddedItemCard), findsOneWidget);
      expect(chipColor(tester, 'Medium'), AppColors.primary);
      expect(gramsFieldText(tester), '${alooMutter.mediumG}'); // 150
      expect(totalKcalText(tester), '${alooMutter.caloriesForGrams(alooMutter.mediumG)} kcal'); // 165
    });

    testWidgets('a Small/Large chip snaps the grams and the total', (tester) async {
      await pump(tester);
      await addDish(tester, 'Aloo Mutter');

      await tester.tap(find.text('Small'));
      await tester.pumpAndSettle();
      expect(chipColor(tester, 'Small'), AppColors.primary);
      expect(gramsFieldText(tester), '${alooMutter.smallG}'); // 90
      expect(totalKcalText(tester), '${alooMutter.caloriesForGrams(alooMutter.smallG)} kcal'); // 99

      await tester.tap(find.text('Large'));
      await tester.pumpAndSettle();
      expect(gramsFieldText(tester), '${alooMutter.largeG}'); // 240
      expect(totalKcalText(tester), '${alooMutter.caloriesForGrams(alooMutter.largeG)} kcal'); // 264
    });

    testWidgets('editing grams into the Large range auto-switches the size + hints', (
      tester,
    ) async {
      await pump(tester);
      await addDish(tester, 'Aloo Mutter'); // Medium 150

      await tester.enterText(find.byType(TextField).first, '250'); // Large band
      await tester.pump();

      expect(find.text('This looks like a Large portion'), findsOneWidget);
      expect(chipColor(tester, 'Large'), AppColors.primary);
      expect(chipColor(tester, 'Medium'), AppColors.surface);
      expect(gramsFieldText(tester), '250'); // user's number kept
      expect(totalKcalText(tester), '${alooMutter.caloriesForGrams(250)} kcal'); // 275
    });

    testWidgets('editing grams into the Small range auto-switches to Small + hints', (
      tester,
    ) async {
      await pump(tester);
      await addDish(tester, 'Aloo Mutter'); // Medium 150

      await tester.enterText(find.byType(TextField).first, '80'); // < sMid (120)
      await tester.pump();

      expect(find.text('This looks like a Small portion'), findsOneWidget);
      expect(chipColor(tester, 'Small'), AppColors.primary);
    });

    testWidgets('grams past our Large max: warns, clamps size to Large, keeps the grams', (
      tester,
    ) async {
      await pump(tester);
      await addDish(tester, 'Aloo Mutter'); // largeMax 330

      await tester.enterText(find.byType(TextField).first, '450');
      await tester.pump();

      expect(find.text('This exceeds our Large portion size'), findsOneWidget);
      expect(chipColor(tester, 'Large'), AppColors.primary);
      expect(gramsFieldText(tester), '450'); // override honoured
      expect(totalKcalText(tester), '${alooMutter.caloriesForGrams(450)} kcal'); // 495
    });

    testWidgets('an in-range edit (still Medium) does not pop a hint', (tester) async {
      await pump(tester);
      await addDish(tester, 'Aloo Mutter'); // Medium band ~120..195

      await tester.enterText(find.byType(TextField).first, '160');
      await tester.pump();

      expect(find.textContaining('looks like'), findsNothing);
      expect(find.textContaining('exceeds'), findsNothing);
      expect(chipColor(tester, 'Medium'), AppColors.primary);
      expect(totalKcalText(tester), '${alooMutter.caloriesForGrams(160)} kcal');
    });
  });

  group('cart — items', () {
    testWidgets('multiple items sum into the total; removing one updates it', (tester) async {
      await pump(tester);
      await addDish(tester, 'Aloo Mutter'); // Medium -> 165
      await addDish(tester, 'Rasgulla'); // Medium -> 86

      expect(find.byType(AddedItemCard), findsNWidgets(2));
      expect(find.text('2 items'), findsOneWidget);
      final expected = alooMutter.caloriesForGrams(alooMutter.mediumG) +
          rasgulla.caloriesForGrams(rasgulla.mediumG);
      expect(totalKcalText(tester), '$expected kcal');

      await tester.tap(find.byIcon(Icons.close_rounded).first);
      await tester.pumpAndSettle();

      expect(find.byType(AddedItemCard), findsOneWidget);
    });

    testWidgets('removing the last item returns to browse', (tester) async {
      await pump(tester);
      await addDish(tester, 'Aloo Mutter');

      await tester.tap(find.byIcon(Icons.close_rounded).first);
      await tester.pumpAndSettle();

      expect(find.byType(AddedItemCard), findsNothing);
      expect(find.text('Search food...'), findsOneWidget);
    });

    testWidgets('picking the same dish again does not add a duplicate row', (tester) async {
      await pump(tester);
      await addDish(tester, 'Aloo Mutter');
      await addDish(tester, 'Aloo Mutter');

      expect(find.byType(AddedItemCard), findsOneWidget);
      expect(find.text('1 item'), findsOneWidget);
    });

    testWidgets('"Add Another Item" returns to browse without losing the cart', (tester) async {
      await pump(tester);
      await addDish(tester, 'Aloo Mutter');
      expect(find.text('Confirm Your Meal'), findsOneWidget);

      await tester.tap(find.text('Add Another Item'));
      await tester.pumpAndSettle();
      expect(find.text('Search food...'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).first, 'rasgulla');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rasgulla'));
      await tester.pumpAndSettle();

      expect(find.byType(AddedItemCard), findsNWidgets(2));
    });
  });

  group('cart — meal type & submit', () {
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

      await tester.tap(find.text('Breakfast'));
      await tester.pumpAndSettle();
      expect(chipColor(tester, 'Breakfast'), AppColors.primary);
      expect(chipColor(tester, 'Lunch'), AppColors.surface);
    });

    testWidgets('"Log This Meal" shows the not-yet-wired snackbar and stays put', (tester) async {
      await pump(tester);
      await addDish(tester, 'Aloo Mutter');

      await tester.ensureVisible(find.text('Log This Meal'));
      await tester.tap(find.text('Log This Meal'));
      await tester.pump();

      expect(find.textContaining("isn't connected to the backend"), findsOneWidget);
      expect(find.text('Confirm Your Meal'), findsOneWidget);
    });
  });

  testWidgets('quick-add chip ("Recently Logged") adds straight to the cart', (tester) async {
    await pump(tester);

    await tester.tap(find.text('Samosa').first); // chip renders before the grid card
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
    expect(find.text('Search food...'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
  });

  group('initialFood (barcode-scanned product)', () {
    const scannedFood = DummyFood(
      name: 'Test Cereal Bar',
      category: 'Scanned',
      emoji: '📦',
      caloriesPer100g: 420,
      carbsPer100g: 60,
      proteinPer100g: 6.5,
      fatsPer100g: 0,
      portionUnit: 'serving',
      gramsPerPortion: 100,
    );

    testWidgets('lands directly on the cart state with the food pre-added', (tester) async {
      tester.view.physicalSize = const Size(500, 2600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(home: ManualLogScreen(initialFood: scannedFood)));
      await tester.pumpAndSettle();

      expect(find.text('Confirm Your Meal'), findsOneWidget);
      expect(find.text('Test Cereal Bar'), findsOneWidget);
      expect(find.byType(AddedItemCard), findsOneWidget);
    });

    testWidgets('with no initialFood the screen still opens on browse', (tester) async {
      await pump(tester);
      expect(find.text('Search food...'), findsOneWidget);
    });
  });
}
