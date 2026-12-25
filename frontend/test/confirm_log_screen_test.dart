import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:nutrix/models/analysis_result.dart';
import 'package:nutrix/screens/confirm_log_screen.dart';
import 'package:nutrix/screens/log_screen.dart';
import 'package:nutrix/services/barcode_service.dart';
import 'package:nutrix/services/scan_camera.dart';
import 'package:nutrix/services/meal_service.dart';
import 'package:nutrix/theme/app_colors.dart';
import 'package:nutrix/widgets/added_item_card.dart';
import 'package:nutrix/widgets/food_search_panel.dart';
import 'package:nutrix/widgets/meal_type_chip.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_food_service.dart';
import 'support/fake_meal_service.dart';
import 'support/fake_portion_preferences.dart';
import 'support/fake_scan_camera.dart';
import 'support/fake_token_storage.dart';

// Minimal valid 1x1 PNG so Image.memory can actually decode it in tests.
final Uint8List _fakeImageBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
);

void main() {
  // Screens built without an injected PortionPreferences use the real
  // shared_preferences one — give it an empty in-memory store.
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Widget wrap({MealService? mealService, FakeTokenStorage? tokenStorage}) => MaterialApp(
    home: ConfirmLogScreen(
      mealService: mealService ?? fakeMealService(),
      tokenStorage: tokenStorage ?? (FakeTokenStorage()..savedToken = 'test-token'),
      foodService: fakeFoodService(),
    ),
  );

  Future<void> pumpTall(
    WidgetTester tester, {
    MealService? mealService,
    FakeTokenStorage? tokenStorage,
  }) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(wrap(mealService: mealService, tokenStorage: tokenStorage));
  }

  testWidgets('shows dish name, meal type chips, weight, macros, and CTA', (tester) async {
    await pumpTall(tester);

    // Default dummy result: biryani, medium = ½ plate = 196 g.
    expect(find.text('Biryani'), findsOneWidget);
    expect(find.text('92% Match'), findsOneWidget);
    expect(find.text('Breakfast'), findsOneWidget);
    expect(find.text('Lunch'), findsOneWidget);
    expect(find.text('Dinner'), findsOneWidget);
    expect(find.text('Snack'), findsOneWidget);
    expect(find.text('Portion'), findsOneWidget);
    expect(find.text('Katori ya Plate?'), findsOneWidget);
    expect(find.text('Kitni plate?'), findsOneWidget);
    expect(find.text('½ plate ≈ 196g · 323 kcal'), findsOneWidget);
    expect(find.text('323 kcal'), findsOneWidget);
    expect(find.text('18g'), findsOneWidget); // protein 17.6
    expect(find.text('39g'), findsOneWidget); // carbs 39.2
    expect(find.text('12g'), findsOneWidget); // fats 11.8
    expect(find.text('Confirm & Log'), findsOneWidget);
  });

  testWidgets('hides the low-confidence warning for a high-confidence result', (tester) async {
    await pumpTall(tester);

    expect(
      find.textContaining('This prediction has low confidence'),
      findsNothing,
    );
  });

  // 65-75% "soft uncertain" band: ml_service does NOT flag it
  // (low_confidence only fires below 65%, and that gets intercepted on the
  // Analyzing screen), so it still reaches Confirm & Log — with a nudge
  // banner under the dish name.
  testWidgets('shows a soft low-confidence warning in the 65-75% band', (tester) async {
    const softLowResult = AnalysisResult(
      dish: 'aloo_gobi',
      weightGrams: 200,
      calories: 300,
      carbs: 30,
      protein: 8,
      fats: 12,
      methodUsed: 'estimated',
      source: 'secondary_estimate',
      confidence: 70,
      portionSize: 'medium',
      foodRatio: 0.2,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ConfirmLogScreen(
          initialResult: softLowResult,
          mealService: fakeMealService(),
          tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
        ),
      ),
    );
    await tester.pump();

    expect(find.text('70% Match'), findsOneWidget);
    expect(
      find.textContaining('This prediction has low confidence'),
      findsOneWidget,
    );
  });

  testWidgets('the low-confidence warning disappears after a manual dish correction', (
    tester,
  ) async {
    const lowConfidenceResult = AnalysisResult(
      dish: 'aloo_gobi',
      weightGrams: 200,
      calories: 300,
      carbs: 30,
      protein: 8,
      fats: 12,
      methodUsed: 'estimated',
      source: 'secondary_estimate',
      confidence: 70,
      portionSize: 'medium',
      foodRatio: 0.2,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ConfirmLogScreen(
          initialResult: lowConfidenceResult,
          mealService: fakeMealService(),
          tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byIcon(Icons.edit_rounded).first); // dish pencil, not calories
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'biryani');
    await tester.pump();
    await tester.tap(find.text('Biryani').last); // the sheet's ListTile
    await tester.pumpAndSettle();

    expect(find.text('Manually selected'), findsOneWidget);
    expect(
      find.textContaining('This prediction has low confidence'),
      findsNothing,
    );
  });

  testWidgets('an unrecognized ("other") result shows the not-recognized card, not a result', (
    tester,
  ) async {
    const unrecognized = AnalysisResult(
      dish: 'other',
      weightGrams: 0,
      calories: 0,
      carbs: 0,
      protein: 0,
      fats: 0,
      methodUsed: 'estimated',
      source: 'secondary_estimate',
      confidence: 0,
      portionSize: 'medium',
      foodRatio: 0,
      isRecognized: false,
      message: 'Yeh khana humari supported 46 dishes mein se nahi hai.',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ConfirmLogScreen(
          initialResult: unrecognized,
          mealService: fakeMealService(),
          tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
        ),
      ),
    );
    await tester.pump();

    expect(find.text("We couldn't recognize this dish"), findsOneWidget);
    expect(find.text('Select Dish Manually'), findsOneWidget);
    expect(find.textContaining('supported 46 dishes'), findsOneWidget);
    // No result / logging affordances until a dish is picked.
    expect(find.text('Confirm & Log'), findsNothing);
    expect(find.text('MEAL TYPE'), findsNothing);
    expect(find.text('Portion'), findsNothing);
  });

  testWidgets('picking a dish for an unrecognized result yields a usable medium-portion result', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const unrecognized = AnalysisResult(
      dish: 'other',
      weightGrams: 0,
      calories: 0,
      carbs: 0,
      protein: 0,
      fats: 0,
      methodUsed: 'estimated',
      source: 'secondary_estimate',
      confidence: 0,
      portionSize: 'medium',
      foodRatio: 0,
      isRecognized: false,
      message: 'Yeh khana humari supported 46 dishes mein se nahi hai.',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ConfirmLogScreen(
          initialResult: unrecognized,
          mealService: fakeMealService(),
          tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Select Dish Manually'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aloo Gobi').last);
    await tester.pumpAndSettle();

    // aloo_gobi: medium = 1 katori of 240 g, per_100g 125 kcal -> 300.
    expect(find.text('Aloo Gobi'), findsOneWidget);
    expect(find.text('Manually selected'), findsOneWidget);
    expect(find.text('1 katori ≈ 240g · 300 kcal'), findsOneWidget);
    expect(find.text('300 kcal'), findsOneWidget);
    expect(find.text('Confirm & Log'), findsOneWidget);
    expect(find.text("We couldn't recognize this dish"), findsNothing);
  });

  // A `low_confidence` result without an `alternative_dish` still gets the
  // generic nudge banner (with one, the alternative banner replaces it).
  testWidgets('renders the nudge banner for a low_confidence result without an alternative', (
    tester,
  ) async {
    const flaggedResult = AnalysisResult(
      dish: 'biryani',
      weightGrams: 300,
      calories: 495,
      carbs: 60,
      protein: 27,
      fats: 18,
      methodUsed: 'plate_calibrated',
      source: 'secondary_estimate',
      confidence: 82, // above the local 75 threshold — only the flag drives it
      portionSize: 'medium',
      foodRatio: 0.22,
      lowConfidence: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ConfirmLogScreen(
          initialResult: flaggedResult,
          mealService: fakeMealService(),
          tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
        ),
      ),
    );
    await tester.pump();

    expect(find.textContaining('This prediction has low confidence'), findsOneWidget);
  });

  testWidgets('shows the captured photo instead of the placeholder when provided', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: ConfirmLogScreen(
          imageBytes: _fakeImageBytes,
          mealService: fakeMealService(),
          tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
        ),
      ),
    );
    await tester.pump();

    // The banner shows the photo; the fallback gradient+icon banner (which
    // uses restaurant_rounded) is skipped, so no restaurant_rounded icon
    // should render anywhere on screen.
    expect(find.byType(Image), findsOneWidget);
    expect(find.byIcon(Icons.restaurant_rounded), findsNothing);
  });

  testWidgets('tapping a meal type chip changes the selection', (tester) async {
    await pumpTall(tester);

    Color chipColor(String label) {
      final container = tester.widget<Container>(
        find.ancestor(of: find.text(label), matching: find.byType(Container)).first,
      );
      return (container.decoration as BoxDecoration).color!;
    }

    expect(chipColor('Dinner'), AppColors.primary); // default selection
    expect(chipColor('Breakfast'), AppColors.surface);

    await tester.tap(find.text('Breakfast'));
    await tester.pump();

    expect(chipColor('Breakfast'), AppColors.primary);
    expect(chipColor('Dinner'), AppColors.surface);
  });

  group('initialMealType pre-selects the Meal Type chip', () {
    Color chipColor(WidgetTester tester, String label) {
      final container = tester.widget<Container>(
        find.ancestor(of: find.text(label), matching: find.byType(Container)).first,
      );
      return (container.decoration as BoxDecoration).color!;
    }

    Future<void> pumpWith(WidgetTester tester, String? initialMealType) async {
      tester.view.physicalSize = const Size(420, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: ConfirmLogScreen(
            initialMealType: initialMealType,
            mealService: fakeMealService(),
            tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
          ),
        ),
      );
      await tester.pump();
    }

    const cases = {
      'breakfast': 'Breakfast',
      'lunch': 'Lunch',
      'dinner': 'Dinner',
      'snack': 'Snack',
    };

    for (final entry in cases.entries) {
      testWidgets('${entry.key} -> "${entry.value}" chip selected', (tester) async {
        await pumpWith(tester, entry.key);

        expect(chipColor(tester, entry.value), AppColors.primary);
        for (final other in cases.values.where((v) => v != entry.value)) {
          expect(chipColor(tester, other), AppColors.surface);
        }
      });
    }

    testWidgets('null (generic camera FAB) keeps the Dinner default', (tester) async {
      await pumpWith(tester, null);
      expect(chipColor(tester, 'Dinner'), AppColors.primary);
    });

    testWidgets('an unrecognized value falls back to the Dinner default', (tester) async {
      await pumpWith(tester, 'brunch');
      expect(chipColor(tester, 'Dinner'), AppColors.primary);
    });
  });

  testWidgets('calories/macros are read-only — no edit icon on the nutrients card', (
    tester,
  ) async {
    await pumpTall(tester);

    // At high confidence the dish pencil is hidden too (see the group
    // below) — so with the old calories pencil already gone, no
    // `edit_rounded` icon remains on this high-confidence default at all.
    expect(find.byIcon(Icons.edit_rounded), findsNothing);
    expect(find.text('Edit calories'), findsNothing);
    expect(find.text('323 kcal'), findsOneWidget); // derived from the portion answer
  });

  group('dish-correction pencil — hidden once the AI is confident enough', () {
    const lowConfidenceBiryani = AnalysisResult(
      dish: 'biryani',
      weightGrams: 300,
      calories: 495,
      carbs: 60,
      protein: 27,
      fats: 18,
      methodUsed: 'plate_calibrated',
      source: 'secondary_estimate',
      confidence: 60, // below lowConfidenceThreshold (75) — pencil stays available
      portionSize: 'medium',
      foodRatio: 0.22,
    );

    Future<void> pumpLowConfidence(WidgetTester tester) async {
      tester.view.physicalSize = const Size(420, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: ConfirmLogScreen(
            initialResult: lowConfidenceBiryani,
            mealService: fakeMealService(),
            tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('a high-confidence result (>= threshold) hides the dish pencil entirely', (
      tester,
    ) async {
      await pumpTall(tester); // default dummy result is 92.4% confidence

      expect(find.text('92% Match'), findsOneWidget);
      expect(find.byIcon(Icons.edit_rounded), findsNothing);
    });

    testWidgets('a low-confidence result (< threshold) still shows the pencil', (tester) async {
      await pumpLowConfidence(tester);

      expect(find.text('60% Match'), findsOneWidget);
      expect(find.byIcon(Icons.edit_rounded), findsOneWidget);
    });

    testWidgets('changing the dish via the pencil icon recalculates weight-consistent macros', (
      tester,
    ) async {
      await pumpLowConfidence(tester);

      expect(find.text('Biryani'), findsOneWidget);
      expect(find.text('60% Match'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.edit_rounded).first);
      await tester.pumpAndSettle();

      expect(find.text('Not right? Change dish'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'wings');
      await tester.pump();
      await tester.tap(find.text('Chicken Wings'));
      await tester.pumpAndSettle();

      // chicken_wings is a pieces dish: medium = 1 piece of 34 g.
      // per_100g 290 / 0 / 26.86 / 19.46 -> 98.6 kcal, 9.1 / 0 / 6.6 g.
      expect(find.text('Chicken Wings'), findsOneWidget);
      expect(find.text('Manually selected'), findsOneWidget);
      expect(find.text('60% Match'), findsNothing);
      expect(find.text('Kitne pieces?'), findsOneWidget);
      expect(find.text('1 piece ≈ 34g · 99 kcal'), findsOneWidget);
      expect(find.text('99 kcal'), findsOneWidget);
      expect(find.text('9g'), findsOneWidget); // protein
      expect(find.text('0g'), findsOneWidget); // carbs
      expect(find.text('7g'), findsOneWidget); // fats
    });

    testWidgets('the dish picker search filters the list', (tester) async {
      await pumpLowConfidence(tester);

      await tester.tap(find.byIcon(Icons.edit_rounded).first);
      await tester.pumpAndSettle();

      // All 46 dishes A-Z: the first ones are built, ones far down aren't.
      expect(find.text('Aloo Anda'), findsOneWidget);
      expect(find.text('Aloo Gobi'), findsOneWidget);
      expect(find.text('Gulab Jamun'), findsNothing);

      await tester.enterText(find.byType(TextField).last, 'gulab');
      await tester.pump();

      expect(find.text('Gulab Jamun'), findsOneWidget);
      expect(find.text('Aloo Gobi'), findsNothing);
    });

    testWidgets('picking the already-selected dish is a no-op (no manual-correction badge)', (
      tester,
    ) async {
      await pumpLowConfidence(tester);

      await tester.tap(find.byIcon(Icons.edit_rounded).first);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Biryani').last); // the sheet's ListTile
      await tester.pumpAndSettle();

      expect(find.text('60% Match'), findsOneWidget);
      expect(find.text('Manually selected'), findsNothing);
    });

    testWidgets('ml_service\'s alternative dish is listed first, marked "Likely match"', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(420, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: ConfirmLogScreen(
            initialResult: const AnalysisResult(
              dish: 'gulab_jamun',
              weightGrams: 45,
              calories: 144,
              carbs: 20.3,
              protein: 1.8,
              fats: 6.3,
              methodUsed: 'photo_suggested',
              source: 'x',
              confidence: 88,
              portionSize: 'medium',
              foodRatio: 0.2,
              lowConfidence: true,
              alternativeDish: 'rasgulla',
            ),
            mealService: fakeMealService(),
            tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
            portionPreferences: FakePortionPreferences(),
          ),
        ),
      );
      await tester.pump();

      // The look-alike banner replaces the generic nudge.
      expect(find.text('This could also be Rasgulla.'), findsOneWidget);
      expect(find.textContaining('This prediction has low confidence'), findsNothing);

      await tester.tap(find.byIcon(Icons.edit_rounded));
      await tester.pumpAndSettle();

      final tiles = tester.widgetList<ListTile>(find.byType(ListTile)).toList();
      expect((tiles.first.title as Text).data, 'Rasgulla');
      expect((tiles.first.subtitle as Text).data, 'Likely match');
    });
  });

  // "Confirm & Log" needs a route to pop back to, so these tests push the
  // screen (like the earlier "back button pops the screen" pattern) rather
  // than using the top-level wrap().
  Future<void> pumpPushed(
    WidgetTester tester, {
    MealService? mealService,
    FakeTokenStorage? tokenStorage,
  }) async {
    tester.view.physicalSize = const Size(420, 1600);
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
                    builder: (_) => ConfirmLogScreen(
                      mealService: mealService ?? fakeMealService(),
                      tokenStorage: tokenStorage ?? (FakeTokenStorage()..savedToken = 'test-token'),
                      foodService: fakeFoodService(),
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

  testWidgets('Confirm & Log posts the meal and pops back to the root on success', (
    tester,
  ) async {
    http.Request? captured;
    final mealService = MealService(
      baseUrl: 'http://localhost:5000',
      client: MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode({
            'meal': {
              'id': '1',
              'dishName': 'Chicken Biryani',
              'confidence': 92.4,
              'portionSize': 'medium',
              'foodRatio': 0.22,
              'plateDetected': true,
              'estimatedGrams': 300,
              'calories': 495,
              'protein': 27,
              'carbs': 60,
              'fats': 18,
              'mealType': 'dinner',
              'imageUrl': null,
              'isManuallyAdjusted': false,
              'loggedAt': '2026-08-20T12:00:00.000Z',
            },
          }),
          201,
        );
      }),
    );

    await pumpPushed(tester, mealService: mealService);

    await tester.tap(find.text('Confirm & Log'));
    await tester.pumpAndSettle();

    expect(find.text('Open'), findsOneWidget); // popped all the way back to root
    expect(captured, isNotNull);
    expect(captured!.method, 'POST');
    final body = jsonDecode(captured!.body) as Map<String, dynamic>;
    expect(body['dishName'], 'Biryani');
    expect(body['portionSize'], 'medium');
    expect(body['estimatedGrams'], 196);
    expect(body['mealType'], 'dinner');
    expect(body['confidence'], 92.4);
    expect(body['foodRatio'], 0.33);
    expect(body['plateDetected'], isFalse);
    expect(body['isManuallyAdjusted'], isFalse);
    // Suggested and confirmed portion stored side by side (unchanged here).
    expect(body['portionType'], 'katori');
    expect(body['suggestedPortion'], {'unit': 'plate', 'amount': 0.5, 'grams': 196});
    expect(body['confirmedPortion'], {'unit': 'plate', 'amount': 0.5, 'grams': 196});
  });

  testWidgets('shows a loading spinner on the button while the request is in flight', (
    tester,
  ) async {
    await pumpPushed(
      tester,
      mealService: fakeMealService(delay: const Duration(milliseconds: 200)),
    );

    await tester.tap(find.text('Confirm & Log'));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pumpAndSettle();
  });

  testWidgets('a backend failure shows an error banner and stays on the screen', (tester) async {
    await pumpPushed(
      tester,
      mealService: failingMealService(statusCode: 500, message: 'Something went wrong.'),
    );

    await tester.tap(find.text('Confirm & Log'));
    await tester.pumpAndSettle();

    expect(find.text('Something went wrong.'), findsOneWidget);
    expect(find.text('Open'), findsNothing); // did not pop
    expect(find.text('Biryani'), findsOneWidget);
  });

  testWidgets('a missing token shows "Please log in again" without calling the backend', (
    tester,
  ) async {
    await pumpPushed(tester, tokenStorage: FakeTokenStorage());

    await tester.tap(find.text('Confirm & Log'));
    await tester.pumpAndSettle();

    expect(find.text('Please log in again.'), findsOneWidget);
    expect(find.text('Open'), findsNothing);
  });

  testWidgets('back button pops the screen', (tester) async {
    await pumpPushed(tester);

    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Open'), findsOneWidget);
  });

  group('portion question (pieces / katori-or-plate / chamach)', () {
    AnalysisResult resultFor(String dish, String tier) {
      final ref = dishReferenceData[dish]!;
      final answer = ref.suggest(tier);
      final grams = ref.gramsFor(answer);
      double r1(double v) => (v * 10).round() / 10;
      return AnalysisResult(
        dish: dish,
        weightGrams: grams,
        calories: r1(ref.calories * grams / 100),
        carbs: r1(ref.carbs * grams / 100),
        protein: r1(ref.protein * grams / 100),
        fats: r1(ref.fats * grams / 100),
        methodUsed: 'photo_suggested',
        source: ref.source,
        confidence: 92.4,
        portionSize: tier,
        foodRatio: 0.3,
        portionType: ref.portionType,
        portionSuggestion: answer,
        portionUnits: ref.unitsG,
      );
    }

    Future<void> pumpResult(
      WidgetTester tester,
      AnalysisResult result, {
      FakePortionPreferences? prefs,
      MealService? mealService,
    }) async {
      tester.view.physicalSize = const Size(420, 1600);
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
                      builder: (_) => ConfirmLogScreen(
                        initialResult: result,
                        mealService: mealService ?? fakeMealService(),
                        tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
                        portionPreferences: prefs ?? FakePortionPreferences(),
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

    bool chipSelected(WidgetTester tester, double amount) =>
        tester.widget<MealTypeChip>(find.byKey(ValueKey('portion-amount-$amount'))).selected;

    String liveTotal(WidgetTester tester) =>
        tester.widget<Text>(find.byKey(const ValueKey('portion-live-total'))).data!;

    testWidgets('pieces: "Kitne pieces?" stepper in steps of ½, live grams + kcal', (tester) async {
      // gulab_jamun large -> 2 pieces of 45 g = 90 g, 320 kcal / 100 g.
      await pumpResult(tester, resultFor('gulab_jamun', 'large'));

      expect(find.text('Kitne pieces?'), findsOneWidget);
      expect(find.text('Katori ya Plate?'), findsNothing);
      expect(liveTotal(tester), '2 pieces ≈ 90g · 288 kcal');

      await tester.tap(find.byKey(const ValueKey('pieces-plus')));
      await tester.pump();
      expect(liveTotal(tester), '2½ pieces ≈ 113g · 360 kcal'); // 112.5 g
      expect(find.text('360 kcal'), findsOneWidget); // nutrients card follows

      for (var i = 0; i < 4; i++) {
        await tester.tap(find.byKey(const ValueKey('pieces-minus')));
        await tester.pump();
      }
      expect(liveTotal(tester), '½ pieces ≈ 23g · 72 kcal'); // the floor
      await tester.tap(find.byKey(const ValueKey('pieces-minus')));
      await tester.pump();
      expect(liveTotal(tester), startsWith('½ pieces')); // can't go below ½
    });

    testWidgets('katori: "Katori ya Plate?" then the amount, suggestion pre-selected', (
      tester,
    ) async {
      // nihari medium -> 1 katori of 240 g, 172.07 kcal / 100 g.
      await pumpResult(tester, resultFor('nihari', 'medium'));

      expect(find.text('Katori ya Plate?'), findsOneWidget);
      expect(find.text('Kitni katori?'), findsOneWidget);
      expect(chipSelected(tester, 1), isTrue);
      expect(chipSelected(tester, 0.5), isFalse);
      expect(liveTotal(tester), '1 katori ≈ 240g · 413 kcal');

      await tester.tap(find.byKey(const ValueKey('portion-amount-1.5')));
      await tester.pump();
      expect(chipSelected(tester, 1.5), isTrue);
      expect(liveTotal(tester), '1½ katori ≈ 360g · 620 kcal');
    });

    testWidgets('switching to Plate re-applies the photo tier as a plate amount', (tester) async {
      // nihari large -> 1½ katori; as a plate that is ¾ (plate = 2 katori).
      await pumpResult(tester, resultFor('nihari', 'large'));

      await tester.tap(find.byKey(const ValueKey('container-plate')));
      await tester.pump();

      expect(find.text('Kitni plate?'), findsOneWidget);
      expect(find.text('Poori'), findsOneWidget);
      expect(chipSelected(tester, 0.75), isTrue);
      expect(liveTotal(tester), '¾ plate ≈ 360g · 620 kcal');

      await tester.tap(find.text('Poori'));
      await tester.pump();
      expect(liveTotal(tester), 'Poori plate ≈ 480g · 826 kcal');
    });

    testWidgets('chamach: "Kitne chamach?" 1 to 6', (tester) async {
      // hari_chutney medium -> 1 chamach of 15 g, 40.8 kcal / 100 g.
      await pumpResult(tester, resultFor('hari_chutney', 'medium'));

      expect(find.text('Kitne chamach?'), findsOneWidget);
      for (final n in [1.0, 2.0, 3.0, 4.0, 5.0, 6.0]) {
        expect(find.byKey(ValueKey('portion-amount-$n')), findsOneWidget);
      }
      expect(liveTotal(tester), '1 chamach ≈ 15g · 6 kcal');

      await tester.tap(find.byKey(const ValueKey('portion-amount-3.0')));
      await tester.pump();
      expect(liveTotal(tester), '3 chamach ≈ 45g · 18 kcal');
    });

    testWidgets('the container defaults to the user\'s last choice for that dish', (tester) async {
      final prefs = FakePortionPreferences({'nihari': PortionUnit.plate});
      await pumpResult(tester, resultFor('nihari', 'medium'), prefs: prefs);

      expect(find.text('Kitni plate?'), findsOneWidget);
      expect(chipSelected(tester, 0.5), isTrue); // medium as a plate = ½
    });

    testWidgets('logging saves the suggested and confirmed portion, and the container', (
      tester,
    ) async {
      final prefs = FakePortionPreferences();
      final postedBodies = <Map<String, dynamic>>[];
      final mealService = MealService(
        baseUrl: 'http://localhost:5000',
        client: MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          postedBodies.add(body);
          return http.Response(
            jsonEncode({
              'meal': {
                ...body,
                'id': '1',
                'loggedAt': '2026-08-20T12:00:00.000Z',
              },
            }),
            201,
          );
        }),
      );
      await pumpResult(
        tester,
        resultFor('nihari', 'medium'),
        prefs: prefs,
        mealService: mealService,
      );

      await tester.tap(find.byKey(const ValueKey('container-plate')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('portion-amount-0.75')));
      await tester.pump();

      await tester.tap(find.text('Confirm & Log'));
      await tester.pumpAndSettle();

      expect(find.text('Open'), findsOneWidget);
      final body = postedBodies.single;
      expect(body['portionType'], 'katori');
      expect(body['suggestedPortion'], {'unit': 'katori', 'amount': 1, 'grams': 240});
      expect(body['confirmedPortion'], {'unit': 'plate', 'amount': 0.75, 'grams': 360});
      expect(body['estimatedGrams'], 360);
      expect(body['portionSize'], 'medium'); // the photo's tier, unchanged
      expect(body['isManuallyAdjusted'], isTrue);
      expect(prefs.saved.single.key, 'nihari');
      expect(prefs.saved.single.value, PortionUnit.plate);
    });

    testWidgets('mask_uncertain shows the "confirm the portion" note', (tester) async {
      final base = resultFor('kulfi', 'medium');
      await pumpResult(
        tester,
        AnalysisResult(
          dish: base.dish,
          weightGrams: base.weightGrams,
          calories: base.calories,
          carbs: base.carbs,
          protein: base.protein,
          fats: base.fats,
          methodUsed: 'classifier_only',
          source: base.source,
          confidence: 99.1,
          portionSize: 'medium',
          foodRatio: 0.01,
          portionType: base.portionType,
          portionSuggestion: base.portionSuggestion,
          portionUnits: base.portionUnits,
          maskUncertain: true,
        ),
      );

      expect(find.text('Mask theek nahi bana, portion confirm karein'), findsOneWidget);
    });

    testWidgets('no mask note for a normal result', (tester) async {
      await pumpResult(tester, resultFor('kulfi', 'medium'));
      expect(find.text('Mask theek nahi bana, portion confirm karein'), findsNothing);
    });
  });

  group('"Add More Food" — additional items logged alongside the primary dish', () {
    Future<void> tapAddMoreFood(WidgetTester tester) async {
      await tester.tap(find.text('Add More Food'));
      await tester.pumpAndSettle();
    }

    testWidgets('opens a choice sheet with Scan Food (Photo) and Log Manually', (tester) async {
      await pumpTall(tester);
      await tester.pump();

      await tapAddMoreFood(tester);

      expect(find.text('Add more food'), findsOneWidget);
      expect(find.text('Scan Food (Photo)'), findsOneWidget);
      expect(find.text('Log Manually'), findsOneWidget);
      expect(find.text('Barcode Scan'), findsOneWidget);
      // The button is just "Add More Food" with its icon, no extra "+".
      expect(find.text('+ Add More Food'), findsNothing);
    });

    Finder sheetSearchField() =>
        find.descendant(of: find.byType(FoodSearchPanel), matching: find.byType(TextField));

    /// "+ Add More Food" -> "Log Manually" -> search [query] -> tap [title].
    Future<void> addManually(WidgetTester tester, String query, String title) async {
      await tapAddMoreFood(tester);
      await tester.tap(find.text('Log Manually'));
      await tester.pumpAndSettle();
      if (query.isNotEmpty) {
        await tester.enterText(sheetSearchField(), query);
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
      } else {
        // An empty box shows the category grid: open the photo dishes.
        await tester.tap(find.byKey(const Key('photo-dishes-card')));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.descendant(of: find.byType(FoodSearchPanel), matching: find.text(title)));
      await tester.pumpAndSettle();
    }

    testWidgets('"Log Manually" searches the food list and adds an editable item', (tester) async {
      await pumpTall(tester);
      await tester.pump();

      await tapAddMoreFood(tester);
      await tester.tap(find.text('Log Manually'));
      await tester.pumpAndSettle();
      expect(find.text('Add Food Manually'), findsOneWidget);
      expect(find.byType(FoodSearchPanel), findsOneWidget);
      await tester.tapAt(const Offset(10, 10)); // close the sheet
      await tester.pumpAndSettle();

      await addManually(tester, 'samosa', 'Samosa');

      expect(find.byType(FoodSearchPanel), findsNothing); // sheet closed
      expect(find.text('ADDITIONAL ITEMS'), findsOneWidget);
      expect(find.byType(AddedItemCard), findsOneWidget);
      expect(find.text('100 g · 290 kcal'), findsOneWidget); // 100 g @ 290/100 g
      // Primary biryani 323.4 + samosa 290.
      expect(find.text('Logging 2 items · 613 kcal total'), findsOneWidget);
    });

    testWidgets('editing a manual item\'s grams updates the total', (tester) async {
      await pumpTall(tester);
      await tester.pump();
      await addManually(tester, 'samosa', 'Samosa');

      await tester.tap(find.text('50 g'));
      await tester.pumpAndSettle();

      expect(find.text('50 g · 145 kcal'), findsOneWidget);
      expect(find.text('Logging 2 items · 468 kcal total'), findsOneWidget);
    });

    testWidgets('a katori/plate dish added manually starts on its last choice', (tester) async {
      tester.view.physicalSize = const Size(420, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final prefs = FakePortionPreferences({'aloo_mutter': PortionUnit.plate});
      await tester.pumpWidget(
        MaterialApp(
          home: ConfirmLogScreen(
            mealService: fakeMealService(),
            tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
            foodService: fakeFoodService(),
            portionPreferences: prefs,
          ),
        ),
      );
      await tester.pump();
      await addManually(tester, '', 'Aloo Mutter');

      // Aloo mutter defaults to 1 katori; the remembered plate wins (½ plate = 240 g).
      expect(find.text('½ plate ≈ 240g · 264 kcal'), findsOneWidget);

      await tester.tap(find.text('Confirm & Log'));
      await tester.pumpAndSettle();
      expect(prefs.saved.map((e) => '${e.key}:${e.value.name}'), contains('aloo_mutter:plate'));
    });

    testWidgets('a photo dish added manually asks its portion question', (tester) async {
      await pumpTall(tester);
      await tester.pump();
      await addManually(tester, '', 'Gulab Jamun');

      expect(find.text('Kitne pieces?'), findsOneWidget);
      expect(find.text('1 piece ≈ 45g · 144 kcal'), findsOneWidget);
    });

    testWidgets('the search filters the manual-add list', (tester) async {
      await pumpTall(tester);
      await tester.pump();

      await tapAddMoreFood(tester);
      await tester.tap(find.text('Log Manually'));
      await tester.pumpAndSettle();

      // An empty box shows the category grid, not foods.
      final inSheet = find.byType(FoodSearchPanel);
      expect(find.descendant(of: inSheet, matching: find.text('BROWSE BY CATEGORY')), findsOneWidget);
      expect(find.descendant(of: inSheet, matching: find.text('Gulab Jamun')), findsNothing);
      await tester.enterText(sheetSearchField(), 'samosa');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(find.descendant(of: inSheet, matching: find.text('Gulab Jamun')), findsNothing);
      expect(find.descendant(of: inSheet, matching: find.text('Samosa')), findsOneWidget);
    });

    testWidgets('removing an additional item clears it from the list and total', (tester) async {
      await pumpTall(tester);
      await tester.pump();
      await addManually(tester, 'samosa', 'Samosa');

      expect(find.text('ADDITIONAL ITEMS'), findsOneWidget);

      await tester.tap(find.byTooltip('Remove'));
      await tester.pump();

      expect(find.text('ADDITIONAL ITEMS'), findsNothing);
      expect(find.textContaining('Logging'), findsNothing);
    });

    testWidgets('multiple additional items can be added and each shows its own card', (
      tester,
    ) async {
      await pumpTall(tester);
      await tester.pump();

      await addManually(tester, 'samosa', 'Samosa');
      await addManually(tester, 'chai', 'Doodh Patti Chai');

      expect(find.byType(AddedItemCard), findsNWidgets(2));
      expect(find.text('Samosa'), findsOneWidget);
      expect(find.text('Doodh Patti Chai'), findsOneWidget);
      expect(find.textContaining('Logging 3 items'), findsOneWidget);
    });

    testWidgets('Confirm & Log persists the primary dish and every additional item', (
      tester,
    ) async {
      final postedBodies = <Map<String, dynamic>>[];
      final mealService = MealService(
        baseUrl: 'http://localhost:5000',
        client: MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          postedBodies.add(body);
          return http.Response(
            jsonEncode({
              'meal': {
                'id': '${postedBodies.length}',
                'dishName': body['dishName'],
                'confidence': body['confidence'],
                'portionSize': body['portionSize'],
                'foodRatio': body['foodRatio'],
                'plateDetected': body['plateDetected'],
                'estimatedGrams': body['estimatedGrams'],
                'calories': body['calories'],
                'protein': body['protein'],
                'carbs': body['carbs'],
                'fats': body['fats'],
                'mealType': body['mealType'],
                'imageUrl': null,
                'isManuallyAdjusted': body['isManuallyAdjusted'] ?? false,
                'loggedAt': '2026-08-20T12:00:00.000Z',
              },
            }),
            201,
          );
        }),
      );

      await pumpPushed(tester, mealService: mealService);
      await tester.pump();

      await addManually(tester, 'samosa', 'Samosa');

      await tester.tap(find.text('Confirm & Log'));
      await tester.pumpAndSettle();

      expect(find.text('Open'), findsOneWidget); // popped all the way back to root
      expect(postedBodies, hasLength(2));
      expect(postedBodies[0]['dishName'], 'Biryani');
      expect(postedBodies[0].containsKey('entryMethod'), isFalse); // photo (default)
      final samosa = postedBodies[1];
      expect(samosa['dishName'], 'Samosa');
      expect(samosa['entryMethod'], 'manual');
      expect(samosa['foodId'], '64b000000000000000000006');
      expect(samosa['estimatedGrams'], 100);
      expect(samosa['calories'], 290);
      expect(samosa['mealType'], postedBodies[0]['mealType']);
      expect(samosa.containsKey('portionSize'), isFalse);
    });

    testWidgets('a retry after one item failed saves only the rest (no duplicates)', (
      tester,
    ) async {
      final bodies = <Map<String, dynamic>>[];
      // Biryani (1) and samosa (2) save, chai (3) fails, then the retry works.
      await pumpPushed(tester, mealService: flakyMealService(bodies, failCalls: {3}));
      await tester.pump();
      await addManually(tester, 'samosa', 'Samosa');
      await addManually(tester, 'chai', 'Doodh Patti Chai');

      await tester.tap(find.text('Confirm & Log'));
      await tester.pumpAndSettle();

      expect(
        find.text('Server error 2 of 3 items saved — tap Confirm & Log to save the rest.'),
        findsOneWidget,
      );
      // Samosa is saved and leaves the list; only the chai is left.
      expect(find.byType(AddedItemCard), findsOneWidget);
      expect(find.text('Doodh Patti Chai'), findsOneWidget);
      expect(find.text('Samosa'), findsNothing);

      // The saved biryani's meal type is fixed now — tapping another chip
      // does nothing, so the rest of the meal keeps the same type.
      await tester.tap(find.text('Breakfast'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Confirm & Log'));
      await tester.pumpAndSettle();

      expect(find.text('Open'), findsOneWidget); // popped back to root
      expect(bodies.map((b) => b['dishName']), [
        'Biryani',
        'Samosa',
        'Tea with Milk', // plain foods are logged by their English name
        'Tea with Milk',
      ]);
      expect(bodies.last['mealType'], bodies.first['mealType']);
    });

    testWidgets('a retry after the main dish failed sends it again', (tester) async {
      final bodies = <Map<String, dynamic>>[];
      // Biryani (1) fails, so nothing is saved; the retry sends both.
      await pumpPushed(tester, mealService: flakyMealService(bodies, failCalls: {1}));
      await tester.pump();
      await addManually(tester, 'samosa', 'Samosa');

      await tester.tap(find.text('Confirm & Log'));
      await tester.pumpAndSettle();
      expect(find.text('Server error'), findsOneWidget); // nothing saved yet
      expect(find.byType(AddedItemCard), findsOneWidget);

      await tester.tap(find.text('Confirm & Log'));
      await tester.pumpAndSettle();

      expect(find.text('Open'), findsOneWidget);
      expect(bodies.map((b) => b['dishName']), ['Biryani', 'Biryani', 'Samosa']);
    });
  });

  group('Add More Food: Barcode Scan and the new Scan Food camera', () {
    Future<void> pumpWith(
      WidgetTester tester, {
      MealService? mealService,
      BarcodeService? barcodeService,
      Future<String?> Function(BuildContext)? scanBarcode,
      Future<Uint8List?> Function(BuildContext)? scanPhoto,
    }) async {
      tester.view.physicalSize = const Size(420, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: ConfirmLogScreen(
            mealService: mealService ?? fakeMealService(),
            tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
            foodService: fakeFoodService(),
            barcodeService: barcodeService,
            scanBarcode: scanBarcode,
            scanPhoto: scanPhoto,
          ),
        ),
      );
      await tester.pump();
    }

    Future<void> choose(WidgetTester tester, String option) async {
      await tester.tap(find.text('Add More Food'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option));
      await tester.pumpAndSettle();
    }

    BarcodeService offService(Map<String, dynamic> body) =>
        BarcodeService(client: MockClient((_) async => http.Response(jsonEncode(body), 200)));

    testWidgets('a scanned packet joins the meal as an editable item', (tester) async {
      await pumpWith(
        tester,
        scanBarcode: (_) async => '4006381333931',
        barcodeService: offService({
          'status': 1,
          'product': {
            'product_name': 'Test Biscuits',
            'nutriments': {'energy-kcal_100g': 480, 'proteins_100g': 7, 'carbohydrates_100g': 65, 'fat_100g': 20},
          },
        }),
      );

      await choose(tester, 'Barcode Scan');

      expect(find.text('ADDITIONAL ITEMS'), findsOneWidget);
      expect(find.byType(AddedItemCard), findsOneWidget);
      expect(find.text('Test Biscuits'), findsWidgets);
      expect(find.text('100 g · 480 kcal'), findsOneWidget);
    });

    testWidgets('a packet Open Food Facts doesn\'t know shows a message and adds nothing', (tester) async {
      await pumpWith(
        tester,
        scanBarcode: (_) async => '5000112637922',
        barcodeService: offService({'status': 0}),
      );

      await choose(tester, 'Barcode Scan');

      expect(find.text('Product not found. Add it with Log Manually instead.'), findsOneWidget);
      expect(find.byType(AddedItemCard), findsNothing);
    });

    testWidgets('closing the barcode scanner adds nothing', (tester) async {
      await pumpWith(tester, scanBarcode: (_) async => null);

      await choose(tester, 'Barcode Scan');

      expect(find.text('ADDITIONAL ITEMS'), findsNothing);
    });

    testWidgets('Scan Food opens the new live-camera screen and analyzes its photo', (tester) async {
      createScanCamera = FakeScanCamera.new;
      addTearDown(() => createScanCamera = PluginScanCamera.new);
      await pumpWith(tester, mealService: analyzeMealService());

      await choose(tester, 'Scan Food (Photo)');

      // The same Scan Food screen as the "+" button, set to hand the photo back.
      final scan = tester.widget<LogScreen>(find.byType(LogScreen));
      expect(scan.returnPhoto, isTrue);
      expect(find.byKey(const Key('scan-preview')), findsOneWidget);
      expect(find.byKey(const Key('scan-flash')), findsOneWidget);
      expect(find.byKey(const Key('scan-gallery')), findsOneWidget);

      await tester.tap(find.byKey(const Key('scan-shutter')));
      await tester.pumpAndSettle();

      expect(find.byType(LogScreen), findsNothing); // back on Confirm & Log
      expect(find.text('ADDITIONAL ITEMS'), findsOneWidget);
      expect(find.text('Aloo Mutter'), findsWidgets);
    });

    testWidgets('a photo handed back by Scan Food is analyzed and added', (tester) async {
      await pumpWith(tester, mealService: analyzeMealService(), scanPhoto: (_) async => _fakeImageBytes);

      await choose(tester, 'Scan Food (Photo)');

      expect(find.text('ADDITIONAL ITEMS'), findsOneWidget);
      expect(find.text('Aloo Mutter'), findsWidgets);
    });
  });
}
