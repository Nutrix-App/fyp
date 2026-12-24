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
    this.pieces,
    this.servings,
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
    pieces: json['pieces'] is Map<String, dynamic>
        ? PieceSizes.fromJson(json['pieces'] as Map<String, dynamic>)
        : null,
    servings: json['servings'] is Map<String, dynamic>
        ? DrinkServings.fromJson(json['servings'] as Map<String, dynamic>)
        : null,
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

  /// Bread (roti, naan, paratha, puri, bread slice): grams of one piece by
  /// size, so it is counted (2 roti) instead of weighed. Null otherwise.
  final PieceSizes? pieces;

  /// Drink (chai, lassi, juice...): grams of a cup or glass by size, so it
  /// is counted (1 glass) instead of weighed. Null otherwise.
  final DrinkServings? servings;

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
    if (pieces != null) 'pieces': pieces!.toJson(),
    if (servings != null) 'servings': servings!.toJson(),
  };

  /// The name shown in lists: the Roman Urdu name.
  String get title => urduName;

  /// The name saved with the meal log: the photo path's display name for a
  /// photo dish (so both paths log it the same way), otherwise dish_name.
  String get logName => nutrixKey != null ? dishDisplayName(nutrixKey!) : dishName;
}

/// One piece of a bread, by size (USDA FoodData Central; the backend's
/// data/breadPieces.json). [word] is what one piece is called ("roti",
/// "naan", "slice").
class PieceSizes {
  const PieceSizes({
    required this.group,
    required this.word,
    required this.small,
    required this.medium,
    required this.large,
  });

  factory PieceSizes.fromJson(Map<String, dynamic> json) => PieceSizes(
    group: json['group'] as String,
    word: json['word'] as String,
    small: (json['small'] as num).toDouble(),
    medium: (json['medium'] as num).toDouble(),
    large: (json['large'] as num).toDouble(),
  );

  final String group;
  final String word;
  final double small;
  final double medium;
  final double large;

  /// Grams of one piece: 'small', 'medium' or 'large'.
  double gramsFor(String size) => switch (size) {
    'small' => small,
    'large' => large,
    _ => medium,
  };

  Map<String, dynamic> toJson() => {
    'group': group,
    'word': word,
    'small': small,
    'medium': medium,
    'large': large,
  };
}

/// A cup or glass of a drink, by size: a medium cup or glass is 250 ml
/// (Pakistan Dietary Guidelines), small and large 125 and 375 ml; grams
/// from ml with the drink's USDA weight (the backend's data/drinkServings.json).
class DrinkServings {
  const DrinkServings({
    required this.container,
    required this.gramsPerMl,
    required this.small,
    required this.medium,
    required this.large,
  });

  factory DrinkServings.fromJson(Map<String, dynamic> json) => DrinkServings(
    container: json['container'] as String,
    gramsPerMl: (json['gramsPerMl'] as num).toDouble(),
    small: (json['small'] as num).toDouble(),
    medium: (json['medium'] as num).toDouble(),
    large: (json['large'] as num).toDouble(),
  );

  /// 'cup' or 'glass'.
  final String container;
  final double gramsPerMl;
  final double small;
  final double medium;
  final double large;

  /// Grams of one cup or glass of [size].
  double gramsFor(String size) => switch (size) {
    'small' => small,
    'large' => large,
    _ => medium,
  };

  Map<String, dynamic> toJson() => {
    'container': container,
    'gramsPerMl': gramsPerMl,
    'small': small,
    'medium': medium,
    'large': large,
  };
}

/// Millilitres of a small / medium / large cup or glass.
const Map<String, int> kDrinkSizesMl = {'small': 125, 'medium': 250, 'large': 375};

/// Bread sizes, in the order shown.
const List<String> kPieceSizes = ['small', 'medium', 'large'];

/// Quick counts for a bread.
const List<int> kPieceCounts = [1, 2, 3, 4];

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
/// path); a bread by count and size (2 medium roti); a drink by cups or
/// glasses and size (1 large glass); any other food by grams typed in by
/// the user.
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

  /// Bread or drink: how many pieces / cups / glasses and their size
  /// (1 medium to start).
  int pieceCount = 1;
  String pieceSize = 'medium';

  /// Counted by piece (a bread that is not a photo dish).
  bool get countsPieces => answer == null && food.pieces != null;

  /// Counted by cup or glass (a drink).
  bool get countsServings => answer == null && food.pieces == null && food.servings != null;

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

  double get grams {
    if (answer != null) return food.photoDish!.gramsFor(answer!);
    if (countsPieces) return pieceCount * food.pieces!.gramsFor(pieceSize);
    if (countsServings) return pieceCount * food.servings!.gramsFor(pieceSize);
    return _grams;
  }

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

extension ManualLogLinePortion on ManualLogLine {
  /// `portionType` saved with the log: the photo dish's, 'pieces' for a
  /// bread, else null (grams only).
  String? get logPortionType {
    if (answer != null) return food.photoDish!.portionType;
    if (countsPieces) return 'pieces';
    return countsServings ? 'drink' : null;
  }

  /// `confirmedPortion` saved with the log, or null for a grams-only food.
  Map<String, dynamic>? get logConfirmedPortion {
    if (answer != null) return answer!.toLogJson(grams);
    if (countsServings) {
      return {'unit': food.servings!.container, 'amount': pieceCount, 'grams': grams, 'size': pieceSize};
    }
    if (!countsPieces) return null;
    return {'unit': 'piece', 'amount': pieceCount, 'grams': grams, 'size': pieceSize};
  }

  /// "2 medium glasses ≈ 500 ml" for a drink.
  String get servingsLabel {
    final container = food.servings!.container;
    final word = pieceCount == 1 ? container : (container == 'glass' ? 'glasses' : 'cups');
    return '$pieceCount $pieceSize $word ≈ ${pieceCount * kDrinkSizesMl[pieceSize]!} ml';
  }

  /// "2 medium roti" for a bread.
  String get piecesLabel {
    final word = food.pieces!.word;
    final plural = pieceCount == 1 ? word : (word == 'slice' ? 'slices' : word);
    return '$pieceCount $pieceSize $plural';
  }
}

/// Sum of [lines].
ManualNutrition manualTotals(Iterable<ManualLogLine> lines) =>
    lines.fold(ManualNutrition.zero, (sum, line) => sum + line.nutrition);
