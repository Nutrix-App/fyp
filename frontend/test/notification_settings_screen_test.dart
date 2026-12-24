import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/models/meal_reminder.dart';
import 'package:nutrix/models/notification_settings.dart';
import 'package:nutrix/providers/history_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/providers/reminders_provider.dart';
import 'package:nutrix/screens/notification_settings_screen.dart';
import 'package:nutrix/screens/reminders_screen.dart';
import 'package:nutrix/widgets/squash_switch.dart';

import 'support/fake_reminder_service.dart';
import 'support/fake_token_storage.dart';

void main() {
  const lunchOn = MealReminder(id: 'x', mealType: 'lunch', hour: 13, minute: 0, enabled: true);

  late FakeReminderService server;
  late FakeReminderNotifications phone;

  RemindersProvider providerFor({NotificationSettings settings = const NotificationSettings()}) {
    server = FakeReminderService(initial: [lunchOn], settings: settings);
    phone = FakeReminderNotifications();
    return RemindersProvider(
      service: server,
      tokenStorage: FakeTokenStorage()..savedToken = 't',
      notifications: phone,
    );
  }

  Future<RemindersProvider> pumpScreen(WidgetTester tester, RemindersProvider reminders) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => HistoryProvider()),
          ChangeNotifierProvider(create: (_) => ProfileProvider()),
          ChangeNotifierProvider.value(value: reminders),
        ],
        child: const MaterialApp(home: NotificationSettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    return reminders;
  }

  SquashSwitch switchIn(WidgetTester tester, String key) =>
      tester.widget<SquashSwitch>(find.descendant(of: find.byKey(Key(key)), matching: find.byType(SquashSwitch)));

  Future<void> flip(WidgetTester tester, String key) async {
    await tester.tap(find.descendant(of: find.byKey(Key(key)), matching: find.byType(SquashSwitch)));
    await tester.pumpAndSettle();
  }

  test('summary line for the Profile row', () {
    expect(notificationSettingsSummary(const NotificationSettings()), 'On');
    expect(notificationSettingsSummary(const NotificationSettings(enabled: false)), 'Paused');
    expect(notificationSettingsSummary(const NotificationSettings(mealReminders: false)), 'Meal reminders off');
    expect(notificationSettingsSummary(const NotificationSettings(birthdayWish: false)), 'Birthday wish off');
    expect(
      notificationSettingsSummary(const NotificationSettings(mealReminders: false, birthdayWish: false)),
      'Meal reminders and birthday wish off',
    );
  });

  testWidgets('loads the saved switches and counts the reminders that are on', (tester) async {
    await pumpScreen(tester, providerFor(settings: const NotificationSettings(birthdayWish: false)));

    expect(find.text('Notifications'), findsOneWidget);
    expect(switchIn(tester, 'notifications-master').value, isTrue);
    expect(switchIn(tester, 'notifications-meals').value, isTrue);
    expect(switchIn(tester, 'notifications-birthday').value, isFalse);
    expect(find.text('1 reminder turned on'), findsOneWidget);
  });

  testWidgets('the master switch pauses everything, keeps the choices, and greys the rest out', (tester) async {
    final reminders = await pumpScreen(tester, providerFor());

    await flip(tester, 'notifications-master');

    expect(server.settings.enabled, isFalse);
    expect(phone.scheduled, isEmpty);
    expect(find.text('All notifications are paused'), findsOneWidget);
    expect(find.textContaining('Paused. Your reminders and their times are kept'), findsOneWidget);
    expect(switchIn(tester, 'notifications-meals').onChanged, isNull);
    expect(switchIn(tester, 'notifications-meals').value, isTrue); // the choice is kept
    expect(reminders.reminders.single.enabled, isTrue);

    await flip(tester, 'notifications-master');
    expect(server.settings.enabled, isTrue);
    expect(phone.scheduled!.single.mealType, 'lunch');
    expect(switchIn(tester, 'notifications-meals').onChanged, isNotNull);
  });

  testWidgets('meal reminders and birthday wish switch on their own', (tester) async {
    await pumpScreen(tester, providerFor());

    await flip(tester, 'notifications-meals');
    expect(server.settings.mealReminders, isFalse);
    expect(phone.scheduled, isEmpty);

    await flip(tester, 'notifications-birthday');
    expect(server.settings, const NotificationSettings(mealReminders: false, birthdayWish: false));
  });

  testWidgets('a failed save puts the switch back and says so', (tester) async {
    final reminders = await pumpScreen(tester, providerFor());
    server.failWrites = true;

    await flip(tester, 'notifications-master');

    expect(find.text(notificationSettingsFailedMessage), findsOneWidget);
    expect(switchIn(tester, 'notifications-master').value, isTrue);
    expect(reminders.settings.enabled, isTrue);
  });

  testWidgets('turning on with notifications blocked by the phone says so', (tester) async {
    await pumpScreen(tester, providerFor(settings: const NotificationSettings(enabled: false)));
    phone.permissionGranted = false;

    await flip(tester, 'notifications-master');

    expect(find.text(notificationSettingsBlockedMessage), findsOneWidget);
  });

  testWidgets('if the settings could not load, the switches are locked and Retry loads them', (tester) async {
    final reminders = providerFor(settings: const NotificationSettings(birthdayWish: false));
    server.failReads = true;
    await pumpScreen(tester, reminders);

    expect(find.textContaining('Settings not loaded.'), findsOneWidget);
    expect(switchIn(tester, 'notifications-master').onChanged, isNull);

    server.failReads = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Settings not loaded.'), findsNothing);
    expect(switchIn(tester, 'notifications-birthday').value, isFalse);
    expect(switchIn(tester, 'notifications-master').onChanged, isNotNull);
  });

  testWidgets('"Manage meal reminders" opens the Reminders screen', (tester) async {
    await pumpScreen(tester, providerFor());

    await tester.tap(find.byKey(const Key('manage-reminders-row')));
    await tester.pumpAndSettle();

    expect(find.byType(RemindersScreen), findsOneWidget);
  });
}
