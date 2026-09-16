import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/dummy_food_data.dart';

/// Thrown for genuine lookup failures (network/timeout/malformed response)
/// — distinct from "product not found", which is a normal `null` return,
/// not an exception.
class BarcodeLookupException implements Exception {
  const BarcodeLookupException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Looks up a scanned barcode against the free, no-API-key-required Open
/// Food Facts database and maps the result onto [DummyFood] — the same
/// shape Manual Log already uses — so a scanned product slots straight
/// into the existing cart/portion-size machinery with no new model.
///
/// Results are cached locally (`shared_preferences`, already a project
/// dependency) so re-scanning the same barcode is instant and doesn't
/// re-hit the network.
class BarcodeService {
  BarcodeService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const _cacheKeyPrefix = 'barcode_cache_v1_';

  /// Returns the matched [DummyFood], or `null` if the barcode isn't a
  /// known/food product (Open Food Facts `status == 0`, no product name,
  /// or no nutrient data at all — treated the same as "not found" per the
  /// task's explicit non-food handling).
  Future<DummyFood?> lookup(String barcode) async {
    final cached = await _readCache(barcode);
    if (cached != null) return cached;

    final uri = Uri.parse('https://world.openfoodfacts.org/api/v0/product/$barcode.json');
    http.Response response;
    try {
      response = await _client.get(uri).timeout(const Duration(seconds: 10));
    } on TimeoutException {
      throw const BarcodeLookupException(
        'The barcode lookup timed out. Please check your connection and try again.',
      );
    } on http.ClientException {
      throw const BarcodeLookupException(
        'Could not reach the barcode database. Please check your connection.',
      );
    }

    Map<String, dynamic> json;
    try {
      json = jsonDecode(response.body) as Map<String, dynamic>;
    } on FormatException {
      throw const BarcodeLookupException('Unexpected response from the barcode database.');
    }

    if (json['status'] != 1) return null; // OFF's own "not found" signal

    final product = json['product'];
    if (product is! Map<String, dynamic>) return null;

    final name = (product['product_name'] as String?)?.trim();
    if (name == null || name.isEmpty) return null;

    final nutriments = product['nutriments'];
    final nutrientsMap = nutriments is Map<String, dynamic> ? nutriments : const <String, dynamic>{};
    // No nutrient data at all almost always means a non-food entry
    // (cosmetics/household items occasionally show up in OFF) — treat the
    // same as "not found" rather than logging a 0-calorie "food".
    if (nutrientsMap.isEmpty) return null;

    double numberOr0(dynamic value) => value is num ? value.toDouble() : 0;

    final food = DummyFood(
      name: name,
      category: 'Scanned',
      emoji: '📦',
      caloriesPer100g: numberOr0(nutrientsMap['energy-kcal_100g']).round(),
      carbsPer100g: numberOr0(nutrientsMap['carbohydrates_100g']),
      proteinPer100g: numberOr0(nutrientsMap['proteins_100g']),
      fatsPer100g: numberOr0(nutrientsMap['fat_100g']),
      portionUnit: 'serving',
      gramsPerPortion: 100,
    );

    await _writeCache(barcode, food);
    return food;
  }

  Future<DummyFood?> _readCache(String barcode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_cacheKeyPrefix$barcode');
      if (raw == null) return null;
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return DummyFood(
        name: map['name'] as String,
        category: 'Scanned',
        emoji: '📦',
        caloriesPer100g: map['caloriesPer100g'] as int,
        carbsPer100g: (map['carbsPer100g'] as num).toDouble(),
        proteinPer100g: (map['proteinPer100g'] as num).toDouble(),
        fatsPer100g: (map['fatsPer100g'] as num).toDouble(),
        portionUnit: 'serving',
        gramsPerPortion: 100,
      );
    } catch (_) {
      // A corrupted/old-shape cache entry should never break a fresh
      // lookup — just fall through and re-fetch.
      return null;
    }
  }

  Future<void> _writeCache(String barcode, DummyFood food) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        '$_cacheKeyPrefix$barcode',
        jsonEncode({
          'name': food.name,
          'caloriesPer100g': food.caloriesPer100g,
          'carbsPer100g': food.carbsPer100g,
          'proteinPer100g': food.proteinPer100g,
          'fatsPer100g': food.fatsPer100g,
        }),
      );
    } catch (_) {
      // Caching is a nice-to-have — a write failure shouldn't surface.
    }
  }
}
