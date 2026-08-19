import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/providers/history_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/screens/reminders_screen.dart';
import 'package:nutrix/widgets/initials_avatar.dart';

void main() {
  Widget wrapPushed() => MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => HistoryProvider()),
      ChangeNotifierProvider(create: (_) => ProfileProvider()),
    ],
    child: MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const RemindersScreen()),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ),
  );

  Future<void> pumpAndOpen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(wrapPushed());
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows all four meal reminders with initial toggle states', (tester) async {
    await pumpAndOpen(tester);

    expect(find.text('Breakfast'), findsOneWidget);
    expect(find.text('08:30 AM'), findsOneWidget);
    expect(find.text('Lunch'), findsOneWidget);
    expect(find.text('01:00 PM'), findsOneWidget);
    expect(find.text('Dinner'), findsOneWidget);
    expect(find.text('07:30 PM'), findsOneWidget);
    expect(find.text('Snacks'), findsOneWidget);
    expect(find.text('04:00 PM'), findsOneWidget);
    expect(find.text('Smart Tracking'), findsOneWidget);

    final switches = tester.widgetList<Switch>(find.byType(Switch)).toList();
    expect(switches.length, 4);
    expect(switches[0].value, isTrue); // Breakfast
    expect(switches[3].value, isFalse); // Snacks
  });

  testWidgets('toggling a reminder updates its state', (tester) async {
    await pumpAndOpen(tester);

    final snacksSwitch = find.byType(Switch).last;
    expect(tester.widget<Switch>(snacksSwitch).value, isFalse);

    await tester.tap(snacksSwitch);
    await tester.pump();

    expect(tester.widget<Switch>(find.byType(Switch).last).value, isTrue);
  });

  testWidgets('back arrow pops the screen', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('top-bar avatar pops back to Profile', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.byType(InitialsAvatar));
    await tester.pumpAndSettle();

    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('Add Reminder opens a sheet with meal-type chips and a time row', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('Add Reminder'));
    await tester.pumpAndSettle();

    expect(find.text('MEAL TYPE'), findsOneWidget);
    expect(find.text('TIME'), findsOneWidget);
    expect(find.text('Breakfast').last, findsOneWidget); // chip, in addition to the list entry
    expect(find.text('Lunch').last, findsOneWidget);
    expect(find.text('Dinner').last, findsOneWidget);
    expect(find.text('Snacks').last, findsOneWidget);
    expect(find.text('08:00 AM'), findsOneWidget); // default time
    expect(find.text('Add'), findsOneWidget);
  });

  testWidgets('submitting with default values adds a new Breakfast reminder', (tester) async {
    await pumpAndOpen(tester);

    expect(find.text('Breakfast'), findsOneWidget);

    await tester.tap(find.text('Add Reminder'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    expect(find.text('Breakfast'), findsNWidgets(2));
    expect(find.text('08:00 AM'), findsOneWidget);

    final switches = tester.widgetList<Switch>(find.byType(Switch)).toList();
    expect(switches.length, 5);
    expect(switches.last.value, isTrue); // new reminders default to enabled
  });

  testWidgets('selecting a different meal type before adding uses that type', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('Add Reminder'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Lunch').last);
    await tester.pump();

    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    expect(find.text('Lunch'), findsNWidgets(2));
    expect(find.text('08:00 AM'), findsOneWidget);
  });
}
