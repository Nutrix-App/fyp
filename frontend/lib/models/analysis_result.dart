/// Shape matches ml_service's POST /analyze response.
///
/// Normal (recognized dish) response:
/// {dish, is_recognized: true, weight_grams, calories, carbs, protein,
/// fats, method_used, source, confidence, portion_size, food_ratio,
/// plate_detected, portion_type, portion_suggestion, portion_units,
/// low_confidence?, alternative_dish?, mask_uncertain?}. `dish` is the
/// reference_data.py key (e.g. "biryani"), not a display name.
/// `confidence` is 0-100. `portion_size` is the photo's tier (small /
/// medium / large); `portion_suggestion` is the answer the app pre-selects
/// for the dish's portion question, e.g. {"pieces": 2}, {"chamach": 1} or
/// {"container": "katori", "amount": 1}; `portion_units` are the dish's
/// gram units ({"piece": 45} or {"katori": 240, "plate": 480}).
///
/// `low_confidence` + `alternative_dish` are sent when the runner-up is a
/// known look-alike of the predicted dish. `mask_uncertain` is sent when
/// the food mask missed the food but the classifier was sure (Rule A).
///
/// "Other" (unrecognized — food, but not one of the 46 supported dishes)
/// response: {dish: "other", is_recognized: false, message, suggestions?}.
/// NO weight/calorie/macro fields — nothing to base them on. [fromJson]
/// zero-fills the numeric fields in that case. `suggestions` (up to 3
/// dish keys) is sent when the model was merely unsure.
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
    this.portionType,
    this.portionSuggestion,
    this.portionUnits = const {},
    this.maskUncertain = false,
    this.alternativeDish,
    this.suggestions = const [],
    this.plateDetectedFlag,
  });

  final String dish;
  final double weightGrams;
  final double calories;
  final double carbs;
  final double protein;
  final double fats;
  final String methodUsed; // "photo_suggested" | "classifier_only" | older values
  final String source;
  final double confidence; // 0-100
  final String portionSize; // "small" | "medium" | "large" (the photo's tier)
  final double foodRatio; // 0-1, raw food/plate (or food/image) pixel ratio

  /// false when ml_service classified the photo as "other" — food, but
  /// not one of the 46 supported dishes. Weight/calories/macros are all
  /// zero in that case.
  final bool isRecognized;

  /// true when ml_service flagged the prediction as uncertain (the
  /// runner-up is a known look-alike, see [alternativeDish]).
  final bool lowConfidence;

  /// Only set for `is_recognized: false` responses — the explanatory
  /// text from ml_service.
  final String? message;

  /// "pieces" | "katori" | "chamach" — which portion question to ask.
  final String? portionType;

  /// The answer pre-selected for the portion question.
  final PortionAnswer? portionSuggestion;

  /// The dish's gram units from ml_service ("piece" / "katori" / "plate" /
  /// "chamach"), so the app can recompute grams when the answer changes.
  final Map<String, double> portionUnits;

  /// The food mask missed the food (Rule A) — the portion is only the
  /// dish's medium default, so ask the user to check it.
  final bool maskUncertain;

  /// The look-alike runner-up dish key, offered first in the dish picker.
  final String? alternativeDish;

  /// For an "other" result: likely dish keys (up to 3), offered first.
  final List<String> suggestions;

  /// ml_service's `plate_detected` key. Older responses didn't send it;
  /// then it's inferred from [methodUsed] ("plate_calibrated").
  final bool? plateDetectedFlag;

  bool get plateDetected => plateDetectedFlag ?? methodUsed == 'plate_calibrated';

  /// Parses ml_service's real `POST /analyze` JSON response (snake_case
  /// keys) — see this file's top docstring for the exact shape.
  factory AnalysisResult.fromJson(Map<String, dynamic> json) {
    final unitsJson = json['portion_units'];
    final suggestionsJson = json['suggestions'];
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
      // Absent key -> recognized (stay lenient with older responses).
      isRecognized: json['is_recognized'] as bool? ?? true,
      lowConfidence: json['low_confidence'] as bool? ?? false,
      message: json['message'] as String?,
      portionType: json['portion_type'] as String?,
      portionSuggestion: PortionAnswer.fromSuggestionJson(json['portion_suggestion']),
      portionUnits: unitsJson is Map
          ? {
              for (final entry in unitsJson.entries)
                if (entry.value is num) entry.key.toString(): (entry.value as num).toDouble(),
            }
          : const {},
      maskUncertain: json['mask_uncertain'] as bool? ?? false,
      alternativeDish: json['alternative_dish'] as String?,
      suggestions: suggestionsJson is List
          ? suggestionsJson.whereType<String>().toList()
          : const [],
      plateDetectedFlag: json['plate_detected'] as bool?,
    );
  }
}

/// Below this confidence (0-100), the classifier's best guess isn't
/// trustworthy enough to show as a result. ml_service already turns any
/// prediction below its own 82% threshold into "other", so in the real
/// flow this is only a defensive floor.
const minConfidenceForResult = 40.0;

/// Below this confidence (0-100), Confirm & Log shows an inline warning
/// under the dish name pointing the user at the manual "Edit" dish
/// picker.
const lowConfidenceThreshold = 75.0;

// ---------------------------------------------------------------------------
// Portion question (mirrors ml_service/config/reference_data.py)
// ---------------------------------------------------------------------------

/// Grams of one plate = kPlateInKatori x grams of one katori, for every
/// katori-type dish. This is an ESTIMATE, not a measurement: a 26 cm plate
/// with a 1.5-2 cm food layer holds about 470-630 ml, and 1 katori = 1 cup
/// = 240 ml. Same value as reference_data.py's PLATE_IN_KATORI.
const double kPlateInKatori = 2;

enum PortionUnit { piece, katori, plate, chamach }

/// One answer to a dish's portion question: [amount] of [unit].
class PortionAnswer {
  const PortionAnswer(this.unit, this.amount);

  final PortionUnit unit;
  final double amount;

  /// Parses ml_service's `portion_suggestion`: {"pieces": n},
  /// {"chamach": n} or {"container": "katori" | "plate", "amount": a}.
  static PortionAnswer? fromSuggestionJson(Object? json) {
    if (json is! Map) return null;
    final pieces = json['pieces'];
    if (pieces is num) return PortionAnswer(PortionUnit.piece, pieces.toDouble());
    final chamach = json['chamach'];
    if (chamach is num) return PortionAnswer(PortionUnit.chamach, chamach.toDouble());
    final amount = json['amount'];
    if (amount is num) {
      switch (json['container']) {
        case 'katori':
          return PortionAnswer(PortionUnit.katori, amount.toDouble());
        case 'plate':
          return PortionAnswer(PortionUnit.plate, amount.toDouble());
      }
    }
    return null;
  }

  /// The shape the Node meal log stores: {unit, amount, grams}.
  Map<String, dynamic> toLogJson(double grams) => {
    'unit': unit.name,
    'amount': amount,
    'grams': grams,
  };

  /// e.g. "2 pieces", "1½ katori", "¼ plate", "Poori plate", "1 chamach".
  String get label {
    final value = formatPortionAmount(amount);
    switch (unit) {
      case PortionUnit.piece:
        return amount == 1 ? '1 piece' : '$value pieces';
      case PortionUnit.katori:
        return '$value katori';
      case PortionUnit.plate:
        return amount == 1 ? 'Poori plate' : '$value plate';
      case PortionUnit.chamach:
        return '$value chamach';
    }
  }

  @override
  bool operator ==(Object other) =>
      other is PortionAnswer && other.unit == unit && other.amount == amount;

  @override
  int get hashCode => Object.hash(unit, amount);

  @override
  String toString() => 'PortionAnswer($label)';
}

/// 0.5 -> "½", 1.5 -> "1½", 0.25 -> "¼", 2 -> "2".
String formatPortionAmount(double amount) {
  final whole = amount.floor();
  final fraction = amount - whole;
  if (fraction == 0) return '$whole';
  final symbol = fraction == 0.25
      ? '¼'
      : fraction == 0.5
      ? '½'
      : fraction == 0.75
      ? '¾'
      : null;
  if (symbol == null) return amount.toStringAsFixed(2);
  return whole == 0 ? symbol : '$whole$symbol';
}

/// The suggested amount for each photo tier, per unit — same table as
/// reference_data.py's PORTION_AMOUNT_BY_TIER.
const Map<PortionUnit, Map<String, double>> portionAmountByTier = {
  PortionUnit.piece: {'small': 1, 'medium': 1, 'large': 2},
  PortionUnit.chamach: {'small': 1, 'medium': 1, 'large': 2},
  PortionUnit.katori: {'small': 0.5, 'medium': 1, 'large': 1.5},
  PortionUnit.plate: {'small': 0.25, 'medium': 0.5, 'large': 0.75},
};

/// The fixed answer options shown for each unit (pieces use a stepper).
const Map<PortionUnit, List<double>> portionAmountOptions = {
  PortionUnit.katori: [0.5, 1, 1.5, 2],
  PortionUnit.plate: [0.25, 0.5, 0.75, 1],
  PortionUnit.chamach: [1, 2, 3, 4, 5, 6],
};

/// Pieces stepper: up to 10, in steps of ½.
const double kMinPieces = 0.5;
const double kMaxPieces = 10;
const double kPieceStep = 0.5;

double _round1(double value) => (value * 10).round() / 10;

/// Grams for [answer], using [unitsG] ("piece" / "katori" / "plate" /
/// "chamach"). A missing "plate" unit is derived from "katori". Returns 0
/// when the dish has no unit for that answer.
double gramsForPortion(PortionAnswer answer, Map<String, double> unitsG) {
  double? perUnit;
  switch (answer.unit) {
    case PortionUnit.piece:
      perUnit = unitsG['piece'];
    case PortionUnit.katori:
      perUnit = unitsG['katori'];
    case PortionUnit.plate:
      final katori = unitsG['katori'];
      perUnit = unitsG['plate'] ?? (katori == null ? null : katori * kPlateInKatori);
    case PortionUnit.chamach:
      perUnit = unitsG['chamach'];
  }
  if (perUnit == null) return 0;
  return _round1(answer.amount * perUnit);
}

/// Display names for meals logged under the old 10-class model whose keys
/// are no longer prediction classes. Not offered in the dish picker.
const Map<String, String> legacyDishDisplayNames = {'mutton_chops': 'Mutton Chops'};

/// Display name for any dish key (current, legacy, or unknown).
String dishDisplayName(String key) => dishDisplayNames[key] ?? legacyDishDisplayNames[key] ?? key;

/// Demo-only dummy result (Biryani, medium = ½ plate), computed the same
/// way the backend does from reference_data.py's biryani values. Used
/// when Confirm & Log is opened without a real AnalysisResult (e.g. direct
/// preview).
const dummyAnalysisResult = AnalysisResult(
  dish: 'biryani',
  weightGrams: 196,
  calories: 323.4,
  carbs: 39.2,
  protein: 17.6,
  fats: 11.8,
  methodUsed: 'photo_suggested',
  source: 'existing app value (reference_data.py)',
  confidence: 92.4,
  portionSize: 'medium',
  foodRatio: 0.33,
  portionType: 'katori',
  portionSuggestion: PortionAnswer(PortionUnit.plate, 0.5),
  portionUnits: {'katori': 196, 'plate': 392},
);

class DishNutritionPer100g {
  const DishNutritionPer100g({
    required this.calories,
    required this.carbs,
    required this.protein,
    required this.fats,
    required this.source,
    required this.portionType,
    this.defaultContainer,
    this.gramsPerPiece,
    this.gramsPerKatori,
    this.gramsPerChamach,
  });

  final double calories;
  final double carbs;
  final double protein;
  final double fats;
  final String source;

  /// "pieces" | "katori" | "chamach" — which portion question to ask.
  final String portionType;

  /// "katori" | "plate" for katori-type dishes (the container used when
  /// the user has no last choice for this dish); null otherwise.
  final String? defaultContainer;

  final double? gramsPerPiece;
  final double? gramsPerKatori;
  final double? gramsPerChamach;

  double? get gramsPerPlate => gramsPerKatori == null ? null : gramsPerKatori! * kPlateInKatori;

  /// Same shape as ml_service's `portion_units`.
  Map<String, double> get unitsG => {
    if (gramsPerPiece != null) 'piece': gramsPerPiece!,
    if (gramsPerKatori != null) 'katori': gramsPerKatori!,
    if (gramsPerPlate != null) 'plate': gramsPerPlate!,
    if (gramsPerChamach != null) 'chamach': gramsPerChamach!,
  };

  /// Katori-type dishes first ask "Katori ya Plate?".
  bool get asksContainer => portionType == 'katori';

  /// The unit asked about when there is no last choice.
  PortionUnit get defaultUnit {
    switch (portionType) {
      case 'pieces':
        return PortionUnit.piece;
      case 'chamach':
        return PortionUnit.chamach;
      default:
        return defaultContainer == 'plate' ? PortionUnit.plate : PortionUnit.katori;
    }
  }

  /// The suggested answer for a photo [tier]. For katori-type dishes
  /// [container] (katori or plate) overrides [defaultContainer].
  PortionAnswer suggest(String tier, {PortionUnit? container}) {
    final unit =
        asksContainer && (container == PortionUnit.katori || container == PortionUnit.plate)
        ? container!
        : defaultUnit;
    final amounts = portionAmountByTier[unit]!;
    return PortionAnswer(unit, amounts[tier] ?? amounts['medium']!);
  }

  double gramsFor(PortionAnswer answer) => gramsForPortion(answer, unitsG);

  /// reference_data.py's `portions_g`: medium is the dish's medium
  /// suggestion; small / large are 50% / 150% of it.
  double get mediumPortionG => gramsFor(suggest('medium'));
  double get smallPortionG => _round1(mediumPortionG * 0.5);
  double get largePortionG => _round1(mediumPortionG * 1.5);
}

/// dish key -> display name for the 46 supported dishes (the `display`
/// column of NutriX_Dish_Data_Final.csv). The manual dish picker lists all
/// of these.
const Map<String, String> dishDisplayNames = {
  'aloo_anda': 'Aloo Anda',
  'aloo_gobi': 'Aloo Gobi',
  'aloo_gosht': 'Aloo Gosht',
  'aloo_keema': 'Aloo Keema',
  'aloo_mutter': 'Aloo Mutter',
  'aloo_shimla_mirch': 'Aloo Shimla Mirch',
  'bhakarwadi': 'Bhakarwadi',
  'bhindi': 'Bhindi',
  'bhutta': 'Bhutta',
  'biryani': 'Biryani',
  'boiled_egg': 'Boiled Egg',
  'champain': 'Champain (Mutton Chanp)',
  'chana_masala': 'Chana Masala',
  'chapli_kabab': 'Chapli Kabab',
  'chicken_manchurian': 'Chicken Manchurian',
  'chicken_roast': 'Chicken Roast',
  'chicken_tikka': 'Chicken Tikka',
  'chicken_white_karahi': 'Chicken White Karahi',
  'chicken_wings': 'Chicken Wings',
  'daal_mash': 'Daal Mash',
  'finger_fish': 'Finger Fish',
  'fried_egg': 'Fried Egg',
  'fried_rice': 'Fried Rice',
  'gajar_ka_halwa': 'Gajar ka Halwa',
  'gulab_jamun': 'Gulab Jamun',
  'haleem': 'Haleem',
  'hari_chutney': 'Hari Chutney',
  'imarti': 'Imarti',
  'kachumar_salad': 'Kachumar Salad',
  'kaju_katli': 'Kaju Katli',
  'kulfi': 'Kulfi',
  'motichoor_laddu': 'Motichoor Laddu',
  'mutanjan': 'Mutanjan',
  'naan_khatai': 'Naan Khatai',
  'namak_paray': 'Namak Paray',
  'nihari': 'Nihari',
  'omelette': 'Omelette',
  'onion_rings': 'Onion Rings',
  'palak_gosht': 'Palak Gosht',
  'paye': 'Paye',
  'phirni': 'Phirni',
  'pulao': 'Pulao',
  'rasgulla': 'Rasgulla',
  'seekh_kebab': 'Seekh Kebab',
  'sohan_halwa': 'Sohan Halwa',
  'suji_halwa': 'Suji Halwa',
};

/// Mirrors ml_service/config/reference_data.py (generated from
/// NutriX_Dish_Data_Final.csv): per_100g, source, portion type, default
/// container and gram units for the 46 supported dishes. Used to
/// recalculate locally when the user changes the dish or the portion on
/// Confirm & Log.
const Map<String, DishNutritionPer100g> dishReferenceData = {
  'aloo_anda': DishNutritionPer100g(
    calories: 138.0,
    carbs: 6.5,
    protein: 7.5,
    fats: 9.3,
    source:
        'UK CoFID (McCance & Widdowson, govt table) via patient.info - \'Curry, egg and potato, homemade\'',
    portionType: 'katori',
    defaultContainer: 'katori',
    gramsPerKatori: 240.0,
  ),
  'aloo_gobi': DishNutritionPer100g(
    calories: 125.0,
    carbs: 15.0,
    protein: 3.0,
    fats: 6.0,
    source: 'existing app value (reference_data.py)',
    portionType: 'katori',
    defaultContainer: 'katori',
    gramsPerKatori: 240.0,
  ),
  'aloo_gosht': DishNutritionPer100g(
    calories: 199.34,
    carbs: 10.8,
    protein: 4.76,
    fats: 15.23,
    source:
        'Khan et al. 2019, Progress in Nutrition 21(2) - lab analysis (AOAC), KP Pakistan (\'Potato meat (aloo gosht)\')',
    portionType: 'katori',
    defaultContainer: 'katori',
    gramsPerKatori: 240.0,
  ),
  'aloo_keema': DishNutritionPer100g(
    calories: 192.81,
    carbs: 16.45,
    protein: 5.42,
    fats: 11.71,
    source: 'nahi mila (nutrition)',
    portionType: 'katori',
    defaultContainer: 'katori',
    gramsPerKatori: 240.0,
  ),
  'aloo_mutter': DishNutritionPer100g(
    calories: 110.0,
    carbs: 13.0,
    protein: 4.0,
    fats: 5.0,
    source: 'existing app value (reference_data.py)',
    portionType: 'katori',
    defaultContainer: 'katori',
    gramsPerKatori: 240.0,
  ),
  'aloo_shimla_mirch': DishNutritionPer100g(
    calories: 125.53,
    carbs: 8.72,
    protein: 1.41,
    fats: 9.33,
    source:
        'final_consolidated_dataset.xlsx Excel row 37 (Indian_Food_Nutrition_Processed, "Potato capsicum (Shimla mirch aloo)")',
    portionType: 'katori',
    defaultContainer: 'katori',
    gramsPerKatori: 240.0,
  ),
  'bhakarwadi': DishNutritionPer100g(
    calories: 549.0,
    carbs: 49.89,
    protein: 7.77,
    fats: 34.22,
    source:
        'Haldiram\'s Mini Bhakarwadi label via FatSecret (nutrition); TarlaDalal (secondary) (weight)',
    portionType: 'katori',
    defaultContainer: 'katori',
    gramsPerKatori: 200.0,
  ),
  'bhindi': DishNutritionPer100g(
    calories: 130.0,
    carbs: 10.0,
    protein: 3.0,
    fats: 8.0,
    source: 'existing app value (reference_data.py)',
    portionType: 'katori',
    defaultContainer: 'katori',
    gramsPerKatori: 165.0,
  ),
  'bhutta': DishNutritionPer100g(
    calories: 100.0,
    carbs: 21.0,
    protein: 3.0,
    fats: 1.0,
    source: 'existing app value (reference_data.py)',
    portionType: 'pieces',
    gramsPerPiece: 103.0,
  ),
  'biryani': DishNutritionPer100g(
    calories: 165.0,
    carbs: 20.0,
    protein: 9.0,
    fats: 6.0,
    source: 'existing app value (reference_data.py)',
    portionType: 'katori',
    defaultContainer: 'plate',
    gramsPerKatori: 196.0,
  ),
  'boiled_egg': DishNutritionPer100g(
    calories: 155.0,
    carbs: 1.12,
    protein: 12.58,
    fats: 10.61,
    source:
        'USDA FoodData Central (SR Legacy FDC 173424, \'Egg, whole, cooked, hard-boiled\') - mirror: MyFoodData',
    portionType: 'pieces',
    gramsPerPiece: 50.0,
  ),
  'champain': DishNutritionPer100g(
    calories: 316.0,
    carbs: 0.0,
    protein: 25.17,
    fats: 23.08,
    source:
        'USDA SR Legacy 17024 (\'Lamb, domestic, loin, lean and fat, 1/4in trim, cooked, broiled\')',
    portionType: 'pieces',
    gramsPerPiece: 64.0,
  ),
  'chana_masala': DishNutritionPer100g(
    calories: 182.52,
    carbs: 19.26,
    protein: 4.15,
    fats: 9.88,
    source:
        'Khan et al. 2019, Progress in Nutrition 21(2) - lab analysis (AOAC), KP Pakistan (\'Chickpea (choley)\'); katori: USDA FNDDS',
    portionType: 'katori',
    defaultContainer: 'katori',
    gramsPerKatori: 245.0,
  ),
  'chapli_kabab': DishNutritionPer100g(
    calories: 279.0,
    carbs: 13.6,
    protein: 12.2,
    fats: 19.5,
    source:
        'Khan et al. 2019, Progress in Nutrition 21(2) - lab analysis, KP Pakistan (nutrition); K&N\'s label (weight)',
    portionType: 'pieces',
    gramsPerPiece: 75.0,
  ),
  'chicken_manchurian': DishNutritionPer100g(
    calories: 230.0,
    carbs: 17.36,
    protein: 20.6,
    fats: 8.17,
    source: 'FatSecret (secondary)',
    portionType: 'katori',
    defaultContainer: 'katori',
    gramsPerKatori: 245.0,
  ),
  'chicken_roast': DishNutritionPer100g(
    calories: 237.0,
    carbs: 0.0,
    protein: 27.07,
    fats: 13.49,
    source: 'existing app value (reference_data.py)',
    portionType: 'pieces',
    gramsPerPiece: 114.0,
  ),
  'chicken_tikka': DishNutritionPer100g(
    calories: 214.0,
    carbs: 2.0,
    protein: 27.0,
    fats: 11.0,
    source:
        'UK CoFID via patient.info (\'Curry, chicken tandoori, retail, reheated\') - nutrition; USDA SR Legacy - weight',
    portionType: 'pieces',
    gramsPerPiece: 95.0,
  ),
  'chicken_white_karahi': DishNutritionPer100g(
    calories: 229.0,
    carbs: 2.4,
    protein: 12.6,
    fats: 18.9,
    source: 'nahi mila (nutrition)',
    portionType: 'katori',
    defaultContainer: 'katori',
    gramsPerKatori: 240.0,
  ),
  'chicken_wings': DishNutritionPer100g(
    calories: 290.0,
    carbs: 0.0,
    protein: 26.86,
    fats: 19.46,
    source: 'existing app value (reference_data.py)',
    portionType: 'pieces',
    gramsPerPiece: 34.0,
  ),
  'daal_mash': DishNutritionPer100g(
    calories: 272.06,
    carbs: 21.21,
    protein: 6.36,
    fats: 17.98,
    source:
        'Khan et al. 2019, Progress in Nutrition 21(2) - lab analysis (AOAC), KP Pakistan; katori: USDA FNDDS \'Dal\'',
    portionType: 'katori',
    defaultContainer: 'katori',
    gramsPerKatori: 240.0,
  ),
  'finger_fish': DishNutritionPer100g(
    calories: 277.0,
    carbs: 21.66,
    protein: 11.01,
    fats: 16.23,
    source: 'USDA SR Legacy (\'Fish, fish sticks, frozen, prepared\', FDC 174195)',
    portionType: 'pieces',
    gramsPerPiece: 28.0,
  ),
  'fried_egg': DishNutritionPer100g(
    calories: 196.0,
    carbs: 0.83,
    protein: 13.61,
    fats: 14.84,
    source: 'USDA SR Legacy (NDB 1128, \'Egg, whole, cooked, fried\') - mirror: ReciPal',
    portionType: 'pieces',
    gramsPerPiece: 46.0,
  ),
  'fried_rice': DishNutritionPer100g(
    calories: 174.0,
    carbs: 32.5,
    protein: 3.84,
    fats: 3.19,
    source: 'USDA FNDDS \'Rice, fried, NFS\' (FDC 2708952)',
    portionType: 'katori',
    defaultContainer: 'plate',
    gramsPerKatori: 198.0,
  ),
  'gajar_ka_halwa': DishNutritionPer100g(
    calories: 270.0,
    carbs: 28.0,
    protein: 4.0,
    fats: 16.0,
    source: 'existing app value (reference_data.py)',
    portionType: 'katori',
    defaultContainer: 'katori',
    gramsPerKatori: 221.0,
  ),
  'gulab_jamun': DishNutritionPer100g(
    calories: 320.0,
    carbs: 45.0,
    protein: 4.0,
    fats: 14.0,
    source: 'existing app value (reference_data.py)',
    portionType: 'pieces',
    gramsPerPiece: 45.0,
  ),
  'haleem': DishNutritionPer100g(
    calories: 158.3,
    carbs: 14.5,
    protein: 10.9,
    fats: 6.3,
    source:
        'Bibi et al. 2024, Sarhad J. Agriculture 40(4) - lab analysis (AOAC), Univ. of Agriculture Peshawar; katori: FatSecret (secondary)',
    portionType: 'katori',
    defaultContainer: 'katori',
    gramsPerKatori: 240.0,
  ),
  'hari_chutney': DishNutritionPer100g(
    calories: 40.8,
    carbs: 4.5,
    protein: 3.8,
    fats: 0.9,
    source: 'Clearcals (secondary) - \'Mint coriander chutney\'',
    portionType: 'chamach',
    gramsPerChamach: 15.0,
  ),
  'imarti': DishNutritionPer100g(
    calories: 226.0,
    carbs: 31.7,
    protein: 3.1,
    fats: 10.6,
    source: 'FatSecret (secondary)',
    portionType: 'pieces',
    gramsPerPiece: 50.0,
  ),
  'kachumar_salad': DishNutritionPer100g(
    calories: 45.0,
    carbs: 4.9,
    protein: 0.6,
    fats: 2.7,
    source:
        'UK CoFID via patient.info - \'Salad, tomato and onion\' (nutrition); Clearcals (secondary) (katori)',
    portionType: 'katori',
    defaultContainer: 'katori',
    gramsPerKatori: 112.0,
  ),
  'kaju_katli': DishNutritionPer100g(
    calories: 479.0,
    carbs: 56.2,
    protein: 10.3,
    fats: 23.1,
    source: 'Haldiram\'s Kaju Katli pack label',
    portionType: 'pieces',
    gramsPerPiece: 12.0,
  ),
  'kulfi': DishNutritionPer100g(
    calories: 457.0,
    carbs: 14.0,
    protein: 5.7,
    fats: 42.0,
    source:
        'UK CoFID (McCance & Widdowson, govt table) via patient.info - USDA mein kulfi nahi hai',
    portionType: 'pieces',
    gramsPerPiece: 45.0,
  ),
  'motichoor_laddu': DishNutritionPer100g(
    calories: 410.0,
    carbs: 60.6,
    protein: 3.8,
    fats: 16.5,
    source: 'Haldiram\'s Motichoor Ladoo pack label',
    portionType: 'pieces',
    gramsPerPiece: 30.0,
  ),
  'mutanjan': DishNutritionPer100g(
    calories: 214.0,
    carbs: 31.0,
    protein: 3.0,
    fats: 9.5,
    source: 'nahi mila',
    portionType: 'katori',
    defaultContainer: 'plate',
    gramsPerKatori: 220.0,
  ),
  'naan_khatai': DishNutritionPer100g(
    calories: 462.0,
    carbs: 53.0,
    protein: 6.23,
    fats: 25.0,
    source: 'Karachi Bakery Fruit Nankhatai pack label (nutrition); FatSecret (secondary) (weight)',
    portionType: 'pieces',
    gramsPerPiece: 30.0,
  ),
  'namak_paray': DishNutritionPer100g(
    calories: 607.0,
    carbs: 42.9,
    protein: 7.1,
    fats: 42.9,
    source:
        'Deep Foods Namak Para label (USDA Branded) (nutrition); Clearcals (secondary) (katori)',
    portionType: 'katori',
    defaultContainer: 'katori',
    gramsPerKatori: 102.5,
  ),
  'nihari': DishNutritionPer100g(
    calories: 172.07,
    carbs: 7.06,
    protein: 6.24,
    fats: 13.21,
    source:
        'Khan et al. 2019, Progress in Nutrition 21(2) - lab analysis (AOAC), KP Pakistan; katori: FatSecret (secondary)',
    portionType: 'katori',
    defaultContainer: 'katori',
    gramsPerKatori: 240.0,
  ),
  'omelette': DishNutritionPer100g(
    calories: 154.0,
    carbs: 0.64,
    protein: 10.57,
    fats: 11.66,
    source:
        'USDA FoodData Central (FDC 172185, \'Egg, whole, cooked, omelet\') - mirror: FoodStruct',
    portionType: 'pieces',
    gramsPerPiece: 122.0,
  ),
  'onion_rings': DishNutritionPer100g(
    calories: 352.0,
    carbs: 39.94,
    protein: 4.19,
    fats: 19.82,
    source: 'USDA FNDDS \'Fried onion rings\' (FDC 2710055)',
    portionType: 'katori',
    defaultContainer: 'katori',
    gramsPerKatori: 50.0,
  ),
  'palak_gosht': DishNutritionPer100g(
    calories: 94.0,
    carbs: 3.6,
    protein: 11.0,
    fats: 4.4,
    source: 'UK CoFID via patient.info - \'Curry, beef and spinach, homemade\'',
    portionType: 'katori',
    defaultContainer: 'katori',
    gramsPerKatori: 200.0,
  ),
  'paye': DishNutritionPer100g(
    calories: 166.2,
    carbs: 12.0,
    protein: 12.9,
    fats: 7.4,
    source:
        'Bibi et al. 2024, Sarhad J. Agriculture 40(4) - lab analysis (AOAC), Univ. of Agriculture Peshawar (\'Siri paya\')',
    portionType: 'katori',
    defaultContainer: 'katori',
    gramsPerKatori: 240.0,
  ),
  'phirni': DishNutritionPer100g(
    calories: 116.12,
    carbs: 16.11,
    protein: 3.49,
    fats: 4.34,
    source:
        'final_consolidated_dataset.xlsx Excel row 766 (Indian_Food_Nutrition_Processed, "Phirni")',
    portionType: 'katori',
    defaultContainer: 'katori',
    gramsPerKatori: 260.0,
  ),
  'pulao': DishNutritionPer100g(
    calories: 180.98,
    carbs: 22.21,
    protein: 5.82,
    fats: 7.65,
    source:
        'Khan et al. 2019, Progress in Nutrition 21(2) - lab analysis (AOAC), KP Pakistan (\'Beef pulao\'); katori: USDA FNDDS \'Rice pilaf\'',
    portionType: 'katori',
    defaultContainer: 'plate',
    gramsPerKatori: 206.0,
  ),
  'rasgulla': DishNutritionPer100g(
    calories: 273.0,
    carbs: 51.0,
    protein: 5.0,
    fats: 5.5,
    source:
        'Aavin (Tamil Nadu Govt dairy) pack label - nutrition; Haldiram\'s label - piece weight',
    portionType: 'pieces',
    gramsPerPiece: 50.0,
  ),
  'seekh_kebab': DishNutritionPer100g(
    calories: 197.0,
    carbs: 4.23,
    protein: 28.2,
    fats: 7.04,
    source: 'Shahnawaz Lamb Seekh Kebab label (Open Food Facts)',
    portionType: 'pieces',
    gramsPerPiece: 71.0,
  ),
  'sohan_halwa': DishNutritionPer100g(
    calories: 475.0,
    carbs: 57.5,
    protein: 7.0,
    fats: 23.5,
    source: 'Hafiz Sweets (Multan) website',
    portionType: 'pieces',
    gramsPerPiece: 40.0,
  ),
  'suji_halwa': DishNutritionPer100g(
    calories: 332.6,
    carbs: 46.5,
    protein: 3.0,
    fats: 15.8,
    source:
        'Bibi et al. 2024, Sarhad J. Agriculture 40(4) - lab analysis (AOAC), Univ. of Agriculture Peshawar (\'Halwa\' = suji); katori: FatSecret (secondary)',
    portionType: 'katori',
    defaultContainer: 'katori',
    gramsPerKatori: 221.0,
  ),
};

AnalysisResult _copyWithPortion(
  AnalysisResult current, {
  required String dish,
  required DishNutritionPer100g per100g,
  required PortionAnswer answer,
  required Map<String, double> unitsG,
  required String methodUsed,
  required String portionSize,
  required bool lowConfidence,
  String? alternativeDish,
  List<String> suggestions = const [],
}) {
  final grams = gramsForPortion(answer, unitsG);
  final factor = grams / 100.0;
  return AnalysisResult(
    dish: dish,
    weightGrams: grams,
    calories: _round1(per100g.calories * factor),
    carbs: _round1(per100g.carbs * factor),
    protein: _round1(per100g.protein * factor),
    fats: _round1(per100g.fats * factor),
    methodUsed: methodUsed,
    source: per100g.source,
    confidence: current.confidence,
    portionSize: portionSize,
    foodRatio: current.foodRatio,
    isRecognized: true,
    lowConfidence: lowConfidence,
    portionType: per100g.portionType,
    portionSuggestion: current.dish == dish ? current.portionSuggestion : answer,
    portionUnits: unitsG,
    maskUncertain: current.maskUncertain,
    alternativeDish: alternativeDish,
    suggestions: suggestions,
    plateDetectedFlag: current.plateDetectedFlag,
  );
}

/// The user picked [newDish] by hand. The photo's tier ([AnalysisResult.
/// portionSize]) is kept and turned into [newDish]'s own suggested answer
/// (in [container] for katori-type dishes, e.g. the user's last choice),
/// and grams/calories/macros are computed from that — mirrors
/// reference_data.py's suggest_portion() + grams_for_portion() +
/// calculate_nutrition(). An unrecognized ("other") result has no tier, so
/// it uses medium.
AnalysisResult recalculateForDish({
  required AnalysisResult current,
  required String newDish,
  PortionUnit? container,
}) {
  final per100g = dishReferenceData[newDish];
  if (per100g == null) return current;

  final tier = current.isRecognized ? current.portionSize : 'medium';
  final answer = per100g.suggest(tier, container: container);
  return _copyWithPortion(
    current,
    dish: newDish,
    per100g: per100g,
    answer: answer,
    unitsG: per100g.unitsG,
    methodUsed: current.isRecognized ? current.methodUsed : 'estimated',
    portionSize: tier,
    // A manual pick always yields a usable, recognized result.
    lowConfidence: false,
  );
}

/// The user changed the answer to the portion question. Same dish; grams
/// come from [answer] and the dish's units (ml_service's `portion_units`
/// when present), calories/macros from per_100g. The photo's tier,
/// suggestion, confidence and flags stay as they were.
AnalysisResult recalculateForPortion({
  required AnalysisResult current,
  required PortionAnswer answer,
}) {
  final per100g = dishReferenceData[current.dish];
  if (per100g == null) return current;
  return _copyWithPortion(
    current,
    dish: current.dish,
    per100g: per100g,
    answer: answer,
    unitsG: current.portionUnits.isNotEmpty ? current.portionUnits : per100g.unitsG,
    methodUsed: current.methodUsed,
    portionSize: current.portionSize,
    lowConfidence: current.lowConfidence,
    alternativeDish: current.alternativeDish,
    suggestions: current.suggestions,
  );
}
