import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:nutrix/screens/analyzing_screen.dart';
import 'package:nutrix/services/analyze_service.dart';

import 'support/fake_analyze_service.dart';

// Minimal valid 1x1 PNG so Image.memory can actually decode it in tests.
final Uint8List _fakeImageBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
);

void main() {
  Future<void> pumpAndOpen(WidgetTester tester, {AnalyzeService? analyzeService}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => AnalyzingScreen(
                      imageBytes: _fakeImageBytes,
                      analyzeService: analyzeService ?? fakeAnalyzeService(),
                    ),
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pump();
  }

  testWidgets('shows the AI ANALYZING badge while the request is in flight', (tester) async {
    await pumpAndOpen(
      tester,
      analyzeService: fakeAnalyzeService(delay: const Duration(milliseconds: 500)),
    );
    await tester.pump(const Duration(milliseconds: 350)); // let the push transition settle

    expect(find.textContaining('AI ANALYZING'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pumpAndSettle();
  });

  testWidgets('a high-confidence result navigates to Confirm & Log with the real data', (
    tester,
  ) async {
    await pumpAndOpen(tester); // default fakeAnalyzeService: aloo_mutter, 92.4%
    await tester.pumpAndSettle();

    expect(find.textContaining('AI ANALYZING'), findsNothing);
    expect(find.text('Aloo Mutter'), findsOneWidget);
    expect(find.text('92% Match'), findsOneWidget); // 92.4 rounds to 92
    expect(find.text('250g'), findsOneWidget);
    expect(find.text('275 kcal'), findsOneWidget);
  });

  testWidgets(
    'an unrecognized ("other") result navigates to Confirm & Log with the "not recognized" card',
    (tester) async {
      await pumpAndOpen(tester, analyzeService: unrecognizedAnalyzeService());
      await tester.pumpAndSettle();

      // Not treated as an analyzing-screen error — no Retry/Back card.
      expect(find.text('Retry'), findsNothing);
      expect(find.textContaining('AI ANALYZING'), findsNothing);

      // Landed on Confirm & Log's unrecognized state.
      expect(find.text('Yeh khana pehchana nahi ja saka'), findsOneWidget);
      expect(find.text('Select Dish Manually'), findsOneWidget);
      expect(find.text('Confirm & Log'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a low-confidence result shows an error instead of navigating', (tester) async {
    await pumpAndOpen(
      tester,
      analyzeService: fakeAnalyzeService(
        response: {
          'dish': 'bhindi',
          'weight_grams': 100,
          'calories': 130.0,
          'carbs': 10.0,
          'protein': 3.0,
          'fats': 8.0,
          'method_used': 'estimated',
          'source': 'secondary_estimate',
          'confidence': 22.0, // below minConfidenceForResult (40)
          'portion_size': 'small',
          'food_ratio': 0.1,
          'plate_detected': false,
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining("Couldn't confidently identify"), findsOneWidget);
    expect(find.textContaining('AI ANALYZING'), findsNothing);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Back'), findsOneWidget);
  });

  testWidgets('the analysis server being down shows a clear error, not a crash', (tester) async {
    await pumpAndOpen(
      tester,
      analyzeService: failingAnalyzeService(statusCode: 500, detail: 'Internal Server Error'),
    );
    await tester.pumpAndSettle();

    expect(find.text('Internal Server Error'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a photo with no food in it (422, ml_service\'s segmentation-mask check) shows a clear error',
    (tester) async {
      await pumpAndOpen(
        tester,
        analyzeService: failingAnalyzeService(
          statusCode: 422,
          detail: 'No food detected in this photo. Please take a clear photo of a plate of food.',
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('No food detected in this photo. Please take a clear photo of a plate of food.'),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Back'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('an unreadable-image 400 shows the backend\'s specific detail message', (
    tester,
  ) async {
    await pumpAndOpen(
      tester,
      analyzeService: failingAnalyzeService(statusCode: 400, detail: 'Could not read image file'),
    );
    await tester.pumpAndSettle();

    expect(find.text('Could not read image file'), findsOneWidget);
  });

  testWidgets('Retry succeeds after an initial failure', (tester) async {
    var shouldFail = true;
    final analyzeService = AnalyzeService(
      baseUrl: 'http://localhost:8000',
      client: MockClient((request) async {
        if (shouldFail) {
          return http.Response(jsonEncode({'detail': 'Internal Server Error'}), 500);
        }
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
            'confidence': 92.4,
            'portion_size': 'large',
            'food_ratio': 0.34,
            'plate_detected': true,
          }),
          200,
        );
      }),
    );

    await pumpAndOpen(tester, analyzeService: analyzeService);
    await tester.pumpAndSettle();
    expect(find.text('Internal Server Error'), findsOneWidget);

    shouldFail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('Internal Server Error'), findsNothing);
    expect(find.text('Aloo Mutter'), findsOneWidget); // landed on Confirm & Log
  });

  testWidgets('Back button pops back to the previous (camera) screen', (tester) async {
    await pumpAndOpen(
      tester,
      analyzeService: failingAnalyzeService(statusCode: 500, detail: 'Internal Server Error'),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();

    expect(find.text('Open'), findsOneWidget);
  });
}
