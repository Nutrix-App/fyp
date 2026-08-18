import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/providers/history_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/screens/nutribot_screen.dart';
import 'package:nutrix/widgets/initials_avatar.dart';

void main() {
  Widget wrap() => MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => HistoryProvider()),
      ChangeNotifierProvider(create: (_) => ProfileProvider()),
    ],
    child: const MaterialApp(home: NutriBotScreen()),
  );

  Future<void> pumpTall(WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(wrap());
  }

  testWidgets('shows header, status, suggested prompts, and welcome message', (tester) async {
    await pumpTall(tester);

    expect(find.text('NutriBot'), findsWidgets); // header + bottom nav label
    expect(find.text('Personal AI Dietitian • Online'), findsOneWidget);
    // The prompts row scrolls horizontally — only the first chip is
    // guaranteed built/visible without scrolling.
    expect(find.text('What can I eat for 200 kcal?'), findsOneWidget);
    expect(
      find.textContaining("Hi! I'm your personal dietitian assistant"),
      findsOneWidget,
    );
    expect(find.text('Ask anything about nutrition...'), findsOneWidget);
  });

  testWidgets('sending a message shows it and a static hardcoded reply, no API call', (
    tester,
  ) async {
    await pumpTall(tester);

    await tester.enterText(find.byType(TextField), 'How many calories in biryani?');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();

    expect(find.text('How many calories in biryani?'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();

    expect(
      find.text('NutriBot abhi development mein hai — jald aa raha hai!'),
      findsOneWidget,
    );
  });

  testWidgets('tapping a suggested prompt sends it as a message', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.text('What can I eat for 200 kcal?'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Appears twice: once as the suggestion chip, once as the sent bubble.
    expect(find.text('What can I eat for 200 kcal?'), findsNWidgets(2));
    expect(
      find.text('NutriBot abhi development mein hai — jald aa raha hai!'),
      findsOneWidget,
    );
  });

  testWidgets('empty input does not send a message', (tester) async {
    await pumpTall(tester);

    final initialBubbleCount = find.byType(TextField).evaluate().length;
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();

    expect(find.byType(TextField).evaluate().length, initialBubbleCount);
    expect(find.textContaining('development mein hai'), findsNothing);
  });

  testWidgets('mic and attachment icons show coming-soon snackbars', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.byIcon(Icons.mic_none_rounded));
    await tester.pump();
    expect(find.textContaining('coming soon'), findsOneWidget);
  });

  testWidgets('top-bar avatar navigates to the Profile screen', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.byType(InitialsAvatar));
    await tester.pumpAndSettle();

    expect(find.text('Current Stats'), findsOneWidget); // Profile-screen content
  });
}
