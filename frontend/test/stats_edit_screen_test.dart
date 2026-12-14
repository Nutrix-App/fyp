import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/providers/dashboard_provider.dart';
import 'package:nutrix/providers/history_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/screens/stats_edit_screen.dart';
import 'package:nutrix/services/user_service.dart';
import 'package:nutrix/utils/units.dart';

import 'support/fake_token_storage.dart';

/// Records each PUT /api/users/setup body and answers like the backend
/// (the saved user, echoing what was sent). [status] != 200 fails every call.
UserService recordingUserService(List<Map<String, dynamic>> sent, {int status = 200}) {
  return UserService(
    baseUrl: 'http://localhost:5000',
    client: MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      sent.add(body);
      if (status != 200) return http.Response(jsonEncode({'message': 'Server error'}), status);
      return http.Response(
        jsonEncode({
          'user': {
            'id': '1',
            'name': 'Scheeza',
            'email': 'scheeza.wellness@email.com',
            'gender': 'female',
            'age': 28,
            'height': body['height'],
            'weight': body['weight'],
            'activityLevel': 'light',
            'goal': 'maintain_weight',
            'targetWeight': body['targetWeight'],
            'heightUnit': body['heightUnit'],
            'weightUnit': body['weightUnit'],
            'customCalorieGoal': body['customCalorieGoal'],
            'isSetupComplete': true,
          },
        }),
        200,
      );
    }),
  );
}

void main() {
  late List<Map<String, dynamic>> sent;
  setUp(() => sent = []);

  Widget wrapPushed({UserService? userService, ProfileProvider? profile}) => MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => HistoryProvider()),
      ChangeNotifierProvider(create: (_) => profile ?? ProfileProvider()),
      ChangeNotifierProvider(create: (_) => DashboardProvider()),
    ],
    child: MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => StatsEditScreen(
                    userService: userService ?? recordingUserService(sent),
                    tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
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

  Future<void> pumpAndOpen(WidgetTester tester, {UserService? userService, ProfileProvider? profile}) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(wrapPushed(userService: userService, profile: profile));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows initial height/weight/target values', (tester) async {
    await pumpAndOpen(tester);

    expect(find.text('Height'), findsOneWidget);
    expect(find.text('175'), findsOneWidget);
    expect(find.text('Current Weight'), findsOneWidget);
    expect(find.text('72'), findsOneWidget);
    expect(find.text('Target Weight'), findsOneWidget);
    expect(find.text('70'), findsOneWidget);
  });

  testWidgets('tapping ft/in toggles the height display and converts the value', (
    tester,
  ) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('ft/in'));
    await tester.pump();

    expect(find.text("5' 9\""), findsOneWidget); // 175cm -> 5'9"
    expect(find.text('175'), findsNothing);
  });

  testWidgets('tapping lbs toggles the current weight display and converts the value', (
    tester,
  ) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('lbs').first);
    await tester.pump();

    expect(find.text('158.7'), findsOneWidget); // 72kg -> ~158.7 lb
    expect(find.text('72'), findsNothing);
  });

  testWidgets('editing height in ft/in mode saves back as cm', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('ft/in'));
    await tester.pump();
    await tester.tap(find.text("5' 9\""));
    await tester.pumpAndSettle();

    expect(find.text('Height (ft/in)'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), '6');
    await tester.enterText(find.byType(TextField).at(1), '0');
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();

    expect(find.text("6' 0\""), findsOneWidget);
  });

  testWidgets('editing a value via the dialog updates the display', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('175'));
    await tester.pumpAndSettle();

    expect(find.text('Height (cm)'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '180');
    await tester.tap(find.text('Save').last); // dialog's Save, not the app-bar one
    await tester.pumpAndSettle();

    expect(find.text('180'), findsOneWidget);
    expect(find.text('175'), findsNothing);
  });

  testWidgets('editing height with an out-of-range cm value shows an inline error and does not save', (
    tester,
  ) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('175'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, '10');
    await tester.tap(find.text('Save').last);
    await tester.pump();

    expect(find.text('Should be at least 50 cm'), findsOneWidget);
    expect(find.text('Height (cm)'), findsOneWidget); // dialog stayed open

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('175'), findsOneWidget); // unchanged
  });

  testWidgets('editing height in ft/in mode with an out-of-range value shows an inline error', (
    tester,
  ) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('ft/in'));
    await tester.pump();
    await tester.tap(find.text("5' 9\""));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), '1');
    await tester.enterText(find.byType(TextField).at(1), '0');
    await tester.tap(find.text('Save').last);
    await tester.pump();

    expect(find.textContaining('Should be at least'), findsOneWidget);
  });

  testWidgets('height has no upper bound — a very tall value in cm is accepted', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('175'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, '300');
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();

    expect(find.text('300'), findsOneWidget); // saved, no error
    expect(find.textContaining('Should be'), findsNothing);
  });

  testWidgets('height has no upper bound — a very tall value in ft/in is accepted', (
    tester,
  ) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('ft/in'));
    await tester.pump();
    await tester.tap(find.text("5' 9\""));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), '9'); // 9ft = 274.3cm
    await tester.enterText(find.byType(TextField).at(1), '0');
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();

    expect(find.text("9' 0\""), findsOneWidget); // saved, no error
    expect(find.textContaining('Should be'), findsNothing);
  });

  testWidgets('editing weight with an out-of-range value shows an inline error', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('72'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, '5');
    await tester.tap(find.text('Save').last);
    await tester.pump();

    expect(find.text('Should be between 20-300 kg'), findsOneWidget);
  });

  testWidgets('Save sends the stats, units and AUTO goal to the account, then pops back', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('175'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '180');
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('save-stats')));
    await tester.pumpAndSettle();

    expect(sent, hasLength(1));
    expect(sent.single, {
      'height': 180.0,
      'weight': 72.0,
      'targetWeight': 70.0,
      'heightUnit': 'cm',
      'weightUnit': 'kg',
      'customCalorieGoal': null,
    });
    expect(find.text('Open'), findsOneWidget);
    expect(find.text('Your stats are saved.'), findsOneWidget);
    final rootContext = tester.element(find.text('Open'));
    expect(rootContext.read<ProfileProvider>().profile.heightCm, 180);
  });

  testWidgets('a failed save keeps the screen open, shows why, and changes nothing', (tester) async {
    await pumpAndOpen(tester, userService: recordingUserService(sent, status: 500));

    await tester.tap(find.text('175'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '180');
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('save-stats')));
    await tester.pumpAndSettle();

    expect(find.text('Edit Stats'), findsOneWidget);
    expect(find.text("Couldn't save your stats. Server error"), findsOneWidget);
    expect(find.text('180'), findsOneWidget); // the edit is still there to retry
    final rootContext = tester.element(find.byType(StatsEditScreen));
    expect(rootContext.read<ProfileProvider>().profile.heightCm, 175);
  });

  testWidgets('starts in the units the user picked', (tester) async {
    final profile = ProfileProvider()..setUnits(heightUnit: HeightUnit.ftIn, weightUnit: WeightUnit.lb);
    await pumpAndOpen(tester, profile: profile);

    expect(find.text("5' 9\""), findsOneWidget); // 175 cm
    expect(find.text('158.7'), findsOneWidget); // 72 kg
    expect(find.text('154.3'), findsOneWidget); // 70 kg target
  });

  testWidgets('target weight always uses the same unit as current weight, and Save remembers it', (
    tester,
  ) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('lbs').last); // the Target Weight card's toggle
    await tester.pump();
    expect(find.text('158.7'), findsOneWidget); // current weight switched too
    expect(find.text('154.3'), findsOneWidget);

    await tester.tap(find.text('ft/in'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('save-stats')));
    await tester.pumpAndSettle();

    expect(sent.single['heightUnit'], 'ftin');
    expect(sent.single['weightUnit'], 'lb');
    final profile = tester.element(find.text('Open')).read<ProfileProvider>().profile;
    expect(profile.heightUnit, HeightUnit.ftIn);
    expect(profile.weightUnit, WeightUnit.lb);
  });

  testWidgets('shows the auto-calculated calorie goal by default', (tester) async {
    await pumpAndOpen(tester);

    // Dummy profile: 175cm/72kg/28yo/female/maintain_weight -> BMR 1512.75
    // x1.375 (light activity, default) = 2080.03... -> rounds to 2080.
    expect(find.text('Daily Calorie Goal'), findsOneWidget);
    expect(find.text('AUTO'), findsOneWidget);
    expect(find.text('2080'), findsOneWidget);
    expect(
      find.text('Auto-calculated from your height, weight, age and goal.'),
      findsOneWidget,
    );
  });

  testWidgets('switching to CUSTOM pre-fills the auto value and makes it editable', (
    tester,
  ) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('CUSTOM'));
    await tester.pump();

    expect(find.text('2080'), findsOneWidget); // pre-filled from auto
    expect(
      find.text('Auto-calculated from your height, weight, age and goal.'),
      findsNothing,
    );

    await tester.tap(find.text('2080'));
    await tester.pumpAndSettle();
    expect(find.text('Daily Calorie Goal (kcal)'), findsOneWidget);
  });

  testWidgets('custom calorie goal rejects out-of-range values', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('CUSTOM'));
    await tester.pump();
    await tester.tap(find.text('2080'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, '100');
    await tester.tap(find.text('Save').last);
    await tester.pump();

    expect(find.text('Should be between 800-6000 kcal'), findsOneWidget);
  });

  testWidgets('Save persists the custom calorie goal into the Dashboard provider', (
    tester,
  ) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('CUSTOM'));
    await tester.pump();
    await tester.tap(find.text('2080'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, '1800');
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();

    // The dialog's own Save only updates local screen state — the
    // ProfileProvider/DashboardProvider don't get the new value until the
    // app-bar's Save button is tapped.
    await tester.tap(find.byKey(const Key('save-stats')));
    await tester.pumpAndSettle();

    expect(sent.single['customCalorieGoal'], 1800);

    final rootContext = tester.element(find.text('Open'));
    expect(rootContext.read<ProfileProvider>().profile.useCustomCalorieGoal, isTrue);
    expect(rootContext.read<ProfileProvider>().profile.customCalorieGoalKcal, 1800.0);
    final dashboardData = rootContext.read<DashboardProvider>().data;
    expect(dashboardData.calorieGoal, 1800);

    // Macro goals must track this custom-override goal too — regression
    // check for the bug where they stayed frozen at the 2000-kcal dummy
    // values regardless of the real calorieGoal. calculateMacroGoals(1800)
    // via the 50/20/30 split.
    expect(dashboardData.carbsGoalG, 225);
    expect(dashboardData.proteinGoalG, 90);
    expect(dashboardData.fatsGoalG, 60);
  });
}
