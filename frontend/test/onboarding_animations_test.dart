import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/widgets/brand_motion.dart';
import 'package:nutrix/widgets/onboarding_animations.dart';

void main() {
  Widget host(Widget child, {bool reduceMotion = false}) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(size: const Size(390, 844), disableAnimations: reduceMotion),
      child: Scaffold(body: Center(child: SizedBox(width: 342, child: OnboardingCard(child: child)))),
    ),
  );

  double opacityOf(WidgetTester tester, Finder text) =>
      tester.widget<Opacity>(find.ancestor(of: text, matching: find.byType(Opacity)).first).opacity;

  testWidgets('NutriBot: the chat plays one step at a time', (tester) async {
    await tester.pumpWidget(host(const ChatAnimation()));
    final user = find.text('Lunch mein 2 roti aur 1 katori daal mash add karo');

    expect(opacityOf(tester, user), 0); // nothing yet
    await tester.pump(const Duration(milliseconds: 800));
    expect(opacityOf(tester, user), greaterThan(0.9)); // your message first
    final question = find.text('Lunch mein yeh add kar doon?');
    expect(opacityOf(tester, question), 0); // NutriBot has not answered yet

    await tester.pump(const Duration(milliseconds: 1400));
    expect(opacityOf(tester, question), greaterThan(0.9)); // then its question
    expect(opacityOf(tester, find.text('Haan, add karo')), lessThan(1)); // buttons come last
    await tester.pumpAndSettle();
    expect(find.text('Haan, add karo'), findsOneWidget);
    expect(opacityOf(tester, find.text('Saved only after you confirm')), 1);
  });

  testWidgets('goals: the ring and the bars fill while the numbers count up', (tester) async {
    await tester.pumpWidget(host(const GoalsAnimation()));
    expect(find.text('0'), findsOneWidget); // calories start at 0
    expect(find.text('0 g'), findsNWidgets(3));

    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('1,850'), findsNothing); // still filling
    await tester.pumpAndSettle();
    expect(find.text('1,850'), findsOneWidget);
    expect(find.text('231 g'), findsOneWidget);
    expect(find.text('93 g'), findsOneWidget);
    expect(find.text('62 g'), findsOneWidget);
  });

  testWidgets('scan: the loop ends by itself (the phone is not kept busy)', (tester) async {
    await tester.pumpWidget(host(const ScanAnimation()));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Biryani'), findsOneWidget);
    await tester.pumpAndSettle(); // would time out if it looped forever
  });

  testWidgets('reduced motion: everything is shown at once', (tester) async {
    await tester.pumpWidget(host(const GoalsAnimation(), reduceMotion: true));
    await tester.pump();
    expect(find.text('1,850'), findsOneWidget);
    expect(find.text('231 g'), findsOneWidget);

    await tester.pumpWidget(host(const ChatAnimation(), reduceMotion: true));
    await tester.pump();
    expect(find.text('Haan, add karo'), findsOneWidget);
  });

  testWidgets('scan: no dashed ring, and the circle behind the plate stays still', (tester) async {
    await tester.pumpWidget(host(const ScanAnimation()));
    expect(find.byType(DashedRing), findsNothing);
    final circle = find.byWidgetPredicate(
      (w) => w is Container && w.constraints?.maxWidth == 252,
    );
    final before = tester.getRect(circle);
    await tester.pump(const Duration(milliseconds: 1500));
    expect(tester.getRect(circle), before); // did not turn, grow or shrink
    expect(find.ancestor(of: circle, matching: find.byType(Transform)), findsNothing);
    await tester.pumpAndSettle();
  });

  testWidgets('scan plays in a slow loop: line down, result card up, then again', (tester) async {
    await tester.pumpWidget(host(const ScanAnimation()));
    final result = find.text('Biryani');

    await tester.pump(const Duration(seconds: 2)); // the line is still going down
    expect(opacityOf(tester, result), 0);
    await tester.pump(const Duration(seconds: 5)); // 7 s: the result is showing
    expect(opacityOf(tester, result), 1);
    await tester.pump(const Duration(seconds: 5)); // 12 s: the next scan, card gone again
    expect(opacityOf(tester, result), 0);
    await tester.pump(const Duration(seconds: 5)); // 17 s: and back
    expect(opacityOf(tester, result), 1);

    await tester.pumpAndSettle(); // stops by itself after a few minutes...
    expect(opacityOf(tester, result), 1); // ...resting on the result
  });

  testWidgets('scan with reduced motion: a still picture with the result', (tester) async {
    await tester.pumpWidget(host(const ScanAnimation(), reduceMotion: true));
    await tester.pump();
    expect(opacityOf(tester, find.text('Biryani')), 1);
  });

  testWidgets('scan: the biryani plate stays still while the scan runs', (tester) async {
    await tester.pumpWidget(host(const ScanAnimation()));
    final plate = find.byWidgetPredicate((w) => w is CustomPaint && w.size == const Size(180, 180));
    final before = tester.getRect(plate);
    for (final ms in [1500, 2500, 3000]) {
      await tester.pump(Duration(milliseconds: ms));
      expect(tester.getRect(plate), before);
    }
    await tester.pumpAndSettle();
  });
}
