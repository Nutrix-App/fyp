/// One box of Manual Log's "Browse by category" grid —
/// `GET /api/foods/categories`. The food list has no category column, so the
/// backend works a food's category out from its names
/// (backend/utils/foodCategories.js).
class FoodCategory {
  const FoodCategory({required this.key, required this.name, required this.count});

  factory FoodCategory.fromJson(Map<String, dynamic> json) => FoodCategory(
    key: json['key'] as String,
    name: json['name'] as String,
    count: (json['count'] as num).toInt(),
  );

  /// rice, meat, veg, lentils, breads, sweets, drinks, fruits, dairy, snacks,
  /// chutney or other.
  final String key;
  final String name;

  /// How many foods it holds.
  final int count;
}

/// The whole grid: the categories in display order, the number of photo
/// dishes, and how many foods the list holds in all.
class FoodCategories {
  const FoodCategories({required this.categories, required this.photoDishCount, required this.total});

  factory FoodCategories.fromJson(Map<String, dynamic> json) => FoodCategories(
    categories: (json['categories'] as List)
        .map((c) => FoodCategory.fromJson(c as Map<String, dynamic>))
        .toList(),
    photoDishCount: (json['photoDishCount'] as num).toInt(),
    total: (json['total'] as num).toInt(),
  );

  final List<FoodCategory> categories;
  final int photoDishCount;
  final int total;
}
