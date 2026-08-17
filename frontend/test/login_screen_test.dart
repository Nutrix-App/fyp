import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/screens/login_screen.dart';

void main() {
  Widget wrap() => const MaterialApp(home: LoginScreen());

  Future<void> pumpTall(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(wrap());
  }

  testWidgets('shows email/password fields and key actions', (tester) async {
    await pumpTall(tester);

    expect(find.text('Welcome Back'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(find.text('Forgot Password?'), findsOneWidget);
    expect(find.text('Login'), findsOneWidget);
    expect(find.text('Google'), findsOneWidget);
    expect(find.text('Apple'), findsOneWidget);
  });

  testWidgets('empty submission shows validation errors', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.text('Login'));
    await tester.pump();

    expect(find.text('Email is required'), findsOneWidget);
    expect(find.text('Password is required'), findsOneWidget);
  });

  testWidgets('invalid email shows format error', (tester) async {
    await pumpTall(tester);

    await tester.enterText(find.byType(TextFormField).at(0), 'not-an-email');
    await tester.enterText(find.byType(TextFormField).at(1), 'password123');

    await tester.tap(find.text('Login'));
    await tester.pump();

    expect(find.text('Enter a valid email address'), findsOneWidget);
  });

  testWidgets('valid form submits without validation errors', (tester) async {
    await pumpTall(tester);

    await tester.enterText(find.byType(TextFormField).at(0), 'jane@nutrix.com');
    await tester.enterText(find.byType(TextFormField).at(1), 'password123');

    await tester.tap(find.text('Login'));
    await tester.pump();

    expect(find.text('Email is required'), findsNothing);
    expect(find.text('Enter a valid email address'), findsNothing);
    expect(find.textContaining('Backend integration comes in Phase 4'), findsOneWidget);
  });

  testWidgets('password visibility toggle switches the obscure icon', (tester) async {
    await pumpTall(tester);

    expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);

    await tester.tap(find.byIcon(Icons.visibility_outlined));
    await tester.pump();

    expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);
  });

  testWidgets('Forgot Password link navigates to the placeholder screen', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.text('Forgot Password?'));
    await tester.pumpAndSettle();

    expect(find.text('Forgot Password — coming next'), findsOneWidget);
  });

  testWidgets('Sign up link navigates to the Signup screen', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.text('Sign up'));
    await tester.pumpAndSettle();

    expect(find.text('Create an Account'), findsOneWidget);
  });
}
