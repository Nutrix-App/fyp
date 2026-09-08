// Hardcoded stand-in for a real food database / `GET /api/foods`.
// Everything the Manual Log screen shows (search results, category
// filters, quick-add chips, meal-time suggestions, per-portion calorie
// math) comes from here — swap this file for a real API layer later,
// the screen shouldn't need to change.

class DummyFood {
  const DummyFood({
    required this.name,
    required this.category,
    required this.emoji,
    required this.caloriesPer100g,
    required this.carbsPer100g,
    required this.proteinPer100g,
    required this.fatsPer100g,
    required this.portionUnit,
    required this.gramsPerPortion,
  });

  final String name;

  /// One of [foodCategories].
  final String category;
  final String emoji;
  final int caloriesPer100g;
  final double carbsPer100g;
  final double proteinPer100g;
  final double fatsPer100g;

  /// Familiar serving noun, e.g. "plate", "katori", "piece", "cup".
  final String portionUnit;

  /// The Medium serving weight. Small / Large are derived from it (same
  /// spirit as reference_data.py's portions_g small/medium/large tiers).
  final int gramsPerPortion;

  int get smallG => (gramsPerPortion * 0.6).round();
  int get mediumG => gramsPerPortion;
  int get largeG => (gramsPerPortion * 1.6).round();

  /// Anything above this is "bigger than our Large portion".
  int get largeMaxG => (gramsPerPortion * 2.2).round();

  int gramsForSize(String size) => switch (size) {
        'small' => smallG,
        'large' => largeG,
        _ => mediumG,
      };

  int caloriesForGrams(int grams) => (caloriesPer100g * grams / 100).round();
  double carbsForGrams(int grams) => carbsPer100g * grams / 100;
  double proteinForGrams(int grams) => proteinPer100g * grams / 100;
  double fatsForGrams(int grams) => fatsPer100g * grams / 100;

  int get caloriesPerPortion => caloriesForGrams(mediumG);
}

/// Which plate size a manually-typed grams value best matches.
enum PortionFit { small, medium, large, exceedsLarge }

/// Classify [grams] against [food]'s Small/Medium/Large ranges. Boundaries
/// are the midpoints between the tier weights; past [DummyFood.largeMaxG]
/// it's [PortionFit.exceedsLarge]. Pure — unit-tested.
PortionFit portionFitForGrams(DummyFood food, int grams) {
  if (grams > food.largeMaxG) return PortionFit.exceedsLarge;
  final sMid = (food.smallG + food.mediumG) / 2;
  final mMid = (food.mediumG + food.largeG) / 2;
  if (grams < sMid) return PortionFit.small;
  if (grams < mMid) return PortionFit.medium;
  return PortionFit.large;
}

const portionSizes = <String>['small', 'medium', 'large'];
const portionSizeLabels = <String, String>{
  'small': 'Small',
  'medium': 'Medium',
  'large': 'Large',
};

const foodCategories = <String>[
  'Curries',
  'Rice',
  'Sweets',
  'Snacks',
  'Drinks',
  'Breads',
];

const dummyFoods = <DummyFood>[
  // --- Curries (katori) ---
  DummyFood(
    name: 'Chicken Karahi',
    category: 'Curries',
    emoji: '🍲',
    caloriesPer100g: 175,
    carbsPer100g: 5,
    proteinPer100g: 16,
    fatsPer100g: 10,
    portionUnit: 'katori',
    gramsPerPortion: 180,
  ),
  DummyFood(
    name: 'Aloo Gobi',
    category: 'Curries',
    emoji: '🥔',
    caloriesPer100g: 125,
    carbsPer100g: 15,
    proteinPer100g: 3,
    fatsPer100g: 6,
    portionUnit: 'katori',
    gramsPerPortion: 150,
  ),
  DummyFood(
    name: 'Aloo Mutter',
    category: 'Curries',
    emoji: '🫛',
    caloriesPer100g: 110,
    carbsPer100g: 13,
    proteinPer100g: 4,
    fatsPer100g: 5,
    portionUnit: 'katori',
    gramsPerPortion: 150,
  ),
  DummyFood(
    name: 'Bhindi Masala',
    category: 'Curries',
    emoji: '🌿',
    caloriesPer100g: 130,
    carbsPer100g: 10,
    proteinPer100g: 3,
    fatsPer100g: 8,
    portionUnit: 'katori',
    gramsPerPortion: 150,
  ),
  DummyFood(
    name: 'Nihari',
    category: 'Curries',
    emoji: '🍖',
    caloriesPer100g: 250,
    carbsPer100g: 6,
    proteinPer100g: 18,
    fatsPer100g: 17,
    portionUnit: 'katori',
    gramsPerPortion: 200,
  ),
  DummyFood(
    name: 'Daal',
    category: 'Curries',
    emoji: '🫘',
    caloriesPer100g: 120,
    carbsPer100g: 18,
    proteinPer100g: 7,
    fatsPer100g: 2,
    portionUnit: 'katori',
    gramsPerPortion: 150,
  ),

  // --- Rice (plate) ---
  DummyFood(
    name: 'Chicken Biryani',
    category: 'Rice',
    emoji: '🍛',
    caloriesPer100g: 165,
    carbsPer100g: 20,
    proteinPer100g: 9,
    fatsPer100g: 6,
    portionUnit: 'plate',
    gramsPerPortion: 300,
  ),
  DummyFood(
    name: 'Chicken Pulao',
    category: 'Rice',
    emoji: '🍚',
    caloriesPer100g: 190,
    carbsPer100g: 24,
    proteinPer100g: 8,
    fatsPer100g: 6,
    portionUnit: 'plate',
    gramsPerPortion: 300,
  ),
  DummyFood(
    name: 'Daal Chawal',
    category: 'Rice',
    emoji: '🍚',
    caloriesPer100g: 150,
    carbsPer100g: 26,
    proteinPer100g: 6,
    fatsPer100g: 2,
    portionUnit: 'plate',
    gramsPerPortion: 300,
  ),

  // --- Sweets (piece) ---
  DummyFood(
    name: 'Gulab Jamun',
    category: 'Sweets',
    emoji: '🍮',
    caloriesPer100g: 320,
    carbsPer100g: 45,
    proteinPer100g: 4,
    fatsPer100g: 14,
    portionUnit: 'piece',
    gramsPerPortion: 40,
  ),
  DummyFood(
    name: 'Gajar Ka Halwa',
    category: 'Sweets',
    emoji: '🥕',
    caloriesPer100g: 270,
    carbsPer100g: 28,
    proteinPer100g: 4,
    fatsPer100g: 16,
    portionUnit: 'katori',
    gramsPerPortion: 100,
  ),
  DummyFood(
    name: 'Rasgulla',
    category: 'Sweets',
    emoji: '⚪',
    caloriesPer100g: 190,
    carbsPer100g: 40,
    proteinPer100g: 4,
    fatsPer100g: 2,
    portionUnit: 'piece',
    gramsPerPortion: 45,
  ),
  DummyFood(
    name: 'Sooji Halwa',
    category: 'Sweets',
    emoji: '🍯',
    caloriesPer100g: 350,
    carbsPer100g: 45,
    proteinPer100g: 5,
    fatsPer100g: 17,
    portionUnit: 'katori',
    gramsPerPortion: 100,
  ),

  // --- Snacks (piece / katori) ---
  DummyFood(
    name: 'Samosa',
    category: 'Snacks',
    emoji: '🥟',
    caloriesPer100g: 290,
    carbsPer100g: 30,
    proteinPer100g: 5,
    fatsPer100g: 17,
    portionUnit: 'piece',
    gramsPerPortion: 50,
  ),
  DummyFood(
    name: 'Chana Chaat',
    category: 'Snacks',
    emoji: '🥗',
    caloriesPer100g: 160,
    carbsPer100g: 22,
    proteinPer100g: 7,
    fatsPer100g: 4,
    portionUnit: 'katori',
    gramsPerPortion: 130,
  ),
  DummyFood(
    name: 'Chapli Kabab',
    category: 'Snacks',
    emoji: '🍔',
    caloriesPer100g: 260,
    carbsPer100g: 5,
    proteinPer100g: 17,
    fatsPer100g: 19,
    portionUnit: 'piece',
    gramsPerPortion: 90,
  ),
  DummyFood(
    name: 'Pakora',
    category: 'Snacks',
    emoji: '🧅',
    caloriesPer100g: 280,
    carbsPer100g: 26,
    proteinPer100g: 6,
    fatsPer100g: 17,
    portionUnit: 'katori',
    gramsPerPortion: 80,
  ),

  // --- Drinks (cup / glass) ---
  DummyFood(
    name: 'Chai',
    category: 'Drinks',
    emoji: '☕',
    caloriesPer100g: 45,
    carbsPer100g: 6,
    proteinPer100g: 1.5,
    fatsPer100g: 1.5,
    portionUnit: 'cup',
    gramsPerPortion: 150,
  ),
  DummyFood(
    name: 'Lassi',
    category: 'Drinks',
    emoji: '🥛',
    caloriesPer100g: 90,
    carbsPer100g: 12,
    proteinPer100g: 3,
    fatsPer100g: 3,
    portionUnit: 'glass',
    gramsPerPortion: 250,
  ),
  DummyFood(
    name: 'Fresh Lime',
    category: 'Drinks',
    emoji: '🍋',
    caloriesPer100g: 35,
    carbsPer100g: 9,
    proteinPer100g: 0,
    fatsPer100g: 0,
    portionUnit: 'glass',
    gramsPerPortion: 250,
  ),

  // --- Breads (piece) ---
  DummyFood(
    name: 'Roti',
    category: 'Breads',
    emoji: '🫓',
    caloriesPer100g: 260,
    carbsPer100g: 50,
    proteinPer100g: 8,
    fatsPer100g: 3,
    portionUnit: 'piece',
    gramsPerPortion: 40,
  ),
  DummyFood(
    name: 'Naan',
    category: 'Breads',
    emoji: '🥖',
    caloriesPer100g: 290,
    carbsPer100g: 50,
    proteinPer100g: 8,
    fatsPer100g: 6,
    portionUnit: 'piece',
    gramsPerPortion: 90,
  ),
  DummyFood(
    name: 'Anda Paratha',
    category: 'Breads',
    emoji: '🍳',
    caloriesPer100g: 300,
    carbsPer100g: 32,
    proteinPer100g: 9,
    fatsPer100g: 15,
    portionUnit: 'piece',
    gramsPerPortion: 120,
  ),
];

DummyFood foodByName(String name) => dummyFoods.firstWhere((f) => f.name == name);

/// Dummy "recently logged" / "frequently used" — names must exist in
/// [dummyFoods] so the quick-add chips can add them straight to the cart.
const recentlyLoggedNames = <String>[
  'Chicken Biryani',
  'Daal Chawal',
  'Chai',
  'Samosa',
  'Gulab Jamun',
];

const frequentlyUsedNames = <String>[
  'Roti',
  'Chicken Karahi',
  'Chai',
  'Daal',
];

/// Which meal a given time of day suggests. Pure — unit-tested.
///  04:00–10:59 breakfast · 11:00–15:59 lunch · 16:00–21:59 dinner ·
///  else (22:00–03:59) snack.
String suggestedMealSlot(DateTime now) {
  final h = now.hour;
  if (h >= 4 && h < 11) return 'breakfast';
  if (h >= 11 && h < 16) return 'lunch';
  if (h >= 16 && h < 22) return 'dinner';
  return 'snack';
}

const _slotSuggestionNames = <String, List<String>>{
  'breakfast': ['Anda Paratha', 'Chai', 'Daal'],
  'lunch': ['Chicken Biryani', 'Daal Chawal', 'Chicken Karahi'],
  'dinner': ['Nihari', 'Chapli Kabab', 'Roti'],
  'snack': ['Samosa', 'Chana Chaat', 'Gulab Jamun'],
};

List<DummyFood> suggestionsForSlot(String slot) =>
    (_slotSuggestionNames[slot] ?? const <String>[]).map(foodByName).toList();

/// One line in the manual-log cart: a food, a plate [size]
/// ('small'|'medium'|'large'), and the actual [grams] (defaults to that
/// size's weight; the user can override the grams and [size] then follows
/// via [portionFitForGrams]).
class CartLine {
  CartLine(this.food, [this.size = 'medium']) : grams = food.gramsForSize(size);

  final DummyFood food;
  String size;
  int grams;

  int get calories => food.caloriesForGrams(grams);
  double get carbsG => food.carbsForGrams(grams);
  double get proteinG => food.proteinForGrams(grams);
  double get fatsG => food.fatsForGrams(grams);
}

class MealTotals {
  const MealTotals({
    required this.calories,
    required this.carbsG,
    required this.proteinG,
    required this.fatsG,
  });

  final int calories;
  final int carbsG;
  final int proteinG;
  final int fatsG;
}

MealTotals mealTotalsFor(List<CartLine> lines) {
  var cal = 0;
  var carbs = 0.0;
  var protein = 0.0;
  var fats = 0.0;
  for (final l in lines) {
    cal += l.calories;
    carbs += l.carbsG;
    protein += l.proteinG;
    fats += l.fatsG;
  }
  return MealTotals(
    calories: cal,
    carbsG: carbs.round(),
    proteinG: protein.round(),
    fatsG: fats.round(),
  );
}
