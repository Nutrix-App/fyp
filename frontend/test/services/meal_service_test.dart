import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:nutrix/services/auth_service.dart';
import 'package:nutrix/services/meal_service.dart';

void main() {
  MealService serviceWith(MockClient client) =>
      MealService(client: client, baseUrl: 'http://localhost:5000');

  group('logMeal', () {
    test('POSTs the full payload and parses the response', () async {
      final client = MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.toString(), 'http://localhost:5000/api/meals');
        expect(request.headers['Authorization'], 'Bearer jwt-token');

        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body, {
          'dishName': 'Chicken Biryani',
          'portionSize': 'medium',
          'estimatedGrams': 300.0,
          'calories': 495.0,
          'protein': 27.0,
          'carbs': 60.0,
          'fats': 18.0,
          'confidence': 92.4,
          'foodRatio': 0.22,
          'plateDetected': true,
          'mealType': 'lunch',
          'isManuallyAdjusted': false,
        });

        return http.Response(
          jsonEncode({
            'meal': {
              'id': '1',
              'dishName': 'Chicken Biryani',
              'confidence': 92.4,
              'portionSize': 'medium',
              'foodRatio': 0.22,
              'plateDetected': true,
              'estimatedGrams': 300,
              'calories': 495,
              'protein': 27,
              'carbs': 60,
              'fats': 18,
              'mealType': 'lunch',
              'imageUrl': null,
              'isManuallyAdjusted': false,
              'loggedAt': '2026-08-20T12:00:00.000Z',
            },
          }),
          201,
        );
      });

      final meal = await serviceWith(client).logMeal(
        token: 'jwt-token',
        dishName: 'Chicken Biryani',
        portionSize: 'medium',
        estimatedGrams: 300,
        calories: 495,
        protein: 27,
        carbs: 60,
        fats: 18,
        confidence: 92.4,
        foodRatio: 0.22,
        plateDetected: true,
        mealType: 'lunch',
        isManuallyAdjusted: false,
      );

      expect(meal.id, '1');
      expect(meal.dishName, 'Chicken Biryani');
      expect(meal.portionSize, 'medium');
      expect(meal.plateDetected, isTrue);
      expect(meal.isManuallyAdjusted, isFalse);
    });

    test('throws a field-specific message on a 400 validation failure', () async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'message': 'Validation failed',
            'errors': [
              {'msg': 'portionSize must be small, medium, or large', 'path': 'portionSize'},
            ],
          }),
          400,
        );
      });

      expect(
        () => serviceWith(client).logMeal(
          token: 'jwt-token',
          dishName: 'X',
          portionSize: 'huge',
          estimatedGrams: 100,
          calories: 100,
          mealType: 'lunch',
        ),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            'portionSize must be small, medium, or large',
          ),
        ),
      );
    });

    test('throws with statusCode 401 on an invalid token', () async {
      final client = MockClient((request) async {
        return http.Response(jsonEncode({'message': 'Not authorized, invalid token'}), 401);
      });

      expect(
        () => serviceWith(client).logMeal(
          token: 'bad-token',
          dishName: 'X',
          portionSize: 'small',
          estimatedGrams: 100,
          calories: 100,
          mealType: 'lunch',
        ),
        throwsA(isA<AuthException>().having((e) => e.statusCode, 'statusCode', 401)),
      );
    });
  });

  group('getMealsForDate', () {
    test('defaults to no date param and parses meals + totals', () async {
      final client = MockClient((request) async {
        expect(request.url.toString(), 'http://localhost:5000/api/meals');
        return http.Response(
          jsonEncode({
            'meals': [
              {
                'id': '1',
                'dishName': 'Bhindi',
                'confidence': null,
                'portionSize': 'small',
                'foodRatio': null,
                'plateDetected': null,
                'estimatedGrams': 100,
                'calories': 130,
                'protein': 3,
                'carbs': 10,
                'fats': 8,
                'mealType': 'dinner',
                'imageUrl': null,
                'isManuallyAdjusted': false,
                'loggedAt': '2026-08-20T12:00:00.000Z',
              },
            ],
            'totals': {'calories': 130, 'protein': 3, 'carbs': 10, 'fats': 8},
          }),
          200,
        );
      });

      final result = await serviceWith(client).getMealsForDate(token: 'jwt-token');

      expect(result.meals, hasLength(1));
      expect(result.meals.first.dishName, 'Bhindi');
      expect(result.totals.calories, 130);
      expect(result.totals.protein, 3);
    });

    test('passes an explicit date as a query param', () async {
      final client = MockClient((request) async {
        expect(request.url.toString(), 'http://localhost:5000/api/meals?date=2026-08-19');
        return http.Response(jsonEncode({'meals': [], 'totals': {}}), 200);
      });

      final result = await serviceWith(
        client,
      ).getMealsForDate(token: 'jwt-token', date: '2026-08-19');
      expect(result.meals, isEmpty);
      expect(result.totals.calories, 0);
    });

    test('throws on a network failure', () async {
      final client = MockClient((request) async {
        throw http.ClientException('Connection refused');
      });

      expect(
        () => serviceWith(client).getMealsForDate(token: 'jwt-token'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            contains('Could not connect to the server'),
          ),
        ),
      );
    });
  });

  group('deleteMeal', () {
    test('sends DELETE to the right path', () async {
      final client = MockClient((request) async {
        expect(request.method, 'DELETE');
        expect(request.url.toString(), 'http://localhost:5000/api/meals/abc123');
        expect(request.headers['Authorization'], 'Bearer jwt-token');
        return http.Response(jsonEncode({'message': 'Meal deleted successfully'}), 200);
      });

      await serviceWith(client).deleteMeal(token: 'jwt-token', id: 'abc123');
      // Reaching here without throwing is the success signal.
    });

    test('throws "Meal not found" on 404 (someone else\'s meal)', () async {
      final client = MockClient((request) async {
        return http.Response(jsonEncode({'message': 'Meal not found'}), 404);
      });

      expect(
        () => serviceWith(client).deleteMeal(token: 'jwt-token', id: 'not-mine'),
        throwsA(isA<AuthException>().having((e) => e.message, 'message', 'Meal not found')),
      );
    });
  });

  group('updateMeal', () {
    test('PATCHes only the provided fields and parses the response', () async {
      final client = MockClient((request) async {
        expect(request.method, 'PATCH');
        expect(request.url.toString(), 'http://localhost:5000/api/meals/abc123');

        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body, {'dishName': 'Aloo Mutter', 'calories': 110.0});

        return http.Response(
          jsonEncode({
            'meal': {
              'id': 'abc123',
              'dishName': 'Aloo Mutter',
              'confidence': null,
              'portionSize': 'small',
              'foodRatio': null,
              'plateDetected': null,
              'estimatedGrams': 100,
              'calories': 110,
              'protein': 4,
              'carbs': 13,
              'fats': 5,
              'mealType': 'breakfast',
              'imageUrl': null,
              'isManuallyAdjusted': true,
              'loggedAt': '2026-08-20T12:00:00.000Z',
            },
          }),
          200,
        );
      });

      final meal = await serviceWith(
        client,
      ).updateMeal(token: 'jwt-token', id: 'abc123', dishName: 'Aloo Mutter', calories: 110);

      expect(meal.dishName, 'Aloo Mutter');
      expect(meal.isManuallyAdjusted, isTrue);
    });

    test('throws "Meal not found" on 404', () async {
      final client = MockClient((request) async {
        return http.Response(jsonEncode({'message': 'Meal not found'}), 404);
      });

      expect(
        () => serviceWith(client).updateMeal(token: 'jwt-token', id: 'not-mine', calories: 999),
        throwsA(isA<AuthException>().having((e) => e.message, 'message', 'Meal not found')),
      );
    });
  });

  group('analyzePhoto', () {
    final fakeImageBytes = Uint8List.fromList([1, 2, 3, 4, 5]);

    test('POSTs a multipart request to /api/meals/analyze and parses the full response', () async {
      final client = MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.toString(), 'http://localhost:5000/api/meals/analyze');
        expect(request.headers['Authorization'], 'Bearer jwt-token');
        expect(request.headers['content-type'], contains('multipart/form-data'));
        expect(request.bodyBytes, isNotEmpty);
        expect(utf8.decode(request.bodyBytes), contains('name="photo"'));

        return http.Response(
          jsonEncode({
            'dish': 'aloo_mutter',
            'is_recognized': true,
            'weight_grams': 250,
            'calories': 275.0,
            'carbs': 32.5,
            'protein': 10.0,
            'fats': 12.5,
            'method_used': 'plate_calibrated',
            'source': 'secondary_estimate',
            'confidence': 99.6,
            'portion_size': 'large',
            'food_ratio': 0.3424,
            'plate_detected': true,
          }),
          200,
        );
      });

      final result = await serviceWith(
        client,
      ).analyzePhoto(token: 'jwt-token', imageBytes: fakeImageBytes);

      expect(result.dish, 'aloo_mutter');
      expect(result.weightGrams, 250);
      expect(result.calories, 275.0);
      expect(result.confidence, 99.6);
      expect(result.portionSize, 'large');
      expect(result.plateDetected, isTrue);
    });

    test('throws the ml_service "detail" message on a pass-through 422 (no food)', () async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'detail': 'No food detected in this photo. Please take a clear photo of a plate of food.',
          }),
          422,
        );
      });

      expect(
        () => serviceWith(client).analyzePhoto(token: 'jwt-token', imageBytes: fakeImageBytes),
        throwsA(
          isA<AuthException>()
              .having(
                (e) => e.message,
                'message',
                'No food detected in this photo. Please take a clear photo of a plate of food.',
              )
              .having((e) => e.statusCode, 'statusCode', 422),
        ),
      );
    });

    test('throws Node\'s own "message" on a 503 (ml_service unreachable)', () async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({'message': 'Could not reach the analysis service. Please try again in a moment.'}),
          503,
        );
      });

      expect(
        () => serviceWith(client).analyzePhoto(token: 'jwt-token', imageBytes: fakeImageBytes),
        throwsA(
          isA<AuthException>()
              .having(
                (e) => e.message,
                'message',
                'Could not reach the analysis service. Please try again in a moment.',
              )
              .having((e) => e.statusCode, 'statusCode', 503),
        ),
      );
    });

    test('throws "Unauthorized" on a 401 (no/expired token)', () async {
      final client = MockClient((request) async {
        return http.Response(jsonEncode({'message': 'Unauthorized'}), 401);
      });

      expect(
        () => serviceWith(client).analyzePhoto(token: 'bad-token', imageBytes: fakeImageBytes),
        throwsA(isA<AuthException>().having((e) => e.statusCode, 'statusCode', 401)),
      );
    });

    test('throws a connection-error message on a network failure (backend down)', () async {
      final client = MockClient((request) async {
        throw http.ClientException('Connection refused');
      });

      expect(
        () => serviceWith(client).analyzePhoto(token: 'jwt-token', imageBytes: fakeImageBytes),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            contains('Could not reach the server'),
          ),
        ),
      );
    });
  });
}
