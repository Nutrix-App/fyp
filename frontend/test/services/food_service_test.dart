import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:nutrix/services/auth_service.dart' show AuthException;
import 'package:nutrix/services/food_service.dart';

void main() {
  FoodService serviceWith(MockClient client) =>
      FoodService(client: client, baseUrl: 'http://localhost:5000');

  test('GETs /api/foods/search with the query and Bearer token, and parses foods', () async {
    late http.Request sent;
    final service = serviceWith(
      MockClient((request) async {
        sent = request;
        return http.Response(
          jsonEncode({
            'foods': [
              {
                'id': 'abc',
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
            ],
          }),
          200,
        );
      }),
    );

    final foods = await service.search(token: 'tok', query: 'meethi lassi');

    expect(sent.method, 'GET');
    expect(sent.url.path, '/api/foods/search');
    expect(sent.url.queryParameters['q'], 'meethi lassi');
    expect(sent.headers['Authorization'], 'Bearer tok');
    expect(foods, hasLength(1));
    expect(foods.single.urduName, 'Meethi Lassi');
    expect(foods.single.calories, 65.0);
    expect(foods.single.source, 'Indian_Food_Nutrition_Processed');
  });

  test('a backend error becomes an AuthException with its message and status', () async {
    final service = serviceWith(
      MockClient((_) async => http.Response(jsonEncode({'message': 'Not authorized'}), 401)),
    );
    expect(
      () => service.search(token: 'tok', query: 'x'),
      throwsA(
        isA<AuthException>()
            .having((e) => e.message, 'message', 'Not authorized')
            .having((e) => e.statusCode, 'statusCode', 401),
      ),
    );
  });

  test('a network failure becomes a readable AuthException', () async {
    final service = serviceWith(
      MockClient((_) async => throw http.ClientException('Connection refused')),
    );
    expect(
      () => service.search(token: 'tok', query: 'x'),
      throwsA(isA<AuthException>().having((e) => e.message, 'message', contains('connect'))),
    );
  });

  test('a malformed response becomes an AuthException', () async {
    final service = serviceWith(MockClient((_) async => http.Response('not json', 200)));
    expect(() => service.search(token: 'tok', query: 'x'), throwsA(isA<AuthException>()));
  });
}
