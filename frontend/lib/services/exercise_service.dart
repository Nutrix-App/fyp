import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../models/saved_exercise_progress.dart';
import 'auth_service.dart' show AuthException;

/// Saves the Exercise tab's progress on the Node backend
/// (`backend/routes/exerciseRoutes.js`) — challenges, custom plans and the
/// 30-day monthly plan. Same pattern as [InsightsService]: injectable
/// [http.Client], Bearer token, [AuthException] with the HTTP status.
/// Every call returns the whole saved progress.
class ExerciseService {
  ExerciseService({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUrl = baseUrl ?? ApiConfig.baseUrl;

  final http.Client _client;
  final String _baseUrl;

  Future<SavedExerciseProgress> getProgress({required String token}) =>
      _send('GET', '/api/exercise/progress', token: token);

  Future<SavedExerciseProgress> startChallenge({required String token, required String challengeId}) =>
      _send('POST', '/api/exercise/challenges/${Uri.encodeComponent(challengeId)}/start', token: token);

  Future<SavedExerciseProgress> completeChallengeDay({
    required String token,
    required String challengeId,
    required int day,
  }) => _send('POST', '/api/exercise/challenges/${Uri.encodeComponent(challengeId)}/days/$day', token: token);

  Future<SavedExerciseProgress> saveCustomPlan({required String token, required SavedCustomPlan plan}) =>
      _send('POST', '/api/exercise/custom-plans', token: token, body: plan.toJson());

  Future<SavedExerciseProgress> deleteCustomPlan({required String token, required String planId}) =>
      _send('DELETE', '/api/exercise/custom-plans/${Uri.encodeComponent(planId)}', token: token);

  Future<SavedExerciseProgress> saveMonthlyPlan({required String token, required SavedMonthlyPlan plan}) =>
      _send('PUT', '/api/exercise/monthly-plan', token: token, body: plan.toJson());

  Future<SavedExerciseProgress> _send(
    String method,
    String path, {
    required String token,
    Map<String, dynamic>? body,
  }) async {
    final request = http.Request(method, Uri.parse('$_baseUrl$path'))
      ..headers['Authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    late final http.Response response;
    try {
      response = await http.Response.fromStream(
        await _client.send(request).timeout(const Duration(seconds: 15)),
      );
    } on TimeoutException {
      throw const AuthException('The request timed out. Please try again.');
    } on http.ClientException {
      throw const AuthException(
        'Could not connect to the server. Check your connection and try again.',
      );
    }

    Map<String, dynamic> json;
    try {
      json = response.body.isEmpty ? const {} : jsonDecode(response.body) as Map<String, dynamic>;
    } on FormatException {
      throw const AuthException('Unexpected server response. Please try again.');
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return SavedExerciseProgress.fromJson(json);
    }
    throw AuthException(
      json['message'] as String? ?? 'Could not save your exercise progress. Please try again.',
      statusCode: response.statusCode,
    );
  }
}
