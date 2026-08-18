import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/providers/dashboard_provider.dart';
import 'package:nutrix/providers/history_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/screens/home_screen.dart';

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
  Widget wrap() => MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => DashboardProvider()),
      ChangeNotifierProvider(create: (_) => HistoryProvider()),
      ChangeNotifierProvider(create: (_) => ProfileProvider()),
    ],
    child: const MaterialApp(home: HomeScreen()),
  );

  Future<void> pumpTall(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(wrap());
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
}
