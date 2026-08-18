/// Shape matches ml_service's POST /analyze response:
/// {dish, weight_grams, calories, carbs, protein, fats, method_used,
/// source, confidence}. `dish` is the reference_data.py key (e.g.
/// "biryani"), not a display name. `confidence` is 0-100.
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
}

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
);
