import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/screens/forgot_password_screen.dart';

void main() {
  Widget wrapPushed() => MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ForgotPasswordScreen()),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );

  Future<void> pumpTallAndOpen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 1300);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(wrapPushed());
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  Future<void> goToResetStep(WidgetTester tester, {String email = 'jane@nutrix.com'}) async {
    await tester.enterText(find.byType(TextFormField).first, email);
    await tester.tap(find.text('Send OTP'));
    await tester.pumpAndSettle();
    // The "Send OTP" SnackBar's auto-dismiss timer is a real Timer, not a
    // frame callback, so tester.pump() won't fast-forward it. Clear it
    // directly so it doesn't block the "Reset Password" SnackBar later.
    tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).clearSnackBars();
    await tester.pumpAndSettle();
  }

  testWidgets('email step shows the email field and Send OTP button', (tester) async {
    await pumpTallAndOpen(tester);

    expect(find.text('Reset Password'), findsOneWidget);
    expect(find.byType(TextFormField), findsOneWidget);
    expect(find.text('Send OTP'), findsOneWidget);
  });

  testWidgets('empty email shows validation error', (tester) async {
    await pumpTallAndOpen(tester);

    await tester.tap(find.text('Send OTP'));
    await tester.pump();

    expect(find.text('Email is required'), findsOneWidget);
  });

  testWidgets('invalid email shows format error', (tester) async {
    await pumpTallAndOpen(tester);

    await tester.enterText(find.byType(TextFormField).first, 'not-an-email');
    await tester.tap(find.text('Send OTP'));
    await tester.pump();

    expect(find.text('Enter a valid email address'), findsOneWidget);
  });

  testWidgets('valid email advances to the reset step', (tester) async {
    await pumpTallAndOpen(tester);
    await goToResetStep(tester);

    expect(find.text('Enter Code & New Password'), findsOneWidget);
    expect(find.text('Verification Code'), findsOneWidget);
    expect(find.text('New Password'), findsOneWidget);
    expect(find.text('Confirm New Password'), findsOneWidget);
    expect(find.text('Reset Password'), findsOneWidget);
  });

  testWidgets('reset step empty submission shows validation errors', (tester) async {
    await pumpTallAndOpen(tester);
    await goToResetStep(tester);

    await tester.tap(find.text('Reset Password'));
    await tester.pump();

    expect(find.text('Enter the 6-digit code'), findsOneWidget);
    expect(find.text('Password is required'), findsOneWidget);
    expect(find.text('Please confirm your password'), findsOneWidget);
  });

  testWidgets('non-6-digit OTP shows format error', (tester) async {
    await pumpTallAndOpen(tester);
    await goToResetStep(tester);

    await tester.enterText(find.byType(TextFormField).at(0), '123');
    await tester.tap(find.text('Reset Password'));
    await tester.pump();

    expect(find.text('Code must be 6 digits'), findsOneWidget);
  });

  testWidgets('mismatched new passwords show error', (tester) async {
    await pumpTallAndOpen(tester);
    await goToResetStep(tester);

    await tester.enterText(find.byType(TextFormField).at(0), '123456');
    await tester.enterText(find.byType(TextFormField).at(1), 'password123');
    await tester.enterText(find.byType(TextFormField).at(2), 'password456');
    await tester.tap(find.text('Reset Password'));
    await tester.pump();

    expect(find.text('Passwords do not match'), findsOneWidget);
  });

  testWidgets('valid reset form submits without validation errors', (tester) async {
    await pumpTallAndOpen(tester);
    await goToResetStep(tester);

    await tester.enterText(find.byType(TextFormField).at(0), '123456');
    await tester.enterText(find.byType(TextFormField).at(1), 'password123');
    await tester.enterText(find.byType(TextFormField).at(2), 'password123');
    await tester.tap(find.text('Reset Password'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Passwords do not match'), findsNothing);
    expect(find.textContaining('Backend integration comes in Phase 4'), findsOneWidget);
  });

  testWidgets('back arrow on reset step returns to the email step', (tester) async {
    await pumpTallAndOpen(tester);
    await goToResetStep(tester);

    expect(find.text('Enter Code & New Password'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Reset Password'), findsOneWidget);
    expect(find.text('Send OTP'), findsOneWidget);
  });

  testWidgets('back arrow on email step pops the screen', (tester) async {
    await pumpTallAndOpen(tester);

    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Open'), findsOneWidget);
    expect(find.text('Reset Password'), findsNothing);
  });
}
