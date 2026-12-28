import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/providers/dashboard_provider.dart';
import 'package:nutrix/providers/exercise_provider.dart';
import 'package:nutrix/providers/reminders_provider.dart';
import 'package:nutrix/providers/history_provider.dart';
import 'package:nutrix/providers/insights_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/screens/user_setup_screen.dart';
import 'package:nutrix/services/meal_service.dart';
import 'package:nutrix/services/user_service.dart';
import 'package:nutrix/utils/units.dart';

import 'support/fake_insights_service.dart';
import 'support/fake_meal_service.dart';
import 'package:nutrix/utils/birthday.dart' show formatDateOfBirth;
import 'support/fake_reminder_service.dart';
import 'support/fake_token_storage.dart';
import 'support/fake_user_service.dart';

void main() {
  // What the fake date-of-birth picker returns next (null = cancelled).
  DateTime? nextPickedDob;
  setUp(() => nextPickedDob = null);

  // A date of birth that makes the user exactly [years] old today.
  DateTime dobForAge(int years) => DateTime(DateTime.now().year - years, 1, 1);

  Future<void> pickDob(WidgetTester tester, DateTime? dob) async {
    nextPickedDob = dob;
    await tester.tap(find.byKey(const Key('date-of-birth-field')));
    await tester.pumpAndSettle();
  }

  Future<void> pickAge(WidgetTester tester, int years) => pickDob(tester, dobForAge(years));

  FakeTokenStorage loggedInTokenStorage() => FakeTokenStorage()..savedToken = 'test-token';

  // HomeScreen (navigated to right after a successful "Complete Setup")
  // reads from these providers, same as main.dart's MultiProvider, and
  // fires its own GET /api/users/me + GET /api/meals — [userService]/
  // [mealService] back those too.
  //
  // userService/mealService/tokenStorage default to safe fakes (never the
  // real, network/platform-channel-touching services) — only tests that
  // reach _onCompleteSetup's backend call need to think about this at all,
  // but defaulting it here means an unrelated future test can't
  // accidentally hang on a real network call just by tapping "Complete
  // Setup".
  Widget wrapPushed({
    UserService? userService,
    MealService? mealService,
    FakeTokenStorage? tokenStorage,
    RemindersProvider? reminders,
  }) => MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => ProfileProvider()),
      ChangeNotifierProvider(create: (_) => DashboardProvider()),
      ChangeNotifierProvider(create: (_) => HistoryProvider()),
      // HomeScreen (reached after completing setup) eager-loads insights.
      ChangeNotifierProvider(create: (_) => ExerciseProvider()),
      ChangeNotifierProvider(create: (_) => reminders ?? RemindersProvider()),
      ChangeNotifierProvider(
        create: (_) => InsightsProvider(
          service: fakeInsightsService(insights: const []),
          tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
        ),
      ),
    ],
    child: MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => UserSetupScreen(
                    userService: userService ?? fakeUserService(),
                    mealService: mealService ?? fakeMealService(),
                    tokenStorage: tokenStorage ?? loggedInTokenStorage(),
                    dateOfBirthPicker: (_, _) async => nextPickedDob,
                  ),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ),
  );

  Future<void> pumpTallAndOpen(
    WidgetTester tester, {
    UserService? userService,
    MealService? mealService,
    FakeTokenStorage? tokenStorage,
    RemindersProvider? reminders,
  }) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      wrapPushed(userService: userService, mealService: mealService, tokenStorage: tokenStorage, reminders: reminders),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  Future<void> goToStatsStep(WidgetTester tester) async {
    await tester.tap(find.text('Male'));
    await tester.pump();
    await pickAge(tester, 25);
    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();
  }

  Future<void> goToGoalStep(WidgetTester tester) async {
    await goToStatsStep(tester);
    await tester.enterText(find.byType(TextFormField).at(0), '175');
    await tester.enterText(find.byType(TextFormField).at(1), '70');
    await tester.tap(find.text('Light'));
    await tester.pump();
    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();
  }

  testWidgets('identity step shows gender options, date-of-birth field, header', (tester) async {
    await pumpTallAndOpen(tester);

    expect(find.text('Step 1 of 3'), findsOneWidget);
    expect(find.text('Tell us about yourself'), findsOneWidget);
    expect(find.text('Male'), findsOneWidget);
    expect(find.text('Female'), findsOneWidget);
    expect(find.text('Other'), findsOneWidget);
    expect(find.byType(TextFormField), findsOneWidget);
    expect(find.text('DATE OF BIRTH'), findsOneWidget);
    expect(find.text('Next Step'), findsOneWidget);
  });

  testWidgets('tapping the date-of-birth field opens the picker and shows the picked date', (
    tester,
  ) async {
    await pumpTallAndOpen(tester);

    await pickDob(tester, DateTime(2000, 12, 14));

    final field = tester.widget<TextFormField>(find.byType(TextFormField).first);
    expect(field.controller!.text, '14 Dec 2000');
  });

  testWidgets('cancelling the picker leaves the field empty', (tester) async {
    await pumpTallAndOpen(tester);

    await pickDob(tester, null);

    final field = tester.widget<TextFormField>(find.byType(TextFormField).first);
    expect(field.controller!.text, isEmpty);
  });

  testWidgets('a date of birth under 1 year old is rejected and blocks advancing', (tester) async {
    await pumpTallAndOpen(tester);

    await tester.tap(find.text('Male'));
    final now = DateTime.now();
    await pickDob(tester, DateTime(now.year, now.month, now.day).subtract(const Duration(days: 100)));
    await tester.tap(find.text('Next Step'));
    await tester.pump();

    expect(find.text('Enter a date of birth for an age between 1 and 120'), findsOneWidget);
    expect(find.text('Step 2 of 3'), findsNothing);
  });

  testWidgets('under 18 is blocked at Setup: a clear message, no advancing, no notice dialog', (tester) async {
    await pumpTallAndOpen(tester);

    await tester.tap(find.text('Male'));
    await pickAge(tester, 17);
    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();

    expect(find.text('NutriX is for people aged 18 and older'), findsOneWidget);
    expect(find.text('Step 2 of 3'), findsNothing);
    expect(find.text('A Quick Note'), findsNothing);
  });

  testWidgets('exactly 18 is allowed to advance', (tester) async {
    await pumpTallAndOpen(tester);

    await tester.tap(find.text('Male'));
    await pickAge(tester, 18);
    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();

    expect(find.text('NutriX is for people aged 18 and older'), findsNothing);
    expect(find.text('Step 2 of 3'), findsOneWidget);
  });

  testWidgets('progress bar reflects TRUE overall progress across all 3 steps, not just the current step', (
    tester,
  ) async {
    await pumpTallAndOpen(tester);

    // 7 total fields across all steps: gender, date of birth, height, weight,
    // activityLevel, goal, targetWeight. "Step X of 3" is the step-number
    // label; "% Complete" is separately the overall filled/total fraction
    // and must persist across steps.
    expect(find.text('Step 1 of 3'), findsOneWidget);
    expect(find.text('0% Complete'), findsOneWidget);

    await tester.tap(find.text('Male'));
    await tester.pump();
    expect(find.text('14% Complete'), findsOneWidget); // 1/7

    await pickAge(tester, 25);
    expect(find.text('29% Complete'), findsOneWidget); // 2/7

    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();
    expect(find.text('Step 2 of 3'), findsOneWidget);
    expect(find.text('29% Complete'), findsOneWidget); // unchanged by moving steps

    await tester.enterText(find.byType(TextFormField).at(0), '175');
    await tester.pump();
    expect(find.text('43% Complete'), findsOneWidget); // 3/7

    await tester.enterText(find.byType(TextFormField).at(1), '70');
    await tester.pump();
    expect(find.text('57% Complete'), findsOneWidget); // 4/7

    await tester.tap(find.text('Moderate'));
    await tester.pump();
    expect(find.text('71% Complete'), findsOneWidget); // 5/7

    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();
    expect(find.text('Step 3 of 3'), findsOneWidget);
    expect(find.text('71% Complete'), findsOneWidget); // still unchanged

    await tester.tap(find.text('Lose Weight'));
    await tester.pump();
    expect(find.text('86% Complete'), findsOneWidget); // 6/7

    await tester.enterText(find.byKey(const Key('target-weight-field')), '65');
    await tester.pump();
    expect(find.text('100% Complete'), findsOneWidget); // 7/7
  });

  testWidgets('identity step blocks Next without gender or date of birth', (tester) async {
    await pumpTallAndOpen(tester);

    await tester.tap(find.text('Next Step'));
    await tester.pump();

    expect(find.text('Please select your gender'), findsOneWidget);
    expect(find.text('Date of birth is required'), findsOneWidget);
    expect(find.text('Step 1 of 3'), findsOneWidget);
  });

  testWidgets('identity step rejects a date of birth older than 120 years', (tester) async {
    await pumpTallAndOpen(tester);

    await tester.tap(find.text('Male'));
    await pickAge(tester, 150);
    await tester.tap(find.text('Next Step'));
    await tester.pump();

    expect(find.text('Enter a date of birth for an age between 1 and 120'), findsOneWidget);
  });

  testWidgets('valid identity advances to stats step', (tester) async {
    await pumpTallAndOpen(tester);
    await goToStatsStep(tester);

    expect(find.text('Step 2 of 3'), findsOneWidget);
    expect(find.text('What are your current stats?'), findsOneWidget);
    expect(find.text('HEIGHT'), findsOneWidget);
    expect(find.text('WEIGHT'), findsOneWidget);
    expect(find.text('CM'), findsOneWidget);
    expect(find.text('KG'), findsOneWidget);
    expect(find.text('ACTIVITY LEVEL'), findsOneWidget);
    expect(find.text('Sedentary'), findsOneWidget);
    expect(find.text('Light'), findsOneWidget);
    expect(find.text('Moderate'), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
  });

  testWidgets('stats step blocks Next when empty', (tester) async {
    await pumpTallAndOpen(tester);
    await goToStatsStep(tester);

    await tester.tap(find.text('Next Step'));
    await tester.pump();

    expect(find.text('Height is required'), findsOneWidget);
    expect(find.text('Weight is required'), findsOneWidget);
    expect(find.text('Please select your activity level'), findsOneWidget);
  });

  testWidgets('stats step blocks Next without an activity level even when height/weight are valid', (
    tester,
  ) async {
    await pumpTallAndOpen(tester);
    await goToStatsStep(tester);

    await tester.enterText(find.byType(TextFormField).at(0), '175');
    await tester.enterText(find.byType(TextFormField).at(1), '70');
    await tester.tap(find.text('Next Step'));
    await tester.pump();

    expect(find.text('Please select your activity level'), findsOneWidget);
    expect(find.text('Step 2 of 3'), findsOneWidget); // still on Stats

    await tester.tap(find.text('Moderate'));
    await tester.pump();
    expect(find.text('Please select your activity level'), findsNothing);

    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();
    expect(find.text('Step 3 of 3'), findsOneWidget);
  });

  testWidgets('stats step rejects out-of-range height and weight (cm/kg mode)', (tester) async {
    await pumpTallAndOpen(tester);
    await goToStatsStep(tester);

    await tester.enterText(find.byType(TextFormField).at(0), '10'); // too short
    await tester.enterText(find.byType(TextFormField).at(1), '999'); // too heavy
    await tester.tap(find.text('Next Step'));
    await tester.pump();

    expect(find.text('Height should be at least 50 cm'), findsOneWidget);
    expect(find.text('Weight should be between 20-300 kg'), findsOneWidget);
  });

  testWidgets('stats step rejects out-of-range height in ft/in mode', (tester) async {
    await pumpTallAndOpen(tester);
    await goToStatsStep(tester);

    await tester.tap(find.text('FT/IN'));
    await tester.pump();
    await tester.enterText(find.byType(TextFormField).at(0), '1'); // feet
    await tester.enterText(find.byType(TextFormField).at(1), '0'); // inches -> 1'0", too short
    await tester.enterText(find.byType(TextFormField).at(2), '70'); // weight, valid
    await tester.tap(find.text('Next Step'));
    await tester.pump();

    // Both the Feet and Inches fields carry the same combined-height range
    // error, since they're both part of one logical "height" value.
    expect(find.textContaining('Height should be at least'), findsWidgets);
  });

  testWidgets('height has no upper bound — a very tall value is accepted', (tester) async {
    await pumpTallAndOpen(tester);
    await goToStatsStep(tester);

    await tester.enterText(find.byType(TextFormField).at(0), '300'); // very tall, but valid
    await tester.enterText(find.byType(TextFormField).at(1), '70');
    await tester.tap(find.text('Moderate'));
    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();

    expect(find.text('Step 3 of 3'), findsOneWidget); // advanced, no height error
  });

  testWidgets('stats step rejects out-of-range weight in lb mode', (tester) async {
    await pumpTallAndOpen(tester);
    await goToStatsStep(tester);

    await tester.enterText(find.byType(TextFormField).at(0), '175'); // height, valid
    await tester.tap(find.text('LB'));
    await tester.pump();
    await tester.enterText(find.byType(TextFormField).at(1), '5'); // ~2.3kg, too light
    await tester.tap(find.text('Next Step'));
    await tester.pump();

    expect(find.textContaining('Weight should be between'), findsOneWidget);
    expect(find.textContaining('lb'), findsWidgets);
  });

  testWidgets('height unit toggle switches to feet/inches and converts the value', (
    tester,
  ) async {
    await pumpTallAndOpen(tester);
    await goToStatsStep(tester);

    await tester.enterText(find.byType(TextFormField).at(0), '175');
    await tester.tap(find.text('FT/IN'));
    await tester.pump();

    expect(find.text('CM'), findsOneWidget); // toggle still shows both segments
    expect(find.text('5'), findsOneWidget); // 175cm -> 5 ft
    expect(find.text('8.9'), findsOneWidget); // remaining inches
    // Filled boxes still say which is feet and which is inches.
    expect(find.text('ft'), findsOneWidget);
    expect(find.text('in'), findsOneWidget);
  });

  testWidgets('weight unit toggle switches to lb and converts the value', (tester) async {
    await pumpTallAndOpen(tester);
    await goToStatsStep(tester);

    await tester.enterText(find.byType(TextFormField).at(1), '70');
    await tester.tap(find.text('LB'));
    await tester.pump();

    expect(find.text('154.3'), findsOneWidget); // 70kg -> ~154.3 lb
    expect(find.text('lb'), findsOneWidget); // unit after the number
  });

  testWidgets('valid stats advances to goal step', (tester) async {
    await pumpTallAndOpen(tester);
    await goToGoalStep(tester);

    expect(find.text('Step 3 of 3'), findsOneWidget);
    expect(find.text('What is your primary goal?'), findsOneWidget);
    expect(find.text('Lose Weight'), findsOneWidget);
    expect(find.text('Maintain Weight'), findsOneWidget);
    expect(find.text('Gain Weight'), findsOneWidget);
    expect(find.text('Complete Setup'), findsOneWidget);
  });

  testWidgets('goal step blocks completion without a selection', (tester) async {
    await pumpTallAndOpen(tester);
    await goToGoalStep(tester);

    await tester.tap(find.text('Complete Setup'));
    await tester.pump();

    expect(find.text('Please select a goal'), findsOneWidget);
  });

  testWidgets('goal step blocks completion without a target weight', (tester) async {
    await pumpTallAndOpen(tester);
    await goToGoalStep(tester);

    await tester.tap(find.text('Lose Weight'));
    await tester.tap(find.text('Complete Setup'));
    await tester.pump();

    expect(find.text('Target weight is required'), findsOneWidget);
  });

  testWidgets('completing setup calls PUT /api/users/setup and navigates to Home (no dialog)', (
    tester,
  ) async {
    await pumpTallAndOpen(tester);
    await goToGoalStep(tester);

    await tester.tap(find.text('Maintain Weight'));
    await tester.tap(find.text('Complete Setup'));
    await tester.pumpAndSettle();

    // The old "Setup Complete (Demo)" dialog is gone — success goes
    // straight to Home instead.
    expect(find.text('Setup Complete (Demo)'), findsNothing);
    expect(find.text('What is your primary goal?'), findsNothing);
    expect(find.text("Today's Meals"), findsOneWidget);
  });

  testWidgets('completing setup uses the real target weight in the calorie-goal calculation', (
    tester,
  ) async {
    await pumpTallAndOpen(tester);
    await goToGoalStep(tester);

    // lose_weight, target 55kg vs current 70kg -> gap=15kg -> max safe
    // 750 kcal/day deficit tier (not the old weightKg-fallback/minimal tier).
    await tester.tap(find.text('Lose Weight'));
    await tester.enterText(find.byType(TextFormField).first, '55');
    await tester.tap(find.text('Complete Setup'));
    await tester.pumpAndSettle();

    // TDEE (maintain) = 2301.40625; lose_weight - 750 = 1551.40625 -> 1551.
    final context = tester.element(find.text("Today's Meals"));
    expect(context.read<DashboardProvider>().data.calorieGoal, 1551);
  });

  testWidgets('completing setup saves gender/age/goal/target-weight/calorie-goal into the app providers', (
    tester,
  ) async {
    await pumpTallAndOpen(tester);
    await goToGoalStep(tester);

    await tester.tap(find.text('Maintain Weight'));
    await tester.tap(find.text('Complete Setup'));
    await tester.pumpAndSettle();

    final context = tester.element(find.text("Today's Meals"));
    final profile = context.read<ProfileProvider>().profile;
    expect(profile.gender, 'male');
    expect(profile.age, 25);
    expect(profile.dateOfBirth, dobForAge(25));
    expect(profile.activityLevel, 'light');
    expect(profile.goal, 'maintain_weight');
    expect(profile.heightCm, 175.0);
    expect(profile.weightKg, 70.0);
    expect(profile.targetWeightKg, 70.0); // maintain: the target is the current weight

    // Mifflin-St Jeor (male, 70kg, 175cm, 25yo) x light activity, maintain:
    // BMR=1673.75, TDEE=1673.75*1.375=2301.4... -> rounds to 2301.
    // (maintain_weight ignores the current/target weight gap entirely.)
    final dashboardData = context.read<DashboardProvider>().data;
    expect(dashboardData.calorieGoal, 2301);

    // Macro goals must track this non-default calorieGoal too (regression
    // check for the bug where they stayed frozen at the 2000-kcal dummy
    // values regardless of the real calorieGoal) — calculateMacroGoals(2301)
    // via the 50/20/30 split.
    expect(dashboardData.carbsGoalG, 288);
    expect(dashboardData.proteinGoalG, 115);
    expect(dashboardData.fatsGoalG, 77);
  });

  testWidgets('the units picked in Setup are saved to the account and remembered', (tester) async {
    await pumpTallAndOpen(tester);
    await goToStatsStep(tester);
    await tester.enterText(find.byType(TextFormField).at(0), '175');
    await tester.enterText(find.byType(TextFormField).at(1), '70');
    await tester.tap(find.text('FT/IN'));
    await tester.tap(find.text('LB'));
    await tester.tap(find.text('Light'));
    await tester.pump();
    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Maintain Weight')); // target = current weight, in lb
    await tester.tap(find.text('Complete Setup'));
    await tester.pumpAndSettle();

    // The fake backend echoes what was sent, so these come from the request.
    final profile = tester.element(find.text("Today's Meals")).read<ProfileProvider>().profile;
    expect(profile.heightUnit, HeightUnit.ftIn);
    expect(profile.weightUnit, WeightUnit.lb);
    expect(profile.targetWeightKg, closeTo(70, 0.1));
  });

  testWidgets('completing setup saves the date of birth and schedules the birthday wish', (tester) async {
    final phone = FakeReminderNotifications();
    await pumpTallAndOpen(tester, reminders: RemindersProvider(notifications: phone));
    await goToGoalStep(tester);

    await tester.tap(find.text('Maintain Weight'));
    await tester.tap(find.text('Complete Setup'));
    await tester.pumpAndSettle();

    expect(phone.permissionRequests, 1); // asked once, after the first step
    expect(phone.setupReminderAt, isNull); // setup done: no reminder left
    expect(phone.birthday!.dateOfBirth, dobForAge(25));
    expect(phone.birthday!.name, 'Jane Doe');
  });

  testWidgets('shows a spinner on Complete Setup while the request is in flight', (tester) async {
    await pumpTallAndOpen(
      tester,
      userService: fakeUserService(delay: const Duration(milliseconds: 200)),
    );
    await goToGoalStep(tester);

    await tester.tap(find.text('Maintain Weight'));
    await tester.tap(find.text('Complete Setup'));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pumpAndSettle();
  });

  testWidgets('a backend error while saving a step shows a banner and stays on that step', (tester) async {
    await pumpTallAndOpen(
      tester,
      userService: failingUserService(statusCode: 500, message: 'Something went wrong.'),
    );
    await goToStatsStep(tester); // tries to save step 1

    expect(find.text('Something went wrong.'), findsOneWidget);
    expect(find.text('Step 1 of 3'), findsOneWidget); // not lost, not moved on
  });

  testWidgets('a missing token shows "Please log in again" instead of calling the backend', (
    tester,
  ) async {
    await pumpTallAndOpen(tester, tokenStorage: FakeTokenStorage());
    await goToStatsStep(tester);

    expect(find.text('Please log in again.'), findsOneWidget);
    expect(find.text('Step 1 of 3'), findsOneWidget);
  });

  testWidgets('back arrow steps backward through the flow; the first step has none', (tester) async {
    await pumpTallAndOpen(tester);
    await goToGoalStep(tester);

    expect(find.text('Step 3 of 3'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Step 2 of 3'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Step 1 of 3'), findsOneWidget);
    // Nothing to go back to from here (not Signup/Login).
    expect(find.byIcon(Icons.arrow_back_rounded), findsNothing);
  });

  testWidgets('Maintain Weight asks no target (it is the current weight); Lose/Gain ask for one', (tester) async {
    await pumpTallAndOpen(tester);
    await goToGoalStep(tester); // weight 70

    await tester.tap(find.text('Maintain Weight'));
    await tester.pump();
    expect(find.byKey(const Key('target-weight-field')), findsNothing);
    expect(find.text('Your target is your current weight (70 kg).'), findsOneWidget);

    // Lose Weight: the field is back, empty (not the current weight).
    await tester.tap(find.text('Lose Weight'));
    await tester.pump();
    expect(find.byKey(const Key('maintain-target-note')), findsNothing);
    final target = tester.widget<TextField>(
      find.descendant(of: find.byKey(const Key('target-weight-field')), matching: find.byType(TextField)),
    );
    expect(target.controller!.text, isEmpty);
    expect(target.readOnly, isFalse);
  });

  testWidgets('a wrong inches value turns red without moving the feet box', (tester) async {
    await pumpTallAndOpen(tester);
    await goToStatsStep(tester);
    await tester.tap(find.text('FT/IN'));
    await tester.pump();
    await tester.enterText(find.byType(TextFormField).at(0), '4');
    await tester.enterText(find.byType(TextFormField).at(1), '12');
    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();

    expect(find.text('Under 12 inches'), findsOneWidget);
    final feetTop = tester.getTopLeft(find.byType(TextField).at(0)).dy;
    final inchesTop = tester.getTopLeft(find.byType(TextField).at(1)).dy;
    expect(inchesTop, feetTop);
  });

  testWidgets('a missing weight shows red, and the red goes away as soon as it is typed', (tester) async {
    await pumpTallAndOpen(tester);
    await goToStatsStep(tester);
    await tester.enterText(find.byType(TextFormField).at(0), '175');
    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();
    expect(find.text('Weight is required'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(1), '70');
    await tester.pump();
    expect(find.text('Weight is required'), findsNothing);
  });

  testWidgets('the target must be below the current weight to lose, above it to gain', (tester) async {
    await pumpTallAndOpen(tester);
    await goToGoalStep(tester); // weight 70

    await tester.tap(find.text('Lose Weight'));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('target-weight-field')), '70');
    await tester.tap(find.text('Complete Setup'));
    await tester.pumpAndSettle();
    expect(find.text('To lose weight, aim below your current weight (70 kg)'), findsOneWidget);
    expect(find.text('Step 3 of 3'), findsOneWidget);

    await tester.tap(find.text('Gain Weight'));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('target-weight-field')), '65');
    await tester.tap(find.text('Complete Setup'));
    await tester.pumpAndSettle();
    expect(find.text('To gain weight, aim above your current weight (70 kg)'), findsOneWidget);

    // Fixed while typing: the error goes away at once, without leaving the field.
    await tester.enterText(find.byKey(const Key('target-weight-field')), '75');
    await tester.pump();
    expect(find.textContaining('aim above your current weight'), findsNothing);
  });

  group('an unfinished setup is kept', () {
    testWidgets('each step is saved; coming back opens the next step, filled in, with a note', (tester) async {
      final account = fakeUserService(); // one fake account for both visits
      await pumpTallAndOpen(tester, userService: account);
      await goToStatsStep(tester); // step 1 saved
      await tester.enterText(find.byType(TextFormField).at(0), '168');
      await tester.enterText(find.byType(TextFormField).at(1), '64');
      await tester.tap(find.text('Moderate'));
      await tester.pump();
      await tester.tap(find.text('Next Step')); // step 2 saved
      await tester.pumpAndSettle();
      expect(find.text('Step 3 of 3'), findsOneWidget);
      expect(find.byKey(const Key('unfinished-setup-note')), findsNothing); // first visit

      // The app is closed and opened again.
      await tester.pumpWidget(const SizedBox());
      await pumpTallAndOpen(tester, userService: account);

      expect(find.text('Step 3 of 3'), findsOneWidget);
      expect(find.byKey(const Key('unfinished-setup-note')), findsOneWidget);
      expect(find.textContaining("Your profile isn't finished yet"), findsOneWidget);

      await tester.tap(find.byIcon(Icons.arrow_back_rounded)); // the answers are there
      await tester.pumpAndSettle();
      expect(find.text('168'), findsOneWidget);
      expect(find.text('64'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pumpAndSettle();
      expect(find.text(formatDateOfBirth(dobForAge(25))), findsOneWidget);
    });

    testWidgets('only step 1 done: it opens at step 2', (tester) async {
      final account = fakeUserService();
      await pumpTallAndOpen(tester, userService: account);
      await goToStatsStep(tester);

      await tester.pumpWidget(const SizedBox());
      await pumpTallAndOpen(tester, userService: account);
      expect(find.text('Step 2 of 3'), findsOneWidget);
      expect(find.byKey(const Key('unfinished-setup-note')), findsOneWidget);
    });

    testWidgets('a "finish your setup" notification is set for later and removed when done', (tester) async {
      final phone = FakeReminderNotifications();
      await pumpTallAndOpen(tester, reminders: RemindersProvider(notifications: phone));
      // Opening the screen already sets it (in case the user leaves at once).
      final first = phone.setupReminderAt;
      expect(first, isNotNull);
      expect(first!.difference(DateTime.now()).inHours, closeTo(24, 1));

      await goToGoalStep(tester);
      expect(phone.setupReminderAt, isNotNull);
      await tester.tap(find.text('Maintain Weight'));
      await tester.tap(find.text('Complete Setup'));
      await tester.pumpAndSettle();
      expect(phone.setupReminderAt, isNull);
    });
  });

  testWidgets('the header has room above it and the question below it', (tester) async {
    await pumpTallAndOpen(tester);
    final header = tester.getRect(find.text('Step 1 of 3'));
    final question = tester.getRect(find.text('Tell us about yourself'));
    expect(header.top, greaterThanOrEqualTo(20)); // was 0: pressed against the top
    expect(question.top - header.bottom, greaterThanOrEqualTo(40));
  });
}
