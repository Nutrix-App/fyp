import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/screens/analyzing_screen.dart';

// Minimal valid 1x1 PNG so Image.memory can actually decode it in tests.
final Uint8List _fakeImageBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
);

void main() {
  testWidgets('shows the analyzing badge over the captured photo', (tester) async {
    await tester.pumpWidget(MaterialApp(home: AnalyzingScreen(imageBytes: _fakeImageBytes)));

    expect(find.text('AI ANALYZING...'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);

    // Let the pending navigation timer resolve before the test ends.
    await tester.pump(const Duration(milliseconds: 2500));
    await tester.pumpAndSettle();
  });

  testWidgets('navigates to Confirm & Log screen after the simulated delay', (tester) async {
    await tester.pumpWidget(MaterialApp(home: AnalyzingScreen(imageBytes: _fakeImageBytes)));

    await tester.pump(const Duration(milliseconds: 2500));
    await tester.pumpAndSettle();

    expect(find.text('AI ANALYZING...'), findsNothing);
    expect(find.text('Chicken Biryani'), findsOneWidget);
  });
}
