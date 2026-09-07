import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:nutrix/services/analyze_service.dart';

/// An [AnalyzeService] that returns a fixed, high-confidence,
/// ml_service-shaped JSON response ("aloo_mutter") — override individual
/// fields (e.g. `confidence`) via [response].
AnalyzeService fakeAnalyzeService({
  Map<String, dynamic>? response,
  Duration delay = Duration.zero,
}) {
  final body =
      response ??
      {
        'dish': 'aloo_mutter',
        'weight_grams': 250,
        'calories': 275.0,
        'carbs': 32.5,
        'protein': 10.0,
        'fats': 12.5,
        'method_used': 'plate_calibrated',
        'source': 'secondary_estimate',
        'confidence': 92.4,
        'portion_size': 'large',
        'food_ratio': 0.34,
        'plate_detected': true,
      };

  return AnalyzeService(
    baseUrl: 'http://localhost:8000',
    client: MockClient((request) async {
      if (delay > Duration.zero) await Future<void>.delayed(delay);
      return http.Response(jsonEncode(body), 200);
    }),
  );
}

/// An [AnalyzeService] that returns ml_service's "other" (unrecognized —
/// food, but not one of the 10 supported dishes) response shape: just
/// `dish`, `is_recognized: false`, and a `message`, with no
/// weight/calorie/macro fields.
AnalyzeService unrecognizedAnalyzeService({
  String message =
      "Yeh khana humari supported 10 dishes mein se nahi hai. Weight/calories "
      "estimate nahi ki ja sakti.",
}) {
  return AnalyzeService(
    baseUrl: 'http://localhost:8000',
    client: MockClient((request) async {
      return http.Response(
        jsonEncode({'dish': 'other', 'is_recognized': false, 'message': message}),
        200,
      );
    }),
  );
}

/// An [AnalyzeService] whose every call fails with [statusCode]/[detail]
/// — matches FastAPI's `{"detail": "..."}` error shape (not the Node
/// backend's `{"message": "...", ...}`).
AnalyzeService failingAnalyzeService({
  int statusCode = 500,
  String detail = 'Internal Server Error',
}) {
  return AnalyzeService(
    baseUrl: 'http://localhost:8000',
    client: MockClient((request) async {
      return http.Response(jsonEncode({'detail': detail}), statusCode);
    }),
  );
}
