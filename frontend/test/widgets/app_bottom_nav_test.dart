import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrix/widgets/app_bottom_nav.dart';

void main() {
  Future<void> pumpAtWidth(WidgetTester tester, double width, {List<String>? tapped}) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          floatingActionButton: FloatingActionButton(onPressed: () {}, child: const Icon(Icons.add)),
          floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
          bottomNavigationBar: AppBottomNav(
            current: AppTab.home,
            onHomeTap: () => tapped?.add('Home'),
            onHistoryTap: () => tapped?.add('History'),
            onExerciseTap: () => tapped?.add('Exercise'),
            onProfileTap: () => tapped?.add('Profile'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  // 240 = a very narrow browser window (where Chrome showed a 65px overflow),
  // 320 = small phone, 400 / 1200 = normal phone and desktop browser.
  for (final width in [240.0, 320.0, 400.0, 1200.0]) {
    testWidgets('fits without overflow at ${width.toInt()}px wide', (tester) async {
      await pumpAtWidth(tester, width);

      expect(tester.takeException(), isNull);
      for (final label in ['Home', 'History', 'Exercise', 'Profile']) {
        expect(find.text(label), findsOneWidget);
      }
    });
  }

  testWidgets('every item is still tappable on a narrow window', (tester) async {
    final tapped = <String>[];
    await pumpAtWidth(tester, 240, tapped: tapped);

    for (final label in ['Home', 'History', 'Exercise', 'Profile']) {
      await tester.tap(find.text(label));
    }

    expect(tapped, ['Home', 'History', 'Exercise', 'Profile']);
  });

  testWidgets('no grey shade on an icon when the mouse is over it or it is pressed', (tester) async {
    await pumpAtWidth(tester, 400);
    for (final label in ['Home', 'History', 'Exercise', 'Profile']) {
      final ink = tester.widget<InkWell>(find.byKey(Key('nav-$label')));
      expect(ink.splashFactory, NoSplash.splashFactory);
      for (final state in [WidgetState.hovered, WidgetState.pressed, WidgetState.selected]) {
        expect(ink.overlayColor!.resolve({state}), Colors.transparent, reason: '$label $state');
      }
    }
  });
}
