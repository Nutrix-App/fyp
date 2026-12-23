import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/screens/login_screen.dart';
import 'package:nutrix/screens/signup_screen.dart';

import 'support/fake_google_auth_service.dart';
import 'support/fake_meal_service.dart';
import 'support/fake_token_storage.dart';
import 'support/fake_user_service.dart';

/// Login and Signup make room on a phone-sized screen so the Google button is
/// on the first screen: the hero box gives way (Signup: also the card). The
/// real sizes were checked in a browser; the test font is bigger than the
/// real one, so these tests check what is shown, not pixel heights.
void main() {
  Future<void> pump(WidgetTester tester, Widget screen, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: screen));
    await tester.pumpAndSettle();
  }

  Widget signup() => SignupScreen(
    tokenStorage: FakeTokenStorage(),
    googleAuthService: FakeGoogleAuthService.cancelled(),
    userService: fakeUserService(),
    mealService: fakeMealService(),
  );

  Widget login() => LoginScreen(
    tokenStorage: FakeTokenStorage(),
    googleAuthService: FakeGoogleAuthService.cancelled(),
    userService: fakeUserService(),
    mealService: fakeMealService(),
  );

  const hero = Icons.eco_rounded;

  testWidgets('Signup on a phone: small leaf badge instead of the hero box, Google button present', (tester) async {
    await pump(tester, signup(), const Size(390, 750));
    expect(find.byKey(const Key('signup-leaf-badge')), findsOneWidget);
    expect(tester.getSize(find.byKey(const Key('signup-leaf-badge'))), const Size(44, 44));
    expect(tester.widget<Icon>(find.byIcon(hero)).size, 24);
    // centred on the screen
    expect(tester.getCenter(find.byKey(const Key('signup-leaf-badge'))).dx, 390 / 2);
    expect(find.textContaining('with Google'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Signup in a tall window keeps the hero box', (tester) async {
    await pump(tester, signup(), const Size(420, 1000));
    expect(find.byIcon(hero), findsOneWidget);
    expect(find.byKey(const Key('signup-leaf-badge')), findsNothing); // the hero box has the leaf
    expect(tester.widget<Icon>(find.byIcon(hero)).size, 56);
  });

  testWidgets('Login shrinks its hero box with the screen height, then drops it', (tester) async {
    double heroHeight() => tester.getSize(find.ancestor(of: find.byIcon(hero), matching: find.byType(Container)).first).height;

    await pump(tester, login(), const Size(390, 1000));
    expect(heroHeight(), 170);
    await pump(tester, login(), const Size(390, 750));
    expect(heroHeight(), 100);
    await pump(tester, login(), const Size(360, 700));
    expect(find.byIcon(hero), findsNothing);
    expect(find.textContaining('with Google'), findsOneWidget);
  });

  testWidgets('a very small screen scrolls instead of overflowing', (tester) async {
    for (final screen in [signup(), login()]) {
      await pump(tester, screen, const Size(320, 480));
      expect(tester.takeException(), isNull);
      final position = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
      expect(position.maxScrollExtent, greaterThan(0));
    }
  });
}
