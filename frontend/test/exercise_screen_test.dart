import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/providers/exercise_provider.dart';
import 'package:nutrix/providers/history_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/screens/exercise_screen.dart';
import 'package:nutrix/widgets/initials_avatar.dart';

void main() {
  Widget wrap() => MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => HistoryProvider()),
      ChangeNotifierProvider(create: (_) => ProfileProvider()),
      ChangeNotifierProvider(create: (_) => ExerciseProvider()),
    ],
    child: const MaterialApp(home: ExerciseScreen()),
  );

  // The hub's content (6 sections) is taller than the default 600px test
  // viewport — a tall physical size avoids needing to scroll to find
  // lower-section widgets, same pattern as home_screen_test.dart's pumpTall.
  Future<void> pumpTall(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
  }

  testWidgets('shows the exercise hub sections and the Exercise tab selected', (tester) async {
    await pumpTall(tester);

    expect(find.text('Challenge Packages'), findsOneWidget);
    expect(find.text('Your Plan Today'), findsOneWidget);
    expect(find.text('Train by Body Part'), findsOneWidget);
    expect(find.text('Train by Goal'), findsOneWidget);
    expect(find.text('Build Your Own Plan'), findsOneWidget);
    expect(find.text('Exercise'), findsWidgets); // header title + nav label
  });

  testWidgets('shows all 6 challenge packages', (tester) async {
    await pumpTall(tester);

    expect(find.text('Full Body Blast'), findsOneWidget);
    expect(find.text('Core Crusher'), findsOneWidget);
    expect(find.text('Upper Body Power'), findsNothing); // not yet scrolled into view

    // The row scrolls horizontally — only ~2 cards fit onscreen at once, so
    // scroll incrementally to bring each remaining card into view in turn.
    final packagesList = find.byKey(const Key('challengePackagesList'));
    for (final name in ['Upper Body Power', 'Fat Burner HIIT', 'Flexibility & Stretch', 'Beginner Kickstart']) {
      await tester.dragUntilVisible(find.text(name), packagesList, const Offset(-250, 0));
      await tester.pumpAndSettle();
      expect(find.text(name), findsOneWidget);
    }
  });

  testWidgets('shows all 8 body-part cards', (tester) async {
    await pumpTall(tester);

    expect(find.text('Abs & Core'), findsOneWidget);
    expect(find.text('Arms'), findsOneWidget);
    expect(find.text('Chest'), findsOneWidget);
    expect(find.text('Back'), findsOneWidget);
    expect(find.text('Legs & Glutes'), findsOneWidget);
    expect(find.text('Shoulders'), findsOneWidget);
    expect(find.text('Full Body'), findsOneWidget);
    expect(find.text('Cardio'), findsOneWidget);
  });

  testWidgets('tapping a challenge package opens its detail screen', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.text('Core Crusher'));
    await tester.pumpAndSettle();

    expect(find.text('Start Challenge'), findsOneWidget);
    expect(find.text('Day 1'), findsOneWidget);
  });

  testWidgets('tapping a body part opens its Beginner/Intermediate/Advanced tabs', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.text('Abs & Core'));
    await tester.pumpAndSettle();

    expect(find.text('Beginner'), findsWidgets);
    expect(find.text('Intermediate'), findsOneWidget);
    expect(find.text('Advanced'), findsOneWidget);
  });

  testWidgets('tapping "Build Your Own Plan" opens the custom plan builder', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.text('Build Your Own Plan'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(ElevatedButton, 'Generate Plan'), findsOneWidget);
  });

  testWidgets('top-bar avatar navigates to the Profile screen', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.byType(InitialsAvatar));
    await tester.pumpAndSettle();

    expect(find.text('Current Stats'), findsOneWidget); // Profile-screen content
  });
}
