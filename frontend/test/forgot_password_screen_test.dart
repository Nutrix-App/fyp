import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:nutrix/screens/forgot_password_screen.dart';
import 'package:nutrix/services/auth_service.dart';

void main() {
  Widget wrapPushed({AuthService? authService}) => MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => ForgotPasswordScreen(authService: authService)),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );

  Future<void> pumpTallAndOpen(WidgetTester tester, {AuthService? authService}) async {
    tester.view.physicalSize = const Size(400, 1300);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(wrapPushed(authService: authService));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  AuthService mockForgotPasswordSuccess({
    String message = 'If that email is registered, an OTP has been sent',
    Duration delay = Duration.zero,
  }) {
    return AuthService(
      baseUrl: 'http://localhost:5000',
      client: MockClient((request) async {
        if (delay > Duration.zero) await Future<void>.delayed(delay);
        if (request.url.path == '/api/auth/forgot-password') {
          return http.Response(jsonEncode({'message': message}), 200);
        }
        return http.Response(jsonEncode({'message': 'unexpected path'}), 404);
      }),
    );
  }

  AuthService mockResetPasswordResult({
    required int statusCode,
    required String message,
    Duration delay = Duration.zero,
  }) {
    return AuthService(
      baseUrl: 'http://localhost:5000',
      client: MockClient((request) async {
        if (delay > Duration.zero) await Future<void>.delayed(delay);
        if (request.url.path == '/api/auth/forgot-password') {
          return http.Response(
            jsonEncode({'message': 'If that email is registered, an OTP has been sent'}),
            200,
          );
        }
        return http.Response(jsonEncode({'message': message}), statusCode);
      }),
    );
  }

  Future<void> goToResetStep(
    WidgetTester tester, {
    String email = 'jane@nutrix.com',
  }) async {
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

  testWidgets('an email with no account: red error on this screen, no OTP step', (tester) async {
    const notFound = "This email isn't registered with NutriX. Enter the email you signed up with.";
    final auth = AuthService(
      baseUrl: 'http://localhost:5000',
      client: MockClient((request) async {
        final email = (jsonDecode(request.body) as Map)['email'];
        if (email == 'jane@nutrix.com') return http.Response(jsonEncode({'message': 'We sent a code to your email.'}), 200);
        return http.Response(jsonEncode({'message': notFound}), 404);
      }),
    );
    await pumpTallAndOpen(tester, authService: auth);

    await tester.enterText(find.byType(TextFormField).first, 'nobody@nutrix.com');
    await tester.tap(find.text('Send OTP'));
    await tester.pumpAndSettle();
    expect(find.text(notFound), findsOneWidget);
    expect(find.text('Send OTP'), findsOneWidget); // still the email step
    expect(find.byType(TextFormField), findsOneWidget);

    // Typing another email clears the red at once.
    await tester.enterText(find.byType(TextFormField).first, 'jane@nutrix.com');
    await tester.pump();
    expect(find.text(notFound), findsNothing);
    await tester.tap(find.text('Send OTP'));
    await tester.pumpAndSettle();
    expect(find.text('Send OTP'), findsNothing); // moved on to the code step
  });

  testWidgets('no connection: a banner on the email step, not a moved screen', (tester) async {
    final auth = AuthService(
      baseUrl: 'http://localhost:5000',
      client: MockClient((request) async => throw http.ClientException('offline')),
    );
    await pumpTallAndOpen(tester, authService: auth);
    await tester.enterText(find.byType(TextFormField).first, 'jane@nutrix.com');
    await tester.tap(find.text('Send OTP'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not connect'), findsOneWidget);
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

  testWidgets('valid email calls forgot-password and advances to the reset step', (tester) async {
    await pumpTallAndOpen(tester, authService: mockForgotPasswordSuccess());
    await goToResetStep(tester);

    expect(find.text('Enter Code & New Password'), findsOneWidget);
    expect(find.text('Verification Code'), findsOneWidget);
    expect(find.text('New Password'), findsOneWidget);
    expect(find.text('Confirm New Password'), findsOneWidget);
    expect(find.text('Reset Password'), findsOneWidget);
  });

  testWidgets('shows a spinner on Send OTP while the request is in flight', (tester) async {
    await pumpTallAndOpen(
      tester,
      authService: mockForgotPasswordSuccess(delay: const Duration(milliseconds: 200)),
    );

    await tester.enterText(find.byType(TextFormField).first, 'jane@nutrix.com');
    await tester.tap(find.text('Send OTP'));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pumpAndSettle();
  });

  testWidgets('a forgot-password network failure keeps the user on the email step', (
    tester,
  ) async {
    final authService = AuthService(
      baseUrl: 'http://localhost:5000',
      client: MockClient((request) async {
        throw http.ClientException('Connection refused');
      }),
    );
    await pumpTallAndOpen(tester, authService: authService);

    await tester.enterText(find.byType(TextFormField).first, 'jane@nutrix.com');
    await tester.tap(find.text('Send OTP'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Could not connect to the server'), findsOneWidget);
    expect(find.text('Enter Code & New Password'), findsNothing);
  });

  testWidgets('reset step empty submission shows validation errors', (tester) async {
    await pumpTallAndOpen(tester, authService: mockForgotPasswordSuccess());
    await goToResetStep(tester);

    await tester.tap(find.text('Reset Password'));
    await tester.pump();

    expect(find.text('Enter the 6-digit code'), findsOneWidget);
    expect(find.text('Password is required'), findsOneWidget);
    expect(find.text('Please confirm your password'), findsOneWidget);
  });

  testWidgets('non-6-digit OTP shows format error', (tester) async {
    await pumpTallAndOpen(tester, authService: mockForgotPasswordSuccess());
    await goToResetStep(tester);

    await tester.enterText(find.byType(TextFormField).at(0), '123');
    await tester.tap(find.text('Reset Password'));
    await tester.pump();

    expect(find.text('Code must be 6 digits'), findsOneWidget);
  });

  testWidgets('mismatched new passwords show error', (tester) async {
    await pumpTallAndOpen(tester, authService: mockForgotPasswordSuccess());
    await goToResetStep(tester);

    await tester.enterText(find.byType(TextFormField).at(0), '123456');
    await tester.enterText(find.byType(TextFormField).at(1), 'password123');
    await tester.enterText(find.byType(TextFormField).at(2), 'password456');
    await tester.tap(find.text('Reset Password'));
    await tester.pump();

    expect(find.text('Passwords do not match'), findsOneWidget);
  });

  testWidgets('valid reset form calls reset-password and returns to the previous screen', (
    tester,
  ) async {
    await pumpTallAndOpen(
      tester,
      authService: mockResetPasswordResult(statusCode: 200, message: 'Password reset successful'),
    );
    await goToResetStep(tester);

    await tester.enterText(find.byType(TextFormField).at(0), '123456');
    await tester.enterText(find.byType(TextFormField).at(1), 'password123');
    await tester.enterText(find.byType(TextFormField).at(2), 'password123');
    await tester.tap(find.text('Reset Password'));
    await tester.pumpAndSettle();

    expect(find.text('Passwords do not match'), findsNothing);
    // Successful reset pops back to whatever pushed this screen ("Open").
    expect(find.text('Open'), findsOneWidget);
    expect(find.text('Enter Code & New Password'), findsNothing);
  });

  testWidgets('an invalid/expired OTP (400) shows the backend error and stays on the reset step', (
    tester,
  ) async {
    await pumpTallAndOpen(
      tester,
      authService: mockResetPasswordResult(statusCode: 400, message: 'Invalid or expired OTP'),
    );
    await goToResetStep(tester);

    await tester.enterText(find.byType(TextFormField).at(0), '000000');
    await tester.enterText(find.byType(TextFormField).at(1), 'password123');
    await tester.enterText(find.byType(TextFormField).at(2), 'password123');
    await tester.tap(find.text('Reset Password'));
    await tester.pumpAndSettle();

    expect(find.text('Invalid or expired OTP'), findsOneWidget);
    expect(find.text('Enter Code & New Password'), findsOneWidget);
  });

  testWidgets('back arrow on reset step returns to the email step', (tester) async {
    await pumpTallAndOpen(tester, authService: mockForgotPasswordSuccess());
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
