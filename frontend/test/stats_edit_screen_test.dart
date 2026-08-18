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

  testWidgets('tapping ft/in toggles the height display and converts the value', (
    tester,
  ) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('ft/in'));
    await tester.pump();

    expect(find.text("5' 9\""), findsOneWidget); // 175cm -> 5'9"
    expect(find.text('175'), findsNothing);
  });

  testWidgets('tapping lbs toggles the current weight display and converts the value', (
    tester,
  ) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('lbs').first);
    await tester.pump();

    expect(find.text('158.7'), findsOneWidget); // 72kg -> ~158.7 lb
    expect(find.text('72'), findsNothing);
  });

  testWidgets('editing height in ft/in mode saves back as cm', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('ft/in'));
    await tester.pump();
    await tester.tap(find.text("5' 9\""));
    await tester.pumpAndSettle();

    expect(find.text('Height (ft/in)'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), '6');
    await tester.enterText(find.byType(TextField).at(1), '0');
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();

    expect(find.text("6' 0\""), findsOneWidget);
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

  testWidgets('editing height with an out-of-range cm value shows an inline error and does not save', (
    tester,
  ) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('175'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, '10');
    await tester.tap(find.text('Save').last);
    await tester.pump();

    expect(find.text('Should be between 50-250 cm'), findsOneWidget);
    expect(find.text('Height (cm)'), findsOneWidget); // dialog stayed open

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('175'), findsOneWidget); // unchanged
  });

  testWidgets('editing height in ft/in mode with an out-of-range value shows an inline error', (
    tester,
  ) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('ft/in'));
    await tester.pump();
    await tester.tap(find.text("5' 9\""));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), '1');
    await tester.enterText(find.byType(TextField).at(1), '0');
    await tester.tap(find.text('Save').last);
    await tester.pump();

    expect(find.textContaining('Should be between'), findsOneWidget);
  });

  testWidgets('editing weight with an out-of-range value shows an inline error', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('72'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, '5');
    await tester.tap(find.text('Save').last);
    await tester.pump();

    expect(find.text('Should be between 20-300 kg'), findsOneWidget);
  });

  testWidgets('Save button persists changes and pops back', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Open'), findsOneWidget);
  });
}
