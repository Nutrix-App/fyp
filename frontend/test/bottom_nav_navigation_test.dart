import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/providers/dashboard_provider.dart';
import 'package:nutrix/providers/exercise_provider.dart';
import 'package:nutrix/providers/reminders_provider.dart';
import 'package:nutrix/providers/history_provider.dart';
import 'package:nutrix/providers/insights_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/screens/home_screen.dart';

import 'support/fake_insights_service.dart';
import 'support/fake_meal_service.dart';
import 'support/fake_token_storage.dart';
import 'support/fake_user_service.dart';

/// Exercises the bottom-nav bar across every screen that has one, the way
/// the real app is structured: HomeScreen as the true navigator root (it
/// becomes the sole route via pushAndRemoveUntil once User Setup finishes
/// in production), with every other tab screen pushed on top of it.
///
/// The bug this guards against: a screen's "Home" tab used `Navigator.pop()`
/// instead of `popUntil((route) => route.isFirst)`, which only worked when
/// that screen happened to be one push away from Home. Reached via a
/// different tab (e.g. Home -> Exercise -> History), "Home" would instead
/// pop back to whatever screen was actually underneath it.
void main() {
  // HomeScreen fires its own GET /api/users/me on load — a fast, fake
  // service/token keep every test here from touching the real network or
  // secure-storage platform channel.
  Widget wrap() => MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => DashboardProvider()),
      ChangeNotifierProvider(create: (_) => HistoryProvider()),
      ChangeNotifierProvider(create: (_) => ProfileProvider()),
      ChangeNotifierProvider(create: (_) => ExerciseProvider()),
      ChangeNotifierProvider(create: (_) => RemindersProvider()),
      // Home eager-loads insights for its dashboard section — keep it
      // empty so that section stays hidden and doesn't affect nav asserts.
      ChangeNotifierProvider(
        create: (_) => InsightsProvider(
          service: fakeInsightsService(insights: const []),
          tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
        ),
      ),
    ],
    child: MaterialApp(
      home: HomeScreen(
        userService: fakeUserService(
          initial: {
            'id': '1',
            'name': 'Scheeza',
            'email': 'scheeza.wellness@email.com',
            'isSetupComplete': true,
          },
        ),
        mealService: fakeMealService(),
        tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
      ),
    ),
  );

  Future<void> pumpTall(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
  }

  Future<void> tapNav(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  // Content unique to each destination screen, used to assert where the
  // navigator actually landed (not just which route *should* be current).
  const homeMarker = 'Hi Scheeza!';
  const historyMarker = 'Weekly Progress';
  const exerciseMarker = 'Challenge Packages';
  const profileMarker = 'Current Stats';

  group('direct tab navigation from Home', () {
    testWidgets('Home -> History', (tester) async {
      await pumpTall(tester);
      await tapNav(tester, 'History');
      expect(find.text(historyMarker), findsOneWidget);
    });

    testWidgets('Home -> Exercise', (tester) async {
      await pumpTall(tester);
      await tapNav(tester, 'Exercise');
      expect(find.text(exerciseMarker), findsOneWidget);
    });

    testWidgets('Home -> Profile', (tester) async {
      await pumpTall(tester);
      await tapNav(tester, 'Profile');
      expect(find.text(profileMarker), findsOneWidget);
    });
  });

  group('cross-tab navigation works directly between History/Exercise/Profile', () {
    testWidgets('History -> Exercise', (tester) async {
      await pumpTall(tester);
      await tapNav(tester, 'History');
      await tapNav(tester, 'Exercise');
      expect(find.text(exerciseMarker), findsOneWidget);
    });

    testWidgets('History -> Profile', (tester) async {
      await pumpTall(tester);
      await tapNav(tester, 'History');
      await tapNav(tester, 'Profile');
      expect(find.text(profileMarker), findsOneWidget);
    });

    testWidgets('Exercise -> History', (tester) async {
      await pumpTall(tester);
      await tapNav(tester, 'Exercise');
      await tapNav(tester, 'History');
      expect(find.text(historyMarker), findsOneWidget);
    });

    testWidgets('Exercise -> Profile', (tester) async {
      await pumpTall(tester);
      await tapNav(tester, 'Exercise');
      await tapNav(tester, 'Profile');
      expect(find.text(profileMarker), findsOneWidget);
    });

    testWidgets('Profile -> History', (tester) async {
      await pumpTall(tester);
      await tapNav(tester, 'Profile');
      await tapNav(tester, 'History');
      expect(find.text(historyMarker), findsOneWidget);
    });

    testWidgets('Profile -> Exercise', (tester) async {
      await pumpTall(tester);
      await tapNav(tester, 'Profile');
      await tapNav(tester, 'Exercise');
      expect(find.text(exerciseMarker), findsOneWidget);
    });
  });

  group('"Home" always lands on the true Home, regardless of the path taken to get there', () {
    testWidgets('Home -> History -> Home', (tester) async {
      await pumpTall(tester);
      await tapNav(tester, 'History');
      await tapNav(tester, 'Home');
      expect(find.text(homeMarker), findsOneWidget);
    });

    testWidgets('Home -> Exercise -> Home', (tester) async {
      await pumpTall(tester);
      await tapNav(tester, 'Exercise');
      await tapNav(tester, 'Home');
      expect(find.text(homeMarker), findsOneWidget);
    });

    testWidgets('Home -> Profile -> Home', (tester) async {
      await pumpTall(tester);
      await tapNav(tester, 'Profile');
      await tapNav(tester, 'Home');
      expect(find.text(homeMarker), findsOneWidget);
    });

    // The reported bug, reproduced exactly: History reached via Exercise
    // (not directly from Home) used to have its "Home" tap pop() back to
    // Exercise instead of the real Home screen.
    testWidgets('Home -> Exercise -> History -> Home lands on Home, not Exercise', (
      tester,
    ) async {
      await pumpTall(tester);
      await tapNav(tester, 'Exercise');
      await tapNav(tester, 'History');
      await tapNav(tester, 'Home');
      expect(find.text(homeMarker), findsOneWidget);
      expect(find.text(exerciseMarker), findsNothing);
      expect(find.text(historyMarker), findsNothing);
    });

    testWidgets('Home -> History -> Exercise -> Home lands on Home, not History', (
      tester,
    ) async {
      await pumpTall(tester);
      await tapNav(tester, 'History');
      await tapNav(tester, 'Exercise');
      await tapNav(tester, 'Home');
      expect(find.text(homeMarker), findsOneWidget);
      expect(find.text(historyMarker), findsNothing);
      expect(find.text(exerciseMarker), findsNothing);
    });

    testWidgets('Home -> Exercise -> Profile -> Home lands on Home, not Exercise', (
      tester,
    ) async {
      await pumpTall(tester);
      await tapNav(tester, 'Exercise');
      await tapNav(tester, 'Profile');
      await tapNav(tester, 'Home');
      expect(find.text(homeMarker), findsOneWidget);
      expect(find.text(exerciseMarker), findsNothing);
      expect(find.text(profileMarker), findsNothing);
    });

    testWidgets('Home -> History -> Profile -> Home lands on Home, not History', (
      tester,
    ) async {
      await pumpTall(tester);
      await tapNav(tester, 'History');
      await tapNav(tester, 'Profile');
      await tapNav(tester, 'Home');
      expect(find.text(homeMarker), findsOneWidget);
      expect(find.text(historyMarker), findsNothing);
      expect(find.text(profileMarker), findsNothing);
    });
  });

  group('Profile sub-screens (Reminders/Account & Security/Change Email/Stats Edit)', () {
    Future<void> goToProfile(WidgetTester tester) async {
      await pumpTall(tester);
      await tapNav(tester, 'Profile');
    }

    testWidgets('Reminders: Home tab returns to the true Home', (tester) async {
      await goToProfile(tester);
      await tapNav(tester, 'Reminders');
      expect(find.text('MEAL REMINDERS'), findsOneWidget);

      await tapNav(tester, 'Home');
      expect(find.text(homeMarker), findsOneWidget);
    });

    testWidgets('Reminders: Profile tab returns to Profile', (tester) async {
      await goToProfile(tester);
      await tapNav(tester, 'Reminders');
      await tapNav(tester, 'Profile');
      expect(find.text(profileMarker), findsOneWidget);
    });

    testWidgets('Account & Security: Home tab returns to the true Home', (tester) async {
      await goToProfile(tester);
      await tapNav(tester, 'Account & Security');
      expect(find.text('Change Password'), findsOneWidget);

      await tapNav(tester, 'Home');
      expect(find.text(homeMarker), findsOneWidget);
    });

    testWidgets('Account & Security: Profile tab returns to Profile', (tester) async {
      await goToProfile(tester);
      await tapNav(tester, 'Account & Security');
      await tapNav(tester, 'Profile');
      expect(find.text(profileMarker), findsOneWidget);
    });

    testWidgets('Change Email (nested under Account & Security): Home tab returns to the true Home', (
      tester,
    ) async {
      await goToProfile(tester);
      await tapNav(tester, 'Account & Security');
      await tapNav(tester, 'Change Email');
      expect(find.text('CURRENT EMAIL'), findsOneWidget);

      await tapNav(tester, 'Home');
      expect(find.text(homeMarker), findsOneWidget);
    });

    testWidgets('Change Email (nested under Account & Security): Profile tab returns to Profile, skipping Account & Security', (
      tester,
    ) async {
      await goToProfile(tester);
      await tapNav(tester, 'Account & Security');
      await tapNav(tester, 'Change Email');

      await tapNav(tester, 'Profile');
      expect(find.text(profileMarker), findsOneWidget);
      expect(find.text('Change Password'), findsNothing); // skipped Account & Security
    });

    testWidgets('Stats Edit: Home tab returns to the true Home', (tester) async {
      await goToProfile(tester);
      await tester.tap(find.byIcon(Icons.edit_rounded).first); // Current Stats pencil
      await tester.pumpAndSettle();
      expect(find.text('Edit Stats'), findsOneWidget);

      await tapNav(tester, 'Home');
      expect(find.text(homeMarker), findsOneWidget);
    });

    testWidgets('Stats Edit: Profile tab returns to Profile', (tester) async {
      await goToProfile(tester);
      await tester.tap(find.byIcon(Icons.edit_rounded).first);
      await tester.pumpAndSettle();

      await tapNav(tester, 'Profile');
      expect(find.text(profileMarker), findsOneWidget);
    });
  });
}
