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
        'dish': 'aloo_mutter',
        'is_recognized': true,
        'weight_grams': 250,
        'calories': 275.0,
        'carbs': 32.5,
        'protein': 10.0,
        'fats': 12.5,
        'method_used': 'plate_calibrated',
        'source': 'secondary_estimate',
        'confidence': 92.4,
        'portion_size': 'large',
        'food_ratio': 0.34,
        'plate_detected': true,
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
      "Yeh khana humari supported 10 dishes mein se nahi hai. Weight/calories "
      "estimate nahi ki ja sakti.",
}) {
  return MealService(
    baseUrl: 'http://localhost:5000',
    client: MockClient((request) async {
      return http.Response(
        jsonEncode({'dish': 'other', 'is_recognized': false, 'message': message}),
        200,
      );
    }),
  );
}

/// A [MealService] whose `POST /api/meals/analyze` returns a recognized
/// dish flagged `low_confidence: true`. Default: gulab_jamun @ 44%.
MealService lowConfidenceAnalyzeMealService({
  String dish = 'gulab_jamun',
  double confidence = 44.0,
}) {
  return MealService(
    baseUrl: 'http://localhost:5000',
    client: MockClient((request) async {
      return http.Response(
        jsonEncode({
          'dish': dish,
          'is_recognized': true,
          'weight_grams': 65,
          'calories': 208.0,
          'carbs': 29.3,
          'protein': 2.6,
          'fats': 9.1,
          'method_used': 'estimated',
          'source': 'secondary_estimate',
          'confidence': confidence,
          'portion_size': 'medium',
          'food_ratio': 0.2,
          'plate_detected': false,
          'low_confidence': true,
        }),
        200,
      );
    }),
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
