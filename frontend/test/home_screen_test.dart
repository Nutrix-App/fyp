import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/providers/dashboard_provider.dart';
import 'package:nutrix/providers/history_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/screens/home_screen.dart';
import 'package:nutrix/services/user_service.dart';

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
  // at DashboardProvider's own dummy seed (2000) so the existing
  // dummy-data assertions below stay meaningful without hardcoding a
  // calorie-math result here too.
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

  Widget wrap({UserService? userService, FakeTokenStorage? tokenStorage}) => MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => DashboardProvider()),
      ChangeNotifierProvider(create: (_) => HistoryProvider()),
      ChangeNotifierProvider(create: (_) => ProfileProvider()),
    ],
    child: MaterialApp(
      home: HomeScreen(
        userService: userService ?? defaultUserService(),
        tokenStorage: tokenStorage ?? (FakeTokenStorage()..savedToken = 'test-token'),
      ),
    ),
  );

  Future<void> pumpTall(
    WidgetTester tester, {
    UserService? userService,
    FakeTokenStorage? tokenStorage,
  }) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(wrap(userService: userService, tokenStorage: tokenStorage));
    await tester.pumpAndSettle();
  }

  testWidgets('shows greeting, date, and calorie summary from dummy data', (tester) async {
    await pumpTall(tester);

    expect(find.text('Hi Scheeza!'), findsOneWidget);
    expect(find.text(_todayLabel()), findsOneWidget);
    expect(find.text('1240'), findsOneWidget); // remaining = 2000 - 760
    expect(find.textContaining('2000'), findsWidgets);
    expect(find.textContaining('760'), findsWidgets);
  });

  testWidgets('shows macro progress rows', (tester) async {
    await pumpTall(tester);

    expect(find.text('Carbs'), findsOneWidget);
    expect(find.text('145 / 250g'), findsOneWidget);
    expect(find.text('Protein'), findsOneWidget);
    expect(find.text('120 / 120g'), findsOneWidget);
    expect(find.text('Fats'), findsOneWidget);
    expect(find.text('42 / 70g'), findsOneWidget);
  });

  testWidgets('shows the achievement banner when present', (tester) async {
    await pumpTall(tester);

    expect(find.text('Great job! You hit your protein goal today.'), findsOneWidget);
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

  testWidgets("not-logged meal cards' + button navigates to the Log screen", (
    tester,
  ) async {
    await pumpTall(tester);

    // Dinner and Snack are both "not logged yet" and each render a "+"
    // quick-add button (Breakfast/Lunch are already logged, no button).
    final addButtons = find.byIcon(Icons.add_rounded);
    expect(addButtons, findsNWidgets(2));

    await tester.tap(addButtons.first); // Dinner's +
    await tester.pumpAndSettle();
    expect(find.text('Nutrition Scan'), findsOneWidget);
  });

  testWidgets("Snack card's + button navigates to the Log screen", (tester) async {
    await pumpTall(tester);

    await tester.tap(find.byIcon(Icons.add_rounded).last); // Snack's +
    await tester.pumpAndSettle();
    expect(find.text('Nutrition Scan'), findsOneWidget);
  });

  testWidgets('History nav item navigates to the History screen', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('Weekly Progress'), findsOneWidget);
  });

  testWidgets('FAB navigates to the Log placeholder screen', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.byIcon(Icons.camera_alt_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Nutrition Scan'), findsOneWidget);
  });

  testWidgets('NutriBot and Profile nav items navigate correctly', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.text('NutriBot'));
    await tester.pumpAndSettle();
    expect(find.text('Personal AI Dietitian • Online'), findsOneWidget);
  });

  testWidgets('top-bar avatar navigates to the Profile screen', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.byType(CircleAvatar).first);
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
      // caloriesConsumed/macros/meals stay DashboardProvider's own dummy
      // seed — this task only wires name + calorie-goal, not meal-log
      // consumption data (a separate, not-yet-built backend piece).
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
}
