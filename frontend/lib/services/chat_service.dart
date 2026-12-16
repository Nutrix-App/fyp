import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../models/chat.dart';
import 'auth_service.dart' show AuthException;

/// Talks to the Node/Express NutriBot chat API (`backend/routes/chatRoutes.js`)
/// — same injectable-[http.Client], `AuthException`-with-`statusCode`,
/// Bearer-token pattern as [MealService]/[InsightsService].
class ChatService {
  ChatService({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUrl = baseUrl ?? ApiConfig.baseUrl;

  final http.Client _client;
  final String _baseUrl;

  /// Sends one message. Pass [conversationId] to continue a thread; omit it
  /// to start a new one (the returned id is the new thread's).
  Future<ChatSendResult> sendMessage({
    required String token,
    required String message,
    String? conversationId,
    Map<String, dynamic>? workout,
  }) async {
    final json = await _send(
      'POST',
      '/api/chat',
      token: token,
      body: {
        'message': message,
        if (conversationId != null) 'conversationId': conversationId,
        'workout': ?workout,
      },
    );
    return ChatSendResult.fromJson(json);
  }

  Future<List<ChatConversationSummary>> listConversations({required String token}) async {
    final json = await _send('GET', '/api/chat/conversations', token: token);
    final list = json['conversations'] as List<dynamic>? ?? const [];
    return list
        .map((c) => ChatConversationSummary.fromJson(c as Map<String, dynamic>))
        .toList();
  }

  Future<ChatConversationDetail> getConversation({
    required String token,
    required String id,
  }) async {
    final json = await _send('GET', '/api/chat/conversations/$id', token: token);
    return ChatConversationDetail.fromJson(json['conversation'] as Map<String, dynamic>);
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    required String token,
    Map<String, dynamic>? body,
  }) async {
    final headers = {'Content-Type': 'application/json', 'Authorization': 'Bearer $token'};
    final uri = Uri.parse('$_baseUrl$path');

    late final http.Response response;
    try {
      final Future<http.Response> future = method == 'GET'
          ? _client.get(uri, headers: headers)
          : _client.post(uri, headers: headers, body: jsonEncode(body ?? const {}));
      // NutriBot makes two Gemini calls server-side, so allow more headroom
      // than the other services' 15s.
      response = await future.timeout(const Duration(seconds: 90));
    } on TimeoutException {
      throw const AuthException('NutriBot took too long to respond. Please try again.');
    } on http.ClientException {
      throw const AuthException(
        'Could not reach NutriBot. Check your connection and try again.',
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
      return json;
    }

    throw AuthException(
      json['message'] as String? ?? 'NutriBot could not respond. Please try again.',
      statusCode: response.statusCode,
    );
  }
}
