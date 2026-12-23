import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:nutrix/screens/manual_log_screen.dart';
import 'package:nutrix/services/barcode_service.dart';
import 'package:nutrix/widgets/log_choice_sheet.dart';

import '../support/fake_food_service.dart';
import '../support/fake_token_storage.dart';

void main() {
  // Each test uses its own barcode below, but the shared_preferences test
  // mock also persists across tests within the same file unless reset —
  // clearing it defensively avoids a stale cache masking a test's own
  // mocked HTTP response.
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Widget wrap(VoidCallback onPressed) => MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: ElevatedButton(onPressed: onPressed, child: const Text('Run')),
      ),
    ),
  );

  Future<void> runFlow(
    WidgetTester tester, {
    required BarcodeService barcodeService,
    required String barcode,
    String? mealType,
  }) async {
    late BuildContext capturedContext;
    await tester.pumpWidget(
      wrap(() {}),
    );
    capturedContext = tester.element(find.byType(ElevatedButton));
    await runBarcodeLookupFlow(
      capturedContext,
      barcode: barcode,
      mealType: mealType,
      barcodeService: barcodeService,
      foodService: fakeFoodService(),
      tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a successful lookup routes to Manual Log pre-filled with the product', (
    tester,
  ) async {
    final client = MockClient((request) async {
      return http.Response(
        jsonEncode({
          'status': 1,
          'product': {
            'product_name': 'Test Cereal Bar',
            'nutriments': {
              'energy-kcal_100g': 420,
              'proteins_100g': 6.5,
              'carbohydrates_100g': 60,
              'fat_100g': 2,
            },
          },
        }),
        200,
      );
    });

    await runFlow(tester, barcode: '1111111111111', barcodeService: BarcodeService(client: client));

    expect(find.text('Confirm Your Meal'), findsOneWidget);
    expect(find.text('Test Cereal Bar'), findsOneWidget);
  });

  testWidgets('a not-found product shows a SnackBar and opens plain Manual Log', (tester) async {
    final client = MockClient((request) async {
      return http.Response(jsonEncode({'status': 0}), 200);
    });

    await runFlow(tester, barcode: '2222222222222', barcodeService: BarcodeService(client: client));

    expect(find.text('Product not found. Please enter details manually.'), findsOneWidget);
    expect(find.byType(ManualLogScreen), findsOneWidget);
  });

  testWidgets('a lookup failure shows the exception message and does not navigate', (
    tester,
  ) async {
    final client = MockClient((request) async {
      throw http.ClientException('Connection refused');
    });

    await runFlow(tester, barcode: '3333333333333', barcodeService: BarcodeService(client: client));

    expect(
      find.text('Could not reach the barcode database. Please check your connection.'),
      findsOneWidget,
    );
    expect(find.byType(ManualLogScreen), findsNothing);
    expect(find.text('Confirm Your Meal'), findsNothing);
  });
}
