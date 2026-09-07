import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:nutrix/services/insights_service.dart';

/// An [InsightsService] whose `GET /api/insights` returns a canned
/// payload — good enough for widget tests that just need the provider to
/// resolve. For parsing/error-shape coverage, see
/// test/services/insights_service_test.dart.
InsightsService fakeInsightsService({
  List<Map<String, dynamic>>? insights,
  Object? goals = const {
    'calorieGoal': 2000,
    'carbsGoalG': 250,
    'proteinGoalG': 100,
    'fatsGoalG': 67,
  },
  Map<String, dynamic> todayTotals = const {
    'calories': 0,
    'protein': 0,
    'carbs': 0,
    'fats': 0,
  },
  Duration delay = Duration.zero,
}) {
  final list = insights ??
      const [
        {
          'id': 'protein-low',
          'type': 'suggestion',
          'nutrient': 'protein',
          'message':
              "You're low on protein today (30g of 100g). Add a protein "
                  'source like chicken, lentils (daal), eggs or yogurt.',
        },
      ];

  return InsightsService(
    baseUrl: 'http://localhost:5000',
    client: MockClient((request) async {
      if (delay > Duration.zero) await Future<void>.delayed(delay);
      return http.Response(
        jsonEncode({
          'insights': list,
          'goals': goals,
          'todayTotals': todayTotals,
          'generatedAt': DateTime.now().toIso8601String(),
        }),
        200,
      );
    }),
  );
}

/// An [InsightsService] whose every call fails with [statusCode]/[message].
InsightsService failingInsightsService({
  int statusCode = 500,
  String message = 'Server error',
}) {
  return InsightsService(
    baseUrl: 'http://localhost:5000',
    client: MockClient(
      (request) async => http.Response(jsonEncode({'message': message}), statusCode),
    ),
  );
}
