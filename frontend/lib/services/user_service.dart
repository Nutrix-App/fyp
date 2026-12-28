import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../config/api_config.dart';
import '../utils/birthday.dart' show parseDateOnly, toDateOnlyString;
import '../utils/units.dart';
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
    this.dateOfBirth,
    this.heightCm,
    this.weightKg,
    this.activityLevel,
    this.goal,
    this.targetWeightKg,
    this.heightUnit = HeightUnit.cm,
    this.weightUnit = WeightUnit.kg,
    this.customCalorieGoal,
    required this.isSetupComplete,
  });

  final String id;
  final String name;
  final String email;
  final String? gender;
  final int? age;

  /// Null for accounts that only typed an age at setup.
  final DateTime? dateOfBirth;
  final double? heightCm;
  final double? weightKg;
  final String? activityLevel;
  final String? goal;
  final double? targetWeightKg;

  /// How height / weight are shown (picked in Setup, changeable in Profile).
  final HeightUnit heightUnit;
  final WeightUnit weightUnit;

  /// Edit Stats "CUSTOM" daily calorie goal; null = AUTO (from the stats).
  final int? customCalorieGoal;
  final bool isSetupComplete;

  factory UserProfileData.fromJson(Map<String, dynamic> json) {
    return UserProfileData(
      id: json['id']?.toString() ?? '',
      name: json['name'] as String? ?? '',
      email: json['email'] as String? ?? '',
      gender: json['gender'] as String?,
      age: (json['age'] as num?)?.toInt(),
      dateOfBirth: parseDateOnly(json['dateOfBirth']),
      heightCm: (json['height'] as num?)?.toDouble(),
      weightKg: (json['weight'] as num?)?.toDouble(),
      activityLevel: json['activityLevel'] as String?,
      goal: json['goal'] as String?,
      targetWeightKg: (json['targetWeight'] as num?)?.toDouble(),
      heightUnit: HeightUnit.fromApi(json['heightUnit'] as String?),
      weightUnit: WeightUnit.fromApi(json['weightUnit'] as String?),
      customCalorieGoal: (json['customCalorieGoal'] as num?)?.round(),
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
    DateTime? dateOfBirth,
    double? height,
    double? weight,
    String? activityLevel,
    String? goal,
    double? targetWeight,
    HeightUnit? heightUnit,
    WeightUnit? weightUnit,
  }) async {
    final json = await _send(
      'PUT',
      '/api/users/setup',
      token: token,
      body: {
        if (heightUnit != null) 'heightUnit': heightUnit.apiValue,
        if (weightUnit != null) 'weightUnit': weightUnit.apiValue,
        if (gender != null) 'gender': gender,
        if (age != null) 'age': age,
        if (dateOfBirth != null) 'dateOfBirth': toDateOnlyString(dateOfBirth),
        if (height != null) 'height': height,
        if (weight != null) 'weight': weight,
        if (activityLevel != null) 'activityLevel': activityLevel,
        if (goal != null) 'goal': goal,
        if (targetWeight != null) 'targetWeight': targetWeight,
      },
    );
    return UserProfileData.fromJson(json['user'] as Map<String, dynamic>);
  }

  /// Edit Stats -> Save. Sends `customCalorieGoal` every time — `null`
  /// switches the goal back to AUTO.
  Future<UserProfileData> updateStats({
    required String token,
    required double height,
    required double weight,
    required double targetWeight,
    required HeightUnit heightUnit,
    required WeightUnit weightUnit,
    required int? customCalorieGoal,
  }) async {
    final json = await _send(
      'PUT',
      '/api/users/setup',
      token: token,
      body: {
        'height': height,
        'weight': weight,
        'targetWeight': targetWeight,
        'heightUnit': heightUnit.apiValue,
        'weightUnit': weightUnit.apiValue,
        'customCalorieGoal': customCalorieGoal,
      },
    );
    return UserProfileData.fromJson(json['user'] as Map<String, dynamic>);
  }

  /// Profile -> Units. Only the units change; the stats stay as they are.
  Future<UserProfileData> updateUnits({
    required String token,
    required HeightUnit heightUnit,
    required WeightUnit weightUnit,
  }) async {
    final json = await _send(
      'PUT',
      '/api/users/setup',
      token: token,
      body: {'heightUnit': heightUnit.apiValue, 'weightUnit': weightUnit.apiValue},
    );
    return UserProfileData.fromJson(json['user'] as Map<String, dynamic>);
  }

  /// `PUT /api/users/birthday` — add or change the date of birth (Profile).
  /// The backend works the age out from it.
  Future<UserProfileData> updateBirthday({required String token, required DateTime dateOfBirth}) async {
    final json = await _send(
      'PUT',
      '/api/users/birthday',
      token: token,
      body: {'dateOfBirth': toDateOnlyString(dateOfBirth)},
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

  /// `PUT /api/users/me/photo` — saves the profile photo on the account
  /// (MongoDB). The server checks the file's real type and refuses anything
  /// over 2MB, so callers resize first.
  Future<void> uploadProfilePhoto({required String token, required Uint8List bytes}) async {
    final type = imageMediaType(bytes);
    final request = http.MultipartRequest('PUT', Uri.parse('$_baseUrl/api/users/me/photo'))
      ..headers['Authorization'] = 'Bearer $token'
      ..files.add(
        http.MultipartFile.fromBytes(
          'photo',
          bytes,
          filename: 'profile.${type.subtype == 'jpeg' ? 'jpg' : type.subtype}',
          contentType: type,
        ),
      );
    final response = await _sendRaw(() async => http.Response.fromStream(await _client.send(request)), seconds: 30);
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    throw AuthException(_errorMessage(_decodeOrEmpty(response)), statusCode: response.statusCode);
  }

  /// `GET /api/users/me/photo` — the saved photo, or null if there is none.
  Future<Uint8List?> getProfilePhoto({required String token}) async {
    final response = await _sendRaw(
      () => _client.get(Uri.parse('$_baseUrl/api/users/me/photo'), headers: {'Authorization': 'Bearer $token'}),
    );
    // 204 = no photo (current backend); 404 = no photo (older backend).
    if (response.statusCode == 204 || response.statusCode == 404) return null;
    final isImage = (response.headers['content-type'] ?? '').startsWith('image/');
    if (response.statusCode == 200 && isImage) return response.bodyBytes;
    throw AuthException(
      response.statusCode == 200 ? 'Unexpected server response. Please try again.' : _errorMessage(_decodeOrEmpty(response)),
      statusCode: response.statusCode,
    );
  }

  /// `DELETE /api/users/me/photo`.
  Future<void> deleteProfilePhoto({required String token}) async {
    await _send('DELETE', '/api/users/me/photo', token: token);
  }

  Future<http.Response> _sendRaw(Future<http.Response> Function() call, {int seconds = 15}) async {
    try {
      return await call().timeout(Duration(seconds: seconds));
    } on TimeoutException {
      throw const AuthException('The request timed out. Please try again.');
    } on http.ClientException {
      throw const AuthException(
        'Could not connect to the server. Check your connection and try again.',
      );
    }
  }

  Map<String, dynamic> _decodeOrEmpty(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);
      return decoded is Map<String, dynamic> ? decoded : const {};
    } catch (_) {
      return const {};
    }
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

/// The image type from the file's first bytes (JPEG if unknown — the photo
/// picker re-encodes to JPEG on most phones).
MediaType imageMediaType(Uint8List bytes) {
  bool startsWith(List<int> sig, [int offset = 0]) =>
      bytes.length >= offset + sig.length && List.generate(sig.length, (i) => bytes[offset + i]).join(',') == sig.join(',');
  if (startsWith([0x89, 0x50, 0x4e, 0x47])) return MediaType('image', 'png');
  if (startsWith('RIFF'.codeUnits) && startsWith('WEBP'.codeUnits, 8)) return MediaType('image', 'webp');
  if (startsWith('GIF8'.codeUnits)) return MediaType('image', 'gif');
  return MediaType('image', 'jpeg');
}
