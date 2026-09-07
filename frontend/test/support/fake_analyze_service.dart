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

/// An [AnalyzeService] that returns a recognized dish flagged
/// `low_confidence: true` (ml_service does this when the top class is
/// below its 65% threshold). Default: gulab_jamun @ 44%.
AnalyzeService lowConfidenceAnalyzeService({
  String dish = 'gulab_jamun',
  double confidence = 44.0,
}) {
  return AnalyzeService(
    baseUrl: 'http://localhost:8000',
    client: MockClient((request) async {
      return http.Response(
        jsonEncode({
          'dish': dish,
          'is_recognized': true,
          'weight_grams': 65,
          'calories': 208.0,
          'carbs': 29.3,
          'protein': 2.6,
          'fats': 9.1,
          'method_used': 'estimated',
          'source': 'secondary_estimate',
          'confidence': confidence,
          'portion_size': 'medium',
          'food_ratio': 0.2,
          'plate_detected': false,
          'low_confidence': true,
        }),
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
