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

enum PortionSize { spoon, katori, plate }

extension PortionSizeLabel on PortionSize {
  String get label => switch (this) {
    PortionSize.spoon => '1 Spoon',
    PortionSize.katori => '1 Katori',
    PortionSize.plate => '1 Plate',
  };

  String get shortLabel => switch (this) {
    PortionSize.spoon => 'Small',
    PortionSize.katori => 'Medium',
    PortionSize.plate => 'Large',
  };
}

/// Demo-only portion presets for the one dummy dish this screen ships with
/// (Chicken Biryani) — computed the same way the backend does
/// (per_100g x factor), using reference_data.py's real biryani values, so
/// the numbers are realistic even though they're not a live API call.
const Map<PortionSize, AnalysisResult> biryaniPortionPresets = {
  PortionSize.spoon: AnalysisResult(
    dish: 'biryani',
    weightGrams: 200,
    calories: 330,
    carbs: 40,
    protein: 18,
    fats: 12,
    methodUsed: 'plate_calibrated',
    source: 'secondary_estimate',
    confidence: 92.4,
  ),
  PortionSize.katori: AnalysisResult(
    dish: 'biryani',
    weightGrams: 300,
    calories: 495,
    carbs: 60,
    protein: 27,
    fats: 18,
    methodUsed: 'plate_calibrated',
    source: 'secondary_estimate',
    confidence: 92.4,
  ),
  PortionSize.plate: AnalysisResult(
    dish: 'biryani',
    weightGrams: 450,
    calories: 742.5,
    carbs: 90,
    protein: 40.5,
    fats: 27,
    methodUsed: 'plate_calibrated',
    source: 'secondary_estimate',
    confidence: 92.4,
  ),
};
