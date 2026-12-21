import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../models/meal_reminder.dart';
import '../models/notification_settings.dart';
import 'auth_service.dart' show AuthException;

/// Result of adding a reminder: the whole list, plus the new reminder's id.
class AddReminderResult {
  const AddReminderResult(this.reminders, this.createdId);
  final List<MealReminder> reminders;
  final String? createdId;
}

/// Everything `GET /api/reminders` returns.
class RemindersSnapshot {
  const RemindersSnapshot(this.reminders, this.settings);
  final List<MealReminder> reminders;
  final NotificationSettings settings;
}

/// Meal reminders saved on the Node backend (`backend/routes/reminderRoutes.js`).
/// Same pattern as [ExerciseService]: injectable [http.Client], Bearer token,
/// [AuthException] with the HTTP status. Every call returns the whole list,
/// sorted by time of day.
class ReminderService {
  ReminderService({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUrl = baseUrl ?? ApiConfig.baseUrl;

  final http.Client _client;
  final String _baseUrl;

  Future<List<MealReminder>> getReminders({required String token}) async =>
      (await getAll(token: token)).reminders;

  /// The reminders and the notification settings, in one request.
  Future<RemindersSnapshot> getAll({required String token}) async {
    final json = await _send('GET', '/api/reminders', token: token);
    return RemindersSnapshot(_parseList(json), _parseSettings(json));
  }

  /// `PUT /api/reminders/settings` — only the switches given change.
  Future<NotificationSettings> updateSettings({
    required String token,
    bool? enabled,
    bool? mealReminders,
    bool? birthdayWish,
    bool? workoutReminders,
  }) async {
    final json = await _send(
      'PUT',
      '/api/reminders/settings',
      token: token,
      body: {
        'notificationsEnabled': ?enabled,
        'mealReminders': ?mealReminders,
        'birthdayWish': ?birthdayWish,
        'workoutReminders': ?workoutReminders,
      },
    );
    return _parseSettings(json);
  }

  NotificationSettings _parseSettings(Map<String, dynamic> json) =>
      NotificationSettings.fromJson(json['settings'] as Map<String, dynamic>?);

  Future<AddReminderResult> addReminder({
    required String token,
    required String mealType,
    required int hour,
    required int minute,
    bool enabled = true,
  }) async {
    final json = await _send(
      'POST',
      '/api/reminders',
      token: token,
      body: {'mealType': mealType, 'hour': hour, 'minute': minute, 'enabled': enabled},
    );
    return AddReminderResult(_parseList(json), json['createdId'] as String?);
  }

  Future<List<MealReminder>> setEnabled({required String token, required String id, required bool enabled}) async =>
      _parseList(
        await _send('PATCH', '/api/reminders/${Uri.encodeComponent(id)}', token: token, body: {'enabled': enabled}),
      );

  Future<List<MealReminder>> setTime({
    required String token,
    required String id,
    required int hour,
    required int minute,
  }) async => _parseList(
    await _send(
      'PATCH',
      '/api/reminders/${Uri.encodeComponent(id)}',
      token: token,
      body: {'hour': hour, 'minute': minute},
    ),
  );

  Future<List<MealReminder>> deleteReminder({required String token, required String id}) async =>
      _parseList(await _send('DELETE', '/api/reminders/${Uri.encodeComponent(id)}', token: token));

  List<MealReminder> _parseList(Map<String, dynamic> json) => (json['reminders'] as List<dynamic>? ?? const [])
      .map((r) => MealReminder.fromJson(r as Map<String, dynamic>))
      .toList();

  Future<Map<String, dynamic>> _send(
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

    if (response.statusCode >= 200 && response.statusCode < 300) return json;
    final errors = json['errors'];
    final firstError = errors is List && errors.isNotEmpty && errors.first is Map ? errors.first['msg'] : null;
    throw AuthException(
      (json['message'] as String?) ?? (firstError as String?) ?? 'Could not save your reminders. Please try again.',
      statusCode: response.statusCode,
    );
  }
}
