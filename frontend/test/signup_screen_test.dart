import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/providers/dashboard_provider.dart';
import 'package:nutrix/providers/exercise_provider.dart';
import 'package:nutrix/providers/reminders_provider.dart';
import 'package:nutrix/providers/history_provider.dart';
import 'package:nutrix/providers/insights_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/screens/signup_screen.dart';
import 'package:nutrix/services/auth_service.dart';
import 'package:nutrix/services/google_auth_service.dart';
import 'package:nutrix/services/meal_service.dart';
import 'package:nutrix/services/user_service.dart';

import 'support/fake_google_auth_service.dart';
import 'support/fake_insights_service.dart';
import 'support/fake_meal_service.dart';
import 'support/fake_token_storage.dart';
import 'support/fake_user_service.dart';

void main() {
  /// Ticks "I agree to the Terms & Conditions and Privacy Policy" (needed
  /// before an account is made) once per screen.
  Future<void> agree(WidgetTester tester) async {
    final box = find.byKey(const Key('terms-agree'));
    if (box.evaluate().isEmpty || tester.widget<Checkbox>(box).value == true) return;
    await tester.ensureVisible(box);
    await tester.tap(box);
    await tester.pump();
  }

  // HomeScreen/UserSetupScreen (both possible post-signup destinations)
  // read from these providers, same as main.dart's MultiProvider — Home
  // also fires its own GET /api/users/me and GET /api/meals, hence the
  // default [userService]/[mealService].
  Widget wrap({
    AuthService? authService,
    FakeTokenStorage? tokenStorage,
    GoogleAuthService? googleAuthService,
    UserService? userService,
    MealService? mealService,
  }) => MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => DashboardProvider()),
      ChangeNotifierProvider(create: (_) => HistoryProvider()),
      ChangeNotifierProvider(create: (_) => ProfileProvider()),
      // HomeScreen (reached on a successful signup) eager-loads insights.
      ChangeNotifierProvider(create: (_) => ExerciseProvider()),
      ChangeNotifierProvider(create: (_) => RemindersProvider()),
      ChangeNotifierProvider(
        create: (_) => InsightsProvider(
          service: fakeInsightsService(insights: const []),
          tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
        ),
      ),
    ],
    child: MaterialApp(
      home: SignupScreen(
        authService: authService,
        tokenStorage: tokenStorage,
        googleAuthService: googleAuthService,
        userService: userService ?? fakeUserService(),
        mealService: mealService ?? fakeMealService(),
      ),
    ),
  );

  Future<void> pumpTall(
    WidgetTester tester, {
    AuthService? authService,
    FakeTokenStorage? tokenStorage,
    GoogleAuthService? googleAuthService,
    UserService? userService,
    MealService? mealService,
  }) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      wrap(
        authService: authService,
        tokenStorage: tokenStorage,
        googleAuthService: googleAuthService,
        userService: userService,
        mealService: mealService,
      ),
    );
  }

  Future<void> fillForm(
    WidgetTester tester, {
    String name = 'Jane Doe',
    String email = 'jane@nutrix.com',
    String password = 'password123',
    String confirmPassword = 'password123',
  }) async {
    await tester.enterText(find.widgetWithText(TextFormField, 'Ayesha Khan').first, name);
    await tester.enterText(find.byType(TextFormField).at(1), email);
    await tester.enterText(find.byType(TextFormField).at(2), password);
    await tester.enterText(find.byType(TextFormField).at(3), confirmPassword);
  }

  AuthService mockSignupSuccess({
    String token = 'jwt-token',
    bool isSetupComplete = false,
    Duration delay = Duration.zero,
  }) {
    return AuthService(
      baseUrl: 'http://localhost:5000',
      client: MockClient((request) async {
        if (delay > Duration.zero) await Future<void>.delayed(delay);
        return http.Response(
          jsonEncode({
            'token': token,
            'user': {
              'id': '1',
              'name': 'Jane Doe',
              'email': 'jane@nutrix.com',
              'isSetupComplete': isSetupComplete,
            },
          }),
          201,
        );
      }),
    );
  }

  AuthService mockSignupFailure(int statusCode, String message) {
    return AuthService(
      baseUrl: 'http://localhost:5000',
      client: MockClient((request) async {
        return http.Response(jsonEncode({'message': message}), statusCode);
      }),
    );
  }

  AuthService mockGoogleSignInSuccess({bool isSetupComplete = false, Duration delay = Duration.zero}) {
    return AuthService(
      baseUrl: 'http://localhost:5000',
      client: MockClient((request) async {
        if (delay > Duration.zero) await Future<void>.delayed(delay);
        return http.Response(
          jsonEncode({
            'token': 'jwt-token',
            'user': {
              'id': '1',
              'name': 'Jane',
              'email': 'jane@nutrix.com',
              'isSetupComplete': isSetupComplete,
            },
          }),
          200,
        );
      }),
    );
  }

  testWidgets('shows all fields and the SignUp button', (tester) async {
    await pumpTall(tester);

    expect(find.text('Create an Account'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(4));
    expect(find.text('SignUp'), findsOneWidget);
    expect(find.text('Sign up with Google'), findsOneWidget);
    expect(find.text('Apple'), findsNothing);
  });

  testWidgets('empty submission shows validation errors', (tester) async {
    await pumpTall(tester);

    await agree(tester);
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

    await agree(tester);
      await tester.tap(find.text('SignUp'));
    await tester.pump();

    expect(find.text('Enter a valid email address'), findsOneWidget);
  });

  testWidgets('short password shows length error', (tester) async {
    await pumpTall(tester);
    await fillForm(tester, password: 'short', confirmPassword: 'short');

    await agree(tester);
      await tester.tap(find.text('SignUp'));
    await tester.pump();

    expect(find.text('Password must be at least 8 characters'), findsOneWidget);
  });

  testWidgets('mismatched passwords show error', (tester) async {
    await pumpTall(tester);
    await fillForm(tester, password: 'password123', confirmPassword: 'password456');

    await agree(tester);
      await tester.tap(find.text('SignUp'));
    await tester.pump();

    expect(find.text('Passwords do not match'), findsOneWidget);
  });

  testWidgets('valid form calls the signup API, saves the token, and advances to Setup', (
    tester,
  ) async {
    final tokenStorage = FakeTokenStorage();
    await pumpTall(tester, authService: mockSignupSuccess(token: 'jwt-token'), tokenStorage: tokenStorage);
    await fillForm(tester);

    await agree(tester);
      await tester.tap(find.text('SignUp'));
    await tester.pumpAndSettle();

    expect(find.text('Full name is required'), findsNothing);
    expect(find.text('Enter a valid email address'), findsNothing);
    expect(find.text('Passwords do not match'), findsNothing);
    expect(find.text('Tell us about yourself'), findsOneWidget);
    // Setup is the only screen: Back on its first step can't return to Signup.
    expect(Navigator.of(tester.element(find.text('Tell us about yourself'))).canPop(), isFalse);
    expect(tokenStorage.savedToken, 'jwt-token');
  });

  testWidgets('shows a spinner on the button while the request is in flight', (tester) async {
    await pumpTall(
      tester,
      authService: mockSignupSuccess(delay: const Duration(milliseconds: 200)),
      tokenStorage: FakeTokenStorage(),
    );
    await fillForm(tester);

    await agree(tester);
      await tester.tap(find.text('SignUp'));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('SignUp'), findsNothing);

    await tester.pumpAndSettle();
  });

  testWidgets(
    'duplicate-email (409) response shows the backend error as an inline banner and stays on the form',
    (tester) async {
      await pumpTall(
        tester,
        authService: mockSignupFailure(409, 'An account with this email already exists'),
        tokenStorage: FakeTokenStorage(),
      );

      expect(find.byIcon(Icons.error_outline_rounded), findsNothing);

      await fillForm(tester);
      await agree(tester);
      await tester.tap(find.text('SignUp'));
      await tester.pumpAndSettle();

      expect(find.text('An account with this email already exists'), findsOneWidget);
      expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
      expect(find.text('Create an Account'), findsOneWidget);
      // Shown as an inline banner, not a SnackBar.
      expect(find.byType(SnackBar), findsNothing);
    },
  );

  testWidgets('a previous error banner clears once a retry succeeds', (tester) async {
    var shouldFail = true;
    final authService = AuthService(
      baseUrl: 'http://localhost:5000',
      client: MockClient((request) async {
        if (shouldFail) {
          return http.Response(
            jsonEncode({'message': 'An account with this email already exists'}),
            409,
          );
        }
        return http.Response(
          jsonEncode({
            'token': 'jwt-token',
            'user': {
              'id': '1',
              'name': 'Jane Doe',
              'email': 'jane@nutrix.com',
              'isSetupComplete': false,
            },
          }),
          201,
        );
      }),
    );
    await pumpTall(tester, authService: authService, tokenStorage: FakeTokenStorage());
    await fillForm(tester);

    await agree(tester);
      await tester.tap(find.text('SignUp'));
    await tester.pumpAndSettle();
    expect(find.text('An account with this email already exists'), findsOneWidget);

    shouldFail = false;
    await agree(tester);
      await tester.tap(find.text('SignUp'));
    await tester.pump(); // the retry starts — the stale banner should clear immediately

    expect(find.text('An account with this email already exists'), findsNothing);

    await tester.pumpAndSettle();
  });

  testWidgets('a network failure shows a connection error message', (tester) async {
    final authService = AuthService(
      baseUrl: 'http://localhost:5000',
      client: MockClient((request) async {
        throw http.ClientException('Connection refused');
      }),
    );
    await pumpTall(tester, authService: authService, tokenStorage: FakeTokenStorage());
    await fillForm(tester);

    await agree(tester);
      await tester.tap(find.text('SignUp'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Could not connect to the server'), findsOneWidget);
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

  group('Google sign-in', () {
    testWidgets('success posts the idToken, saves the token, and advances to Setup', (
      tester,
    ) async {
      final tokenStorage = FakeTokenStorage();
      await pumpTall(
        tester,
        authService: mockGoogleSignInSuccess(),
        tokenStorage: tokenStorage,
        googleAuthService: FakeGoogleAuthService.returning('google-id-token'),
      );

      await agree(tester);
      await tester.tap(find.text('Sign up with Google'));
      await tester.pumpAndSettle();

      expect(find.text('Tell us about yourself'), findsOneWidget);
      expect(tokenStorage.savedToken, 'jwt-token');
    });

    testWidgets('success for an already-set-up Google account goes to Home instead', (
      tester,
    ) async {
      await pumpTall(
        tester,
        authService: mockGoogleSignInSuccess(isSetupComplete: true),
        tokenStorage: FakeTokenStorage(),
        googleAuthService: FakeGoogleAuthService.returning('google-id-token'),
      );

      await agree(tester);
      await tester.tap(find.text('Sign up with Google'));
      await tester.pumpAndSettle();

      expect(find.text('Create an Account'), findsNothing);
      expect(find.text('Tell us about yourself'), findsNothing);
    });

    testWidgets('user cancelling the Google picker shows no error and stays on the form', (
      tester,
    ) async {
      await pumpTall(
        tester,
        tokenStorage: FakeTokenStorage(),
        googleAuthService: FakeGoogleAuthService.cancelled(),
      );

      await agree(tester);
      await tester.tap(find.text('Sign up with Google'));
      await tester.pumpAndSettle();

      expect(find.text('Create an Account'), findsOneWidget);
      expect(find.byIcon(Icons.error_outline_rounded), findsNothing);
    });

    testWidgets('a Google sign-in failure shows the error as an inline banner', (tester) async {
      await pumpTall(
        tester,
        tokenStorage: FakeTokenStorage(),
        googleAuthService: FakeGoogleAuthService.throwing(
          const AuthException('Google sign-in failed. Please try again.'),
        ),
      );

      await agree(tester);
      await tester.tap(find.text('Sign up with Google'));
      await tester.pumpAndSettle();

      expect(find.text('Google sign-in failed. Please try again.'), findsOneWidget);
    });

    testWidgets(
      'a duplicate-account (409) response from the backend shows that error as a banner',
      (tester) async {
        await pumpTall(
          tester,
          authService: mockSignupFailure(
            409,
            'An account with this email already exists. Please log in with your password instead.',
          ),
          tokenStorage: FakeTokenStorage(),
          googleAuthService: FakeGoogleAuthService.returning('google-id-token'),
        );

        await agree(tester);
      await tester.tap(find.text('Sign up with Google'));
        await tester.pumpAndSettle();

        expect(
          find.text('An account with this email already exists. Please log in with your password instead.'),
          findsOneWidget,
        );
      },
    );

    testWidgets('shows a spinner on the Google button while the request is in flight', (
      tester,
    ) async {
      await pumpTall(
        tester,
        authService: mockGoogleSignInSuccess(delay: const Duration(milliseconds: 200)),
        tokenStorage: FakeTokenStorage(),
        googleAuthService: FakeGoogleAuthService.returning('google-id-token'),
      );

      await agree(tester);
      await tester.tap(find.text('Sign up with Google'));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      // The email/password SignUp button is disabled too — only one auth
      // action can run at a time.
      expect(
        tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
        isNull,
      );

      await tester.pumpAndSettle();
    });
  });

  group('Google sign-in on web (access token)', () {
    testWidgets('posts the access token (not an idToken), saves the JWT and goes to Setup', (tester) async {
      Map<String, dynamic>? body;
      final tokenStorage = FakeTokenStorage();
      await pumpTall(
        tester,
        authService: AuthService(
          baseUrl: 'http://localhost:5000',
          client: MockClient((request) async {
            body = jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({
                'token': 'jwt-token',
                'user': {'id': '1', 'name': 'Jane', 'email': 'jane@nutrix.com', 'isSetupComplete': false},
              }),
              200,
            );
          }),
        ),
        tokenStorage: tokenStorage,
        googleAuthService: FakeGoogleAuthService.returningAccessToken('web-access-token'),
      );

      await agree(tester);
      await tester.tap(find.text('Sign up with Google'));
      await tester.pumpAndSettle();

      expect(body, {'accessToken': 'web-access-token'});
      expect(tokenStorage.savedToken, 'jwt-token');
      expect(find.text('Tell us about yourself'), findsOneWidget);
    });
  });

  group('Terms & Privacy agreement', () {
    testWidgets('SignUp without ticking it shows the reminder and calls no backend', (tester) async {
      var calls = 0;
      await pumpTall(
        tester,
        authService: AuthService(
          baseUrl: 'http://localhost:5000',
          client: MockClient((_) async {
            calls++;
            return http.Response('{}', 500);
          }),
        ),
        tokenStorage: FakeTokenStorage(),
      );
      await tester.enterText(find.byType(TextFormField).at(0), 'Jane Doe');
      await tester.enterText(find.byType(TextFormField).at(1), 'jane@nutrix.com');
      await tester.enterText(find.byType(TextFormField).at(2), 'Secret123');
      await tester.enterText(find.byType(TextFormField).at(3), 'Secret123');
      await tester.tap(find.text('SignUp'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('terms-agree-error')), findsOneWidget);
      expect(calls, 0);

      await agree(tester);
      expect(find.byKey(const Key('terms-agree-error')), findsNothing);
    });

    testWidgets('Google sign-up also waits for the tick', (tester) async {
      final google = FakeGoogleAuthService.returning('google-id-token');
      await pumpTall(tester, tokenStorage: FakeTokenStorage(), googleAuthService: google);
      await tester.tap(find.text('Sign up with Google'));
      await tester.pumpAndSettle();
      expect(google.signInCalls, 0);
      expect(find.byKey(const Key('terms-agree-error')), findsOneWidget);
    });

    testWidgets('the two names open the documents', (tester) async {
      await pumpTall(tester, tokenStorage: FakeTokenStorage());
      await tester.tap(find.text('Privacy Policy'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('legal-summary')), findsOneWidget);
      expect(find.text('1. Information We Collect'), findsOneWidget);
    });
  });
}
