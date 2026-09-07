import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../models/insight.dart';
import 'auth_service.dart' show AuthException;

/// Talks to the Node/Express insights API (`backend/routes/insightsRoutes.js`)
/// — same injectable-[http.Client], `AuthException`-with-`statusCode`,
/// Bearer-token pattern as [AuthService]/[MealService].
///
/// `GET /api/insights` takes no params: the whole response is derived
/// server-side from the authenticated user's own profile + meal logs.
class InsightsService {
  InsightsService({http.Client? client, String? baseUrl})
      : _client = client ?? http.Client(),
        _baseUrl = baseUrl ?? ApiConfig.baseUrl;

  final http.Client _client;
  final String _baseUrl;

  Future<InsightsResult> getInsights({required String token}) async {
    final uri = Uri.parse('$_baseUrl/api/insights');

    http.Response response;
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
      json = response.body.isEmpty
          ? const {}
          : jsonDecode(response.body) as Map<String, dynamic>;
    } on FormatException {
      throw const AuthException('Unexpected server response. Please try again.');
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return InsightsResult.fromJson(json);
    }

    throw AuthException(
      json['message'] as String? ?? 'Could not load insights. Please try again.',
      statusCode: response.statusCode,
    );
  }
}
