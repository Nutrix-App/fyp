import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/screens/confirm_log_screen.dart';
import 'package:nutrix/theme/app_colors.dart';

// Minimal valid 1x1 PNG so Image.memory can actually decode it in tests.
final Uint8List _fakeImageBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
);

void main() {
  Widget wrap() => const MaterialApp(home: ConfirmLogScreen());

  Future<void> pumpTall(WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(wrap());
  }

  testWidgets('shows dish name, meal type chips, weight, macros, and CTA', (tester) async {
    await pumpTall(tester);

    expect(find.text('Chicken Biryani'), findsOneWidget);
    expect(find.text('92% Match'), findsOneWidget);
    expect(find.text('Breakfast'), findsOneWidget);
    expect(find.text('Lunch'), findsOneWidget);
    expect(find.text('Dinner'), findsOneWidget);
    expect(find.text('Snack'), findsOneWidget);
    expect(find.text('Estimated Weight'), findsOneWidget);
    expect(find.text('300g'), findsOneWidget);
    expect(find.text('495 kcal'), findsOneWidget);
    expect(find.text('27g'), findsOneWidget); // protein
    expect(find.text('60g'), findsOneWidget); // carbs
    expect(find.text('18g'), findsOneWidget); // fats
    expect(find.text('Confirm & Log'), findsOneWidget);
  });

  testWidgets('shows the captured photo instead of the placeholder when provided', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(home: ConfirmLogScreen(imageBytes: _fakeImageBytes)));
    await tester.pump();

    // The banner shows the photo; the fallback gradient+icon banner (which
    // uses restaurant_rounded) is skipped, so no restaurant_rounded icon
    // should render anywhere on screen.
    expect(find.byType(Image), findsOneWidget);
    expect(find.byIcon(Icons.restaurant_rounded), findsNothing);
  });

  testWidgets('tapping a meal type chip changes the selection', (tester) async {
    await pumpTall(tester);

    Color chipColor(String label) {
      final container = tester.widget<Container>(
        find.ancestor(of: find.text(label), matching: find.byType(Container)).first,
      );
      return (container.decoration as BoxDecoration).color!;
    }

    expect(chipColor('Dinner'), AppColors.primary); // default selection
    expect(chipColor('Breakfast'), AppColors.surface);

    await tester.tap(find.text('Breakfast'));
    await tester.pump();

    expect(chipColor('Breakfast'), AppColors.primary);
    expect(chipColor('Dinner'), AppColors.surface);
  });

  testWidgets('editing calories via the pencil icon overrides the total', (tester) async {
    await pumpTall(tester);

    final pencilIcons = find.byIcon(Icons.edit_rounded);
    await tester.tap(pencilIcons.last); // the one inside the nutrients card
    await tester.pumpAndSettle();

    expect(find.text('Edit calories'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '600');
    await tester.tap(find.text('Save'));
    await tester.pump();

    expect(find.text('600 kcal'), findsOneWidget);
  });

  testWidgets('Confirm & Log shows the info snackbar', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.text('Confirm & Log'));
    await tester.pump();

    expect(find.textContaining('Backend integration comes in Phase 4'), findsOneWidget);
  });

  testWidgets('back button pops the screen', (tester) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const ConfirmLogScreen()),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Open'), findsOneWidget);
  });
}
