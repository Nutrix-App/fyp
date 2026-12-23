import 'analysis_result.dart';

/// One food from the manual-logging list — `GET /api/foods/search`, which
/// serves final_consolidated_dataset.xlsx (2,488 foods, values per 100 g).
/// A barcode-scanned product is also a [ManualFood], with no [id] (it is
/// not in that list).
class ManualFood {
  const ManualFood({
    this.id,
    required this.dishName,
    required this.urduName,
    required this.calories,
    required this.carbs,
    required this.protein,
    required this.fats,
    this.nutrixKey,
    this.source,
    this.matchType,
  });

  factory ManualFood.fromJson(Map<String, dynamic> json) => ManualFood(
    id: json['id'] as String?,
    dishName: json['dishName'] as String,
    urduName: json['urduName'] as String,
    calories: (json['calories'] as num).toDouble(),
    carbs: (json['carbs'] as num).toDouble(),
    protein: (json['protein'] as num).toDouble(),
    fats: (json['fats'] as num).toDouble(),
    nutrixKey: json['nutrixKey'] as String?,
    source: json['source'] as String?,
    matchType: json['matchType'] as String?,
  );

  /// The food's id in the list, saved with the meal log; null for a
  /// barcode product.
  final String? id;

  /// `dish_name` (English) and `standard_urdu_name` (Roman Urdu).
  final String dishName;
  final String urduName;

  /// Per 100 g.
  final double calories;
  final double carbs;
  final double protein;
  final double fats;

  /// One of the 46 photo dishes (reference_data.py key), or null.
  final String? nutrixKey;

  /// `matched_dataset` (null in 1,322 rows) and `match_type`.
  final String? source;
  final String? matchType;

  /// The photo path's data for this dish — its portion question and per-100 g
  /// values (equal to this food's own; see the import tests) — or null for a
  /// plain food.
  DishNutritionPer100g? get photoDish => nutrixKey == null ? null : dishReferenceData[nutrixKey];

  /// Same keys as [ManualFood.fromJson] (used to remember recent foods).
  Map<String, dynamic> toJson() => {
    'id': id,
    'dishName': dishName,
    'urduName': urduName,
    'calories': calories,
    'carbs': carbs,
    'protein': protein,
    'fats': fats,
    'nutrixKey': nutrixKey,
    'source': source,
    'matchType': matchType,
  };

  /// The name shown in lists: the Roman Urdu name.
  String get title => urduName;

  /// The name saved with the meal log: the photo path's display name for a
  /// photo dish (so both paths log it the same way), otherwise dish_name.
  String get logName => nutrixKey != null ? dishDisplayName(nutrixKey!) : dishName;
}

/// Grams for a plain (non-photo-dish) food when it is first added.
const double kDefaultManualGrams = 100;

/// Quick grams choices for a plain food.
const List<double> kManualGramChoices = [50, 100, 150, 200, 250];

double _round1(double value) => (value * 10).round() / 10;

/// Calories and macros for [grams] of a food with these per-100 g values,
/// rounded like the photo path (`recalculateForPortion`).
class ManualNutrition {
  const ManualNutrition({
    required this.calories,
    required this.carbs,
    required this.protein,
    required this.fats,
  });

  factory ManualNutrition.forGrams({
    required double grams,
    required double caloriesPer100g,
    required double carbsPer100g,
    required double proteinPer100g,
    required double fatsPer100g,
  }) {
    final factor = grams / 100.0;
    return ManualNutrition(
      calories: _round1(caloriesPer100g * factor),
      carbs: _round1(carbsPer100g * factor),
      protein: _round1(proteinPer100g * factor),
      fats: _round1(fatsPer100g * factor),
    );
  }

  static const zero = ManualNutrition(calories: 0, carbs: 0, protein: 0, fats: 0);

  final double calories;
  final double carbs;
  final double protein;
  final double fats;

  ManualNutrition operator +(ManualNutrition other) => ManualNutrition(
    calories: _round1(calories + other.calories),
    carbs: _round1(carbs + other.carbs),
    protein: _round1(protein + other.protein),
    fats: _round1(fats + other.fats),
  );
}

/// One food in a manual meal. A photo dish is measured by its portion
/// question ([answer], e.g. 1 katori — same grams and calories as the photo
/// path); any other food by grams typed in by the user.
class ManualLogLine {
  ManualLogLine(this.food) : _grams = kDefaultManualGrams {
    final dish = food.photoDish;
    if (dish != null) {
      suggested = dish.suggest('medium');
      answer = suggested;
    }
  }

  final ManualFood food;

  /// Photo dishes only: the default answer offered (medium) and the
  /// user's current answer.
  PortionAnswer? suggested;
  PortionAnswer? answer;

  double _grams;

  /// The user changed the portion answer on this line.
  bool portionTouched = false;

  bool get asksPortion => answer != null;

  /// For a "Katori ya Plate?" dish: switch to [container] — the user's
  /// last choice for this dish — keeping the medium amount (1 katori or
  /// ½ plate), unless the user already changed the answer. Returns
  /// whether anything changed.
  bool applyLastContainer(PortionUnit container) {
    final dish = food.photoDish;
    if (dish == null || !dish.asksContainer || portionTouched) return false;
    if (container != PortionUnit.katori && container != PortionUnit.plate) return false;
    if (answer?.unit == container) return false;
    suggested = dish.suggest('medium', container: container);
    answer = suggested;
    return true;
  }

  double get grams => answer != null ? food.photoDish!.gramsFor(answer!) : _grams;
  set grams(double value) => _grams = value;

  ManualNutrition get nutrition {
    final dish = food.photoDish;
    return ManualNutrition.forGrams(
      grams: grams,
      caloriesPer100g: dish?.calories ?? food.calories,
      carbsPer100g: dish?.carbs ?? food.carbs,
      proteinPer100g: dish?.protein ?? food.protein,
      fatsPer100g: dish?.fats ?? food.fats,
    );
  }
}

/// Sum of [lines].
ManualNutrition manualTotals(Iterable<ManualLogLine> lines) =>
    lines.fold(ManualNutrition.zero, (sum, line) => sum + line.nutrition);
