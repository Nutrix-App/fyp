import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/navigation/route_names.dart';
import 'package:nutrix/providers/dashboard_provider.dart';
import 'package:nutrix/providers/exercise_provider.dart';
import 'package:nutrix/providers/reminders_provider.dart';
import 'package:nutrix/providers/history_provider.dart';
import 'package:nutrix/providers/insights_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/screens/exercise_screen.dart';
import 'package:nutrix/screens/home_screen.dart';
import 'package:nutrix/screens/log_screen.dart';
import 'package:nutrix/screens/manual_log_screen.dart';
import 'package:nutrix/services/meal_service.dart';
import 'package:nutrix/services/notification_actions.dart';
import 'package:nutrix/services/user_service.dart';
import 'package:nutrix/utils/pkt_date.dart';
import 'package:nutrix/widgets/initials_avatar.dart';
import 'package:nutrix/widgets/meal_card.dart';
import 'package:nutrix/widgets/weekly_consistency_card.dart';

import 'support/fake_insights_service.dart';
import 'support/fake_scan_camera.dart';
import 'support/fake_meal_service.dart';
import 'support/fake_reminder_service.dart';
import 'support/fake_token_storage.dart';
import 'support/fake_user_service.dart';
import 'support/tiny_image.dart';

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
  // The Scan Food screen opens a camera; use a fake one here.
  setUp(() => createScanCamera = FakeScanCamera.new);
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
    RemindersProvider? reminders,
  }) => MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => DashboardProvider()),
      ChangeNotifierProvider(create: (_) => HistoryProvider()),
      ChangeNotifierProvider(create: (_) => ProfileProvider()),
      ChangeNotifierProvider(create: (_) => ExerciseProvider()),
      ChangeNotifierProvider(create: (_) => reminders ?? RemindersProvider()),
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
    RemindersProvider? reminders,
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
        reminders: reminders,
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

    testWidgets('the FAB opens a sheet with all three options', (tester) async {
      await pumpTall(tester);

      await tester.tap(fabAdd);
      await tester.pumpAndSettle();

      expect(find.text('Scan Food (Photo)'), findsOneWidget);
      expect(find.text('Log Manually'), findsOneWidget);
      expect(find.text('Barcode Scan'), findsOneWidget);
    });

    testWidgets('FAB -> "Scan Food" opens the camera flow with no meal type', (tester) async {
      await pumpTall(tester);

      await tester.tap(fabAdd);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Scan Food (Photo)'));
      await tester.pumpAndSettle();

      expect(find.text('Scan Food'), findsOneWidget);
      expect(tester.widget<LogScreen>(find.byType(LogScreen)).mealType, isNull);
    });

    testWidgets('FAB -> "Log Manually" opens the manual-log screen', (tester) async {
      await pumpTall(tester);

      await tester.tap(fabAdd);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Log Manually'));
      await tester.pumpAndSettle();

      expect(find.text('Search food (English or Roman Urdu)...'), findsOneWidget);
      expect(tester.widget<ManualLogScreen>(find.byType(ManualLogScreen)).mealType, isNull);
    });

    testWidgets('a meal-card "+" -> "Scan Food" carries that card\'s meal type', (tester) async {
      await pumpTall(tester); // Dinner + Snack are the two not-logged cards (index 2, 3)

      await tester.tap(mealCardAdd(2)); // Dinner card
      await tester.pumpAndSettle();
      await tester.tap(find.text('Scan Food (Photo)'));
      await tester.pumpAndSettle();

      expect(find.text('Scan Food'), findsOneWidget);
      expect(tester.widget<LogScreen>(find.byType(LogScreen)).mealType, 'dinner');
    });

    testWidgets('a meal-card "+" -> "Log Manually" carries that card\'s meal type', (tester) async {
      await pumpTall(tester);

      await tester.tap(mealCardAdd(3)); // Snack card
      await tester.pumpAndSettle();
      await tester.tap(find.text('Log Manually'));
      await tester.pumpAndSettle();

      expect(find.text('Search food (English or Roman Urdu)...'), findsOneWidget);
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


  testWidgets('Exercise and Profile nav items navigate correctly', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.text('Exercise'));
    await tester.pumpAndSettle();
    expect(find.text("TODAY'S WORKOUT"), findsOneWidget);
  });

  group('Home "Insights" section (not a nav tab — a Home section + standalone route)', () {
    // 3+ insights so the top-2 preview shows AND "See all" appears.
    const threeInsights = [
      {'id': 'a', 'type': 'warning', 'nutrient': 'calories', 'message': 'Insight card A alpha.'},
      {'id': 'b', 'type': 'suggestion', 'nutrient': 'protein', 'message': 'Insight card B beta.'},
      {'id': 'c', 'type': 'suggestion', 'nutrient': 'carbs', 'message': 'Insight card C gamma.'},
    ];

    testWidgets('insights are a toast stack that spreads out on tap', (tester) async {
      await pumpTall(tester, insights: threeInsights);

      expect(find.text('Insights'), findsOneWidget); // the Home section header
      expect(find.text('See all'), findsOneWidget);
      expect(find.text('Tap to see all 3'), findsOneWidget);
      Rect card(String letter) => tester.getRect(find.textContaining('Insight card $letter'));
      // Folded: B sits behind A, not below it.
      expect(card('B').top, lessThan(card('A').bottom));

      await tester.tap(find.byKey(const Key('insight-stack')));
      await tester.pumpAndSettle();
      expect(find.text('Show less'), findsOneWidget);
      // Spread out: one below the other.
      expect(card('B').top, greaterThan(card('A').bottom));
      expect(card('C').top, greaterThan(card('B').bottom));

      await tester.tap(find.byKey(const Key('insight-stack')));
      await tester.pumpAndSettle();
      expect(find.text('Tap to see all 3'), findsOneWidget);
      expect(card('B').top, lessThan(card('A').bottom));
      // The bottom-nav 4th tab is Exercise, not Insights — Insights is a
      // Home section, not a tab.
      expect(find.text('Exercise'), findsOneWidget);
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

  group('Weekly Consistency card', () {
    // History meals across the last 7 PKT days (goal stays 2000 for the
    // default user). Within range: today, -1, -4  -> 3/7. Streak counts
    // back from today: today (within) + -1 (within), then -2 is much-over
    // -> streak of 2.
    MealService consistencyMealService() {
      String isoDaysAgo(int daysAgo) {
        // Noon PKT that day, expressed in UTC (PKT = UTC+5).
        final key = todayPktDayKey().subtract(Duration(days: daysAgo));
        return key.add(const Duration(hours: 7)).toIso8601String();
      }

      Map<String, dynamic> meal(String id, int calories, int daysAgo) => {
        'id': id,
        'dishName': 'Something',
        'portionSize': 'medium',
        'estimatedGrams': 100,
        'calories': calories,
        'protein': 0,
        'carbs': 0,
        'fats': 0,
        'mealType': 'lunch',
        'isManuallyAdjusted': false,
        'loggedAt': isoDaysAgo(daysAgo),
      };

      final history = [
        meal('h0', 1500, 0), // today  -> within range
        meal('h1', 1800, 1), // -> within range
        meal('h2', 2600, 2), // -> much over (red)
        // day -3: nothing logged -> grey
        meal('h4', 1900, 4), // -> within range
        meal('h5', 2100, 5), // -> slightly over (amber)
        // day -6: nothing logged -> grey
      ];

      return MealService(
        baseUrl: 'http://localhost:5000',
        client: MockClient((request) async {
          if (request.method == 'GET' && request.url.path.endsWith('/history')) {
            return http.Response(jsonEncode({'meals': history}), 200);
          }
          if (request.method == 'GET') {
            return http.Response(
              jsonEncode({
                'meals': <Map<String, dynamic>>[],
                'totals': {'calories': 0, 'protein': 0, 'carbs': 0, 'fats': 0},
              }),
              200,
            );
          }
          return http.Response(jsonEncode({'message': 'unused'}), 200);
        }),
      );
    }

    testWidgets('renders 7 heatmap cells with the percentage + streak text', (tester) async {
      await pumpTall(tester, mealService: consistencyMealService());

      expect(find.text('Weekly Consistency'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(WeeklyConsistencyCard),
          matching: find.byType(AspectRatio),
        ),
        findsNWidgets(7),
      );
      expect(find.text('43% (3/7 din target ke andar)'), findsOneWidget);
      expect(find.text('2-Day Streak'), findsOneWidget);
      expect(find.byIcon(Icons.local_fire_department_rounded), findsOneWidget);
    });

    testWidgets('a week with nothing logged in it shows 0% and no streak', (tester) async {
      // defaultMeals() are dated well outside the trailing 7-day window.
      await pumpTall(tester);

      expect(find.text('0% (0/7 din target ke andar)'), findsOneWidget);
      expect(find.text('No streak yet'), findsOneWidget);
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
      // Let the (also delayed) profile-photo fetch finish.
      await tester.pump(const Duration(milliseconds: 300));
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

    testWidgets('a custom calorie goal saved on the account wins over the calculated one', (tester) async {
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
            'customCalorieGoal': 1800,
            'isSetupComplete': true,
          },
        ),
      );

      final context = tester.element(find.text('Hi Aisha!'));
      final dashboard = context.read<DashboardProvider>().data;
      expect(dashboard.calorieGoal, 1800);
      expect(dashboard.proteinGoalG, 90);
      final profile = context.read<ProfileProvider>().profile;
      expect(profile.useCustomCalorieGoal, isTrue);
      expect(profile.customCalorieGoalKcal, 1800);
    });

    testWidgets('loads the saved profile photo once, not on every return to Home', (tester) async {
      final photo = tinyPng;
      final photos = FakePhotoStore(bytes: photo);
      await pumpTall(tester, userService: fakeUserService(photos: photos));

      final profile = tester.element(find.byType(HomeScreen)).read<ProfileProvider>();
      expect(profile.photoBytes, photo);
      expect(tester.widget<InitialsAvatar>(find.byType(InitialsAvatar)).photoBytes, photo);

      // Coming back to Home reloads the dashboard, but not the photo.
      tester.state<NavigatorState>(find.byType(Navigator)).push(
        MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('Other'))),
      );
      await tester.pumpAndSettle();
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      expect(photos.fetches, 1);
    });

    UserService userWithDob(String? dob) => fakeUserService(
      initial: {
        'id': '1',
        'name': 'Scheeza Ahmad',
        'email': 'scheeza.wellness@email.com',
        'dateOfBirth': dob,
        'isSetupComplete': true,
      },
    );

    String dobString(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    testWidgets('on the user\'s birthday Home shows a birthday card', (tester) async {
      final now = DateTime.now();
      await pumpTall(tester, userService: userWithDob(dobString(DateTime(now.year - 25, now.month, now.day))));

      expect(find.byKey(const Key('birthday-card')), findsOneWidget);
      expect(find.text('Happy Birthday, Scheeza!'), findsOneWidget);
    });

    testWidgets('on other days there is no birthday card', (tester) async {
      final notToday = DateTime.now().add(const Duration(days: 2));
      await pumpTall(tester, userService: userWithDob(dobString(DateTime(notToday.year - 25, notToday.month, notToday.day))));
      expect(find.text("Today's Meals"), findsOneWidget);
      expect(find.byKey(const Key('birthday-card')), findsNothing);
    });

    testWidgets('without a date of birth there is no birthday card', (tester) async {
      await pumpTall(tester, userService: userWithDob(null));
      expect(find.text("Today's Meals"), findsOneWidget);
      expect(find.byKey(const Key('birthday-card')), findsNothing);
    });

    testWidgets('keeps the phone\'s birthday wish in step with the account, without a prompt', (tester) async {
      final phone = FakeReminderNotifications();
      await pumpTall(
        tester,
        userService: userWithDob('2000-12-14'),
        reminders: RemindersProvider(notifications: phone),
      );

      expect(phone.birthday!.dateOfBirth, DateTime(2000, 12, 14));
      expect(phone.birthday!.name, 'Scheeza Ahmad');
      expect(phone.permissionRequests, 0);
    });

    testWidgets('no saved photo: initials stay', (tester) async {
      final photos = FakePhotoStore();
      await pumpTall(tester, userService: fakeUserService(photos: photos));

      expect(photos.fetches, 1);
      expect(tester.widget<InitialsAvatar>(find.byType(InitialsAvatar)).photoBytes, isNull);
      expect(tester.element(find.byType(HomeScreen)).read<ProfileProvider>().photoFetched, isTrue);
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
          // The Weekly Consistency card also GETs /history each load — not
          // what this test is counting.
          if (request.url.path.endsWith('/history')) {
            return http.Response(jsonEncode({'meals': <Map<String, dynamic>>[]}), 200);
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

  group('workout reminder taps', () {
    tearDown(() => pendingNotificationIntent.value = null);

    testWidgets('"Start workout" opens the Exercise tab and starts the workout', (tester) async {
      await pumpTall(tester);
      pendingNotificationIntent.value = NotificationIntent.startWorkout;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      final screen = tester.widget<ExerciseScreen>(find.byType(ExerciseScreen));
      expect(screen.autoStart, isTrue);
      expect(pendingNotificationIntent.value, isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('tapping the reminder itself opens the Exercise tab without starting', (tester) async {
      await pumpTall(tester);
      pendingNotificationIntent.value = NotificationIntent.openExercise;
      await tester.pumpAndSettle();

      expect(tester.widget<ExerciseScreen>(find.byType(ExerciseScreen)).autoStart, isFalse);
    });

    testWidgets('a tap that came before Home was on screen is handled once Home shows', (tester) async {
      pendingNotificationIntent.value = NotificationIntent.openExercise;
      await pumpTall(tester);

      expect(find.byType(ExerciseScreen), findsOneWidget);
      expect(pendingNotificationIntent.value, isNull);
    });
  });
}
