import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:nutrix/services/barcode_service.dart';

void main() {
  BarcodeService serviceWith(MockClient client) => BarcodeService(client: client);

  test('maps a found product onto ManualFood, defaulting missing macros to 0', () async {
    final client = MockClient((request) async {
      expect(
        request.url.toString(),
        'https://world.openfoodfacts.org/api/v0/product/1234567890123.json',
      );
      return http.Response(
        jsonEncode({
          'status': 1,
          'product': {
            'product_name': 'Test Cereal Bar',
            'nutriments': {
              'energy-kcal_100g': 420,
              'proteins_100g': 6.5,
              'carbohydrates_100g': 60,
              // fat_100g deliberately omitted -> should default to 0
            },
          },
        }),
        200,
      );
    });

    final food = await serviceWith(client).lookup('1234567890123');

    expect(food, isNotNull);
    expect(food!.dishName, 'Test Cereal Bar');
    expect(food.urduName, 'Test Cereal Bar');
    expect(food.id, isNull); // not in the food list
    expect(food.nutrixKey, isNull);
    expect(food.source, 'Open Food Facts');
    expect(food.calories, 420);
    expect(food.protein, 6.5);
    expect(food.carbs, 60);
    expect(food.fats, 0); // missing field, defaulted, no crash
  });

  test('status == 0 (not found) returns null', () async {
    final client = MockClient((request) async {
      return http.Response(jsonEncode({'status': 0}), 200);
    });

    expect(await serviceWith(client).lookup('0000000000000'), isNull);
  });

  test('a product with no name is treated as not found', () async {
    final client = MockClient((request) async {
      return http.Response(
        jsonEncode({
          'status': 1,
          'product': {'nutriments': {'energy-kcal_100g': 100}},
        }),
        200,
      );
    });

    expect(await serviceWith(client).lookup('1111111111111'), isNull);
  });

  test('a product with no nutrient data at all is treated as not-food/not-found', () async {
    final client = MockClient((request) async {
      return http.Response(
        jsonEncode({
          'status': 1,
          'product': {'product_name': 'Some Non-Food Item'},
        }),
        200,
      );
    });

    expect(await serviceWith(client).lookup('2222222222222'), isNull);
  });

  test('a network failure throws a readable BarcodeLookupException', () async {
    final client = MockClient((request) async {
      throw http.ClientException('Connection refused');
    });

    expect(
      () => serviceWith(client).lookup('3333333333333'),
      throwsA(
        isA<BarcodeLookupException>().having(
          (e) => e.message,
          'message',
          contains('Could not reach'),
        ),
      ),
    );
  });

  test('a malformed JSON response throws a readable BarcodeLookupException', () async {
    final client = MockClient((request) async {
      return http.Response('not json', 200);
    });

    expect(
      () => serviceWith(client).lookup('4444444444444'),
      throwsA(isA<BarcodeLookupException>()),
    );
  });

  group('caloriesPer100g', () {
    test('uses kcal when Open Food Facts has it', () {
      expect(BarcodeService.caloriesPer100g({'energy-kcal_100g': 536, 'energy_100g': 2243}), 536);
    });

    test('falls back to kJ, turned into kcal', () {
      expect(BarcodeService.caloriesPer100g({'energy-kj_100g': 2243}), closeTo(536.1, 0.05));
      expect(BarcodeService.caloriesPer100g({'energy_100g': '418.4'}), 100);
    });

    test('null when the product lists no energy at all', () {
      expect(BarcodeService.caloriesPer100g({'added-sugars_100g': 0}), isNull);
    });
  });
}
