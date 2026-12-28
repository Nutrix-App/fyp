import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../config/api_config.dart';
import '../models/analysis_result.dart';
import '../models/manual_food.dart';
import 'auth_service.dart' show AuthException;

/// Mirrors the `meal` object `backend/controllers/mealController.js`
/// returns from every endpoint (`id` not `_id`, no internal fields).
class MealLogEntry {
  const MealLogEntry({
    required this.id,
    required this.dishName,
    this.confidence,
    required this.portionSize,
    this.foodRatio,
    this.plateDetected,
    required this.estimatedGrams,
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fats,
    required this.mealType,
    this.imageUrl,
    required this.isManuallyAdjusted,
    required this.loggedAt,
  });

  final String id;
  final String dishName;
  final double? confidence;
  final String portionSize; // "small" | "medium" | "large"
  final double? foodRatio;
  final bool? plateDetected;
  final double estimatedGrams;
  final double calories;
  final double protein;
  final double carbs;
  final double fats;
  final String mealType; // "breakfast" | "lunch" | "dinner" | "snack"
  final String? imageUrl;
  final bool isManuallyAdjusted;
  final DateTime loggedAt;

  factory MealLogEntry.fromJson(Map<String, dynamic> json) {
    return MealLogEntry(
      id: json['id']?.toString() ?? '',
      dishName: json['dishName'] as String? ?? '',
      confidence: (json['confidence'] as num?)?.toDouble(),
      portionSize: json['portionSize'] as String? ?? '',
      foodRatio: (json['foodRatio'] as num?)?.toDouble(),
      plateDetected: json['plateDetected'] as bool?,
      estimatedGrams: (json['estimatedGrams'] as num?)?.toDouble() ?? 0,
      calories: (json['calories'] as num?)?.toDouble() ?? 0,
      protein: (json['protein'] as num?)?.toDouble() ?? 0,
      carbs: (json['carbs'] as num?)?.toDouble() ?? 0,
      fats: (json['fats'] as num?)?.toDouble() ?? 0,
      mealType: json['mealType'] as String? ?? '',
      imageUrl: json['imageUrl'] as String?,
      isManuallyAdjusted: json['isManuallyAdjusted'] as bool? ?? false,
      // Kept in UTC (not .toLocal()) — History groups these into PKT
      // calendar days (see utils/pkt_date.dart), which needs a fixed,
      // known offset from UTC rather than the device's own timezone.
      loggedAt: DateTime.tryParse(json['loggedAt'] as String? ?? '')?.toUtc() ?? DateTime.now().toUtc(),
    );
  }
}

class MealTotals {
  const MealTotals({
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fats,
  });

  final double calories;
  final double protein;
  final double carbs;
  final double fats;

  factory MealTotals.fromJson(Map<String, dynamic> json) {
    return MealTotals(
      calories: (json['calories'] as num?)?.toDouble() ?? 0,
      protein: (json['protein'] as num?)?.toDouble() ?? 0,
      carbs: (json['carbs'] as num?)?.toDouble() ?? 0,
      fats: (json['fats'] as num?)?.toDouble() ?? 0,
    );
  }
}

class MealsForDate {
  const MealsForDate({required this.meals, required this.totals});

  final List<MealLogEntry> meals;
  final MealTotals totals;

  factory MealsForDate.fromJson(Map<String, dynamic> json) {
    final mealsJson = json['meals'] as List<dynamic>? ?? const [];
    return MealsForDate(
      meals: mealsJson.map((m) => MealLogEntry.fromJson(m as Map<String, dynamic>)).toList(),
      totals: MealTotals.fromJson(json['totals'] as Map<String, dynamic>? ?? const {}),
    );
  }
}

/// Talks to the Node/Express meal-log API (`backend/routes/mealRoutes.js`)
/// — same injectable-[http.Client], `AuthException`-with-`statusCode`,
/// Bearer-token pattern as [AuthService]/[UserService].
class MealService {
  MealService({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUrl = baseUrl ?? ApiConfig.baseUrl;

  final http.Client _client;
  final String _baseUrl;

  Future<MealLogEntry> logMeal({
    required String token,
    required String dishName,
    String? portionSize,
    required double estimatedGrams,
    required double calories,
    double? protein,
    double? carbs,
    double? fats,
    double? confidence,
    double? foodRatio,
    bool? plateDetected,
    required String mealType,
    String? imageUrl,
    bool? isManuallyAdjusted,
    String? portionType,
    Map<String, dynamic>? suggestedPortion,
    Map<String, dynamic>? confirmedPortion,
    String? entryMethod,
    String? foodId,
  }) async {
    final json = await _send(
      'POST',
      '/api/meals',
      token: token,
      body: {
        'dishName': dishName,
        // Photo meals: small / medium / large. Manual entries have none.
        if (portionSize != null) 'portionSize': portionSize,
        'estimatedGrams': estimatedGrams,
        'calories': calories,
        if (protein != null) 'protein': protein,
        if (carbs != null) 'carbs': carbs,
        if (fats != null) 'fats': fats,
        if (confidence != null) 'confidence': confidence,
        if (foodRatio != null) 'foodRatio': foodRatio,
        if (plateDetected != null) 'plateDetected': plateDetected,
        'mealType': mealType,
        if (imageUrl != null) 'imageUrl': imageUrl,
        if (isManuallyAdjusted != null) 'isManuallyAdjusted': isManuallyAdjusted,
        // Portion question (pieces / katori / chamach): what the photo
        // suggested and what the user confirmed, each {unit, amount, grams}
        // — kept so the report can compare them.
        if (portionType != null) 'portionType': portionType,
        if (suggestedPortion != null) 'suggestedPortion': suggestedPortion,
        if (confirmedPortion != null) 'confirmedPortion': confirmedPortion,
        // 'photo' (default) or 'manual'; foodId = the manual food's id in
        // the food list.
        if (entryMethod != null) 'entryMethod': entryMethod,
        if (foodId != null) 'foodId': foodId,
      },
    );
    return MealLogEntry.fromJson(json['meal'] as Map<String, dynamic>);
  }

  /// Saves one manually entered food ([line]) as a meal log
  /// (`entryMethod: manual`, with its food-list id). A photo dish also
  /// sends its portion type and the user's answer; there is no photo
  /// suggestion, so no `suggestedPortion`. A bread sends its count and size
  /// (`{unit: piece, amount, grams, size}`). Used by Manual Log and by
  /// Confirm & Log's manually added extras.
  Future<MealLogEntry> logManualLine({
    required String token,
    required ManualLogLine line,
    required String mealType,
  }) {
    final n = line.nutrition;
    return logMeal(
      token: token,
      dishName: line.food.logName,
      estimatedGrams: line.grams,
      calories: n.calories,
      protein: n.protein,
      carbs: n.carbs,
      fats: n.fats,
      mealType: mealType,
      entryMethod: 'manual',
      foodId: line.food.id,
      portionType: line.logPortionType,
      confirmedPortion: line.logConfirmedPortion,
    );
  }

  /// [date] is a YYYY-MM-DD string (PKT calendar day) — omit for today.
  Future<MealsForDate> getMealsForDate({required String token, String? date}) async {
    final path = date != null ? '/api/meals?date=$date' : '/api/meals';
    final json = await _send('GET', path, token: token);
    return MealsForDate.fromJson(json);
  }

  /// Flat list of every meal logged in the last [days] PKT calendar days
  /// (default 7, oldest first) — feeds the History screen, which groups
  /// this itself into per-day totals and a recent-logs feed (mirrors how
  /// [aggregateMealCards] groups [getMealsForDate]'s flat list for Home).
  Future<List<MealLogEntry>> getMealsHistory({required String token, int days = 7}) async {
    final json = await _send('GET', '/api/meals/history?days=$days', token: token);
    final mealsJson = json['meals'] as List<dynamic>? ?? const [];
    return mealsJson.map((m) => MealLogEntry.fromJson(m as Map<String, dynamic>)).toList();
  }

  Future<void> deleteMeal({required String token, required String id}) async {
    await _send('DELETE', '/api/meals/$id', token: token);
  }

  /// Only the fields being corrected need to be passed — mirrors
  /// [UserService.updateSetup]'s partial-update shape. The backend can't
  /// recompute macros itself (that logic lives in ml_service's
  /// reference_data.py), so recalculated values must come from the
  /// caller (see `recalculateForDish()` in analysis_result.dart).
  Future<MealLogEntry> updateMeal({
    required String token,
    required String id,
    String? dishName,
    String? portionSize,
    double? estimatedGrams,
    double? calories,
    double? protein,
    double? carbs,
    double? fats,
    String? mealType,
    String? imageUrl,
  }) async {
    final json = await _send(
      'PATCH',
      '/api/meals/$id',
      token: token,
      body: {
        if (dishName != null) 'dishName': dishName,
        if (portionSize != null) 'portionSize': portionSize,
        if (estimatedGrams != null) 'estimatedGrams': estimatedGrams,
        if (calories != null) 'calories': calories,
        if (protein != null) 'protein': protein,
        if (carbs != null) 'carbs': carbs,
        if (fats != null) 'fats': fats,
        if (mealType != null) 'mealType': mealType,
        if (imageUrl != null) 'imageUrl': imageUrl,
      },
    );
    return MealLogEntry.fromJson(json['meal'] as Map<String, dynamic>);
  }

  /// Sends a captured photo to the Node-proxied `POST /api/meals/analyze`
  /// (multipart/form-data, field "photo") — behind JWT auth + rate-limiting
  /// (ml_service itself has no auth). ml_service's response is forwarded
  /// verbatim by the backend, so
  /// this parses the exact same JSON shape [AnalysisResult.fromJson] does.
  Future<AnalysisResult> analyzePhoto({
    required String token,
    required Uint8List imageBytes,
  }) async {
    final uri = Uri.parse('$_baseUrl/api/meals/analyze');
    final request = http.MultipartRequest('POST', uri)
      ..headers['Authorization'] = 'Bearer $token'
      ..files.add(
        http.MultipartFile.fromBytes(
          'photo',
          imageBytes,
          filename: 'photo.jpg',
          contentType: MediaType('image', 'jpeg'),
        ),
      );

    http.Response response;
    try {
      // 60s: after the photo server has been idle, its first analysis can
      // take 25-30s (the models load again); later ones take a few seconds.
      final streamed = await _client.send(request).timeout(const Duration(seconds: 60));
      response = await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw const AuthException('The analysis is taking too long. Please try again.');
    } on http.ClientException {
      throw const AuthException(
        'Could not reach the server. Check your connection and try again.',
      );
    }

    Map<String, dynamic> json;
    try {
      json = response.body.isEmpty ? const {} : jsonDecode(response.body) as Map<String, dynamic>;
    } on FormatException {
      throw const AuthException('Unexpected server response. Please try again.');
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return AnalysisResult.fromJson(json);
    }

    throw AuthException(_analyzeErrorMessage(json), statusCode: response.statusCode);
  }

  /// This endpoint can fail two different ways: Node's own errors use
  /// `{message: "..."}` (401 no-token, 400 missing-file, 503 ml_service
  /// unreachable), while ml_service's pass-through errors use FastAPI's
  /// `{detail: "..."}` shape (400 bad image, 422 no food detected) — see
  /// backend/services/mlServiceClient.js. Check both.
  String _analyzeErrorMessage(Map<String, dynamic> json) {
    final detail = json['detail'];
    if (detail is String) return detail;
    return _errorMessage(json);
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
        case 'PATCH':
          future = _client.patch(uri, headers: headers, body: jsonEncode(body ?? const {}));
        default:
          future = _client.post(uri, headers: headers, body: jsonEncode(body ?? const {}));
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
