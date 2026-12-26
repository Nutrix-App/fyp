import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/screens/login_screen.dart';
import 'package:nutrix/screens/signup_screen.dart';
import 'package:nutrix/widgets/auth_backdrop.dart';

import 'support/fake_google_auth_service.dart';
import 'support/fake_meal_service.dart';
import 'support/fake_token_storage.dart';
import 'support/fake_user_service.dart';

/// Login and Signup share the approved redesign: the same backdrop (gradient,
/// glows, NutriBot chat bubble, outline leaf), the centred logo, and the form
/// on a raised card. The test font is bigger than the real one, so these
/// tests check what is shown and where, not pixel heights.
void main() {
  Future<void> pump(WidgetTester tester, Widget screen, Size size, {bool reduceMotion = false}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
          child: child!,
        ),
        home: screen,
      ),
    );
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

  for (final entry in {'Login': login, 'Signup': signup}.entries) {
    testWidgets('${entry.key}: backdrop, centred logo and the card', (tester) async {
      await pump(tester, entry.value(), const Size(390, 844));
      expect(find.byType(AuthBackdrop), findsOneWidget);
      expect(tester.getCenter(find.byKey(const Key('auth-logo'))).dx, 390 / 2);
      expect(find.byKey(const Key('auth-card')), findsOneWidget);
      // The logo sits above the card, and the form is inside the card.
      expect(
        tester.getBottomLeft(find.byKey(const Key('auth-logo'))).dy,
        lessThan(tester.getTopLeft(find.byKey(const Key('auth-card'))).dy),
      );
      expect(find.descendant(of: find.byKey(const Key('auth-card')), matching: find.textContaining('with Google')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('${entry.key}: the Google button is on the first screen of a phone', (tester) async {
      await pump(tester, entry.value(), const Size(390, 844));
      expect(tester.getBottomLeft(find.textContaining('with Google')).dy, lessThan(844));
    });

    testWidgets('${entry.key}: logo and card sit in the middle of a tall screen', (tester) async {
      await pump(tester, entry.value(), const Size(390, 1200));
      final top = tester.getTopLeft(find.byKey(const Key('auth-logo'))).dy;
      final cardBottom = tester.getBottomLeft(find.byKey(const Key('auth-card'))).dy;
      final linkTop = tester.getTopLeft(find.byType(Wrap).last).dy;
      // Same free space above the logo as between the card and the bottom link.
      expect((top - 16 - (linkTop - 16 - cardBottom)).abs(), lessThan(24));
    });

    testWidgets('${entry.key}: leaves room for the notch and the gesture bar', (tester) async {
      tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
      tester.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      await pump(tester, entry.value(), const Size(390, 844));
      expect(tester.getTopLeft(find.byKey(const Key('auth-logo'))).dy, greaterThanOrEqualTo(47));
      // The form area (everything but the backdrop) stays between the notch
      // and the gesture bar. Signup fits without scrolling; Login may scroll
      // with the big test font.
      final fitted = find.byKey(const Key('signup-fit'));
      final area = tester.getRect(fitted.evaluate().isNotEmpty ? fitted : find.byType(Scrollable).first);
      expect(area.top, greaterThanOrEqualTo(47));
      expect(area.bottom, lessThanOrEqualTo(844 - 34));
      expect(tester.takeException(), isNull);
    });

    testWidgets('${entry.key}: the motion rests after a while', (tester) async {
      await pump(tester, entry.value(), const Size(390, 844));
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('${entry.key}: no motion when the phone asks for reduced motion', (tester) async {
      await pump(tester, entry.value(), const Size(390, 844), reduceMotion: true);
      await tester.pump(const Duration(seconds: 1));
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  }

  testWidgets('Signup does not scroll on a phone: the whole form fits on the screen', (tester) async {
    for (final size in const [Size(390, 844), Size(360, 740), Size(412, 915)]) {
      tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
      tester.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      await pump(tester, signup(), size);
      expect(find.byType(CustomScrollView), findsNothing, reason: '$size');
      final card = tester.getRect(find.byKey(const Key('auth-card')));
      expect(card.top, greaterThanOrEqualTo(47), reason: '$size');
      expect(card.bottom, lessThanOrEqualTo(size.height - 34), reason: '$size');
      expect(find.text('Login'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Signup scrolls while the keyboard is open, so the field stays visible', (tester) async {
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await pump(tester, signup(), const Size(390, 844));
    expect(find.byKey(const Key('signup-fit')), findsNothing);
    expect(find.byType(CustomScrollView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a very small screen scrolls instead of overflowing', (tester) async {
    for (final screen in [signup(), login()]) {
      await pump(tester, screen, const Size(320, 480));
      expect(tester.takeException(), isNull);
      final position = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
      expect(position.maxScrollExtent, greaterThan(0));
    }
  });

  testWidgets('dark mode draws the same layout without errors', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final screen in [signup(), login()]) {
      await tester.pumpWidget(MaterialApp(theme: ThemeData.dark(), home: screen));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('auth-card')), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Signup: opening and closing the keyboard does not restart the form', (tester) async {
    await pump(tester, signup(), const Size(390, 844));
    final field = find.byType(EditableText).first;
    await tester.tap(field);
    await tester.enterText(field, 'Ayesha Khan');
    await tester.pump();
    final cardElement = tester.element(find.byKey(const Key('auth-card')));
    final focusedBefore = tester.widget<EditableText>(field).focusNode.hasFocus;

    // Keyboard opens (Safari shrinks the page), then closes again.
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pump();
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pump();

    // The same card, not a new one fading in again.
    expect(tester.element(find.byKey(const Key('auth-card'))), same(cardElement));
    expect(tester.widget<EditableText>(find.byType(EditableText).first).controller.text, 'Ayesha Khan');
    expect(tester.widget<EditableText>(find.byType(EditableText).first).focusNode.hasFocus, focusedBefore);
    // Nothing is half-transparent mid fade-in.
    final opacities = tester.widgetList<Opacity>(find.ancestor(of: find.byKey(const Key('auth-card')), matching: find.byType(Opacity)));
    expect(opacities.every((o) => o.opacity == 1.0), isTrue);
    expect(tester.takeException(), isNull);
  });
}
