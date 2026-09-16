import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:nutrix/models/analysis_result.dart';
import 'package:nutrix/screens/confirm_log_screen.dart';
import 'package:nutrix/services/meal_service.dart';
import 'package:nutrix/theme/app_colors.dart';

import 'support/fake_meal_service.dart';
import 'support/fake_token_storage.dart';

// Minimal valid 1x1 PNG so Image.memory can actually decode it in tests.
final Uint8List _fakeImageBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
);

void main() {
  Widget wrap({MealService? mealService, FakeTokenStorage? tokenStorage}) => MaterialApp(
    home: ConfirmLogScreen(
      mealService: mealService ?? fakeMealService(),
      tokenStorage: tokenStorage ?? (FakeTokenStorage()..savedToken = 'test-token'),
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

    expect(find.text('Chicken Biryani'), findsOneWidget);
    expect(find.text('92% Match'), findsOneWidget);
    expect(find.text('Breakfast'), findsOneWidget);
    expect(find.text('Lunch'), findsOneWidget);
    expect(find.text('Dinner'), findsOneWidget);
    expect(find.text('Snack'), findsOneWidget);
    expect(find.text('Estimated Weight'), findsOneWidget);
    expect(find.text('300'), findsOneWidget); // grams field
    expect(find.text('Medium'), findsOneWidget); // plate-size chip pre-selected
    expect(find.text('495 kcal'), findsOneWidget);
    expect(find.text('27g'), findsOneWidget); // protein
    expect(find.text('60g'), findsOneWidget); // carbs
    expect(find.text('18g'), findsOneWidget); // fats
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
    await tester.tap(find.text('Chicken Biryani').last); // the sheet's ListTile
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
      message: 'Yeh khana humari supported 10 dishes mein se nahi hai.',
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
    expect(find.textContaining('supported 10 dishes'), findsOneWidget);
    // No result / logging affordances until a dish is picked.
    expect(find.text('Confirm & Log'), findsNothing);
    expect(find.text('MEAL TYPE'), findsNothing);
    expect(find.text('Estimated Weight'), findsNothing);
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
      message: 'Yeh khana humari supported 10 dishes mein se nahi hai.',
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

    // aloo_gobi: medium portion 175g, per_100g 125 cal -> 218.75 -> 219.
    expect(find.text('Aloo Gobi'), findsOneWidget);
    expect(find.text('Manually selected'), findsOneWidget);
    expect(find.text('175'), findsOneWidget); // grams field
    expect(find.text('219 kcal'), findsOneWidget);
    expect(find.text('Confirm & Log'), findsOneWidget);
    expect(find.text("We couldn't recognize this dish"), findsNothing);
  });

  // Defensive: in the real flow a `low_confidence: true` result never
  // reaches Confirm & Log (the Analyzing screen intercepts it into the
  // uncertain-result card). If one is handed in anyway, the screen must
  // still render sanely and surface the nudge banner.
  testWidgets('renders the nudge banner if handed a low_confidence result directly', (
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
    expect(find.text('495 kcal'), findsOneWidget); // unchanged, derived from grams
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

      expect(find.text('Chicken Biryani'), findsOneWidget);
      expect(find.text('60% Match'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.edit_rounded).first);
      await tester.pumpAndSettle();

      expect(find.text('Not right? Change dish'), findsOneWidget);
      await tester.tap(find.text('Chicken Wings'));
      await tester.pumpAndSettle();

      // Weight stays 300g; chicken_wings per_100g (290/0/26.86/19.46) x3.
      expect(find.text('Chicken Wings'), findsOneWidget);
      expect(find.text('Manually selected'), findsOneWidget);
      expect(find.text('60% Match'), findsNothing);
      expect(find.text('300'), findsOneWidget); // grams field, weight unchanged
      expect(find.text('870 kcal'), findsOneWidget);
      expect(find.text('81g'), findsOneWidget); // protein, 80.6 rounds to 81
      expect(find.text('0g'), findsOneWidget); // carbs
      expect(find.text('58g'), findsOneWidget); // fats, 58.4 rounds to 58
    });

    testWidgets('the dish picker search filters the list', (tester) async {
      await pumpLowConfidence(tester);

      await tester.tap(find.byIcon(Icons.edit_rounded).first);
      await tester.pumpAndSettle();

      expect(find.text('Aloo Gobi'), findsOneWidget);
      expect(find.text('Gulab Jamun'), findsOneWidget);

      await tester.enterText(find.byType(TextField).last, 'gulab'); // the sheet's search field, not the grams field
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

      await tester.tap(find.text('Chicken Biryani').last); // the sheet's ListTile
      await tester.pumpAndSettle();

      expect(find.text('60% Match'), findsOneWidget);
      expect(find.text('Manually selected'), findsNothing);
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
    expect(body['dishName'], 'Chicken Biryani');
    expect(body['portionSize'], 'medium');
    expect(body['mealType'], 'dinner');
    expect(body['confidence'], 92.4);
    expect(body['foodRatio'], 0.22);
    expect(body['plateDetected'], isTrue);
    expect(body['isManuallyAdjusted'], isFalse);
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
    expect(find.text('Chicken Biryani'), findsOneWidget);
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

  group('Estimated Weight — smart-editable plate size (biryani: small 150 / medium 300 / large 450)', () {
    Color chipColor(WidgetTester tester, String label) {
      final container = tester.widget<Container>(
        find.ancestor(of: find.text(label), matching: find.byType(Container)).first,
      );
      return (container.decoration as BoxDecoration).color!;
    }

    AnalysisResult biryaniAt({required double weightGrams, required String portionSize}) =>
        AnalysisResult(
          dish: 'biryani',
          weightGrams: weightGrams,
          calories: (165 * weightGrams / 100 * 10).round() / 10,
          carbs: (20 * weightGrams / 100 * 10).round() / 10,
          protein: (9 * weightGrams / 100 * 10).round() / 10,
          fats: (6 * weightGrams / 100 * 10).round() / 10,
          methodUsed: 'plate_calibrated',
          source: 'secondary_estimate',
          confidence: 92.4,
          portionSize: portionSize,
          foodRatio: 0.22,
        );

    Future<void> pumpWithResult(WidgetTester tester, AnalysisResult result) async {
      tester.view.physicalSize = const Size(420, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: ConfirmLogScreen(
            initialResult: result,
            mealService: fakeMealService(),
            tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
          ),
        ),
      );
      await tester.pump();
    }

    group('the backend\'s portion_size auto-selects the matching chip', () {
      const cases = {'small': 150.0, 'medium': 300.0, 'large': 450.0};

      for (final entry in cases.entries) {
        testWidgets('portion_size "${entry.key}" -> "${entry.key[0].toUpperCase()}${entry.key.substring(1)}" chip selected', (
          tester,
        ) async {
          await pumpWithResult(
            tester,
            biryaniAt(weightGrams: entry.value, portionSize: entry.key),
          );

          final label = '${entry.key[0].toUpperCase()}${entry.key.substring(1)}';
          expect(chipColor(tester, label), AppColors.primary);
          for (final other in ['Small', 'Medium', 'Large'].where((l) => l != label)) {
            expect(chipColor(tester, other), AppColors.surface);
          }
        });
      }
    });

    testWidgets('tapping a plate-size chip snaps grams to that tier and recalculates', (
      tester,
    ) async {
      await pumpWithResult(tester, biryaniAt(weightGrams: 300, portionSize: 'medium'));

      await tester.tap(find.text('Large'));
      await tester.pump();

      expect(chipColor(tester, 'Large'), AppColors.primary);
      expect(find.text('450'), findsOneWidget); // grams field snapped to Large's 450g
      expect(find.text('743 kcal'), findsOneWidget); // 165 * 450 / 100 = 742.5 -> 743
    });

    testWidgets('manually editing the grams field recalculates calories/macros', (tester) async {
      await pumpWithResult(tester, biryaniAt(weightGrams: 300, portionSize: 'medium'));

      await tester.enterText(find.byType(TextField), '320');
      await tester.pump();

      expect(find.text('528 kcal'), findsOneWidget); // 165 * 320 / 100 = 528
      expect(find.text('64g'), findsOneWidget); // carbs: 20 * 3.2 = 64
      expect(find.text('29g'), findsOneWidget); // protein: 9 * 3.2 = 28.8 -> 29
      expect(find.text('19g'), findsOneWidget); // fats: 6 * 3.2 = 19.2 -> 19
    });

    testWidgets('the +/- stepper buttons adjust grams by 10g and recalculate', (tester) async {
      await pumpWithResult(tester, biryaniAt(weightGrams: 300, portionSize: 'medium'));

      await tester.tap(find.byTooltip('Increase'));
      await tester.pump();
      await tester.tap(find.byTooltip('Increase'));
      await tester.pump();

      expect(find.text('320'), findsOneWidget); // 300 + 10 + 10
      expect(find.text('528 kcal'), findsOneWidget);

      await tester.tap(find.byTooltip('Decrease'));
      await tester.pump();
      await tester.tap(find.byTooltip('Decrease'));
      await tester.pump();
      await tester.tap(find.byTooltip('Decrease'));
      await tester.pump();
      await tester.tap(find.byTooltip('Decrease'));
      await tester.pump();

      expect(find.text('280'), findsOneWidget); // 320 - 40
      expect(find.text('462 kcal'), findsOneWidget); // 165 * 2.8 = 462
    });

    testWidgets('editing grams into a different tier\'s range auto-switches the chip + shows a hint', (
      tester,
    ) async {
      await pumpWithResult(tester, biryaniAt(weightGrams: 300, portionSize: 'medium'));
      expect(chipColor(tester, 'Medium'), AppColors.primary);

      // medium/large midpoint is (300+450)/2 = 375 — 400 lands in the Large band.
      await tester.enterText(find.byType(TextField), '400');
      await tester.pump();

      expect(chipColor(tester, 'Large'), AppColors.primary);
      expect(chipColor(tester, 'Medium'), AppColors.surface);
      expect(find.text('This looks like a Large portion'), findsOneWidget);
      expect(find.text('400'), findsOneWidget); // grams honoured
      expect(find.text('660 kcal'), findsOneWidget); // 165 * 4 = 660
    });

    testWidgets('editing grams into the Small range auto-switches to Small', (tester) async {
      await pumpWithResult(tester, biryaniAt(weightGrams: 300, portionSize: 'medium'));

      // small/medium midpoint is (150+300)/2 = 225 — 200 lands in the Small band.
      await tester.enterText(find.byType(TextField), '200');
      await tester.pump();

      expect(chipColor(tester, 'Small'), AppColors.primary);
      expect(find.text('This looks like a Small portion'), findsOneWidget);
    });

    testWidgets('grams past the Large ceiling shows "exceeds" and clamps the chip but keeps the grams', (
      tester,
    ) async {
      await pumpWithResult(tester, biryaniAt(weightGrams: 300, portionSize: 'medium'));

      // exceeds-boundary = large + (large - medium)/2 midpoint-extrapolated = (450 + 600) / 2 = 525.
      await tester.enterText(find.byType(TextField), '600');
      await tester.pump();

      expect(find.text('This exceeds our Large portion size'), findsOneWidget);
      expect(chipColor(tester, 'Large'), AppColors.primary); // clamped to Large
      expect(find.text('600'), findsOneWidget); // grams NOT clamped — honoured as typed
      expect(find.text('990 kcal'), findsOneWidget); // 165 * 6 = 990
    });

    testWidgets('a value that still fits the current tier does not switch or hint', (tester) async {
      await pumpWithResult(tester, biryaniAt(weightGrams: 300, portionSize: 'medium'));

      await tester.enterText(find.byType(TextField), '310'); // still within [225, 375)
      await tester.pump();

      expect(chipColor(tester, 'Medium'), AppColors.primary);
      expect(find.textContaining('This looks like'), findsNothing);
      expect(find.textContaining('This exceeds'), findsNothing);
    });

    testWidgets('editing grams marks the meal as manually adjusted when logged', (tester) async {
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
                'portionSize': 'large',
                'estimatedGrams': 400,
                'calories': 660,
                'mealType': 'dinner',
                'isManuallyAdjusted': true,
                'loggedAt': '2026-08-20T12:00:00.000Z',
              },
            }),
            201,
          );
        }),
      );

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
                        initialResult: biryaniAt(weightGrams: 300, portionSize: 'medium'),
                        mealService: mealService,
                        tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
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

      await tester.enterText(find.byType(TextField), '400');
      await tester.pump();

      await tester.tap(find.text('Confirm & Log'));
      await tester.pumpAndSettle();

      final body = jsonDecode(captured!.body) as Map<String, dynamic>;
      expect(body['estimatedGrams'], 400);
      expect(body['portionSize'], 'large');
      expect(body['isManuallyAdjusted'], isTrue);
    });
  });

  group('"+ Add More Food" — additional items logged alongside the primary dish', () {
    Future<void> tapAddMoreFood(WidgetTester tester) async {
      await tester.tap(find.text('+ Add More Food'));
      await tester.pumpAndSettle();
    }

    testWidgets('opens a choice sheet with Scan Food (Photo) and Log Manually', (tester) async {
      await pumpTall(tester);
      await tester.pump();

      await tapAddMoreFood(tester);

      expect(find.text('Add more food'), findsOneWidget);
      expect(find.text('Scan Food (Photo)'), findsOneWidget);
      expect(find.text('Log Manually'), findsOneWidget);
    });

    testWidgets('"Log Manually" adds a searched dish as an additional item', (tester) async {
      await pumpTall(tester);
      await tester.pump();

      await tapAddMoreFood(tester);
      await tester.tap(find.text('Log Manually'));
      await tester.pumpAndSettle();

      expect(find.text('Add Food Manually'), findsOneWidget);

      await tester.enterText(find.byType(TextField).last, 'Samosa');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Samosa'));
      await tester.pumpAndSettle();

      expect(find.text('ADDITIONAL ITEMS'), findsOneWidget);
      expect(find.text('Samosa'), findsOneWidget);
      expect(find.text('50g · 145 kcal'), findsOneWidget); // Samosa medium: 50g @ 290/100g
      expect(find.textContaining('Logging 2 items'), findsOneWidget);
    });

    testWidgets('the search filters the manual-add list', (tester) async {
      await pumpTall(tester);
      await tester.pump();

      await tapAddMoreFood(tester);
      await tester.tap(find.text('Log Manually'));
      await tester.pumpAndSettle();

      // "Chicken Karahi" is first in the (unfiltered) list — near the top,
      // so it's actually rendered without needing to scroll the sheet.
      expect(find.text('Chicken Karahi'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'Samosa');
      await tester.pumpAndSettle();

      expect(find.text('Chicken Karahi'), findsNothing);
      expect(find.widgetWithText(ListTile, 'Samosa'), findsOneWidget);
    });

    testWidgets('removing an additional item clears it from the list and total', (tester) async {
      await pumpTall(tester);
      await tester.pump();

      await tapAddMoreFood(tester);
      await tester.tap(find.text('Log Manually'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Samosa');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Samosa'));
      await tester.pumpAndSettle();

      expect(find.text('ADDITIONAL ITEMS'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close_rounded).last);
      await tester.pump();

      expect(find.text('ADDITIONAL ITEMS'), findsNothing);
      expect(find.textContaining('Logging'), findsNothing);
    });

    testWidgets('multiple additional items can be added and each shows its own row', (tester) async {
      await pumpTall(tester);
      await tester.pump();

      for (final name in ['Samosa', 'Chai']) {
        await tapAddMoreFood(tester);
        await tester.tap(find.text('Log Manually'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).last, name);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ListTile, name));
        await tester.pumpAndSettle();
      }

      expect(find.text('Samosa'), findsOneWidget);
      expect(find.text('Chai'), findsOneWidget);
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

      await tapAddMoreFood(tester);
      await tester.tap(find.text('Log Manually'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Samosa');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Samosa'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Confirm & Log'));
      await tester.pumpAndSettle();

      expect(find.text('Open'), findsOneWidget); // popped all the way back to root
      expect(postedBodies, hasLength(2));
      expect(postedBodies[0]['dishName'], 'Chicken Biryani');
      expect(postedBodies[1]['dishName'], 'Samosa');
      expect(postedBodies[1]['estimatedGrams'], 50);
      expect(postedBodies[1]['isManuallyAdjusted'], isTrue);
    });
  });
}
