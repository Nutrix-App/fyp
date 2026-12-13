import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:nutrix/services/meal_service.dart';

/// A [MealService] whose GET returns [meals] (defaulting to none logged
/// yet) with correctly-summed totals, and whose POST/PATCH echo back
/// whatever was sent (filling in safe defaults for anything omitted, so
/// the response always parses). Good enough for widget tests that don't
/// care about exact persisted values — for that, prefer the unit tests
/// in test/services/meal_service_test.dart.
MealService fakeMealService({
  List<Map<String, dynamic>>? meals,
  Duration delay = Duration.zero,
}) {
  final mealsList = meals ?? const <Map<String, dynamic>>[];

  Map<String, num> totals() {
    num calories = 0, protein = 0, carbs = 0, fats = 0;
    for (final meal in mealsList) {
      calories += (meal['calories'] as num?) ?? 0;
      protein += (meal['protein'] as num?) ?? 0;
      carbs += (meal['carbs'] as num?) ?? 0;
      fats += (meal['fats'] as num?) ?? 0;
    }
    return {'calories': calories, 'protein': protein, 'carbs': carbs, 'fats': fats};
  }

  Map<String, dynamic> mealResponse(Map<String, dynamic> body, {required bool isUpdate}) {
    return {
      'id': body['id'] as String? ?? 'fake-meal-id',
      'dishName': body['dishName'] as String? ?? 'Unknown Dish',
      'confidence': body['confidence'],
      'portionSize': body['portionSize'] as String? ?? 'medium',
      'foodRatio': body['foodRatio'],
      'plateDetected': body['plateDetected'],
      'estimatedGrams': body['estimatedGrams'] as num? ?? 100,
      'calories': body['calories'] as num? ?? 100,
      'protein': body['protein'] as num? ?? 0,
      'carbs': body['carbs'] as num? ?? 0,
      'fats': body['fats'] as num? ?? 0,
      'mealType': body['mealType'] as String? ?? 'lunch',
      'imageUrl': body['imageUrl'],
      'isManuallyAdjusted': isUpdate ? true : (body['isManuallyAdjusted'] as bool? ?? false),
      'loggedAt': DateTime.now().toIso8601String(),
    };
  }

  return MealService(
    baseUrl: 'http://localhost:5000',
    client: MockClient((request) async {
      if (delay > Duration.zero) await Future<void>.delayed(delay);

      switch (request.method) {
        case 'GET':
          if (request.url.path.endsWith('/history')) {
            return http.Response(jsonEncode({'meals': mealsList}), 200);
          }
          return http.Response(
            jsonEncode({'meals': mealsList, 'totals': totals()}),
            200,
          );
        case 'POST':
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({'meal': mealResponse(body, isUpdate: false)}),
            201,
          );
        case 'PATCH':
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({'meal': mealResponse(body, isUpdate: true)}),
            200,
          );
        default: // DELETE
          return http.Response(jsonEncode({'message': 'Meal deleted successfully'}), 200);
      }
    }),
  );
}

/// A [MealService] whose every call fails with [statusCode]/[message] —
/// for error-path tests.
MealService failingMealService({int statusCode = 500, String message = 'Server error'}) {
  return MealService(
    baseUrl: 'http://localhost:5000',
    client: MockClient((request) async {
      return http.Response(jsonEncode({'message': message}), statusCode);
    }),
  );
}

/// A [MealService] that records every `POST /api/meals` body in [bodies]
/// (failed ones too) and fails the calls whose 1-based number is in
/// [failCalls] with a 500 "Server error"; the rest save. For the "retry
/// after one item failed must not save the others twice" tests.
MealService flakyMealService(List<Map<String, dynamic>> bodies, {required Set<int> failCalls}) {
  return MealService(
    baseUrl: 'http://localhost:5000',
    client: MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      bodies.add(body);
      if (failCalls.contains(bodies.length)) {
        return http.Response(jsonEncode({'message': 'Server error'}), 500);
      }
      return http.Response(
        jsonEncode({
          'meal': {
            'id': '${bodies.length}',
            'dishName': body['dishName'],
            'portionSize': body['portionSize'],
            'estimatedGrams': body['estimatedGrams'],
            'calories': body['calories'],
            'protein': body['protein'],
            'carbs': body['carbs'],
            'fats': body['fats'],
            'mealType': body['mealType'],
            'isManuallyAdjusted': body['isManuallyAdjusted'] ?? false,
            'loggedAt': '2026-12-13T12:00:00.000Z',
          },
        }),
        201,
      );
    }),
  );
}

/// A [MealService] whose `POST /api/meals/analyze` returns a fixed,
/// high-confidence, ml_service-shaped JSON response ("aloo_mutter") —
/// override individual fields (e.g. `confidence`) via [response]. Used by
/// AnalyzingScreen tests (the Node-proxied analyze path).
MealService analyzeMealService({
  Map<String, dynamic>? response,
  Duration delay = Duration.zero,
}) {
  final body =
      response ??
      {
        // Same shape ml_service sends after Part C2: aloo_mutter, large
        // tier -> 1½ katori of 240 g = 360 g.
        'dish': 'aloo_mutter',
        'is_recognized': true,
        'weight_grams': 360.0,
        'calories': 396.0,
        'carbs': 46.8,
        'protein': 14.4,
        'fats': 18.0,
        'method_used': 'photo_suggested',
        'source': 'existing app value (reference_data.py)',
        'confidence': 92.4,
        'portion_size': 'large',
        'food_ratio': 0.34,
        'plate_detected': true,
        'portion_type': 'katori',
        'portion_suggestion': {'container': 'katori', 'amount': 1.5},
        'portion_units': {'katori': 240.0, 'plate': 480.0},
      };

  return MealService(
    baseUrl: 'http://localhost:5000',
    client: MockClient((request) async {
      if (delay > Duration.zero) await Future<void>.delayed(delay);
      return http.Response(jsonEncode(body), 200);
    }),
  );
}

/// A [MealService] whose `POST /api/meals/analyze` returns ml_service's
/// "other" (unrecognized) response shape.
MealService unrecognizedAnalyzeMealService({
  String message =
      "Yeh khana humari supported 46 dishes mein se nahi hai. Weight/calories "
      "estimate nahi ki ja sakti.",
  List<String>? suggestions,
}) {
  return MealService(
    baseUrl: 'http://localhost:5000',
    client: MockClient((request) async {
      return http.Response(
        jsonEncode({
          'dish': 'other',
          'is_recognized': false,
          'message': message,
          if (suggestions != null) 'suggestions': suggestions,
        }),
        200,
      );
    }),
  );
}

/// A [MealService] whose `POST /api/meals/analyze` returns a look-alike
/// result: a recognized dish flagged `low_confidence: true` with an
/// `alternative_dish`. Default: gulab_jamun @ 88%, alternative rasgulla.
MealService lowConfidenceAnalyzeMealService({
  String dish = 'gulab_jamun',
  double confidence = 88.0,
  String alternativeDish = 'rasgulla',
}) {
  return MealService(
    baseUrl: 'http://localhost:5000',
    client: MockClient((request) async {
      return http.Response(
        jsonEncode({
          'dish': dish,
          'is_recognized': true,
          'weight_grams': 45.0,
          'calories': 144.0,
          'carbs': 20.3,
          'protein': 1.8,
          'fats': 6.3,
          'method_used': 'photo_suggested',
          'source': 'existing app value (reference_data.py)',
          'confidence': confidence,
          'portion_size': 'medium',
          'food_ratio': 0.2,
          'plate_detected': false,
          'portion_type': 'pieces',
          'portion_suggestion': {'pieces': 1},
          'portion_units': {'piece': 45.0},
          'low_confidence': true,
          'alternative_dish': alternativeDish,
        }),
        200,
      );
    }),
  );
}

/// A [MealService] whose `POST /api/meals/analyze` returns a recognized
/// dish below the app's defensive floor (`minConfidenceForResult`, 40%):
/// bhindi @ 22%, no flag.
MealService uncertainAnalyzeMealService() {
  return analyzeMealService(
    response: {
      'dish': 'bhindi',
      'is_recognized': true,
      'weight_grams': 82.5,
      'calories': 107.3,
      'carbs': 8.3,
      'protein': 2.5,
      'fats': 6.6,
      'method_used': 'photo_suggested',
      'source': 'existing app value (reference_data.py)',
      'confidence': 22.0,
      'portion_size': 'small',
      'food_ratio': 0.1,
      'plate_detected': false,
      'portion_type': 'katori',
      'portion_suggestion': {'container': 'katori', 'amount': 0.5},
      'portion_units': {'katori': 165.0, 'plate': 330.0},
    },
  );
}

/// A [MealService] whose `POST /api/meals/analyze` fails with
/// [statusCode]/[detail] — matches ml_service's pass-through
/// `{"detail": "..."}` error shape (see backend/services/mlServiceClient.js).
MealService failingAnalyzeMealService({
  int statusCode = 500,
  String detail = 'Internal Server Error',
}) {
  return MealService(
    baseUrl: 'http://localhost:5000',
    client: MockClient((request) async {
      return http.Response(jsonEncode({'detail': detail}), statusCode);
    }),
  );
}
