import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../config/app_info.dart';
import 'auth_service.dart' show AuthException;

/// What a Help & Support message is about (`category` on the backend).
enum SupportCategory {
  problem('problem', 'Problem'),
  question('question', 'Question'),
  feedback('feedback', 'Feedback');

  const SupportCategory(this.apiValue, this.label);
  final String apiValue;
  final String label;
}

/// `POST /api/support` — the backend emails the message to the NutriX team
/// (reply goes to the user's own email). Same pattern as the other services:
/// injectable [http.Client], Bearer token, [AuthException] with the status.
class SupportService {
  SupportService({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUrl = baseUrl ?? ApiConfig.baseUrl;

  final http.Client _client;
  final String _baseUrl;

  /// The phone/browser, sent with the message to help find the problem.
  static String get platformName => kIsWeb ? 'web' : defaultTargetPlatform.name;

  /// Returns the backend's thank-you message.
  Future<String> send({required String token, required SupportCategory category, required String message}) async {
    late final http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse('$_baseUrl/api/support'),
            headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
            body: jsonEncode({
              'category': category.apiValue,
              'message': message,
              'appVersion': appVersion,
              'platform': platformName,
            }),
          )
          .timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw const AuthException('The request timed out. Please try again.');
    } on http.ClientException {
      throw const AuthException('Could not connect to the server. Check your connection and try again.');
    }

    Map<String, dynamic> json;
    try {
      json = response.body.isEmpty ? const {} : jsonDecode(response.body) as Map<String, dynamic>;
    } on FormatException {
      throw const AuthException('Unexpected server response. Please try again.');
    }

    if (response.statusCode == 200) {
      return json['message'] as String? ?? 'Thanks! We got your message.';
    }
    final errors = json['errors'];
    final firstError = errors is List && errors.isNotEmpty && errors.first is Map ? errors.first['msg'] : null;
    throw AuthException(
      (firstError as String?) ?? (json['message'] as String?) ?? 'Could not send your message. Please try again.',
      statusCode: response.statusCode,
    );
  }
}
