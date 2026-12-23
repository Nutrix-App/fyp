import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:nutrix/models/analysis_result.dart';
import 'package:nutrix/services/food_service.dart';

/// A photo dish as `GET /api/foods/search` returns it — per-100 g values
/// from [dishReferenceData] (the import tests check the real list matches).
Map<String, dynamic> photoFoodJson(String id, String key, {String? dishName}) {
  final ref = dishReferenceData[key]!;
  return {
    'id': id,
    'dishName': dishName ?? dishDisplayName(key),
    'urduName': dishDisplayName(key),
    'calories': ref.calories,
    'carbs': ref.carbs,
    'protein': ref.protein,
    'fats': ref.fats,
    'nutrixKey': key,
    'source': 'NutriX_Dish_Data_Final',
    'matchType': 'Exact',
  };
}

/// A small food list: 3 photo dishes (biryani — katori/plate, gulab jamun
/// — pieces, aloo mutter — katori) and 3 plain foods (measured in grams).
final List<Map<String, dynamic>> fakeFoodList = [
  photoFoodJson('64b000000000000000000001', 'biryani'),
  photoFoodJson('64b000000000000000000002', 'gulab_jamun'),
  photoFoodJson('64b000000000000000000003', 'aloo_mutter'),
  {
    'id': '64b000000000000000000004',
    'dishName': 'Sweet Lassi',
    'urduName': 'Meethi Lassi',
    'calories': 65,
    'carbs': 10.5,
    'protein': 2.4,
    'fats': 1.6,
    'nutrixKey': null,
    'source': 'Indian_Food_Nutrition_Processed',
    'matchType': null,
  },
  {
    'id': '64b000000000000000000005',
    'dishName': 'Tea with Milk',
    'urduName': 'Doodh Patti Chai',
    'calories': 40,
    'carbs': 5,
    'protein': 1.5,
    'fats': 1.4,
    'nutrixKey': null,
    'source': null,
    'matchType': null,
  },
  {
    'id': '64b000000000000000000006',
    'dishName': 'Samosa',
    'urduName': 'Samosa',
    'calories': 290,
    'carbs': 30,
    'protein': 5,
    'fats': 17,
    'nutrixKey': null,
    'source': null,
    'matchType': null,
  },
];

/// The category of each food in [fakeFoodList] (the backend works it out
/// from the names; see backend/utils/foodCategories.js).
const Map<String, String> fakeFoodCategories = {
  'Biryani': 'rice',
  'Gulab Jamun': 'sweets',
  'Aloo Mutter': 'veg',
  'Meethi Lassi': 'drinks',
  'Doodh Patti Chai': 'drinks',
  'Samosa': 'snacks',
};

const _categoryNames = {
  'rice': 'Rice & Biryani',
  'meat': 'Chicken & Meat',
  'veg': 'Vegetables & Curries',
  'lentils': 'Lentils & Beans',
  'breads': 'Breads',
  'sweets': 'Sweets & Desserts',
  'drinks': 'Drinks',
  'fruits': 'Fruits',
  'dairy': 'Dairy',
  'snacks': 'Snacks',
  'chutney': 'Chutney & Sauces',
  'other': 'Other',
};

String _categoryOf(Map<String, dynamic> f) => fakeFoodCategories[f['urduName']] ?? 'other';

/// A [FoodService] over [foods] (default [fakeFoodList]) that answers like
/// the backend: `GET /api/foods/categories` counts the foods per category;
/// a search with an empty query lists the photo dishes, otherwise English or
/// Roman Urdu name contains the query, case ignored; `category` keeps that
/// category's foods. Every search query is added to [queries] if given.
FoodService fakeFoodService({List<Map<String, dynamic>>? foods, List<String>? queries}) {
  final list = foods ?? fakeFoodList;
  return FoodService(
    baseUrl: 'http://localhost:5000',
    client: MockClient((request) async {
      if (request.url.path.endsWith('/categories')) {
        final counts = <String, int>{};
        for (final f in list) {
          counts[_categoryOf(f)] = (counts[_categoryOf(f)] ?? 0) + 1;
        }
        return http.Response(
          jsonEncode({
            'categories': [
              for (final e in _categoryNames.entries) {'key': e.key, 'name': e.value, 'count': counts[e.key] ?? 0},
            ],
            'photoDishCount': list.where((f) => f['nutrixKey'] != null).length,
            'total': list.length,
          }),
          200,
        );
      }
      final q = (request.url.queryParameters['q'] ?? '').trim().toLowerCase();
      final category = request.url.queryParameters['category'];
      queries?.add(q);
      bool nameHas(Map<String, dynamic> f) =>
          (f['dishName'] as String).toLowerCase().contains(q) || (f['urduName'] as String).toLowerCase().contains(q);
      final Iterable<Map<String, dynamic>> matches;
      if (category != null) {
        matches = list.where((f) => _categoryOf(f) == category && (q.isEmpty || nameHas(f)));
      } else if (q.isEmpty) {
        matches = list.where((f) => f['nutrixKey'] != null);
      } else {
        matches = list.where(nameHas);
      }
      return http.Response(jsonEncode({'foods': matches.toList()}), 200);
    }),
  );
}

/// A [FoodService] whose every search fails with [statusCode]/[message].
FoodService failingFoodService({int statusCode = 500, String message = 'Server error'}) {
  return FoodService(
    baseUrl: 'http://localhost:5000',
    client: MockClient((request) async {
      return http.Response(jsonEncode({'message': message}), statusCode);
    }),
  );
}
