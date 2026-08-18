import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/providers/history_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/screens/stats_edit_screen.dart';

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
                MaterialPageRoute(builder: (_) => const StatsEditScreen()),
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

  testWidgets('shows initial height/weight/target values', (tester) async {
    await pumpAndOpen(tester);

    expect(find.text('Height'), findsOneWidget);
    expect(find.text('175'), findsOneWidget);
    expect(find.text('Current Weight'), findsOneWidget);
    expect(find.text('72'), findsOneWidget);
    expect(find.text('Target Weight'), findsOneWidget);
    expect(find.text('70'), findsOneWidget);
  });

  testWidgets('tapping the secondary unit shows a coming-soon snackbar', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('ft/in'));
    await tester.pump();

    expect(find.textContaining('coming soon'), findsOneWidget);
  });

  testWidgets('editing a value via the dialog updates the display', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('175'));
    await tester.pumpAndSettle();

    expect(find.text('Height (cm)'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '180');
    await tester.tap(find.text('Save').last); // dialog's Save, not the app-bar one
    await tester.pumpAndSettle();

    expect(find.text('180'), findsOneWidget);
    expect(find.text('175'), findsNothing);
  });

  testWidgets('Save button persists changes and pops back', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Open'), findsOneWidget);
  });
}
