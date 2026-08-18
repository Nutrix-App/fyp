import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/screens/log_screen.dart';

void main() {
  Widget wrapPushed() => MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const LogScreen()),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );

  Future<void> pumpAndOpen(WidgetTester tester) async {
    await tester.pumpWidget(wrapPushed());
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows the scan UI with top bar and capture button', (tester) async {
    await pumpAndOpen(tester);

    expect(find.text('Nutrition Scan'), findsOneWidget);
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    expect(find.byIcon(Icons.flash_off_rounded), findsOneWidget);
    expect(find.text('Center the dish inside the frame'), findsOneWidget);
    // No live AI detection overlay (dish label / kcal) — per CLAUDE.md.
    expect(find.textContaining('kcal'), findsNothing);
    expect(find.textContaining('AI ANALYZING'), findsNothing);
  });

  testWidgets('flash icon toggles on tap', (tester) async {
    await pumpAndOpen(tester);

    expect(find.byIcon(Icons.flash_off_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.flash_off_rounded));
    await tester.pump();
    expect(find.byIcon(Icons.flash_on_rounded), findsOneWidget);
  });

  testWidgets('close button pops the screen', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Open'), findsOneWidget);
  });
}
