import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:nutrix/services/analyze_service.dart';
import 'package:nutrix/services/auth_service.dart';

final Uint8List _fakeImageBytes = Uint8List.fromList([1, 2, 3, 4, 5]);

void main() {
  AnalyzeService serviceWith(MockClient client) =>
      AnalyzeService(client: client, baseUrl: 'http://localhost:8000');

  test('POSTs a multipart request to /analyze and parses the full response', () async {
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.toString(), 'http://localhost:8000/analyze');
      expect(request.headers['content-type'], contains('multipart/form-data'));
      expect(request.bodyBytes, isNotEmpty);
      // Regression check: MultipartFile.fromBytes() defaults to
      // application/octet-stream unless contentType is set explicitly —
      // that default fails ml_service's `content_type.startswith("image/")`
      // check on every request (found via live browser-driven testing,
      // not by mocked unit tests — this raw-body-string check is what
      // would have caught it here).
      expect(utf8.decode(request.bodyBytes), contains('content-type: image/jpeg'));

      return http.Response(
        jsonEncode({
          'dish': 'aloo_mutter',
          'weight_grams': 250,
          'calories': 275.0,
          'carbs': 32.5,
          'protein': 10.0,
          'fats': 12.5,
          'method_used': 'plate_calibrated',
          'source': 'secondary_estimate',
          'confidence': 99.6,
          'portion_size': 'large',
          'food_ratio': 0.3424,
          'plate_detected': true,
        }),
        200,
      );
    });

    final result = await serviceWith(client).analyzeImage(_fakeImageBytes);

    expect(result.dish, 'aloo_mutter');
    expect(result.weightGrams, 250);
    expect(result.calories, 275.0);
    expect(result.carbs, 32.5);
    expect(result.protein, 10.0);
    expect(result.fats, 12.5);
    expect(result.methodUsed, 'plate_calibrated');
    expect(result.source, 'secondary_estimate');
    expect(result.confidence, 99.6);
    expect(result.portionSize, 'large');
    expect(result.foodRatio, 0.3424);
    expect(result.plateDetected, isTrue);
  });

  test('throws the FastAPI "detail" message on a 400 (unreadable image)', () async {
    final client = MockClient((request) async {
      return http.Response(jsonEncode({'detail': 'Could not read image file'}), 400);
    });

    expect(
      () => serviceWith(client).analyzeImage(_fakeImageBytes),
      throwsA(
        isA<AuthException>()
            .having((e) => e.message, 'message', 'Could not read image file')
            .having((e) => e.statusCode, 'statusCode', 400),
      ),
    );
  });

  test('throws a generic message on a 500 with no detail field', () async {
    final client = MockClient((request) async {
      return http.Response('', 500);
    });

    expect(
      () => serviceWith(client).analyzeImage(_fakeImageBytes),
      throwsA(
        isA<AuthException>().having(
          (e) => e.message,
          'message',
          'Could not analyze this photo. Please try again.',
        ),
      ),
    );
  });

  test('throws a connection-error message on a network failure (service down)', () async {
    final client = MockClient((request) async {
      throw http.ClientException('Connection refused');
    });

    expect(
      () => serviceWith(client).analyzeImage(_fakeImageBytes),
      throwsA(
        isA<AuthException>().having(
          (e) => e.message,
          'message',
          contains('Could not reach the analysis server'),
        ),
      ),
    );
  });
}
