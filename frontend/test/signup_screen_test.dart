import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/screens/signup_screen.dart';

void main() {
  Widget wrap() => const MaterialApp(home: SignupScreen());

  Future<void> pumpTall(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(wrap());
  }

  Future<void> fillForm(
    WidgetTester tester, {
    String name = 'Jane Doe',
    String email = 'jane@nutrix.com',
    String password = 'password123',
    String confirmPassword = 'password123',
  }) async {
    await tester.enterText(find.widgetWithText(TextFormField, 'John Doe').first, name);
    await tester.enterText(find.byType(TextFormField).at(1), email);
    await tester.enterText(find.byType(TextFormField).at(2), password);
    await tester.enterText(find.byType(TextFormField).at(3), confirmPassword);
  }

  testWidgets('shows all fields and the SignUp button', (tester) async {
    await pumpTall(tester);

    expect(find.text('Create an Account'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(4));
    expect(find.text('SignUp'), findsOneWidget);
    expect(find.text('Google'), findsOneWidget);
    expect(find.text('Apple'), findsOneWidget);
  });

  testWidgets('empty submission shows validation errors', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.text('SignUp'));
    await tester.pump();

    expect(find.text('Full name is required'), findsOneWidget);
    expect(find.text('Email is required'), findsOneWidget);
    expect(find.text('Password is required'), findsOneWidget);
    expect(find.text('Please confirm your password'), findsOneWidget);
  });

  testWidgets("an invalid field's own error stays hidden while typing, and only shows after it loses focus", (
    tester,
  ) async {
    await pumpTall(tester);

    final emailField = find.byType(TextFormField).at(1);
    await tester.enterText(emailField, 'not-an-email');
    await tester.pump();
    expect(find.text('Enter a valid email address'), findsNothing);

    // Moving focus elsewhere blurs the email field, which is when it
    // validates (AutovalidateMode.onUnfocus) — not on every keystroke.
    await tester.tap(find.byType(TextFormField).at(2));
    await tester.pump();
    expect(find.text('Enter a valid email address'), findsOneWidget);
  });

  testWidgets('typing in one field does not show errors on other untouched fields', (
    tester,
  ) async {
    await pumpTall(tester);

    // Type into just the email field, without touching name/password/
    // confirm-password. Only email's own validation should ever fire —
    // a Form-level autovalidateMode bug used to re-validate every field
    // on every keystroke anywhere in the form.
    await tester.enterText(find.byType(TextFormField).at(1), 'x');
    await tester.pump();

    expect(find.text('Full name is required'), findsNothing);
    expect(find.text('Password is required'), findsNothing);
    expect(find.text('Please confirm your password'), findsNothing);
  });

  testWidgets('invalid email shows format error', (tester) async {
    await pumpTall(tester);
    await fillForm(tester, email: 'not-an-email');

    await tester.tap(find.text('SignUp'));
    await tester.pump();

    expect(find.text('Enter a valid email address'), findsOneWidget);
  });

  testWidgets('short password shows length error', (tester) async {
    await pumpTall(tester);
    await fillForm(tester, password: 'short', confirmPassword: 'short');

    await tester.tap(find.text('SignUp'));
    await tester.pump();

    expect(find.text('Password must be at least 8 characters'), findsOneWidget);
  });

  testWidgets('mismatched passwords show error', (tester) async {
    await pumpTall(tester);
    await fillForm(tester, password: 'password123', confirmPassword: 'password456');

    await tester.tap(find.text('SignUp'));
    await tester.pump();

    expect(find.text('Passwords do not match'), findsOneWidget);
  });

  testWidgets('valid form submits without validation errors', (tester) async {
    await pumpTall(tester);
    await fillForm(tester);

    await tester.tap(find.text('SignUp'));
    await tester.pumpAndSettle();

    expect(find.text('Full name is required'), findsNothing);
    expect(find.text('Enter a valid email address'), findsNothing);
    expect(find.text('Passwords do not match'), findsNothing);
    expect(find.text('Tell us about yourself'), findsOneWidget);
  });

  testWidgets('password visibility toggle switches the obscure icon', (tester) async {
    await pumpTall(tester);

    expect(find.byIcon(Icons.visibility_outlined), findsNWidgets(2));

    await tester.tap(find.byIcon(Icons.visibility_outlined).first);
    await tester.pump();

    expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);
  });

  testWidgets('Login link navigates to the Login screen', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();

    expect(find.text('Welcome Back'), findsOneWidget);
  });
}
