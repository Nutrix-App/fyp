import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/providers/chat_provider.dart';
import 'package:nutrix/providers/dashboard_provider.dart';
import 'package:nutrix/providers/exercise_provider.dart';
import 'package:nutrix/providers/reminders_provider.dart';
import 'package:nutrix/providers/history_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/screens/profile_screen.dart';
import 'package:nutrix/services/user_service.dart';

import 'support/fake_token_storage.dart';
import 'support/fake_user_service.dart';

void main() {
  Widget wrap({UserService? userService, FakeTokenStorage? tokenStorage}) => MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => DashboardProvider()),
      ChangeNotifierProvider(create: (_) => HistoryProvider()),
      ChangeNotifierProvider(create: (_) => ProfileProvider()),
      ChangeNotifierProvider(create: (_) => ChatProvider()),
      ChangeNotifierProvider(create: (_) => ExerciseProvider()),
      ChangeNotifierProvider(create: (_) => RemindersProvider()),
    ],
    child: MaterialApp(
      home: ProfileScreen(userService: userService, tokenStorage: tokenStorage),
    ),
  );

  Future<void> pumpTall(
    WidgetTester tester, {
    UserService? userService,
    FakeTokenStorage? tokenStorage,
  }) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(wrap(userService: userService, tokenStorage: tokenStorage));
  }

  testWidgets('shows profile identity, stats, and settings sections', (tester) async {
    await pumpTall(tester);

    expect(find.text('Scheeza'), findsWidgets); // heading + avatar initial context
    expect(find.text('scheeza.wellness@email.com'), findsOneWidget);
    expect(find.text('Current Stats'), findsOneWidget);
    expect(find.text('175'), findsOneWidget);
    expect(find.text('72'), findsOneWidget);
    expect(find.text('70'), findsOneWidget);
    expect(find.text('Health Profile'), findsOneWidget);
    expect(find.text('Add Condition'), findsOneWidget);
    expect(find.text('Theme (Dark/Light)'), findsOneWidget);
    expect(find.text('Reminders'), findsOneWidget);
    expect(find.text('Account & Security'), findsOneWidget);
    expect(find.text('Delete Account'), findsOneWidget);
    expect(find.text('About NutriX'), findsOneWidget);
    expect(find.text('v2.4.0'), findsOneWidget);
    expect(find.text('Sign Out'), findsOneWidget);
  });

  testWidgets('shows the BMI card computed from height/weight, color-coded by category', (
    tester,
  ) async {
    await pumpTall(tester);

    // Dummy profile: 175cm/72kg -> BMI 23.5 -> Healthy range.
    expect(find.text('Body Mass Index (BMI)'), findsOneWidget);
    expect(find.text('BMI: 23.5 — Healthy range'), findsOneWidget);
  });

  testWidgets('Add Condition shows a coming-soon snackbar, no medical logic', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.text('Add Condition'));
    await tester.pump();

    expect(find.textContaining('coming soon'), findsOneWidget);
  });

  testWidgets('camera badge on the photo opens a photo-source picker sheet', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.byKey(const Key('profile-photo-badge')));
    await tester.pumpAndSettle();

    expect(find.text('Take Photo'), findsOneWidget);
    expect(find.text('Choose from Gallery'), findsOneWidget);
  });

  testWidgets('theme toggle flips the ProfileProvider dark-theme flag', (tester) async {
    await pumpTall(tester);

    final switchFinder = find.byType(Switch);
    expect(tester.widget<Switch>(switchFinder).value, isFalse);

    await tester.tap(switchFinder);
    await tester.pump();

    expect(tester.widget<Switch>(switchFinder).value, isTrue);
  });

  testWidgets('tapping Reminders navigates to the Reminders screen', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.text('Reminders'));
    await tester.pumpAndSettle();

    expect(find.text('MEAL REMINDERS'), findsOneWidget);
  });

  testWidgets('tapping Account & Security navigates to that screen', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.text('Account & Security'));
    await tester.pumpAndSettle();

    expect(find.text('CURRENT EMAIL', skipOffstage: false), findsNothing); // sanity: not Change Email
    expect(find.text('Change Email'), findsOneWidget);
    expect(find.text('Change Password'), findsOneWidget);
  });

  testWidgets('edit-stats pencil navigates to Stats Edit screen', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.byIcon(Icons.edit_rounded).first);
    await tester.pumpAndSettle();

    expect(find.text('Edit Stats'), findsOneWidget);
  });

  testWidgets('Delete Account requires confirmation before doing anything', (tester) async {
    final tokenStorage = FakeTokenStorage()..savedToken = 'test-token';
    await pumpTall(tester, tokenStorage: tokenStorage);

    await tester.tap(find.text('Delete Account'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'This action is permanent and cannot be undone. Are you sure you want to delete your account?',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(tokenStorage.savedToken, 'test-token'); // untouched
    expect(find.text('Delete Account'), findsOneWidget); // still on Profile
  });

  testWidgets(
    'confirming Delete Account calls the backend, clears the token, resets providers, and goes to Signup',
    (tester) async {
      final tokenStorage = FakeTokenStorage()..savedToken = 'test-token';
      await pumpTall(
        tester,
        userService: fakeUserService(delay: const Duration(milliseconds: 50)),
        tokenStorage: tokenStorage,
      );

      await tester.tap(find.text('Delete Account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pump(); // deletion starts

      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await tester.pumpAndSettle();

      expect(tokenStorage.savedToken, isNull);
      expect(find.text('Create an Account'), findsOneWidget); // Signup screen heading
      expect(find.text('Delete Account'), findsNothing);

      final context = tester.element(find.text('Create an Account'));
      expect(context.read<ProfileProvider>().profile.name, 'Scheeza'); // back to dummy default
    },
  );

  testWidgets(
    'a backend error on Delete Account shows a SnackBar and does not clear the token or navigate',
    (tester) async {
      final tokenStorage = FakeTokenStorage()..savedToken = 'test-token';
      await pumpTall(
        tester,
        userService: failingUserService(statusCode: 500, message: 'Something went wrong.'),
        tokenStorage: tokenStorage,
      );

      await tester.tap(find.text('Delete Account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(find.text('Something went wrong.'), findsOneWidget);
      expect(tokenStorage.savedToken, 'test-token'); // untouched
      expect(find.text('Delete Account'), findsOneWidget); // still on Profile
    },
  );

  testWidgets('Sign Out requires confirmation, clears the token, then navigates to Login', (
    tester,
  ) async {
    final tokenStorage = FakeTokenStorage()..savedToken = 'test-token';
    await pumpTall(tester, tokenStorage: tokenStorage);

    await tester.tap(find.text('Sign Out'));
    await tester.pumpAndSettle();

    expect(find.text('Are you sure you want to sign out?'), findsOneWidget);
    await tester.tap(find.text('Sign Out').last);
    await tester.pumpAndSettle();

    expect(tokenStorage.savedToken, isNull);
    expect(find.text('Welcome Back'), findsOneWidget); // Login screen heading
  });

  testWidgets('cancelling Sign Out leaves the token untouched', (tester) async {
    final tokenStorage = FakeTokenStorage()..savedToken = 'test-token';
    await pumpTall(tester, tokenStorage: tokenStorage);

    await tester.tap(find.text('Sign Out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(tokenStorage.savedToken, 'test-token');
    expect(find.text('Sign Out'), findsOneWidget); // still on Profile
  });
}
