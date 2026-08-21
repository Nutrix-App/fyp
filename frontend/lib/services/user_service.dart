import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import 'auth_service.dart' show AuthException;

/// Mirrors the `user` object `backend/controllers/userController.js`
/// returns from both `GET /api/users/me` and `PUT /api/users/setup`.
/// Setup fields are nullable — they're `null` until the user actually
/// completes (or partially completes) User Setup.
class UserProfileData {
  const UserProfileData({
    required this.id,
    required this.name,
    required this.email,
    this.gender,
    this.age,
    this.heightCm,
    this.weightKg,
    this.activityLevel,
    this.goal,
    this.targetWeightKg,
    required this.isSetupComplete,
  });

  final String id;
  final String name;
  final String email;
  final String? gender;
  final int? age;
  final double? heightCm;
  final double? weightKg;
  final String? activityLevel;
  final String? goal;
  final double? targetWeightKg;
  final bool isSetupComplete;

  factory UserProfileData.fromJson(Map<String, dynamic> json) {
    return UserProfileData(
      id: json['id']?.toString() ?? '',
      name: json['name'] as String? ?? '',
      email: json['email'] as String? ?? '',
      gender: json['gender'] as String?,
      age: (json['age'] as num?)?.toInt(),
      heightCm: (json['height'] as num?)?.toDouble(),
      weightKg: (json['weight'] as num?)?.toDouble(),
      activityLevel: json['activityLevel'] as String?,
      goal: json['goal'] as String?,
      targetWeightKg: (json['targetWeight'] as num?)?.toDouble(),
      isSetupComplete: json['isSetupComplete'] as bool? ?? false,
    );
  }
}

/// Talks to the Node/Express user API (`backend/routes/userRoutes.js`),
/// both of which require an `Authorization: Bearer <token>` header — same
/// injectable-[http.Client] pattern as [AuthService], for the same reason
/// (tests supply a `package:http/testing.dart` `MockClient`).
class UserService {
  UserService({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUrl = baseUrl ?? ApiConfig.baseUrl;

  final http.Client _client;
  final String _baseUrl;

  Future<UserProfileData> getMe({required String token}) async {
    final json = await _send('GET', '/api/users/me', token: token);
    return UserProfileData.fromJson(json['user'] as Map<String, dynamic>);
  }

  /// Only the fields collected so far need to be sent — the backend keeps
  /// whatever it already had for the rest (see `updateSetup`'s partial
  /// `if (x !== undefined)` updates).
  Future<UserProfileData> updateSetup({
    required String token,
    String? gender,
    int? age,
    double? height,
    double? weight,
    String? activityLevel,
    String? goal,
    double? targetWeight,
  }) async {
    final json = await _send(
      'PUT',
      '/api/users/setup',
      token: token,
      body: {
        if (gender != null) 'gender': gender,
        if (age != null) 'age': age,
        if (height != null) 'height': height,
        if (weight != null) 'weight': weight,
        if (activityLevel != null) 'activityLevel': activityLevel,
        if (goal != null) 'goal': goal,
        if (targetWeight != null) 'targetWeight': targetWeight,
      },
    );
    return UserProfileData.fromJson(json['user'] as Map<String, dynamic>);
  }

  /// Deletes the authenticated user's account (and all their data,
  /// server-side — see `backend/controllers/userController.js`'s
  /// `deleteMe`). Irreversible; there's nothing to return on success.
  Future<void> deleteAccount({required String token}) async {
    await _send('DELETE', '/api/users/me', token: token);
  }

  /// `PUT /api/users/email` — Change-Email screen. Requires the current
  /// password (bcrypt-checked server-side); throws [AuthException] with
  /// `statusCode: 401` on a wrong password, `409` if `newEmail` is already
  /// taken, `400` on validation failure (or a Google-only account with no
  /// password to verify).
  Future<UserProfileData> changeEmail({
    required String token,
    required String currentPassword,
    required String newEmail,
  }) async {
    final json = await _send(
      'PUT',
      '/api/users/email',
      token: token,
      body: {'currentPassword': currentPassword, 'newEmail': newEmail},
    );
    return UserProfileData.fromJson(json['user'] as Map<String, dynamic>);
  }

  /// `PUT /api/users/password` — Account & Security's password-change
  /// screen. Same error-shape as [changeEmail] (401 wrong password, 400
  /// validation/Google-only-account).
  Future<void> changePassword({
    required String token,
    required String currentPassword,
    required String newPassword,
  }) async {
    await _send(
      'PUT',
      '/api/users/password',
      token: token,
      body: {'currentPassword': currentPassword, 'newPassword': newPassword},
    );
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
      final Future<http.Response> future;
      switch (method) {
        case 'GET':
          future = _client.get(uri, headers: headers);
        case 'DELETE':
          future = _client.delete(uri, headers: headers);
        default:
          future = _client.put(uri, headers: headers, body: jsonEncode(body ?? const {}));
      }
      response = await future.timeout(const Duration(seconds: 15));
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
