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

  /// Familiar serving unit shown in the quantity stepper, e.g. "plate",
  /// "katori", "piece", "cup".
  final String portionUnit;
  final int gramsPerPortion;

  int get caloriesPerPortion => (caloriesPer100g * gramsPerPortion / 100).round();
  double get carbsPerPortion => carbsPer100g * gramsPerPortion / 100;
  double get proteinPerPortion => proteinPer100g * gramsPerPortion / 100;
  double get fatsPerPortion => fatsPer100g * gramsPerPortion / 100;

  /// "1 plate", "2 katori", …
  String portionLabel(int qty) => '$qty $portionUnit';
}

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

/// One line in the manual-log cart: a food + how many portions of it.
class CartLine {
  CartLine(this.food, [this.quantity = 1]);

  final DummyFood food;
  int quantity;

  int get calories => food.caloriesPerPortion * quantity;
  double get carbsG => food.carbsPerPortion * quantity;
  double get proteinG => food.proteinPerPortion * quantity;
  double get fatsG => food.fatsPerPortion * quantity;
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
