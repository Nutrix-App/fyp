import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:nutrix/models/analysis_result.dart' show PortionUnit;
import 'package:nutrix/models/manual_food.dart';
import 'package:nutrix/screens/manual_log_screen.dart';
import 'package:nutrix/services/food_service.dart';
import 'package:nutrix/services/meal_service.dart';
import 'package:nutrix/theme/app_colors.dart';
import 'package:nutrix/utils/meal_slot.dart';
import 'package:nutrix/widgets/added_item_card.dart';
import 'package:nutrix/widgets/food_search_panel.dart';
import 'package:nutrix/widgets/meal_type_chip.dart';

import 'support/fake_food_service.dart';
import 'support/fake_meal_service.dart';
import 'support/fake_portion_preferences.dart';
import 'support/fake_token_storage.dart';

/// The fake list holds 6 foods.
const _searchHint = 'Search 6 foods (English or Roman Urdu)';

void main() {
  // Recent foods live in shared_preferences: start every test empty.
  setUp(() => SharedPreferences.setMockInitialValues({}));

  /// Opens ManualLogScreen on top of a root "Open" page (so "Log This
  /// Meal" can pop back to it).
  Future<void> pump(
    WidgetTester tester, {
    String? mealType,
    ManualFood? initialFood,
    FoodService? foodService,
    MealService? mealService,
    List<String>? queries,
    FakePortionPreferences? portionPreferences,
  }) async {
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
                  MaterialPageRoute(
                    builder: (_) => ManualLogScreen(
                      mealType: mealType,
                      initialFood: initialFood,
                      foodService: foodService ?? fakeFoodService(queries: queries),
                      mealService: mealService ?? fakeMealService(),
                      tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
                      portionPreferences: portionPreferences ?? FakePortionPreferences(),
                    ),
                  ),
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
  }

  /// Types [query] and waits out the search debounce.
  Future<void> search(WidgetTester tester, String query) async {
    await tester.enterText(find.byType(TextFormField).first, query);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
  }

  /// Opens the "Photo dishes" card of the browse view.
  Future<void> openPhotoDishes(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('photo-dishes-card')));
    await tester.pumpAndSettle();
  }

  /// Searches [query] (an empty one opens the photo dishes) and taps the
  /// result titled [title] into the cart.
  Future<void> addFood(WidgetTester tester, String query, String title) async {
    if (find.text('Add Another Item').evaluate().isNotEmpty) {
      await tester.tap(find.text('Add Another Item'));
      await tester.pumpAndSettle();
    }
    if (query.isEmpty) {
      await openPhotoDishes(tester);
    } else {
      await search(tester, query);
    }
    await tester.tap(find.descendant(of: find.byType(FoodResultTile), matching: find.text(title)).first);
    await tester.pumpAndSettle();
  }

  Color chipColor(WidgetTester tester, String label) {
    final container = tester.widget<Container>(
      find.ancestor(of: find.text(label), matching: find.byType(Container)).first,
    );
    return (container.decoration as BoxDecoration).color!;
  }

  group('search state', () {
    testWidgets('an empty box shows the category grid and the Photo dishes card', (tester) async {
      final queries = <String>[];
      await pump(tester, queries: queries);

      expect(find.text('Log Manually'), findsOneWidget);
      expect(find.text(_searchHint), findsOneWidget);
      expect(find.text('BROWSE BY CATEGORY'), findsOneWidget);
      expect(find.text('12 categories'), findsOneWidget);
      expect(find.text('Rice & Biryani'), findsOneWidget);
      expect(find.text('Drinks'), findsOneWidget);
      expect(find.text('2 foods'), findsOneWidget); // drinks: lassi + chai
      expect(find.text('Other'), findsOneWidget);
      expect(find.text('Photo dishes (3)'), findsOneWidget);
      expect(find.text('RECENT'), findsNothing); // nothing picked yet
      expect(queries, isEmpty); // no food list loaded until asked
    });

    testWidgets('the Photo dishes card lists them, each with a "Photo dish" badge', (tester) async {
      final queries = <String>[];
      await pump(tester, queries: queries);
      await openPhotoDishes(tester);

      expect(find.text('Photo dishes'), findsOneWidget);
      expect(find.text('3 foods'), findsOneWidget);
      expect(find.text('Biryani'), findsOneWidget);
      expect(find.text('Gulab Jamun'), findsOneWidget);
      expect(find.text('Aloo Mutter'), findsOneWidget);
      expect(find.text('Photo dish'), findsNWidgets(3));
      expect(find.text('165 kcal / 100 g'), findsOneWidget); // biryani
      expect(find.text('Meethi Lassi'), findsNothing);
      expect(queries, ['']);
    });

    testWidgets('a category lists its foods; the back arrow returns to the grid', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('category-drinks')));
      await tester.pumpAndSettle();

      expect(find.text('Meethi Lassi'), findsOneWidget);
      expect(find.text('Doodh Patti Chai'), findsOneWidget);
      expect(find.text('Biryani'), findsNothing);
      expect(find.text('BROWSE BY CATEGORY'), findsNothing);

      await tester.tap(find.byKey(const Key('food-list-back')));
      await tester.pumpAndSettle();
      expect(find.text('BROWSE BY CATEGORY'), findsOneWidget);
    });

    testWidgets('a food picked from a category goes in the cart and shows under Recent next time', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('category-drinks')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Meethi Lassi'));
      await tester.pumpAndSettle();
      expect(find.text('1 item'), findsOneWidget);

      await tester.tap(find.text('Add Another Item'));
      await tester.pumpAndSettle();
      expect(find.text('RECENT'), findsOneWidget);
      await tester.tap(find.widgetWithText(ActionChip, 'Meethi Lassi'));
      await tester.pumpAndSettle();
      expect(find.text('1 item'), findsOneWidget); // same food: still one row
    });

    testWidgets('searching by Roman Urdu name shows both names and kcal per 100 g', (tester) async {
      await pump(tester);
      await search(tester, 'meethi');

      expect(find.text('RESULTS'), findsOneWidget);
      expect(find.text('Meethi Lassi'), findsOneWidget);
      expect(find.text('Sweet Lassi'), findsOneWidget);
      expect(find.text('65 kcal / 100 g'), findsOneWidget);
      expect(find.text('Photo dish'), findsNothing);
      expect(find.text('Biryani'), findsNothing);
    });

    testWidgets('searching by English name finds the same food', (tester) async {
      await pump(tester);
      await search(tester, 'TEA');

      expect(find.text('Doodh Patti Chai'), findsOneWidget);
      expect(find.text('Tea with Milk'), findsOneWidget);
    });

    testWidgets('typing waits for a pause before searching (debounce)', (tester) async {
      final queries = <String>[];
      await pump(tester, queries: queries);

      await tester.enterText(find.byType(TextFormField).first, 'l');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.enterText(find.byType(TextFormField).first, 'la');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.enterText(find.byType(TextFormField).first, 'lassi');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(queries, ['lassi']);
    });

    testWidgets('no matches shows a clear message', (tester) async {
      await pump(tester);
      await search(tester, 'pizza');

      expect(find.text('No foods match "pizza".'), findsOneWidget);
    });

    testWidgets('a failed search shows the error and a Retry button', (tester) async {
      await pump(tester, foodService: failingFoodService(message: 'Server error'));

      expect(find.text('Server error'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('Back-arrow pops the screen', (tester) async {
      await pump(tester);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      expect(find.text('Open'), findsOneWidget);
      expect(find.byType(ManualLogScreen), findsNothing);
    });
  });

  group('a plain food is measured in grams', () {
    testWidgets('adding it opens the cart at 100 g', (tester) async {
      await pump(tester);
      await addFood(tester, 'lassi', 'Meethi Lassi');

      expect(find.text('Confirm Your Meal'), findsOneWidget);
      expect(find.text('1 item'), findsOneWidget);
      expect(find.byType(AddedItemCard), findsOneWidget);
      expect(find.text('Kitne grams?'), findsOneWidget);
      expect(find.text('100 g · 65 kcal'), findsOneWidget);
      expect(find.text('65 kcal'), findsOneWidget); // Meal Total
      final field = tester.widget<TextField>(find.byKey(const ValueKey('manual-grams-field')));
      expect(field.controller!.text, '100');
    });

    testWidgets('a quick grams chip updates the item and the total', (tester) async {
      await pump(tester);
      await addFood(tester, 'lassi', 'Meethi Lassi');

      await tester.tap(find.text('250 g'));
      await tester.pumpAndSettle();

      expect(find.text('250 g · 162.5 kcal'), findsOneWidget);
      expect(find.text('163 kcal'), findsOneWidget);
      expect(chipColor(tester, '250 g'), isNot(AppColors.surface));
      final field = tester.widget<TextField>(find.byKey(const ValueKey('manual-grams-field')));
      expect(field.controller!.text, '250');
    });

    testWidgets('typed grams update the item and the total', (tester) async {
      await pump(tester);
      await addFood(tester, 'lassi', 'Meethi Lassi');

      await tester.enterText(find.byKey(const ValueKey('manual-grams-field')), '300');
      await tester.pumpAndSettle();

      expect(find.text('300 g · 195 kcal'), findsOneWidget);
      expect(find.text('195 kcal'), findsOneWidget);
    });
  });

  group('a photo dish asks its portion question', () {
    testWidgets('biryani: "Katori ya Plate?" with its medium answer (½ plate = 196 g)', (
      tester,
    ) async {
      await pump(tester);
      await addFood(tester, '', 'Biryani');

      expect(find.text('Katori ya Plate?'), findsOneWidget);
      expect(find.text('Kitne grams?'), findsNothing);
      expect(find.text('½ plate ≈ 196g · 323 kcal'), findsOneWidget);
      expect(find.text('323 kcal'), findsOneWidget); // Meal Total
    });

    testWidgets('changing the answer updates grams and calories', (tester) async {
      await pump(tester);
      await addFood(tester, '', 'Biryani');

      await tester.tap(find.byKey(const ValueKey('portion-amount-0.75')));
      await tester.pumpAndSettle();

      // ¾ plate = 0.75 × 392 g = 294 g → 165 × 2.94 = 485.1 kcal.
      expect(find.text('¾ plate ≈ 294g · 485 kcal'), findsOneWidget);
      expect(find.text('485 kcal'), findsOneWidget);
    });

    testWidgets('Katori <-> Plate re-applies the medium answer in that container', (tester) async {
      await pump(tester);
      await addFood(tester, '', 'Biryani');

      await tester.tap(find.byKey(const ValueKey('container-katori')));
      await tester.pumpAndSettle();

      expect(find.text('1 katori ≈ 196g · 323 kcal'), findsOneWidget);
    });

    testWidgets('"Katori ya Plate?" starts on the last choice for that dish', (tester) async {
      await pump(
        tester,
        portionPreferences: FakePortionPreferences({'biryani': PortionUnit.katori}),
      );
      await addFood(tester, '', 'Biryani');

      // Default would be ½ plate; the remembered katori wins (medium = 1).
      expect(find.text('1 katori ≈ 196g · 323 kcal'), findsOneWidget);
    });

    testWidgets('logging remembers katori/plate per dish (not for plain foods)', (tester) async {
      final prefs = FakePortionPreferences();
      await pump(tester, portionPreferences: prefs);
      await addFood(tester, '', 'Biryani');
      await tester.tap(find.byKey(const ValueKey('container-katori')));
      await tester.pumpAndSettle();
      await addFood(tester, 'lassi', 'Meethi Lassi');

      expect(prefs.saved, isEmpty); // only saved once the meal is logged

      await tester.tap(find.text('Log This Meal'));
      await tester.pumpAndSettle();

      expect(prefs.saved.map((e) => '${e.key}:${e.value.name}'), ['biryani:katori']);
    });

    testWidgets('gulab jamun: "Kitne pieces?" stepper', (tester) async {
      await pump(tester);
      await addFood(tester, '', 'Gulab Jamun');

      expect(find.text('Kitne pieces?'), findsOneWidget);
      expect(find.text('1 piece ≈ 45g · 144 kcal'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('pieces-plus')));
      await tester.pumpAndSettle();

      expect(find.text('1½ pieces ≈ 68g · 216 kcal'), findsOneWidget);
    });
  });

  group('cart', () {
    testWidgets('several foods add up in the Meal Total', (tester) async {
      await pump(tester);
      await addFood(tester, 'lassi', 'Meethi Lassi'); // 65
      await addFood(tester, '', 'Gulab Jamun'); // 144

      expect(find.text('2 items'), findsOneWidget);
      expect(find.byType(AddedItemCard), findsNWidgets(2));
      expect(find.text('209 kcal'), findsOneWidget);
    });

    testWidgets('adding the same food again does not add a second row', (tester) async {
      await pump(tester);
      await addFood(tester, 'lassi', 'Meethi Lassi');
      await addFood(tester, 'lassi', 'Meethi Lassi');

      expect(find.text('1 item'), findsOneWidget);
      expect(find.byType(AddedItemCard), findsOneWidget);
    });

    testWidgets('"Add Another Item" goes back to search and keeps the cart', (tester) async {
      await pump(tester);
      await addFood(tester, 'lassi', 'Meethi Lassi');

      await tester.tap(find.text('Add Another Item'));
      await tester.pumpAndSettle();
      expect(find.text(_searchHint), findsOneWidget);

      await openPhotoDishes(tester);
      await tester.tap(find.text('Biryani'));
      await tester.pumpAndSettle();
      expect(find.text('2 items'), findsOneWidget);
    });

    testWidgets('removing the last item goes back to search', (tester) async {
      await pump(tester);
      await addFood(tester, 'lassi', 'Meethi Lassi');

      await tester.tap(find.byTooltip('Remove'));
      await tester.pumpAndSettle();

      expect(find.text('Log Manually'), findsOneWidget);
      expect(find.text(_searchHint), findsOneWidget);
    });

    testWidgets('meal type comes from the argument, and a chip changes it', (tester) async {
      await pump(tester, mealType: 'breakfast');
      await addFood(tester, 'lassi', 'Meethi Lassi');

      expect(chipColor(tester, 'Breakfast'), isNot(AppColors.surface));
      expect(chipColor(tester, 'Lunch'), AppColors.surface);

      await tester.tap(find.text('Lunch'));
      await tester.pumpAndSettle();
      expect(chipColor(tester, 'Lunch'), isNot(AppColors.surface));
      expect(chipColor(tester, 'Breakfast'), AppColors.surface);
    });

    testWidgets('without a meal type it follows the clock', (tester) async {
      await pump(tester);
      await addFood(tester, 'lassi', 'Meethi Lassi');

      final expected = kMealTypeLabels[suggestedMealSlot(DateTime.now())]!;
      expect(chipColor(tester, expected), isNot(AppColors.surface));
    });

    testWidgets('initialFood (a barcode product) opens straight on the cart', (tester) async {
      const scanned = ManualFood(
        dishName: 'Test Cereal Bar',
        urduName: 'Test Cereal Bar',
        calories: 420,
        carbs: 60,
        protein: 6.5,
        fats: 2,
        source: 'Open Food Facts',
      );
      await pump(tester, initialFood: scanned);

      expect(find.text('Confirm Your Meal'), findsOneWidget);
      expect(find.text('Test Cereal Bar'), findsOneWidget);
      expect(find.text('100 g · 420 kcal'), findsOneWidget);
    });
  });

  group('"Log This Meal" saves every food', () {
    MealService recordingMealService(List<Map<String, dynamic>> bodies) => MealService(
      baseUrl: 'http://localhost:5000',
      client: MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        bodies.add(body);
        return http.Response(
          jsonEncode({
            'meal': {
              'id': '${bodies.length}',
              'dishName': body['dishName'],
              'portionSize': body['portionSize'],
              'estimatedGrams': body['estimatedGrams'],
              'calories': body['calories'],
              'protein': body['protein'],
              'carbs': body['carbs'],
              'fats': body['fats'],
              'mealType': body['mealType'],
              'isManuallyAdjusted': false,
              'loggedAt': '2026-12-12T12:00:00.000Z',
            },
          }),
          201,
        );
      }),
    );

    testWidgets('one manual meal log per food, then back to the root', (tester) async {
      final bodies = <Map<String, dynamic>>[];
      await pump(tester, mealType: 'lunch', mealService: recordingMealService(bodies));
      await addFood(tester, '', 'Biryani');
      await addFood(tester, 'lassi', 'Meethi Lassi');
      await tester.tap(find.text('250 g'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Log This Meal'));
      await tester.pumpAndSettle();

      expect(find.text('Open'), findsOneWidget); // popped back to root
      expect(bodies, hasLength(2));

      final biryani = bodies[0];
      expect(biryani['dishName'], 'Biryani');
      expect(biryani['entryMethod'], 'manual');
      expect(biryani['foodId'], '64b000000000000000000001');
      expect(biryani['mealType'], 'lunch');
      expect(biryani['estimatedGrams'], 196);
      expect(biryani['calories'], 323.4);
      expect(biryani['protein'], 17.6);
      expect(biryani['carbs'], 39.2);
      expect(biryani['fats'], 11.8);
      expect(biryani['portionType'], 'katori');
      expect(biryani['confirmedPortion'], {'unit': 'plate', 'amount': 0.5, 'grams': 196});
      expect(biryani.containsKey('suggestedPortion'), isFalse); // no photo suggestion
      expect(biryani.containsKey('portionSize'), isFalse); // photo-only field

      final lassi = bodies[1];
      expect(lassi['dishName'], 'Sweet Lassi');
      expect(lassi['entryMethod'], 'manual');
      expect(lassi['foodId'], '64b000000000000000000004');
      expect(lassi['estimatedGrams'], 250);
      expect(lassi['calories'], 162.5);
      expect(lassi.containsKey('portionType'), isFalse);
      expect(lassi.containsKey('confirmedPortion'), isFalse);
      expect(lassi.containsKey('portionSize'), isFalse);
    });

    testWidgets('a barcode product is logged without a foodId', (tester) async {
      final bodies = <Map<String, dynamic>>[];
      const scanned = ManualFood(
        dishName: 'Test Cereal Bar',
        urduName: 'Test Cereal Bar',
        calories: 420,
        carbs: 60,
        protein: 6.5,
        fats: 2,
        source: 'Open Food Facts',
      );
      await pump(tester, initialFood: scanned, mealService: recordingMealService(bodies));

      await tester.tap(find.text('Log This Meal'));
      await tester.pumpAndSettle();

      expect(bodies, hasLength(1));
      expect(bodies.single['dishName'], 'Test Cereal Bar');
      expect(bodies.single['entryMethod'], 'manual');
      expect(bodies.single.containsKey('foodId'), isFalse);
      expect(bodies.single['calories'], 420);
    });

    testWidgets('a bread is logged by count and size', (tester) async {
      final bodies = <Map<String, dynamic>>[];
      final naan = ManualFood.fromJson({
        'id': '64b000000000000000000099',
        'dishName': 'Naan',
        'urduName': 'Naan',
        'calories': 300,
        'carbs': 50,
        'protein': 9,
        'fats': 6,
        'nutrixKey': null,
        'pieces': {'group': 'naan', 'word': 'naan', 'small': 53, 'medium': 106, 'large': 159},
      });
      await pump(tester, initialFood: naan, mealService: recordingMealService(bodies));

      expect(find.text('Kitni naan?'), findsOneWidget);
      expect(find.text('Kitne grams?'), findsNothing);
      expect(find.text('1 medium naan ≈ 106 g'), findsOneWidget);
      expect(find.text('106 g · 318 kcal'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('pieces-plus')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('piece-size-small')));
      await tester.pumpAndSettle();

      expect(find.text('2 small naan ≈ 106 g'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('piece-size-large')));
      await tester.pumpAndSettle();
      expect(find.text('2 large naan ≈ 318 g'), findsOneWidget);
      expect(find.text('318 g · 954 kcal'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('pieces-minus')));
      await tester.pumpAndSettle();
      expect(find.text('1 large naan ≈ 159 g'), findsOneWidget);
      // One is the least.
      final minus = tester.widget<InkWell>(
        find.descendant(of: find.byKey(const ValueKey('pieces-minus')), matching: find.byType(InkWell)),
      );
      expect(minus.onTap, isNull);

      await tester.tap(find.text('Log This Meal'));
      await tester.pumpAndSettle();

      expect(bodies, hasLength(1));
      final body = bodies.single;
      expect(body['dishName'], 'Naan');
      expect(body['estimatedGrams'], 159);
      expect(body['calories'], 477);
      expect(body['portionType'], 'pieces');
      expect(body['confirmedPortion'], {'unit': 'piece', 'amount': 1, 'grams': 159, 'size': 'large'});
    });

    testWidgets('a drink is logged by cup and size', (tester) async {
      final bodies = <Map<String, dynamic>>[];
      final chai = ManualFood.fromJson({
        'id': '64b000000000000000000098',
        'dishName': 'Pakistani Chai (milk tea)',
        'urduName': 'Pakistani Chai',
        'calories': 42,
        'carbs': 5,
        'protein': 1.5,
        'fats': 1.4,
        'nutrixKey': null,
        'servings': {'container': 'cup', 'gramsPerMl': 1.0144, 'small': 127, 'medium': 254, 'large': 380},
      });
      await pump(tester, initialFood: chai, mealService: recordingMealService(bodies));

      expect(find.text('Kitne cup?'), findsOneWidget);
      expect(find.text('Kitne grams?'), findsNothing);
      expect(find.text('Small · 125 ml'), findsOneWidget);
      expect(find.text('1 medium cup ≈ 250 ml (254 g)'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('pieces-plus')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('piece-size-small')));
      await tester.pumpAndSettle();
      expect(find.text('2 small cups ≈ 250 ml (254 g)'), findsOneWidget);
      expect(find.text('254 g · 106.7 kcal'), findsOneWidget);

      await tester.tap(find.text('Log This Meal'));
      await tester.pumpAndSettle();

      final body = bodies.single;
      expect(body['estimatedGrams'], 254);
      expect(body['portionType'], 'drink');
      expect(body['confirmedPortion'], {'unit': 'cup', 'amount': 2, 'grams': 254, 'size': 'small'});
    });

    testWidgets('a backend error shows a banner and keeps the cart', (tester) async {
      await pump(tester, mealService: failingMealService(message: 'Could not save meal'));
      await addFood(tester, 'lassi', 'Meethi Lassi');

      await tester.tap(find.text('Log This Meal'));
      await tester.pumpAndSettle();

      expect(find.text('Could not save meal'), findsOneWidget);
      expect(find.text('Confirm Your Meal'), findsOneWidget);
      expect(find.byType(AddedItemCard), findsOneWidget);
    });

    testWidgets('a retry after one food failed saves only the rest (no duplicates)', (
      tester,
    ) async {
      final bodies = <Map<String, dynamic>>[];
      // 1st save (biryani) works, 2nd (lassi) fails, then the retry works.
      await pump(tester, mealService: flakyMealService(bodies, failCalls: {2}));
      await addFood(tester, '', 'Biryani');
      await addFood(tester, 'lassi', 'Meethi Lassi');

      await tester.tap(find.text('Log This Meal'));
      await tester.pumpAndSettle();

      // Biryani is saved and leaves the cart; only the lassi is left.
      expect(
        find.text('Server error 1 of 2 items saved — tap Log This Meal to save the rest.'),
        findsOneWidget,
      );
      expect(find.byType(AddedItemCard), findsOneWidget);
      expect(find.text('Meethi Lassi'), findsOneWidget);
      expect(find.text('Biryani'), findsNothing);

      await tester.tap(find.text('Log This Meal'));
      await tester.pumpAndSettle();

      expect(find.text('Open'), findsOneWidget); // popped back to root
      expect(bodies.map((b) => b['dishName']), ['Biryani', 'Sweet Lassi', 'Sweet Lassi']);
      expect(bodies.where((b) => b['dishName'] == 'Biryani'), hasLength(1));
    });
  });
}
