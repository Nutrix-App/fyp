import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/screens/analyzing_screen.dart';
import 'package:nutrix/screens/log_screen.dart';
import 'package:nutrix/services/meal_service.dart';
import 'package:nutrix/theme/app_colors.dart';

import 'support/fake_meal_service.dart';
import 'support/fake_token_storage.dart';

// Minimal valid 1x1 PNG so Image.memory can actually decode it in tests.
final Uint8List _fakeImageBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
);

void main() {
  FakeTokenStorage tokenStorage() => FakeTokenStorage()..savedToken = 'fake-token';

  Future<void> pumpAndOpen(WidgetTester tester, {MealService? mealService}) async {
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
                      mealService: mealService ?? analyzeMealService(),
                      tokenStorage: tokenStorage(),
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
      mealService: analyzeMealService(delay: const Duration(milliseconds: 500)),
    );
    await tester.pump(const Duration(milliseconds: 350)); // let the push transition settle

    expect(find.textContaining('AI ANALYZING'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pumpAndSettle();
  });

  testWidgets('a high-confidence result navigates to Confirm & Log with the real data', (
    tester,
  ) async {
    await pumpAndOpen(tester); // default analyzeMealService: aloo_mutter, 92.4%
    await tester.pumpAndSettle();

    expect(find.textContaining('AI ANALYZING'), findsNothing);
    expect(find.text('Aloo Mutter'), findsOneWidget);
    expect(find.text('92% Match'), findsOneWidget); // 92.4 rounds to 92
    expect(find.text('250'), findsOneWidget); // grams field
    expect(find.text('275 kcal'), findsOneWidget);
  });

  testWidgets('mealType carried from the Home card lands pre-selected on Confirm & Log', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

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
                      mealService: analyzeMealService(),
                      tokenStorage: tokenStorage(),
                      mealType: 'breakfast',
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
    await tester.pumpAndSettle();

    Color chipColor(String label) {
      final container = tester.widget<Container>(
        find.ancestor(of: find.text(label), matching: find.byType(Container)).first,
      );
      return (container.decoration as BoxDecoration).color!;
    }

    expect(find.text('Aloo Mutter'), findsOneWidget); // landed on Confirm & Log
    expect(chipColor('Breakfast'), AppColors.primary); // pre-selected
    expect(chipColor('Dinner'), AppColors.surface); // not the old default
  });

  testWidgets('no token in storage shows a clear error, not a crash', (tester) async {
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
                      mealService: analyzeMealService(),
                      tokenStorage: FakeTokenStorage(), // no saved token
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
    await tester.pumpAndSettle();

    expect(find.textContaining('logged in'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('out-of-scope ("other") -> its own card (distinct from non-food)', () {
    testWidgets('shows an English out-of-scope message, a red cross icon, Log Manually + Retry, and the dismiss-X', (
      tester,
    ) async {
      await pumpAndOpen(tester, mealService: unrecognizedAnalyzeMealService());
      await tester.pumpAndSettle();

      expect(find.text("This isn't one of our supported dishes."), findsOneWidget);
      expect(find.byIcon(Icons.cancel_rounded), findsOneWidget);
      final crossIcon = tester.widget<Icon>(find.byIcon(Icons.cancel_rounded));
      expect(crossIcon.color, AppColors.error);
      expect(find.text('Log Manually'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.byIcon(Icons.close_rounded), findsOneWidget); // dismiss-X, red for this card
      final dismissIcon = tester.widget<Icon>(find.byIcon(Icons.close_rounded));
      expect(dismissIcon.color, AppColors.error);

      // Never reaches Confirm & Log.
      expect(find.text('Confirm & Log'), findsNothing);
      expect(find.textContaining('AI ANALYZING'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('"Log Manually" opens the manual-log screen', (tester) async {
      await pumpAndOpen(tester, mealService: unrecognizedAnalyzeMealService());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Log Manually'));
      await tester.pumpAndSettle();

      expect(find.text('Search food...'), findsOneWidget); // ManualLogScreen
    });

    testWidgets('the dismiss-X pops the whole capture flow back to the launcher', (tester) async {
      await pumpAndOpen(tester, mealService: unrecognizedAnalyzeMealService());
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      expect(find.text('Open'), findsOneWidget); // back at the root
      expect(find.text("This isn't one of our supported dishes."), findsNothing);
    });

    testWidgets('a non-food (422) result keeps its own 3-element card (Retry + X + Log Manually)', (
      tester,
    ) async {
      await pumpAndOpen(
        tester,
        mealService: failingAnalyzeMealService(
          statusCode: 422,
          detail: 'No food detected in this photo. Please take a clear photo of a plate of food.',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('No food detected'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget); // non-food HAS retry
      expect(find.text('Log Manually'), findsOneWidget);
      expect(find.byIcon(Icons.close_rounded), findsOneWidget); // and the dismiss-X
      // The non-food card's dismiss-X is white, not red (that's the
      // out-of-scope card's own treatment).
      final dismissIcon = tester.widget<Icon>(find.byIcon(Icons.close_rounded));
      expect(dismissIcon.color, Colors.white);
    });
  });

  group('low-confidence -> uncertain-result decision card', () {
    testWidgets('a backend low_confidence flag stops on the uncertain card, not Confirm & Log', (
      tester,
    ) async {
      await pumpAndOpen(tester, mealService: lowConfidenceAnalyzeMealService()); // gulab_jamun @ 44%
      await tester.pumpAndSettle();

      // The model's guess + its confidence, spelled out.
      expect(find.textContaining('Gulab Jamun'), findsOneWidget);
      expect(find.textContaining('44%'), findsOneWidget);
      expect(find.textContaining("isn't confident enough"), findsOneWidget);

      // Decision screen, not a result screen.
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Log Manually'), findsOneWidget);
      expect(find.text('Confirm & Log'), findsNothing);
      expect(find.textContaining('AI ANALYZING'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a below-floor confidence (no flag) also stops on the uncertain card', (
      tester,
    ) async {
      await pumpAndOpen(
        tester,
        mealService: analyzeMealService(
          response: {
            'dish': 'bhindi',
            'is_recognized': true,
            'weight_grams': 100,
            'calories': 130.0,
            'carbs': 10.0,
            'protein': 3.0,
            'fats': 8.0,
            'method_used': 'estimated',
            'source': 'secondary_estimate',
            'confidence': 22.0, // below minConfidenceForResult (40), no explicit flag
            'portion_size': 'small',
            'food_ratio': 0.1,
            'plate_detected': false,
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Bhindi'), findsOneWidget);
      expect(find.textContaining('22%'), findsOneWidget);
      expect(find.text('Confirm & Log'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Log Manually'), findsOneWidget);
    });

    testWidgets('"Log Manually" from the uncertain card opens the manual-log screen', (tester) async {
      await pumpAndOpen(tester, mealService: lowConfidenceAnalyzeMealService());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Log Manually'));
      await tester.pumpAndSettle();

      expect(find.text('Search food...'), findsOneWidget); // ManualLogScreen search
    });

    testWidgets('the top-right X leaves the whole capture flow', (tester) async {
      await pumpAndOpen(tester, mealService: lowConfidenceAnalyzeMealService());
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      expect(find.text('Open'), findsOneWidget); // back at the launcher
    });
  });

  testWidgets('the analysis server being down shows a clear error, not a crash', (tester) async {
    await pumpAndOpen(
      tester,
      mealService: failingAnalyzeMealService(statusCode: 500, detail: 'Internal Server Error'),
    );
    await tester.pumpAndSettle();

    expect(find.text('Internal Server Error'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Log Manually'), findsOneWidget);
    expect(find.text('Back'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a photo with no food in it (422, ml_service\'s segmentation-mask check) shows a clear error',
    (tester) async {
      await pumpAndOpen(
        tester,
        mealService: failingAnalyzeMealService(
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
      expect(find.text('Log Manually'), findsOneWidget);
      expect(find.text('Back'), findsNothing);
      expect(find.byIcon(Icons.close_rounded), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('the no-food error screen: "Log Manually" opens the manual-log screen', (
    tester,
  ) async {
    await pumpAndOpen(
      tester,
      mealService: failingAnalyzeMealService(
        statusCode: 422,
        detail: 'No food detected in this photo. Please take a clear photo of a plate of food.',
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Log Manually'));
    await tester.pumpAndSettle();
    expect(find.text('Search food...'), findsOneWidget); // ManualLogScreen search
  });

  testWidgets('an unreadable-image 400 shows the backend\'s specific detail message', (
    tester,
  ) async {
    await pumpAndOpen(
      tester,
      mealService: failingAnalyzeMealService(statusCode: 400, detail: 'Could not read image file'),
    );
    await tester.pumpAndSettle();

    expect(find.text('Could not read image file'), findsOneWidget);
  });

  group('Retry -> back to the camera screen (not a re-analyze, not the file picker)', () {
    // Stack it the way production does: LogScreen (camera) -> AnalyzingScreen.
    final navKey = GlobalKey<NavigatorState>();

    Future<void> pumpFromCamera(WidgetTester tester, MealService mealService) async {
      await tester.pumpWidget(MaterialApp(navigatorKey: navKey, home: const LogScreen()));
      await tester.pumpAndSettle();
      navKey.currentState!.push(
        MaterialPageRoute(
          builder: (_) => AnalyzingScreen(
            imageBytes: _fakeImageBytes,
            mealService: mealService,
            tokenStorage: tokenStorage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('non-food error: "Retry" reveals the scan-frame camera screen', (tester) async {
      await pumpFromCamera(
        tester,
        failingAnalyzeMealService(
          statusCode: 422,
          detail: 'No food detected in this photo. Please take a clear photo of a plate of food.',
        ),
      );
      expect(find.textContaining('No food detected'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      // Back on LogScreen — scan-frame UI, capture button, NOT a picker dialog.
      expect(find.text('Nutrition Scan'), findsOneWidget);
      expect(find.text('Center the dish inside the frame'), findsOneWidget);
      // The Analyzing route is gone from the stack.
      expect(find.byType(AnalyzingScreen), findsNothing);
      expect(find.textContaining('No food detected'), findsNothing);
    });

    testWidgets('low-confidence: "Retry" also goes back to the camera screen', (tester) async {
      await pumpFromCamera(tester, lowConfidenceAnalyzeMealService());
      expect(find.textContaining("isn't confident enough"), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('Nutrition Scan'), findsOneWidget);
      expect(find.byType(AnalyzingScreen), findsNothing);
    });
  });

  testWidgets('the top-right X on an error screen leaves the whole capture flow', (tester) async {
    await pumpAndOpen(
      tester,
      mealService: failingAnalyzeMealService(statusCode: 500, detail: 'Internal Server Error'),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Open'), findsOneWidget);
  });
}
