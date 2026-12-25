import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/widgets/theme_ink_transition.dart';

void main() {
  Widget app({bool reduceMotion = false, required Widget home}) => MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
      child: ThemeInkHost(key: themeInkHostKey, child: child!),
    ),
    home: home,
  );

  testWidgets('without the host the theme just changes', (tester) async {
    var applied = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => switchThemeWithInk(context, from: Offset.zero, apply: () => applied++),
            child: const Text('switch'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('switch'));
    expect(applied, 1);
  });

  testWidgets('reduced motion: the theme changes at once, no ink', (tester) async {
    var applied = 0;
    await tester.pumpWidget(
      app(
        reduceMotion: true,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => switchThemeWithInk(context, from: Offset.zero, apply: () => applied++),
            child: const Text('switch'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('switch'));
    expect(applied, 1);
    expect(themeInkHostKey.currentState!.isAnimating, isFalse);
  });

  testWidgets('the ink covers the screen, then the old picture is gone', (tester) async {
    var applied = 0;
    late BuildContext buttonContext;
    await tester.pumpWidget(
      app(
        home: Scaffold(
          body: Center(
            child: Builder(
              builder: (context) {
                buttonContext = context;
                return const Text('switch');
              },
            ),
          ),
        ),
      ),
    );
    late Future<void> running;
    await tester.runAsync(() async {
      running = switchThemeWithInk(buttonContext, from: globalCenterOf(buttonContext), apply: () => applied++);
      // Let the screen picture be taken.
      for (var i = 0; i < 20 && !themeInkHostKey.currentState!.isAnimating; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await tester.pump();
    expect(applied, 1);
    expect(themeInkHostKey.currentState!.isAnimating, isTrue);
    await tester.pump(ThemeInkHost.duration + const Duration(milliseconds: 50));
    await tester.runAsync(() => running.timeout(const Duration(seconds: 5)));
    await tester.pump();
    expect(themeInkHostKey.currentState!.isAnimating, isFalse);
    expect(tester.takeException(), isNull);
  });

  test('the theme change is a quick fade, not a long animation', () {
    expect(ThemeInkHost.duration, lessThanOrEqualTo(const Duration(milliseconds: 400)));
  });
}
