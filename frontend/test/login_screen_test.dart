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
import 'package:nutrix/screens/login_screen.dart';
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
  // HomeScreen/UserSetupScreen (both possible post-login destinations)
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
      // HomeScreen (reached on a successful login) eager-loads insights.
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
      home: LoginScreen(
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
    tester.view.physicalSize = const Size(400, 1200);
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

  AuthService mockLoginSuccess({
    String token = 'jwt-token',
    required bool isSetupComplete,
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

  AuthService mockLoginFailure(int statusCode, String message) {
    return AuthService(
      baseUrl: 'http://localhost:5000',
      client: MockClient((request) async {
        return http.Response(jsonEncode({'message': message}), statusCode);
      }),
    );
  }

  AuthService mockGoogleSignInSuccess({required bool isSetupComplete, Duration delay = Duration.zero}) {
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

  testWidgets('shows email/password fields and key actions', (tester) async {
    await pumpTall(tester);

    expect(find.text('Welcome Back'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(find.text('Forgot Password?'), findsOneWidget);
    expect(find.text('Login'), findsOneWidget);
    expect(find.text('Google'), findsOneWidget);
    expect(find.text('Apple'), findsNothing);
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

  testWidgets(
    'valid credentials for a set-up account log in, save the token, and go to Home',
    (tester) async {
      final tokenStorage = FakeTokenStorage();
      await pumpTall(
        tester,
        authService: mockLoginSuccess(token: 'jwt-token', isSetupComplete: true),
        tokenStorage: tokenStorage,
      );

      await tester.enterText(find.byType(TextFormField).at(0), 'jane@nutrix.com');
      await tester.enterText(find.byType(TextFormField).at(1), 'password123');
      await tester.tap(find.text('Login'));
      await tester.pumpAndSettle();

      expect(find.text('Email is required'), findsNothing);
      expect(find.text('Welcome Back'), findsNothing);
      expect(tokenStorage.savedToken, 'jwt-token');
    },
  );

  testWidgets(
    'valid credentials for an account still in Setup go to the Setup flow instead of Home',
    (tester) async {
      await pumpTall(
        tester,
        authService: mockLoginSuccess(isSetupComplete: false),
        tokenStorage: FakeTokenStorage(),
      );

      await tester.enterText(find.byType(TextFormField).at(0), 'jane@nutrix.com');
      await tester.enterText(find.byType(TextFormField).at(1), 'password123');
      await tester.tap(find.text('Login'));
      await tester.pumpAndSettle();

      expect(find.text('Tell us about yourself'), findsOneWidget);
    },
  );

  testWidgets('shows a spinner on the button while the request is in flight', (tester) async {
    await pumpTall(
      tester,
      authService: mockLoginSuccess(isSetupComplete: true, delay: const Duration(milliseconds: 200)),
      tokenStorage: FakeTokenStorage(),
    );

    await tester.enterText(find.byType(TextFormField).at(0), 'jane@nutrix.com');
    await tester.enterText(find.byType(TextFormField).at(1), 'password123');
    await tester.tap(find.text('Login'));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pumpAndSettle();
  });

  testWidgets(
    'invalid credentials (401) show the generic backend error as an inline banner',
    (tester) async {
      await pumpTall(
        tester,
        authService: mockLoginFailure(401, 'Invalid email or password'),
        tokenStorage: FakeTokenStorage(),
      );

      expect(find.byIcon(Icons.error_outline_rounded), findsNothing);

      await tester.enterText(find.byType(TextFormField).at(0), 'jane@nutrix.com');
      await tester.enterText(find.byType(TextFormField).at(1), 'wrongpassword');
      await tester.tap(find.text('Login'));
      await tester.pumpAndSettle();

      expect(find.text('Invalid email or password'), findsOneWidget);
      expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
      expect(find.text('Welcome Back'), findsOneWidget);
      // Shown as an inline banner, not a SnackBar — and never a more
      // specific message (e.g. which field was wrong), since that would
      // leak whether the email is registered.
      expect(find.byType(SnackBar), findsNothing);
    },
  );

  testWidgets('a previous error banner clears once a retry succeeds', (tester) async {
    var shouldFail = true;
    final authService = AuthService(
      baseUrl: 'http://localhost:5000',
      client: MockClient((request) async {
        if (shouldFail) {
          return http.Response(jsonEncode({'message': 'Invalid email or password'}), 401);
        }
        return http.Response(
          jsonEncode({
            'token': 'jwt-token',
            'user': {
              'id': '1',
              'name': 'Jane',
              'email': 'jane@nutrix.com',
              'isSetupComplete': true,
            },
          }),
          200,
        );
      }),
    );
    await pumpTall(tester, authService: authService, tokenStorage: FakeTokenStorage());

    await tester.enterText(find.byType(TextFormField).at(0), 'jane@nutrix.com');
    await tester.enterText(find.byType(TextFormField).at(1), 'wrongpassword');
    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();
    expect(find.text('Invalid email or password'), findsOneWidget);

    shouldFail = false;
    await tester.tap(find.text('Login'));
    await tester.pump(); // the retry starts — the stale banner should clear immediately

    expect(find.text('Invalid email or password'), findsNothing);

    await tester.pumpAndSettle();
  });

  testWidgets('rate-limited login (429) shows the backend error', (tester) async {
    await pumpTall(
      tester,
      authService: mockLoginFailure(429, 'Too many login attempts. Please try again later.'),
      tokenStorage: FakeTokenStorage(),
    );

    await tester.enterText(find.byType(TextFormField).at(0), 'jane@nutrix.com');
    await tester.enterText(find.byType(TextFormField).at(1), 'password123');
    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();

    expect(find.text('Too many login attempts. Please try again later.'), findsOneWidget);
  });

  testWidgets('password visibility toggle switches the obscure icon', (tester) async {
    await pumpTall(tester);

    expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);

    await tester.tap(find.byIcon(Icons.visibility_outlined));
    await tester.pump();

    expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);
  });

  testWidgets('Forgot Password link navigates to the Forgot Password screen', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.text('Forgot Password?'));
    await tester.pumpAndSettle();

    expect(find.text('Reset Password'), findsOneWidget);
  });

  testWidgets('Sign up link navigates to the Signup screen', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.text('Sign up'));
    await tester.pumpAndSettle();

    expect(find.text('Create an Account'), findsOneWidget);
  });

  group('Google sign-in', () {
    testWidgets('success for a set-up account posts the idToken, saves the token, and goes to Home', (
      tester,
    ) async {
      final tokenStorage = FakeTokenStorage();
      await pumpTall(
        tester,
        authService: mockGoogleSignInSuccess(isSetupComplete: true),
        tokenStorage: tokenStorage,
        googleAuthService: FakeGoogleAuthService.returning('google-id-token'),
      );

      await tester.tap(find.text('Google'));
      await tester.pumpAndSettle();

      expect(find.text('Welcome Back'), findsNothing);
      expect(tokenStorage.savedToken, 'jwt-token');
    });

    testWidgets('success for an account still in Setup goes to the Setup flow', (tester) async {
      await pumpTall(
        tester,
        authService: mockGoogleSignInSuccess(isSetupComplete: false),
        tokenStorage: FakeTokenStorage(),
        googleAuthService: FakeGoogleAuthService.returning('google-id-token'),
      );

      await tester.tap(find.text('Google'));
      await tester.pumpAndSettle();

      expect(find.text('Tell us about yourself'), findsOneWidget);
    });

    testWidgets('user cancelling the Google picker shows no error and stays on the form', (
      tester,
    ) async {
      await pumpTall(
        tester,
        tokenStorage: FakeTokenStorage(),
        googleAuthService: FakeGoogleAuthService.cancelled(),
      );

      await tester.tap(find.text('Google'));
      await tester.pumpAndSettle();

      expect(find.text('Welcome Back'), findsOneWidget);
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

      await tester.tap(find.text('Google'));
      await tester.pumpAndSettle();

      expect(find.text('Google sign-in failed. Please try again.'), findsOneWidget);
    });

    testWidgets('shows a spinner on the Google button, and disables (not spins) Login', (
      tester,
    ) async {
      await pumpTall(
        tester,
        authService: mockGoogleSignInSuccess(
          isSetupComplete: true,
          delay: const Duration(milliseconds: 200),
        ),
        tokenStorage: FakeTokenStorage(),
        googleAuthService: FakeGoogleAuthService.returning('google-id-token'),
      );

      await tester.tap(find.text('Google'));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed, isNull);

      await tester.pumpAndSettle();
    });
  });

  group('Google sign-in on web (Google\'s own button)', () {
    testWidgets('shows Google\'s own button instead of ours', (tester) async {
      final google = FakeGoogleAuthService.web();
      await pumpTall(tester, tokenStorage: FakeTokenStorage(), googleAuthService: google);

      expect(find.byKey(FakeGoogleAuthService.webButtonKey), findsOneWidget);
      expect(find.text('Google'), findsNothing);
      expect(google.lastWebButtonSignup, isFalse);
    });

    testWidgets('a sign-in on Google\'s button posts that ID token, saves the JWT, and goes Home', (
      tester,
    ) async {
      final google = FakeGoogleAuthService.web();
      final tokenStorage = FakeTokenStorage();
      String? postedIdToken;
      final authService = AuthService(
        baseUrl: 'http://localhost:5000',
        client: MockClient((request) async {
          postedIdToken = (jsonDecode(request.body) as Map<String, dynamic>)['idToken'] as String?;
          return http.Response(
            jsonEncode({
              'token': 'jwt-token',
              'user': {'id': '1', 'name': 'Jane', 'email': 'jane@nutrix.com', 'isSetupComplete': true},
            }),
            200,
          );
        }),
      );
      await pumpTall(tester, authService: authService, tokenStorage: tokenStorage, googleAuthService: google);

      google.emitWebIdToken('web-id-token');
      await tester.pumpAndSettle();

      expect(postedIdToken, 'web-id-token');
      expect(tokenStorage.savedToken, 'jwt-token');
      expect(find.text('Welcome Back'), findsNothing);
      expect(google.signInCalls, 0);
    });

    testWidgets('a spinner takes the button\'s place while the backend call runs', (tester) async {
      final google = FakeGoogleAuthService.web();
      await pumpTall(
        tester,
        authService: mockGoogleSignInSuccess(isSetupComplete: true, delay: const Duration(milliseconds: 200)),
        tokenStorage: FakeTokenStorage(),
        googleAuthService: google,
      );

      google.emitWebIdToken('web-id-token');
      await tester.pump();

      expect(find.byKey(FakeGoogleAuthService.webButtonKey), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await tester.pumpAndSettle();
    });

    testWidgets('a backend rejection shows the error banner and keeps the form', (tester) async {
      final google = FakeGoogleAuthService.web();
      final authService = AuthService(
        baseUrl: 'http://localhost:5000',
        client: MockClient(
          (request) async => http.Response(jsonEncode({'message': 'Invalid Google token'}), 401),
        ),
      );
      await pumpTall(tester, authService: authService, tokenStorage: FakeTokenStorage(), googleAuthService: google);

      google.emitWebIdToken('bad-token');
      await tester.pumpAndSettle();

      expect(find.text('Invalid Google token'), findsOneWidget);
      expect(find.text('Welcome Back'), findsOneWidget);
      expect(find.byKey(FakeGoogleAuthService.webButtonKey), findsOneWidget);
    });

    testWidgets('ignores a Google sign-in while another screen is on top of it', (tester) async {
      final google = FakeGoogleAuthService.web();
      var posts = 0;
      final authService = AuthService(
        baseUrl: 'http://localhost:5000',
        client: MockClient((request) async {
          posts++;
          return http.Response('{}', 500);
        }),
      );
      await pumpTall(tester, authService: authService, tokenStorage: FakeTokenStorage(), googleAuthService: google);
      Navigator.of(tester.element(find.byType(LoginScreen))).push(
        MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('Other screen'))),
      );
      await tester.pumpAndSettle();

      google.emitWebIdToken('web-id-token');
      await tester.pumpAndSettle();

      expect(posts, 0);
      expect(find.text('Other screen'), findsOneWidget);
    });

    testWidgets('an error from Google\'s button shows a plain error banner', (tester) async {
      final google = FakeGoogleAuthService.web();
      await pumpTall(tester, tokenStorage: FakeTokenStorage(), googleAuthService: google);

      google.emitWebError();
      await tester.pumpAndSettle();

      expect(find.text('Google sign-in failed. Please try again.'), findsOneWidget);
    });
  });
}
