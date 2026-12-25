import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/manual_food.dart';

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
/// Food Facts database and maps the result onto [ManualFood] — the same
/// shape Manual Log's food list uses (values per 100 g) — so a scanned
/// product goes straight into the Manual Log cart, measured in grams. It
/// has no id: it is not in the food list.
///
/// Results are cached locally (`shared_preferences`, already a project
/// dependency) so re-scanning the same barcode is instant and doesn't
/// re-hit the network.
class BarcodeService {
  BarcodeService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  // v3: v2 could hold 0-kcal entries for products whose calories Open Food
  // Facts doesn't list; those are never cached now, so start fresh.
  static const _cacheKeyPrefix = 'barcode_cache_v3_';

  /// Returns the matched [ManualFood], or `null` if the barcode isn't a
  /// known/food product (Open Food Facts `status == 0`, no product name,
  /// or no nutrient data at all — treated the same as "not found" per the
  /// task's explicit non-food handling).
  Future<ManualFood?> lookup(String barcode) async {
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

    final food = _scanned(
      name: name,
      calories: caloriesPer100g(nutrientsMap) ?? 0,
      carbs: numberOr0(nutrientsMap['carbohydrates_100g']),
      protein: numberOr0(nutrientsMap['proteins_100g']),
      fats: numberOr0(nutrientsMap['fat_100g']),
    );

    await _writeCache(barcode, food);
    return food;
  }

  Future<ManualFood?> _readCache(String barcode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_cacheKeyPrefix$barcode');
      if (raw == null) return null;
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return _scanned(
        name: map['name'] as String,
        calories: (map['calories'] as num).toDouble(),
        carbs: (map['carbs'] as num).toDouble(),
        protein: (map['protein'] as num).toDouble(),
        fats: (map['fats'] as num).toDouble(),
      );
    } catch (_) {
      // A corrupted/old-shape cache entry should never break a fresh
      // lookup — just fall through and re-fetch.
      return null;
    }
  }

  Future<void> _writeCache(String barcode, ManualFood food) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        '$_cacheKeyPrefix$barcode',
        jsonEncode({
          'name': food.dishName,
          'calories': food.calories,
          'carbs': food.carbs,
          'protein': food.protein,
          'fats': food.fats,
        }),
      );
    } catch (_) {
      // Caching is a nice-to-have — a write failure shouldn't surface.
    }
  }

  /// kcal per 100 g from Open Food Facts' nutriments, or null when the
  /// product lists no energy at all. Some products give it only in kJ
  /// (1 kcal = 4.184 kJ).
  static double? caloriesPer100g(Map<String, dynamic> nutriments) {
    double? number(String key) {
      final v = nutriments[key];
      if (v is num) return v.toDouble();
      if (v is String) return double.tryParse(v);
      return null;
    }

    final kcal = number('energy-kcal_100g');
    if (kcal != null) return kcal;
    final kj = number('energy-kj_100g') ?? number('energy_100g');
    if (kj != null) return double.parse((kj / 4.184).toStringAsFixed(1));
    return null;
  }

  static ManualFood _scanned({
    required String name,
    required double calories,
    required double carbs,
    required double protein,
    required double fats,
  }) => ManualFood(
    dishName: name,
    urduName: name,
    calories: calories,
    carbs: carbs,
    protein: protein,
    fats: fats,
    source: 'Open Food Facts',
  );
}
