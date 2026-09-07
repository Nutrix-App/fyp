import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:nutrix/models/insight.dart';
import 'package:nutrix/services/auth_service.dart';
import 'package:nutrix/services/insights_service.dart';

void main() {
  InsightsService serviceWith(MockClient client) =>
      InsightsService(client: client, baseUrl: 'http://localhost:5000');

  test('GETs /api/insights with the bearer token and parses the payload', () async {
    final client = MockClient((request) async {
      expect(request.method, 'GET');
      expect(request.url.toString(), 'http://localhost:5000/api/insights');
      expect(request.headers['Authorization'], 'Bearer jwt-token');

      return http.Response(
        jsonEncode({
          'insights': [
            {
              'id': 'protein-low',
              'type': 'suggestion',
              'nutrient': 'protein',
              'message': 'Low on protein today.',
            },
            {
              'id': 'calories-over',
              'type': 'warning',
              'nutrient': 'calories',
              'message': 'Over your calorie goal.',
            },
          ],
          'goals': {
            'calorieGoal': 2301,
            'carbsGoalG': 288,
            'proteinGoalG': 115,
            'fatsGoalG': 77,
          },
          'todayTotals': {'calories': 1800, 'protein': 60, 'carbs': 220, 'fats': 55},
          'generatedAt': '2026-09-08T10:00:00.000Z',
        }),
        200,
      );
    });

    final result = await serviceWith(client).getInsights(token: 'jwt-token');

    expect(result.insights, hasLength(2));
    expect(result.insights.first.id, 'protein-low');
    expect(result.insights.first.type, InsightType.suggestion);
    expect(result.insights[1].type, InsightType.warning);
    expect(result.goals!.calorieGoal, 2301);
    expect(result.goals!.proteinGoalG, 115);
    expect(result.todayTotals.calories, 1800);
    expect(result.isSetupIncomplete, isFalse);
  });

  test('parses a null goals payload (incomplete setup) without throwing', () async {
    final client = MockClient((request) async {
      return http.Response(
        jsonEncode({
          'insights': [
            {'id': 'setup-incomplete', 'type': 'prompt', 'nutrient': null, 'message': 'Finish setup.'},
          ],
          'goals': null,
          'todayTotals': {'calories': 0, 'protein': 0, 'carbs': 0, 'fats': 0},
        }),
        200,
      );
    });

    final result = await serviceWith(client).getInsights(token: 't');

    expect(result.goals, isNull);
    expect(result.isSetupIncomplete, isTrue);
    expect(result.insights.single.type, InsightType.prompt);
  });

  test('throws AuthException with the status code on a non-2xx response', () async {
    final client = MockClient((request) async {
      return http.Response(jsonEncode({'message': 'Not authorized, no token'}), 401);
    });

    expect(
      () => serviceWith(client).getInsights(token: 'bad'),
      throwsA(
        isA<AuthException>()
            .having((e) => e.statusCode, 'statusCode', 401)
            .having((e) => e.message, 'message', 'Not authorized, no token'),
      ),
    );
  });

  test('maps a network failure to a friendly AuthException', () async {
    final client = MockClient((request) async {
      throw http.ClientException('Connection refused');
    });

    expect(
      () => serviceWith(client).getInsights(token: 't'),
      throwsA(
        isA<AuthException>().having((e) => e.statusCode, 'statusCode', isNull),
      ),
    );
  });
}
