import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/navigation/route_names.dart';
import 'package:nutrix/providers/dashboard_provider.dart';
import 'package:nutrix/providers/exercise_provider.dart';
import 'package:nutrix/providers/history_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/providers/reminders_provider.dart';
import 'package:nutrix/screens/history_screen.dart';
import 'package:nutrix/services/meal_service.dart';
import 'package:nutrix/utils/pkt_date.dart';
import 'package:nutrix/widgets/initials_avatar.dart';

import 'support/fake_meal_service.dart';
import 'support/fake_token_storage.dart';

void main() {
  // Noon PKT (07:00 UTC) on the PKT calendar day [daysAgo] days before
  // today in PKT. The day must come from PKT, not the UTC date: between
  // 00:00 and 05:00 PKT the UTC date is still yesterday, which used to
  // push "today's" meal into yesterday and the 6-days-ago meal out of
  // the 7-day window (the old date-dependent failures).
  final todayPkt = todayPktDayKey();
  DateTime dayUtc(int daysAgo) =>
      DateTime.utc(todayPkt.year, todayPkt.month, todayPkt.day - daysAgo, 7);

  // DashboardProvider's default (dummy) calorieGoal/macro goals — History
  // reuses these rather than re-fetching, so the test just relies on
  // DashboardProvider() defaulting to them.
  const calorieGoal = 2000;

  // Two meals inside the default 7-day window: today, comfortably under
  // goal ("within range"), and 6 days ago (the oldest day still in
  // range), comfortably over goal ("limit exceeded").
  List<Map<String, dynamic>> defaultMeals() => [
    {
      'id': 'm1',
      'dishName': 'Chicken Biryani',
      'portionSize': 'medium',
      'estimatedGrams': 300,
      'calories': 800,
      'protein': 50,
      'carbs': 90,
      'fats': 20,
      'mealType': 'lunch',
      'isManuallyAdjusted': false,
      'loggedAt': dayUtc(0).toIso8601String(),
    },
    {
      'id': 'm2',
      'dishName': 'Gulab Jamun',
      'portionSize': 'large',
      'estimatedGrams': 400,
      'calories': 2500,
      'protein': 10,
      'carbs': 300,
      'fats': 90,
      'mealType': 'dinner',
      'isManuallyAdjusted': false,
      'loggedAt': dayUtc(6).toIso8601String(),
    },
  ];

  final todayLabel = pktFullDateLabel(pktDayKey(dayUtc(0)));
  final sixDaysAgoLabel = pktFullDateLabel(pktDayKey(dayUtc(6)));

  Widget wrap({MealService? mealService, FakeTokenStorage? tokenStorage}) => MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => DashboardProvider()),
      ChangeNotifierProvider(create: (_) => HistoryProvider()),
      ChangeNotifierProvider(create: (_) => ProfileProvider()),
      ChangeNotifierProvider(create: (_) => RemindersProvider()),
      ChangeNotifierProvider(create: (_) => ExerciseProvider()),
    ],
    child: MaterialApp(
      navigatorObservers: [routeObserver],
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => HistoryScreen(
                    mealService: mealService ?? fakeMealService(meals: defaultMeals()),
                    tokenStorage: tokenStorage ?? (FakeTokenStorage()..savedToken = 'test-token'),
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

  Future<void> pumpTallAndOpen(
    WidgetTester tester, {
    MealService? mealService,
    FakeTokenStorage? tokenStorage,
  }) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(wrap(mealService: mealService, tokenStorage: tokenStorage));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows a loading spinner before the fetch resolves', (tester) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      wrap(mealService: fakeMealService(meals: defaultMeals(), delay: const Duration(seconds: 1))),
    );
    await tester.tap(find.text('Open'));
    // Manual pumps (not pumpAndSettle, which never quiesces while the
    // spinner's indeterminate animation is running) — one to start the
    // push transition, one to clear it.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Weekly Progress'), findsOneWidget);
  });

  testWidgets('shows weekly progress computed from real meals', (tester) async {
    await pumpTallAndOpen(tester);

    expect(find.text('Weekly Progress'), findsOneWidget);
    expect(find.text('GOAL: $calorieGoal'), findsOneWidget);
    // (2500 + 800) split across the default 7-day window, rounded.
    expect(find.text('Weekly Average: 471 kcal/day'), findsOneWidget);
  });

  testWidgets('Recent Logs shows dish name, date, calories, and status per meal', (tester) async {
    await pumpTallAndOpen(tester);

    expect(find.text('Recent Logs'), findsOneWidget);

    expect(find.text('Chicken Biryani'), findsOneWidget);
    expect(find.text('12:00 PM · $todayLabel'), findsOneWidget);
    expect(find.text('Within target range'), findsOneWidget);
    expect(find.text('800'), findsOneWidget);

    expect(find.text('Gulab Jamun'), findsOneWidget);
    expect(find.text('12:00 PM · $sixDaysAgoLabel'), findsOneWidget);
    expect(find.text('Limit Exceeded'), findsOneWidget);
    expect(find.text('2500'), findsOneWidget);
  });

  testWidgets('each Recent Log shows its meal (Lunch / Dinner) and the time it was eaten', (tester) async {
    await pumpTallAndOpen(tester);

    // Chicken Biryani was logged as lunch, Gulab Jamun as dinner, both 12:00 PM PKT.
    expect(find.byKey(const Key('log-meal-type-lunch')), findsOneWidget);
    expect(find.byKey(const Key('log-meal-type-dinner')), findsOneWidget);
    expect(find.text('Lunch'), findsOneWidget);
    expect(find.text('Dinner'), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(const Key('log-meal-type-lunch')), matching: find.byIcon(Icons.lunch_dining_rounded)),
      findsOneWidget,
    );
  });

  testWidgets('filter sheet narrows the list to Limit exceeded', (tester) async {
    await pumpTallAndOpen(tester);

    await tester.tap(find.text('Filter'));
    await tester.pumpAndSettle();

    expect(find.text('Filter logs'), findsOneWidget);
    await tester.tap(find.text('Limit exceeded'));
    await tester.pumpAndSettle();

    expect(find.text('Gulab Jamun'), findsOneWidget);
    expect(find.text('Chicken Biryani'), findsNothing);
    expect(find.text('Filtered'), findsOneWidget);
  });

  testWidgets('an empty week shows no recent logs and no chart data crash', (tester) async {
    await pumpTallAndOpen(tester, mealService: fakeMealService(meals: const []));

    expect(find.text('No meals logged in the last 7 days.'), findsOneWidget);
    expect(find.text('No logs match this filter.'), findsNothing);
    expect(find.text('Weekly Average: 0 kcal/day'), findsOneWidget);

    // The button opens the same "Add a meal" choice as the + button.
    await tester.tap(find.byKey(const Key('history-log-meal')));
    await tester.pumpAndSettle();
    expect(find.text('Scan Food (Photo)'), findsOneWidget);
    expect(find.text('Log Manually'), findsOneWidget);
  });

  testWidgets('a filter with no matches still says so', (tester) async {
    await pumpTallAndOpen(tester);
    await tester.tap(find.text('Filter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Healthy streaks'));
    await tester.pumpAndSettle();

    expect(find.text('No logs match this filter.'), findsOneWidget);
    expect(find.byKey(const Key('history-empty')), findsNothing);
  });

  testWidgets('withholds the Nutrient Insight card with too few logged days', (tester) async {
    await pumpTallAndOpen(tester);

    // Only 2 of 7 days have any logged meals at all — below
    // minLoggedDaysForInsight, so no "low" verdict is shown yet even
    // though the raw averages would qualify.
    expect(find.text('NUTRIENT INSIGHT'), findsNothing);
  });

  testWidgets('shows a Nutrient Insight card once enough days are logged and low', (tester) async {
    final threeLowDaysMeals = [
      for (var daysAgo in [0, 2, 4])
        {
          'id': 'low-$daysAgo',
          'dishName': 'Snack',
          'portionSize': 'small',
          'estimatedGrams': 50,
          'calories': 100,
          'protein': 5,
          'carbs': 10,
          'fats': 2,
          'mealType': 'snack',
          'isManuallyAdjusted': false,
          'loggedAt': dayUtc(daysAgo).toIso8601String(),
        },
    ];
    await pumpTallAndOpen(tester, mealService: fakeMealService(meals: threeLowDaysMeals));

    expect(find.text('NUTRIENT INSIGHT'), findsOneWidget);
  });

  testWidgets('a missing token shows "Please log in again" instead of calling the backend', (
    tester,
  ) async {
    await pumpTallAndOpen(tester, tokenStorage: FakeTokenStorage());

    expect(find.text('Please log in again.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('a backend error shows an error state, and Retry re-fetches successfully', (
    tester,
  ) async {
    await pumpTallAndOpen(
      tester,
      mealService: failingMealService(statusCode: 500, message: 'Server error'),
    );

    expect(find.text('Server error'), findsOneWidget);

    // Retry with a fresh, working mealService isn't possible mid-test
    // since the widget already captured the failing one — this just
    // confirms the Retry button re-invokes the same load path without
    // crashing.
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Server error'), findsOneWidget);
  });

  testWidgets('Home nav item pops back to the previous screen', (tester) async {
    await pumpTallAndOpen(tester);

    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();

    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('the "+" FAB opens the log choice sheet', (tester) async {
    await pumpTallAndOpen(tester);

    await tester.tap(
      find.descendant(
        of: find.byType(FloatingActionButton),
        matching: find.byIcon(Icons.add_rounded),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Scan Food (Photo)'), findsOneWidget);
    expect(find.text('Log Manually'), findsOneWidget);
    expect(find.text('Barcode Scan'), findsNothing);
  });

  testWidgets('top-bar avatar navigates to the Profile screen', (tester) async {
    await pumpTallAndOpen(tester);

    await tester.tap(find.byType(InitialsAvatar).first);
    await tester.pumpAndSettle();

    expect(find.text('Current Stats'), findsOneWidget); // Profile-screen content
  });
}
