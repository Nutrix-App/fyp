import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../models/food_category.dart';
import '../models/manual_food.dart';
import 'auth_service.dart' show AuthException;

/// Manual Log's food list — `GET /api/foods/search` on the Node backend
/// (final_consolidated_dataset.xlsx, 2,488 foods). Same pattern as
/// MealService: injectable [http.Client], Bearer token, [AuthException]
/// with the HTTP status on failure.
class FoodService {
  FoodService({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUrl = baseUrl ?? ApiConfig.baseUrl;

  final http.Client _client;
  final String _baseUrl;

  /// Foods whose English or Roman Urdu name contains [query] (case
  /// ignored), best matches first, at most 30. An empty [query] returns
  /// the 46 photo dishes. With a [category] key: every food of that
  /// category (photo dishes first), or those matching [query].
  Future<List<ManualFood>> search({required String token, required String query, String? category}) async {
    final uri = Uri.parse('$_baseUrl/api/foods/search').replace(
      queryParameters: {'q': query, if (category != null) 'category': category},
    );
    final json = await _get(uri, token, 'Could not search foods.');
    final foods = json['foods'];
    if (foods is! List) {
      throw const AuthException('Unexpected server response. Please try again.');
    }
    return foods.map((f) => ManualFood.fromJson(f as Map<String, dynamic>)).toList();
  }

  /// The "Browse by category" grid — `GET /api/foods/categories`.
  Future<FoodCategories> categories({required String token}) async {
    final json = await _get(Uri.parse('$_baseUrl/api/foods/categories'), token, 'Could not load categories.');
    try {
      return FoodCategories.fromJson(json);
    } catch (_) {
      throw const AuthException('Unexpected server response. Please try again.');
    }
  }

  Future<Map<String, dynamic>> _get(Uri uri, String token, String fallback) async {
    late final http.Response response;
    try {
      response = await _client
          .get(uri, headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw const AuthException('The request timed out. Please try again.');
    } on http.ClientException {
      throw const AuthException(
        'Could not connect to the server. Check your connection and try again.',
      );
    }

    Map<String, dynamic> json;
    try {
      json = jsonDecode(response.body) as Map<String, dynamic>;
    } on FormatException {
      throw const AuthException('Unexpected server response. Please try again.');
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = json['message'];
      throw AuthException(
        message is String && message.isNotEmpty ? message : fallback,
        statusCode: response.statusCode,
      );
    }
    return json;
  }
}
