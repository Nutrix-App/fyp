import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';

/// Thrown for any auth/user-API failure — [message] is always safe to show
/// directly to the user (either the backend's own error message, e.g.
/// "Invalid email or password", or a generic fallback for network/parsing
/// failures).
///
/// [statusCode] is the HTTP status when the server actually responded
/// (`null` for network/timeout/parse failures, where there was no
/// response to take a status from) — lets callers distinguish "server
/// said no" (e.g. 401 = token definitely invalid) from "couldn't reach
/// the server" (transient, don't act on it as if the token were bad).
class AuthException implements Exception {
  const AuthException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Successful signup/login response — mirrors authController.js's
/// `{ token, user: { id, name, email, isSetupComplete } }` shape.
class AuthResponse {
  const AuthResponse({
    required this.token,
    required this.userId,
    required this.name,
    required this.email,
    required this.isSetupComplete,
  });

  final String token;
  final String userId;
  final String name;
  final String email;
  final bool isSetupComplete;

  factory AuthResponse.fromJson(Map<String, dynamic> json) {
    final user = json['user'] as Map<String, dynamic>? ?? const {};
    return AuthResponse(
      token: json['token'] as String? ?? '',
      userId: user['id']?.toString() ?? '',
      name: user['name'] as String? ?? '',
      email: user['email'] as String? ?? '',
      isSetupComplete: user['isSetupComplete'] as bool? ?? false,
    );
  }
}

/// Talks to the Node/Express auth API (`backend/routes/authRoutes.js`).
/// Takes an injectable [http.Client] so tests can supply a
/// `package:http/testing.dart` `MockClient` instead of hitting the network.
class AuthService {
  AuthService({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUrl = baseUrl ?? ApiConfig.baseUrl;

  final http.Client _client;
  final String _baseUrl;

  Future<AuthResponse> signup({
    required String name,
    required String email,
    required String password,
  }) async {
    final json = await _post('/api/auth/signup', {
      'name': name,
      'email': email,
      'password': password,
    });
    return AuthResponse.fromJson(json);
  }

  Future<AuthResponse> login({required String email, required String password}) async {
    final json = await _post('/api/auth/login', {'email': email, 'password': password});
    return AuthResponse.fromJson(json);
  }

  /// [idToken] (Android/iOS) or [accessToken] (web) comes from
  /// `GoogleAuthService.signIn()` — the backend checks either against the same
  /// Web Client ID (`ApiConfig.googleWebClientId`) that produced it.
  Future<AuthResponse> googleSignIn({String? idToken, String? accessToken}) async {
    assert(idToken != null || accessToken != null, 'idToken or accessToken is needed');
    final json = await _post('/api/auth/google-signin', {
      if (idToken != null) 'idToken': idToken,
      if (idToken == null && accessToken != null) 'accessToken': accessToken,
    });
    return AuthResponse.fromJson(json);
  }

  /// Backend always responds 200 with a generic message (doesn't reveal
  /// whether the email is registered) — see authController.js's
  /// forgotPassword.
  Future<String> forgotPassword({required String email}) async {
    final json = await _post('/api/auth/forgot-password', {'email': email});
    return json['message'] as String? ?? 'If that email is registered, an OTP has been sent';
  }

  Future<String> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
  }) async {
    final json = await _post('/api/auth/reset-password', {
      'email': email,
      'otp': otp,
      'newPassword': newPassword,
    });
    return json['message'] as String? ?? 'Password reset successful';
  }

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body) async {
    late final http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse('$_baseUrl$path'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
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
      return json;
    }

    throw AuthException(_errorMessage(json), statusCode: response.statusCode);
  }

  /// validateRequest.js returns `{ message: 'Validation failed', errors: [...] }`
  /// for 400s — surface the first field-specific message when present,
  /// since "Validation failed" alone isn't actionable. Every other error
  /// path (401/409/429/500) already has a direct, user-facing `message`.
  String _errorMessage(Map<String, dynamic> json) {
    final errors = json['errors'];
    if (errors is List && errors.isNotEmpty) {
      final first = errors.first;
      if (first is Map && first['msg'] is String) {
        return first['msg'] as String;
      }
    }
    return json['message'] as String? ?? 'Something went wrong. Please try again.';
  }
}
