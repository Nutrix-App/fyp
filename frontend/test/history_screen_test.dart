import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/providers/history_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/screens/history_screen.dart';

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
                MaterialPageRoute(builder: (_) => const HistoryScreen()),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ),
  );

  Future<void> pumpTallAndOpen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(wrapPushed());
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows weekly progress summary and chart day labels', (tester) async {
    await pumpTallAndOpen(tester);

    expect(find.text('Weekly Progress'), findsOneWidget);
    expect(find.text('Weekly Average: 1850 kcal/day'), findsOneWidget);
    expect(find.text('GOAL: 2000'), findsOneWidget);
    expect(find.text('M'), findsOneWidget);
    expect(find.text('W'), findsOneWidget);
    expect(find.text('F'), findsOneWidget);
    // 2 day-labels (Sat/Sun) + 1 top-bar avatar initial ("Scheeza" -> "S").
    expect(find.text('S'), findsNWidgets(3));
  });

  testWidgets('shows all recent log entries with correct status text', (tester) async {
    await pumpTallAndOpen(tester);

    expect(find.text('Recent Logs'), findsOneWidget);
    expect(find.text('Monday, May 15'), findsOneWidget);
    expect(find.text('Within target range'), findsNWidgets(2));
    expect(find.text('Sunday, May 14'), findsOneWidget);
    expect(find.text('Limit Exceeded'), findsOneWidget);
    expect(find.text('Friday, May 12'), findsOneWidget);
    expect(find.text('Healthy streak: 4 days'), findsOneWidget);
  });

  testWidgets('filter sheet narrows the list to the selected status', (tester) async {
    await pumpTallAndOpen(tester);

    await tester.tap(find.text('Filter'));
    await tester.pumpAndSettle();

    expect(find.text('Filter logs'), findsOneWidget);
    await tester.tap(find.text('Limit exceeded'));
    await tester.pumpAndSettle();

    expect(find.text('Sunday, May 14'), findsOneWidget);
    expect(find.text('Monday, May 15'), findsNothing);
    expect(find.text('Filtered'), findsOneWidget);
  });

  testWidgets('Home nav item pops back to the previous screen', (tester) async {
    await pumpTallAndOpen(tester);

    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();

    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('FAB navigates to the Log placeholder screen', (tester) async {
    await pumpTallAndOpen(tester);

    await tester.tap(find.byIcon(Icons.camera_alt_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Nutrition Scan'), findsOneWidget);
  });

  testWidgets('top-bar avatar navigates to the Profile screen', (tester) async {
    await pumpTallAndOpen(tester);

    await tester.tap(find.byType(CircleAvatar).first);
    await tester.pumpAndSettle();

    expect(find.text('Current Stats'), findsOneWidget); // Profile-screen content
  });
}
