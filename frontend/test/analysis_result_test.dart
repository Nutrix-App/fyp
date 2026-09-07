import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/models/analysis_result.dart';

void main() {
  test('dishReferenceData covers exactly the same 10 dishes as dishDisplayNames', () {
    expect(dishReferenceData.keys.toSet(), dishDisplayNames.keys.toSet());
    expect(dishReferenceData.length, 10);
  });

  group('fromJson', () {
    test('a normal response parses is_recognized/low_confidence', () {
      final r = AnalysisResult.fromJson({
        'dish': 'biryani',
        'is_recognized': true,
        'weight_grams': 300,
        'calories': 495.0,
        'carbs': 60.0,
        'protein': 27.0,
        'fats': 18.0,
        'method_used': 'plate_calibrated',
        'source': 'secondary_estimate',
        'confidence': 92.4,
        'portion_size': 'medium',
        'food_ratio': 0.22,
      });
      expect(r.isRecognized, isTrue);
      expect(r.lowConfidence, isFalse);
      expect(r.message, isNull);
    });

    test('low_confidence: true is carried through', () {
      final r = AnalysisResult.fromJson({
        'dish': 'biryani',
        'is_recognized': true,
        'weight_grams': 300,
        'calories': 495.0,
        'carbs': 60.0,
        'protein': 27.0,
        'fats': 18.0,
        'method_used': 'estimated',
        'source': 'secondary_estimate',
        'confidence': 55.0,
        'portion_size': 'medium',
        'food_ratio': 0.22,
        'low_confidence': true,
      });
      expect(r.lowConfidence, isTrue);
    });

    test('an "other" response parses as unrecognized with a message and zeroed numbers', () {
      final r = AnalysisResult.fromJson({
        'dish': 'other',
        'is_recognized': false,
        'message': 'Yeh khana humari supported 10 dishes mein se nahi hai.',
      });
      expect(r.isRecognized, isFalse);
      expect(r.dish, 'other');
      expect(r.message, contains('supported 10 dishes'));
      expect(r.weightGrams, 0);
      expect(r.calories, 0);
    });

    test('a legacy response with no is_recognized key defaults to recognized', () {
      final r = AnalysisResult.fromJson({
        'dish': 'biryani',
        'weight_grams': 300,
        'calories': 495.0,
        'carbs': 60.0,
        'protein': 27.0,
        'fats': 18.0,
        'method_used': 'estimated',
        'source': 'secondary_estimate',
        'confidence': 92.4,
        'portion_size': 'medium',
        'food_ratio': 0.22,
      });
      expect(r.isRecognized, isTrue);
    });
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

    test('correcting an unrecognized ("other") result falls back to the dish medium portion', () {
      const other = AnalysisResult(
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
        message: 'nope',
      );

      final result = recalculateForDish(current: other, newDish: 'gulab_jamun');

      // gulab_jamun medium portion 65g, per_100g 320 cal -> 208.
      expect(result.isRecognized, isTrue);
      expect(result.weightGrams, 65);
      expect(result.portionSize, 'medium');
      expect(result.calories, 208.0);
      expect(result.message, isNull);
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
