import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/providers/dashboard_provider.dart';
import 'package:nutrix/providers/exercise_provider.dart';
import 'package:nutrix/providers/reminders_provider.dart';
import 'package:nutrix/providers/history_provider.dart';
import 'package:nutrix/providers/insights_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/screens/splash_screen.dart';
import 'package:nutrix/widgets/brand_motion.dart';
import 'package:nutrix/services/meal_service.dart';
import 'package:nutrix/services/user_service.dart';

import 'support/fake_insights_service.dart';
import 'support/fake_meal_service.dart';
import 'support/fake_token_storage.dart';
import 'support/fake_user_service.dart';

void main() {
  // HomeScreen/UserSetupScreen (both possible Splash destinations for a
  // logged-in user) read from these providers, same as main.dart's
  // MultiProvider. HomeScreen also fires its own GET /api/meals on load,
  // hence the default [mealService] — otherwise a test landing on Home
  // would hit the real network and hang.
  Widget wrap({
    UserService? userService,
    MealService? mealService,
    FakeTokenStorage? tokenStorage,
  }) => MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => DashboardProvider()),
      ChangeNotifierProvider(create: (_) => HistoryProvider()),
      ChangeNotifierProvider(create: (_) => ProfileProvider()),
      // HomeScreen (a possible Splash destination) eager-loads insights.
      ChangeNotifierProvider(create: (_) => ExerciseProvider()),
      ChangeNotifierProvider(create: (_) => RemindersProvider()),
      ChangeNotifierProvider(
        create: (_) => InsightsProvider(
          service: fakeInsightsService(insights: const []),
          tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
        ),
      ),
    ],
    child: MaterialApp(
      home: SplashScreen(
        userService: userService,
        mealService: mealService ?? fakeMealService(),
        tokenStorage: tokenStorage,
      ),
    ),
  );

  Future<void> pumpAndWaitForSplash(
    WidgetTester tester, {
    UserService? userService,
    MealService? mealService,
    FakeTokenStorage? tokenStorage,
  }) async {
    await tester.pumpWidget(
      wrap(userService: userService, mealService: mealService, tokenStorage: tokenStorage),
    );
    // The splash's own 2s timer, then the resulting network call settling.
    await tester.pumpAndSettle(const Duration(seconds: 3));
  }

  UserService userServiceReturning({required bool isSetupComplete}) => fakeUserService(
    initial: {
      'id': '1',
      'name': 'Scheeza',
      'email': 'scheeza.wellness@email.com',
      'isSetupComplete': isSetupComplete,
    },
  );

  testWidgets('the logo and name sit in the middle of the screen', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(wrap(tokenStorage: FakeTokenStorage()));
    await tester.pump(const Duration(milliseconds: 1500));

    final middle = 390 / 2;
    expect(tester.getCenter(find.text('AI NUTRITION ANALYZER')).dx, closeTo(middle, 1));
    expect(tester.getCenter(find.text('Made for Pakistani food')).dx, closeTo(middle, 1));
    expect(tester.getCenter(find.byType(LeafMark)).dx, closeTo(middle, 1));
    expect(find.byType(DashedRing), findsNothing); // no turning dashed ring
    await tester.pumpAndSettle(const Duration(seconds: 3));
  });

  testWidgets('no token goes to Onboarding', (tester) async {
    await pumpAndWaitForSplash(tester, tokenStorage: FakeTokenStorage());

    expect(find.text('Skip'), findsOneWidget); // Onboarding-screen content
  });

  testWidgets('a valid token with setup complete goes straight to Home', (tester) async {
    await pumpAndWaitForSplash(
      tester,
      userService: userServiceReturning(isSetupComplete: true),
      tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
    );

    expect(find.text("Today's Meals"), findsOneWidget); // Home-screen content
  });

  testWidgets('a valid token with setup incomplete resumes at User Setup', (tester) async {
    await pumpAndWaitForSplash(
      tester,
      userService: userServiceReturning(isSetupComplete: false),
      tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
    );

    expect(find.text('Tell us about yourself'), findsOneWidget); // Setup Identity step
  });

  testWidgets('a 401 (invalid/expired token) clears it and goes to Onboarding', (tester) async {
    final tokenStorage = FakeTokenStorage()..savedToken = 'stale-token';
    final userService = UserService(
      baseUrl: 'http://localhost:5000',
      client: MockClient((request) async {
        return http.Response(jsonEncode({'message': 'Not authorized, invalid token'}), 401);
      }),
    );

    await pumpAndWaitForSplash(tester, userService: userService, tokenStorage: tokenStorage);

    expect(tokenStorage.savedToken, isNull);
    expect(find.text('Skip'), findsOneWidget); // Onboarding-screen content
  });

  testWidgets(
    'a network failure stays on the splash with Try again, without touching the token',
    (tester) async {
      final tokenStorage = FakeTokenStorage()..savedToken = 'test-token';
      final userService = UserService(
        baseUrl: 'http://localhost:5000',
        client: MockClient((request) async {
          throw http.ClientException('Connection refused');
        }),
      );

      await pumpAndWaitForSplash(tester, userService: userService, tokenStorage: tokenStorage);

      expect(tokenStorage.savedToken, 'test-token'); // untouched — might still be valid
      // Not Onboarding: a logged-in user must not look logged out.
      expect(find.text('Skip'), findsNothing);
      expect(find.byKey(const Key('splash-connection-error')), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    },
  );

  testWidgets('a 500 server error stays on the splash with Try again, without touching the token', (
    tester,
  ) async {
    final tokenStorage = FakeTokenStorage()..savedToken = 'test-token';
    final userService = UserService(
      baseUrl: 'http://localhost:5000',
      client: MockClient((request) async {
        return http.Response(jsonEncode({'message': 'Something went wrong.'}), 500);
      }),
    );

    await pumpAndWaitForSplash(tester, userService: userService, tokenStorage: tokenStorage);

    expect(tokenStorage.savedToken, 'test-token'); // untouched
    expect(find.text('Skip'), findsNothing);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('Try again goes to Home once the server answers', (tester) async {
    var calls = 0;
    final userService = UserService(
      baseUrl: 'http://localhost:5000',
      client: MockClient((request) async {
        if (request.url.path.endsWith('/api/users/me')) {
          calls += 1;
          if (calls == 1) throw http.ClientException('Connection refused');
          return http.Response(
            jsonEncode({
              'user': {
                'id': '1',
                'name': 'Scheeza',
                'email': 'scheeza.wellness@email.com',
                'isSetupComplete': true,
              },
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'message': 'Not found'}), 404);
      }),
    );

    await pumpAndWaitForSplash(
      tester,
      userService: userService,
      tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
    );
    expect(find.text('Try again'), findsOneWidget);

    await tester.tap(find.byKey(const Key('splash-retry')));
    await tester.pumpAndSettle(const Duration(seconds: 3));

    expect(calls, greaterThanOrEqualTo(2));
    expect(find.text("Today's Meals"), findsOneWidget); // Home
  });
}
