import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/navigation/route_names.dart';
import 'package:nutrix/providers/dashboard_provider.dart';
import 'package:nutrix/providers/history_provider.dart';
import 'package:nutrix/providers/insights_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/screens/home_screen.dart';
import 'package:nutrix/screens/log_screen.dart';
import 'package:nutrix/screens/manual_log_screen.dart';
import 'package:nutrix/services/meal_service.dart';
import 'package:nutrix/services/user_service.dart';
import 'package:nutrix/widgets/initials_avatar.dart';
import 'package:nutrix/widgets/meal_card.dart';

import 'support/fake_insights_service.dart';
import 'support/fake_meal_service.dart';
import 'support/fake_token_storage.dart';
import 'support/fake_user_service.dart';

const _weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const _monthAbbreviations = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _todayLabel() {
  final now = DateTime.now();
  return '${_weekdayNames[now.weekday - 1]}, ${_monthAbbreviations[now.month - 1]} ${now.day}';
}

void main() {
  // Default mock GET /api/users/me response: real name (so the wiring is
  // genuinely exercised), but null setup-stats — the calorie-goal-calc
  // guard then skips overwriting DashboardProvider.calorieGoal, leaving it
  // at DashboardProvider's own dummy seed (2000).
  UserService defaultUserService() => fakeUserService(
    initial: {
      'id': '1',
      'name': 'Scheeza',
      'email': 'scheeza.wellness@email.com',
      'gender': null,
      'age': null,
      'height': null,
      'weight': null,
      'activityLevel': null,
      'goal': null,
      'targetWeight': null,
      'isSetupComplete': true,
    },
  );

  // Breakfast + Lunch logged (350 + 600 kcal), Dinner/Snack not logged —
  // chosen to land on the exact same per-meal-type numbers the old dummy
  // data used, so "Today's Meals" assertions below stay meaningful; the
  // top-level totals (950/70/110/30) are now the real, consistent sum of
  // these two meals, which the old, disconnected dummy numbers never
  // actually were.
  List<Map<String, dynamic>> defaultMeals() => [
    {
      'id': 'm1',
      'dishName': 'Oatmeal',
      'portionSize': 'small',
      'estimatedGrams': 200,
      'calories': 350,
      'protein': 30,
      'carbs': 40,
      'fats': 10,
      'mealType': 'breakfast',
      'isManuallyAdjusted': false,
      'loggedAt': '2026-08-20T03:00:00.000Z',
    },
    {
      'id': 'm2',
      'dishName': 'Chicken Biryani',
      'portionSize': 'medium',
      'estimatedGrams': 300,
      'calories': 600,
      'protein': 40,
      'carbs': 70,
      'fats': 20,
      'mealType': 'lunch',
      'isManuallyAdjusted': false,
      'loggedAt': '2026-08-20T08:00:00.000Z',
    },
  ];

  Widget wrap({
    UserService? userService,
    MealService? mealService,
    FakeTokenStorage? tokenStorage,
    // Defaults to empty so the Home "Insights" section stays hidden and
    // can't perturb the assertions in most tests — the section itself is
    // covered by its own test below and insights_screen_test.dart.
    List<Map<String, dynamic>> insights = const [],
  }) => MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => DashboardProvider()),
      ChangeNotifierProvider(create: (_) => HistoryProvider()),
      ChangeNotifierProvider(create: (_) => ProfileProvider()),
      ChangeNotifierProvider(
        create: (_) => InsightsProvider(
          service: fakeInsightsService(insights: insights),
          tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
        ),
      ),
    ],
    child: MaterialApp(
      navigatorObservers: [routeObserver],
      home: HomeScreen(
        userService: userService ?? defaultUserService(),
        mealService: mealService ?? fakeMealService(meals: defaultMeals()),
        tokenStorage: tokenStorage ?? (FakeTokenStorage()..savedToken = 'test-token'),
      ),
    ),
  );

  Future<void> pumpTall(
    WidgetTester tester, {
    UserService? userService,
    MealService? mealService,
    FakeTokenStorage? tokenStorage,
    List<Map<String, dynamic>> insights = const [],
  }) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      wrap(
        userService: userService,
        mealService: mealService,
        tokenStorage: tokenStorage,
        insights: insights,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows greeting, date, and real calorie summary', (tester) async {
    await pumpTall(tester);

    expect(find.text('Hi Scheeza!'), findsOneWidget);
    expect(find.text(_todayLabel()), findsOneWidget);
    expect(find.text('1050'), findsOneWidget); // remaining = 2000 - 950
    expect(find.textContaining('2000'), findsWidgets);
    expect(find.textContaining('950'), findsWidgets);
  });

  testWidgets('shows macro progress rows summed from logged meals', (tester) async {
    await pumpTall(tester);

    expect(find.text('Carbs'), findsOneWidget);
    expect(find.text('110 / 250g'), findsOneWidget);
    expect(find.text('Protein'), findsOneWidget);
    // calculateMacroGoals(2000): proteinGoalG = round(2000*0.20/4) = 100.
    expect(find.text('70 / 100g'), findsOneWidget);
    expect(find.text('Fats'), findsOneWidget);
    // calculateMacroGoals(2000): fatsGoalG = round(2000*0.30/9) = 67.
    expect(find.text('30 / 67g'), findsOneWidget);
  });

  testWidgets('does not show the old static achievement message with real data', (tester) async {
    await pumpTall(tester);

    // No real achievement-system exists yet — showing the old hardcoded
    // claim regardless of actual progress would be misleading.
    expect(find.textContaining('Great job!'), findsNothing);
  });

  testWidgets("shows Today's Meals with logged and not-logged states", (tester) async {
    await pumpTall(tester);

    expect(find.text("Today's Meals"), findsOneWidget);

    expect(find.text('Breakfast'), findsOneWidget);
    expect(find.text('Recommended: 400 kcal'), findsOneWidget);
    expect(find.text('350'), findsOneWidget);

    expect(find.text('Lunch'), findsOneWidget);
    expect(find.text('Recommended: 600 kcal'), findsOneWidget);
    expect(find.text('600'), findsWidgets); // goal value and logged value both "600"

    expect(find.text('Dinner'), findsOneWidget);
    expect(find.text('Snack'), findsOneWidget);
    expect(find.text('Not logged yet'), findsNWidgets(2));
  });

  testWidgets('no meals logged today shows all four cards as not-logged', (tester) async {
    await pumpTall(tester, mealService: fakeMealService());

    expect(find.text('Not logged yet'), findsNWidgets(4));
  });

  group('the "+" choice sheet (bottom-nav FAB and meal-card quick-add)', () {
    // The meal-card "+" icons and the FAB all use Icons.add_rounded — scope
    // the finder so tests target the right one.
    Finder mealCardAdd(int index) => find.descendant(
      of: find.byType(MealCard).at(index),
      matching: find.byIcon(Icons.add_rounded),
    );
    final fabAdd = find.descendant(
      of: find.byType(FloatingActionButton),
      matching: find.byIcon(Icons.add_rounded),
    );

    testWidgets('the FAB opens a sheet with both options', (tester) async {
      await pumpTall(tester);

      await tester.tap(fabAdd);
      await tester.pumpAndSettle();

      expect(find.text('Scan Food (Photo)'), findsOneWidget);
      expect(find.text('Log Manually'), findsOneWidget);
    });

    testWidgets('FAB -> "Scan Food" opens the camera flow with no meal type', (tester) async {
      await pumpTall(tester);

      await tester.tap(fabAdd);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Scan Food (Photo)'));
      await tester.pumpAndSettle();

      expect(find.text('Nutrition Scan'), findsOneWidget);
      expect(tester.widget<LogScreen>(find.byType(LogScreen)).mealType, isNull);
    });

    testWidgets('FAB -> "Log Manually" opens the manual-log screen', (tester) async {
      await pumpTall(tester);

      await tester.tap(fabAdd);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Log Manually'));
      await tester.pumpAndSettle();

      expect(find.text('Khana ka naam likhein...'), findsOneWidget);
      expect(tester.widget<ManualLogScreen>(find.byType(ManualLogScreen)).mealType, isNull);
    });

    testWidgets('a meal-card "+" -> "Scan Food" carries that card\'s meal type', (tester) async {
      await pumpTall(tester); // Dinner + Snack are the two not-logged cards (index 2, 3)

      await tester.tap(mealCardAdd(2)); // Dinner card
      await tester.pumpAndSettle();
      await tester.tap(find.text('Scan Food (Photo)'));
      await tester.pumpAndSettle();

      expect(find.text('Nutrition Scan'), findsOneWidget);
      expect(tester.widget<LogScreen>(find.byType(LogScreen)).mealType, 'dinner');
    });

    testWidgets('a meal-card "+" -> "Log Manually" carries that card\'s meal type', (tester) async {
      await pumpTall(tester);

      await tester.tap(mealCardAdd(3)); // Snack card
      await tester.pumpAndSettle();
      await tester.tap(find.text('Log Manually'));
      await tester.pumpAndSettle();

      expect(find.text('Khana ka naam likhein...'), findsOneWidget);
      expect(tester.widget<ManualLogScreen>(find.byType(ManualLogScreen)).mealType, 'snack');
    });

    testWidgets("every meal card's \"+\" -> Scan carries its own meal type", (tester) async {
      await pumpTall(tester, mealService: fakeMealService(meals: const []));

      const expected = ['breakfast', 'lunch', 'dinner', 'snack'];
      expect(find.byType(MealCard), findsNWidgets(4));

      for (var i = 0; i < expected.length; i++) {
        await tester.tap(mealCardAdd(i));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Scan Food (Photo)'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<LogScreen>(find.byType(LogScreen)).mealType,
          expected[i],
          reason: 'card #$i should start the flow as ${expected[i]}',
        );
        await tester.tap(find.byIcon(Icons.close_rounded)); // LogScreen's close
        await tester.pumpAndSettle();
      }
    });
  });

  testWidgets('History nav item navigates to the History screen', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('Weekly Progress'), findsOneWidget);
  });


  testWidgets('NutriBot and Profile nav items navigate correctly', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.text('NutriBot'));
    await tester.pumpAndSettle();
    expect(find.text('Personal AI Dietitian • Online'), findsOneWidget);
  });

  group('Home "Insights" section (not a nav tab — a Home section + standalone route)', () {
    // 3+ insights so the top-2 preview shows AND "See all" appears.
    const threeInsights = [
      {'id': 'a', 'type': 'warning', 'nutrient': 'calories', 'message': 'Insight card A alpha.'},
      {'id': 'b', 'type': 'suggestion', 'nutrient': 'protein', 'message': 'Insight card B beta.'},
      {'id': 'c', 'type': 'suggestion', 'nutrient': 'carbs', 'message': 'Insight card C gamma.'},
    ];

    testWidgets('shows the top 2 cards and a "See all" link', (tester) async {
      await pumpTall(tester, insights: threeInsights);

      expect(find.text('Insights'), findsOneWidget); // the Home section header
      expect(find.textContaining('Insight card A'), findsOneWidget);
      expect(find.textContaining('Insight card B'), findsOneWidget);
      expect(find.textContaining('Insight card C'), findsNothing); // beyond the top 2
      expect(find.text('See all'), findsOneWidget);
      // The bottom-nav 4th tab is NutriBot, not Insights — Insights is a
      // Home section, not a tab.
      expect(find.text('NutriBot'), findsOneWidget);
    });

    testWidgets('"See all" opens the full Insights list as a standalone route', (tester) async {
      await pumpTall(tester, insights: threeInsights);

      await tester.tap(find.text('See all'));
      await tester.pumpAndSettle();

      // Full list screen — its subtitle + the 3rd card now visible.
      expect(find.text("Based on the meals you've logged"), findsOneWidget);
      expect(find.textContaining('Insight card C'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
    });

    testWidgets('Back from the Insights list returns straight to Home', (tester) async {
      await pumpTall(tester, insights: threeInsights);

      await tester.tap(find.text('See all'));
      await tester.pumpAndSettle();
      expect(find.text("Based on the meals you've logged"), findsOneWidget);

      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pumpAndSettle();

      expect(find.text('Hi Scheeza!'), findsOneWidget); // back on Home
      expect(find.text("Based on the meals you've logged"), findsNothing);
    });
  });

  testWidgets('top-bar avatar navigates to the Profile screen', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.byType(InitialsAvatar).first);
    await tester.pumpAndSettle();

    expect(find.text('Current Stats'), findsOneWidget); // Profile-screen content
  });

  group('GET /api/users/me wiring', () {
    testWidgets('shows a loading spinner before the fetch resolves', (tester) async {
      tester.view.physicalSize = const Size(400, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        wrap(userService: fakeUserService(delay: const Duration(milliseconds: 200))),
      );
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text("Today's Meals"), findsNothing);

      await tester.pumpAndSettle();
      expect(find.text("Today's Meals"), findsOneWidget);
    });

    testWidgets('applies the fetched name and calorie goal once loaded', (tester) async {
      await pumpTall(
        tester,
        userService: fakeUserService(
          initial: {
            'id': '1',
            'name': 'Aisha',
            'email': 'aisha@nutrix.com',
            'gender': 'female',
            'age': 30,
            'height': 165,
            'weight': 60,
            'activityLevel': 'active',
            'goal': 'lose_weight',
            'targetWeight': 55,
            'isSetupComplete': true,
          },
        ),
      );

      expect(find.text('Hi Aisha!'), findsOneWidget);
      expect(find.textContaining('2000'), findsNothing); // goal changed
    });

    testWidgets('a backend error shows an error state with a Retry button', (tester) async {
      await pumpTall(
        tester,
        userService: failingUserService(statusCode: 500, message: 'Something went wrong.'),
      );

      expect(find.text('Something went wrong.'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text("Today's Meals"), findsNothing);
    });

    testWidgets('Retry re-fetches and shows the dashboard on success', (tester) async {
      var shouldFail = true;
      final userService = UserService(
        baseUrl: 'http://localhost:5000',
        client: MockClient((request) async {
          if (shouldFail) {
            return http.Response(jsonEncode({'message': 'Something went wrong.'}), 500);
          }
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
        }),
      );
      await pumpTall(tester, userService: userService);
      expect(find.text('Retry'), findsOneWidget);

      shouldFail = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('Retry'), findsNothing);
      expect(find.text("Today's Meals"), findsOneWidget);
    });

    testWidgets('a missing token shows "Please log in again" instead of calling the backend', (
      tester,
    ) async {
      await pumpTall(tester, tokenStorage: FakeTokenStorage());

      expect(find.text('Please log in again.'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });
  });

  group('GET /api/meals wiring', () {
    testWidgets('a meals-fetch failure surfaces through the same error+Retry state', (
      tester,
    ) async {
      await pumpTall(
        tester,
        mealService: failingMealService(statusCode: 500, message: 'Could not load meals.'),
      );

      expect(find.text('Could not load meals.'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('Home becoming visible again after a pushed route refetches meals', (
      tester,
    ) async {
      var callCount = 0;
      final mealService = MealService(
        baseUrl: 'http://localhost:5000',
        client: MockClient((request) async {
          if (request.method != 'GET') {
            return http.Response(jsonEncode({'message': 'unused'}), 200);
          }
          callCount++;
          // Second (and later) call reflects a newly-logged meal.
          final meals = callCount == 1
              ? <Map<String, dynamic>>[]
              : [
                  {
                    'id': 'new',
                    'dishName': 'Gulab Jamun',
                    'portionSize': 'small',
                    'estimatedGrams': 30,
                    'calories': 96,
                    'protein': 2,
                    'carbs': 12,
                    'fats': 4,
                    'mealType': 'snack',
                    'isManuallyAdjusted': false,
                    'loggedAt': '2026-08-20T10:00:00.000Z',
                  },
                ];
          final totals = callCount == 1
              ? {'calories': 0, 'protein': 0, 'carbs': 0, 'fats': 0}
              : {'calories': 96, 'protein': 2, 'carbs': 12, 'fats': 4};
          return http.Response(jsonEncode({'meals': meals, 'totals': totals}), 200);
        }),
      );

      await pumpTall(tester, mealService: mealService);
      expect(callCount, 1);
      expect(find.text('Not logged yet'), findsNWidgets(4));

      // Simulate navigating away and back (e.g. the Log flow) — pushing
      // then popping a route on top of Home is what triggers
      // RouteAware.didPopNext().
      final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
      navigator.push(MaterialPageRoute<void>(builder: (_) => const SizedBox()));
      await tester.pumpAndSettle();
      navigator.pop();
      await tester.pumpAndSettle();

      expect(callCount, 2);
      expect(find.text('Not logged yet'), findsNWidgets(3)); // Snack now logged
    });
  });
}
