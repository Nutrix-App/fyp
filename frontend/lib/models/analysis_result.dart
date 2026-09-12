/// Shape matches ml_service's POST /analyze response.
///
/// Normal (recognized dish) response:
/// {dish, is_recognized: true, weight_grams, calories, carbs, protein,
/// fats, method_used, source, confidence, portion_size, food_ratio,
/// plate_detected, low_confidence?}. `dish` is the reference_data.py key
/// (e.g. "biryani"), not a display name. `confidence` is 0-100.
/// `low_confidence` is present+true only when the classifier picked a
/// specific dish but below ml_service's LOW_CONFIDENCE_THRESHOLD.
///
/// "Other" (unrecognized — food, but not one of the 10 supported dishes)
/// response: {dish: "other", is_recognized: false, message}. NO
/// weight/calorie/macro fields — nothing to base them on. [fromJson]
/// zero-fills the numeric fields in that case.
class AnalysisResult {
  const AnalysisResult({
    required this.dish,
    required this.weightGrams,
    required this.calories,
    required this.carbs,
    required this.protein,
    required this.fats,
    required this.methodUsed,
    required this.source,
    required this.confidence,
    required this.portionSize,
    required this.foodRatio,
    this.isRecognized = true,
    this.lowConfidence = false,
    this.message,
  });

  final String dish;
  final double weightGrams;
  final double calories;
  final double carbs;
  final double protein;
  final double fats;
  final String methodUsed; // "plate_calibrated" | "estimated"
  final String source; // "USDA_FoodData_Central" | "secondary_estimate"
  final double confidence; // 0-100
  final String portionSize; // "small" | "medium" | "large"
  final double foodRatio; // 0-1, raw food/plate (or food/image) pixel ratio

  /// false when ml_service classified the photo as "other" — food, but
  /// not one of the 10 supported dishes. Weight/calories/macros are all
  /// zero in that case; the UI shows [message] and the manual dish picker
  /// instead of a result.
  final bool isRecognized;

  /// true when a specific dish was predicted but below ml_service's
  /// confidence threshold (65%) — show a "might be wrong, tap Edit"
  /// warning but keep the result.
  final bool lowConfidence;

  /// Only set for `is_recognized: false` responses — the explanatory
  /// text from ml_service.
  final String? message;

  /// [methodUsed] already encodes this 1:1 ("plate_calibrated" iff a
  /// plate was found) — a getter avoids storing the same fact twice.
  bool get plateDetected => methodUsed == 'plate_calibrated';

  /// Parses ml_service's real `POST /analyze` JSON response (snake_case
  /// keys) — see this file's top docstring for the exact shape.
  factory AnalysisResult.fromJson(Map<String, dynamic> json) {
    return AnalysisResult(
      dish: json['dish'] as String? ?? '',
      weightGrams: (json['weight_grams'] as num?)?.toDouble() ?? 0,
      calories: (json['calories'] as num?)?.toDouble() ?? 0,
      carbs: (json['carbs'] as num?)?.toDouble() ?? 0,
      protein: (json['protein'] as num?)?.toDouble() ?? 0,
      fats: (json['fats'] as num?)?.toDouble() ?? 0,
      methodUsed: json['method_used'] as String? ?? 'estimated',
      source: json['source'] as String? ?? 'secondary_estimate',
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0,
      portionSize: json['portion_size'] as String? ?? 'medium',
      foodRatio: (json['food_ratio'] as num?)?.toDouble() ?? 0,
      // Absent key -> recognized (normal response omits it historically;
      // ml_service now always sends `true`, but stay lenient).
      isRecognized: json['is_recognized'] as bool? ?? true,
      lowConfidence: json['low_confidence'] as bool? ?? false,
      message: json['message'] as String?,
    );
  }
}

/// Below this confidence (0-100), the classifier's best guess isn't
/// trustworthy enough to show as a result. The model has no "not food"
/// class — predict_dish() always forces a pick among its 10 known
/// dishes, even for a photo of something else entirely — so a low score
/// is the only signal available that the photo probably isn't one of
/// them. Not tuned against real photos yet (same pending-tuning caveat
/// as reference_data.py's get_portion_grams() thresholds and
/// plate_detection.py's filters) — a reasonable starting value.
const minConfidenceForResult = 40.0;

/// Below this confidence (0-100), Confirm & Log shows an inline warning
/// under the dish name pointing the user at the manual "Edit" dish
/// picker — the prediction still clears [minConfidenceForResult] (so it
/// wasn't rejected outright), but is uncertain enough to flag.
const lowConfidenceThreshold = 75.0;

/// dish key -> human-readable name, matching CLAUDE.md's 10 target classes.
const Map<String, String> dishDisplayNames = {
  'biryani': 'Chicken Biryani',
  'aloo_gobi': 'Aloo Gobi',
  'aloo_mutter': 'Aloo Mutter',
  'bhindi': 'Bhindi',
  'gulab_jamun': 'Gulab Jamun',
  'gajar_ka_halwa': 'Gajar Ka Halwa',
  'bhutta': 'Bhutta (Boiled Corn)',
  'mutton_chops': 'Mutton Chops',
  'chicken_wings': 'Chicken Wings',
  'chicken_roast': 'Chicken Roast',
};

/// Demo-only dummy result for the one dish this screen ships with
/// (Chicken Biryani, medium/katori-sized portion) — computed the same way
/// the backend does (per_100g x factor), using reference_data.py's real
/// biryani values, so the numbers are realistic even though they're not a
/// live API call. Used when this screen is opened without a real
/// AnalysisResult (e.g. direct preview).
const dummyAnalysisResult = AnalysisResult(
  dish: 'biryani',
  weightGrams: 300,
  calories: 495,
  carbs: 60,
  protein: 27,
  fats: 18,
  methodUsed: 'plate_calibrated',
  source: 'secondary_estimate',
  confidence: 92.4,
  portionSize: 'medium', // matches biryani's 300g "medium" tier
  foodRatio: 0.22, // synthetic — within the medium tier's 0.15-0.30 band
);

class DishNutritionPer100g {
  const DishNutritionPer100g({
    required this.calories,
    required this.carbs,
    required this.protein,
    required this.fats,
    required this.source,
    required this.smallPortionG,
    required this.mediumPortionG,
    required this.largePortionG,
  });

  final double calories;
  final double carbs;
  final double protein;
  final double fats;
  final String source; // 'USDA_FoodData_Central' | 'secondary_estimate'

  /// reference_data.py's `portions_g` for this dish — small/medium/large,
  /// the Swedish Food Agency 50%/100%/150% tiers (`medium` is the
  /// authoritative standard serving, `small`/`large` are `round(medium *
  /// 0.5)`/`round(medium * 1.5)`; see reference_data.py's `_tiers()`).
  /// `mediumPortionG` doubles as the fallback weight when the user
  /// manually picks a dish for an *unrecognized* ("other") photo — there's
  /// no weight estimate at all in that case.
  final double smallPortionG;
  final double mediumPortionG;
  final double largePortionG;
}

/// Mirrors ml_service/config/reference_data.py's REFERENCE_DATA per_100g +
/// source + small/medium/large portion values exactly (same Swedish Food
/// Agency tiers, same numbers — see CLAUDE.md's "Weight/Calorie
/// Estimation" section for the derivation). Used to locally recalculate
/// calories/macros when the user manually corrects the predicted dish, or
/// edits the estimated weight / plate size, on Confirm & Log — there's no
/// backend call for either yet.
const Map<String, DishNutritionPer100g> dishReferenceData = {
  'biryani': DishNutritionPer100g(
    calories: 165,
    carbs: 20,
    protein: 9,
    fats: 6,
    source: 'secondary_estimate',
    smallPortionG: 150,
    mediumPortionG: 300,
    largePortionG: 450,
  ),
  'aloo_gobi': DishNutritionPer100g(
    calories: 125,
    carbs: 15,
    protein: 3,
    fats: 6,
    source: 'secondary_estimate',
    smallPortionG: 88,
    mediumPortionG: 175,
    largePortionG: 262,
  ),
  'aloo_mutter': DishNutritionPer100g(
    calories: 110,
    carbs: 13,
    protein: 4,
    fats: 5,
    source: 'secondary_estimate',
    smallPortionG: 88,
    mediumPortionG: 175,
    largePortionG: 262,
  ),
  'bhindi': DishNutritionPer100g(
    calories: 130,
    carbs: 10,
    protein: 3,
    fats: 8,
    source: 'secondary_estimate',
    smallPortionG: 75,
    mediumPortionG: 150,
    largePortionG: 225,
  ),
  'gulab_jamun': DishNutritionPer100g(
    calories: 320,
    carbs: 45,
    protein: 4,
    fats: 14,
    source: 'secondary_estimate',
    smallPortionG: 32,
    mediumPortionG: 65,
    largePortionG: 98,
  ),
  'gajar_ka_halwa': DishNutritionPer100g(
    calories: 270,
    carbs: 28,
    protein: 4,
    fats: 16,
    source: 'secondary_estimate',
    smallPortionG: 50,
    mediumPortionG: 100,
    largePortionG: 150,
  ),
  'bhutta': DishNutritionPer100g(
    calories: 100,
    carbs: 21,
    protein: 3,
    fats: 1,
    source: 'secondary_estimate',
    smallPortionG: 75,
    mediumPortionG: 150,
    largePortionG: 225,
  ),
  'mutton_chops': DishNutritionPer100g(
    calories: 280,
    carbs: 3,
    protein: 25,
    fats: 19,
    source: 'secondary_estimate',
    smallPortionG: 75,
    mediumPortionG: 150,
    largePortionG: 225,
  ),
  'chicken_wings': DishNutritionPer100g(
    calories: 290,
    carbs: 0,
    protein: 26.86,
    fats: 19.46,
    source: 'USDA_FoodData_Central',
    smallPortionG: 90,
    mediumPortionG: 180,
    largePortionG: 270,
  ),
  'chicken_roast': DishNutritionPer100g(
    calories: 237,
    carbs: 0,
    protein: 27.07,
    fats: 13.49,
    source: 'USDA_FoodData_Central',
    smallPortionG: 100,
    mediumPortionG: 200,
    largePortionG: 300,
  ),
};

/// Recalculates calories/macros for [newDish], keeping [current]'s
/// weightGrams constant — mirrors reference_data.py's calculate_nutrition()
/// (per_100g x weight/100, rounded to 1 decimal). methodUsed, confidence,
/// portionSize, and foodRatio are left as-is: they describe the photo's
/// weight estimate, not the dish identity, so a manual dish correction
/// doesn't change them. `source` DOES change, since it's a per-dish
/// reference-data property.
AnalysisResult recalculateForDish({required AnalysisResult current, required String newDish}) {
  final per100g = dishReferenceData[newDish];
  if (per100g == null) return current;

  // An unrecognized ("other") result has no weight estimate (weightGrams
  // == 0) — fall back to the picked dish's typical medium serving so the
  // calories/macros are meaningful rather than all zero.
  final baseWeight = current.isRecognized && current.weightGrams > 0
      ? current.weightGrams
      : per100g.mediumPortionG;

  final factor = baseWeight / 100.0;
  double round1(double value) => (value * 10).round() / 10;

  return AnalysisResult(
    dish: newDish,
    weightGrams: baseWeight,
    calories: round1(per100g.calories * factor),
    carbs: round1(per100g.carbs * factor),
    protein: round1(per100g.protein * factor),
    fats: round1(per100g.fats * factor),
    methodUsed: current.isRecognized ? current.methodUsed : 'estimated',
    source: per100g.source,
    confidence: current.confidence,
    portionSize: current.isRecognized ? current.portionSize : 'medium',
    foodRatio: current.foodRatio,
    // A manual pick always yields a usable, recognized result.
    isRecognized: true,
    lowConfidence: false,
  );
}

/// Recalculates calories/macros for [current]'s dish at a new
/// [newWeightGrams] (paired with [newPortionSize]) — same per_100g x
/// weight/100 math as reference_data.py's `calculate_nutrition()`. Used
/// when the user edits the Estimated Weight / Plate Size on Confirm & Log
/// — the dish identity, confidence, methodUsed, and foodRatio are all
/// properties of the original photo/prediction and don't change just
/// because the portion was corrected; only weight-derived numbers do.
AnalysisResult recalculateForWeight({
  required AnalysisResult current,
  required double newWeightGrams,
  required String newPortionSize,
}) {
  final per100g = dishReferenceData[current.dish];
  if (per100g == null) return current;

  final factor = newWeightGrams / 100.0;
  double round1(double value) => (value * 10).round() / 10;

  return AnalysisResult(
    dish: current.dish,
    weightGrams: newWeightGrams,
    calories: round1(per100g.calories * factor),
    carbs: round1(per100g.carbs * factor),
    protein: round1(per100g.protein * factor),
    fats: round1(per100g.fats * factor),
    methodUsed: current.methodUsed,
    source: per100g.source,
    confidence: current.confidence,
    portionSize: newPortionSize,
    foodRatio: current.foodRatio,
    isRecognized: current.isRecognized,
    lowConfidence: current.lowConfidence,
    message: current.message,
  );
}
