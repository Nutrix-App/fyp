import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/models/analysis_result.dart';

void main() {
  test('dishReferenceData covers exactly the same 10 dishes as dishDisplayNames', () {
    expect(dishReferenceData.keys.toSet(), dishDisplayNames.keys.toSet());
    expect(dishReferenceData.length, 10);
  });

  group('recalculateForDish', () {
    const original = AnalysisResult(
      dish: 'biryani',
      weightGrams: 300,
      calories: 495,
      carbs: 60,
      protein: 27,
      fats: 18,
      methodUsed: 'plate_calibrated',
      source: 'secondary_estimate',
      confidence: 92.4,
      portionSize: 'medium',
      foodRatio: 0.22,
    );

    test('keeps weightGrams, methodUsed, confidence, portionSize, and foodRatio unchanged', () {
      final result = recalculateForDish(current: original, newDish: 'aloo_gobi');

      expect(result.weightGrams, original.weightGrams);
      expect(result.methodUsed, original.methodUsed);
      expect(result.confidence, original.confidence);
      expect(result.portionSize, original.portionSize);
      expect(result.foodRatio, original.foodRatio);
    });

    test('recomputes calories/macros from the new dish\'s per_100g x weight/100', () {
      // aloo_gobi per_100g: 125 cal, 15 carbs, 3 protein, 6 fats. 300g -> x3.
      final result = recalculateForDish(current: original, newDish: 'aloo_gobi');

      expect(result.dish, 'aloo_gobi');
      expect(result.calories, 375.0);
      expect(result.carbs, 45.0);
      expect(result.protein, 9.0);
      expect(result.fats, 18.0);
    });

    test('updates source to the new dish\'s reference-data source (USDA vs secondary)', () {
      // chicken_wings is USDA-sourced, unlike biryani's secondary_estimate.
      final result = recalculateForDish(current: original, newDish: 'chicken_wings');

      expect(result.source, 'USDA_FoodData_Central');
      expect(result.calories, 870.0); // 290 * 3
      expect(result.carbs, 0.0);
      expect(result.protein, 80.6); // 26.86 * 3, rounded to 1 decimal
      expect(result.fats, 58.4); // 19.46 * 3, rounded to 1 decimal
    });

    test('an unrecognized dish key returns the original result unchanged', () {
      final result = recalculateForDish(current: original, newDish: 'not_a_real_dish');
      expect(result, same(original));
    });
  });

  group('plateDetected', () {
    test('is true when methodUsed is plate_calibrated', () {
      const result = AnalysisResult(
        dish: 'biryani',
        weightGrams: 300,
        calories: 495,
        carbs: 60,
        protein: 27,
        fats: 18,
        methodUsed: 'plate_calibrated',
        source: 'secondary_estimate',
        confidence: 92.4,
        portionSize: 'medium',
        foodRatio: 0.22,
      );
      expect(result.plateDetected, isTrue);
    });

    test('is false when methodUsed is estimated', () {
      const result = AnalysisResult(
        dish: 'biryani',
        weightGrams: 300,
        calories: 495,
        carbs: 60,
        protein: 27,
        fats: 18,
        methodUsed: 'estimated',
        source: 'secondary_estimate',
        confidence: 92.4,
        portionSize: 'medium',
        foodRatio: 0.22,
      );
      expect(result.plateDetected, isFalse);
    });
  });
}
