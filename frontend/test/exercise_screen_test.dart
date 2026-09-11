import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/providers/history_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/screens/exercise_screen.dart';
import 'package:nutrix/widgets/initials_avatar.dart';

void main() {
  Widget wrap() => MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => HistoryProvider()),
      ChangeNotifierProvider(create: (_) => ProfileProvider()),
    ],
    child: const MaterialApp(home: ExerciseScreen()),
  );

  testWidgets('shows the placeholder message and the Exercise tab selected', (tester) async {
    await tester.pumpWidget(wrap());

    expect(find.text('Exercise feature coming soon'), findsOneWidget);
    expect(find.textContaining('activity and workout tracking'), findsOneWidget);
    expect(find.text('Exercise'), findsWidgets); // header title + nav label
  });

  testWidgets('top-bar avatar navigates to the Profile screen', (tester) async {
    await tester.pumpWidget(wrap());

    await tester.tap(find.byType(InitialsAvatar));
    await tester.pumpAndSettle();

    expect(find.text('Current Stats'), findsOneWidget); // Profile-screen content
  });
}
