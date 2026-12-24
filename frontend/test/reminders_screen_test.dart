import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/providers/history_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/models/notification_settings.dart';
import 'package:nutrix/providers/reminders_provider.dart';
import 'package:nutrix/screens/notification_settings_screen.dart';
import 'package:nutrix/screens/reminders_screen.dart';
import 'package:nutrix/widgets/initials_avatar.dart';
import 'package:nutrix/widgets/squash_switch.dart';

import 'support/fake_reminder_service.dart';
import 'support/fake_token_storage.dart';

void main() {
  Widget wrapPushed(RemindersProvider reminders) => MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => HistoryProvider()),
      ChangeNotifierProvider(create: (_) => ProfileProvider()),
      ChangeNotifierProvider.value(value: reminders),
    ],
    child: MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const RemindersScreen()),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ),
  );

  Future<void> pumpAndOpen(WidgetTester tester, [RemindersProvider? reminders]) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(wrapPushed(reminders ?? RemindersProvider()));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  List<bool> switchValues(WidgetTester tester) =>
      tester.widgetList<SquashSwitch>(find.byType(SquashSwitch)).map((s) => s.value).toList();

  testWidgets('shows the 5 default reminders, sorted by time and all off', (tester) async {
    await pumpAndOpen(tester);

    expect(find.text('Breakfast'), findsOneWidget);
    expect(find.text('08:30 AM'), findsOneWidget);
    expect(find.text('Lunch'), findsOneWidget);
    expect(find.text('01:00 PM'), findsOneWidget);
    expect(find.text('Snack'), findsOneWidget);
    expect(find.text('04:00 PM'), findsOneWidget);
    expect(find.text('Dinner'), findsOneWidget);
    expect(find.text('07:30 PM'), findsOneWidget);
    expect(find.text('Tap a time to set your own.'), findsOneWidget);
    expect(find.text('Smart Tracking'), findsNothing);

    expect(switchValues(tester), [false, false, false, false, false]);
    expect(tester.getTopLeft(find.text('Lunch')).dy, lessThan(tester.getTopLeft(find.text('Snack')).dy));
  });

  testWidgets('toggling a reminder updates its state', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.byType(SquashSwitch).first);
    await tester.pumpAndSettle();

    expect(switchValues(tester).first, isTrue);
  });

  testWidgets('back arrow pops the screen', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('top-bar avatar pops back to Profile', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.byType(InitialsAvatar));
    await tester.pumpAndSettle();

    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('Add Reminder opens a sheet with meal-type chips and a time row', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('Add Reminder'));
    await tester.pumpAndSettle();

    expect(find.text('TYPE'), findsOneWidget);
    expect(find.text('Workout'), findsNWidgets(2)); // chip + list entry
    expect(find.text('TIME'), findsOneWidget);
    expect(find.text('Breakfast'), findsNWidgets(2)); // chip + list entry
    expect(find.text('Snack'), findsNWidgets(2));
    expect(find.text('08:00 AM'), findsOneWidget); // default time
    expect(find.text('Add'), findsOneWidget);
  });

  testWidgets('submitting with default values adds a new Breakfast reminder, turned on', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('Add Reminder'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    expect(find.text('Breakfast'), findsNWidgets(2));
    expect(find.text('08:00 AM'), findsOneWidget);
    // 08:00 sorts before 08:30, so the new one is first.
    expect(switchValues(tester), [true, false, false, false, false, false]);
  });

  testWidgets('selecting a different meal type before adding uses that type', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('Add Reminder'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lunch').last);
    await tester.pump();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    expect(find.text('Lunch'), findsNWidgets(2));
    expect(find.text('08:00 AM'), findsOneWidget);
  });

  group('saved to the account', () {
    late FakeReminderService server;
    late FakeReminderNotifications phone;
    late RemindersProvider reminders;

    setUp(() {
      server = FakeReminderService();
      phone = FakeReminderNotifications();
      reminders = RemindersProvider(
        service: server,
        tokenStorage: FakeTokenStorage()..savedToken = 't',
        notifications: phone,
      );
    });

    testWidgets('loads the reminders from the backend when opened', (tester) async {
      await pumpAndOpen(tester, reminders);

      expect(server.reads, 1);
      expect(find.text('Dinner'), findsOneWidget);
      expect(switchValues(tester), [false, false, false, false, false]);
      expect(phone.scheduled, isEmpty);
    });

    testWidgets('turning one on saves it and schedules a phone notification', (tester) async {
      await pumpAndOpen(tester, reminders);

      await tester.tap(find.byType(SquashSwitch).first);
      await tester.pumpAndSettle();

      expect(server.saved.firstWhere((r) => r.mealType == 'breakfast').enabled, isTrue);
      expect(phone.permissionRequests, 1);
      expect(phone.scheduled!.map((r) => r.mealType), ['breakfast']);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('offline: the switch goes back and a message is shown', (tester) async {
      await pumpAndOpen(tester, reminders);
      server.failWrites = true;

      await tester.tap(find.byType(SquashSwitch).first);
      await tester.pumpAndSettle();

      expect(switchValues(tester).first, isFalse);
      expect(find.text(reminderSaveFailedMessage), findsOneWidget);
      expect(phone.scheduled, isEmpty);
    });

    testWidgets('notifications blocked on the phone: saved, but the user is told', (tester) async {
      phone.permissionGranted = false;
      await pumpAndOpen(tester, reminders);

      await tester.tap(find.byType(SquashSwitch).first);
      await tester.pumpAndSettle();

      expect(switchValues(tester).first, isTrue);
      expect(find.text(notificationsBlockedMessage), findsOneWidget);
    });

    testWidgets('adding a reminder saves it on the account', (tester) async {
      await pumpAndOpen(tester, reminders);

      await tester.tap(find.text('Add Reminder'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dinner').last);
      await tester.pump();
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();

      expect(server.saved.length, 6);
      expect(server.saved.last.mealType, 'dinner');
      expect(server.saved.last.enabled, isTrue);
      expect(phone.scheduled!.single.hour, 8);
    });

    testWidgets('swipe-to-delete removes it from the account', (tester) async {
      await pumpAndOpen(tester, reminders);

      await tester.drag(find.text('Lunch'), const Offset(-500, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(find.text('Lunch'), findsNothing);
      expect(server.saved.any((r) => r.mealType == 'lunch'), isFalse);
    });

    testWidgets('load failure shows a banner, and Retry loads them', (tester) async {
      server.failReads = true;
      await pumpAndOpen(tester, reminders);

      expect(find.textContaining('Reminders not loaded.'), findsOneWidget);
      expect(find.byType(SquashSwitch), findsNothing);

      server.failReads = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Reminders not loaded.'), findsNothing);
      expect(find.byType(SquashSwitch), findsNWidgets(5));
    });
  });

  group('paused by the Notifications settings', () {
    RemindersProvider loadedWith(NotificationSettings settings) => RemindersProvider(
      service: FakeReminderService(settings: settings),
      tokenStorage: FakeTokenStorage()..savedToken = 't',
      notifications: FakeReminderNotifications(),
    );

    testWidgets('no banner while meal reminders can ring', (tester) async {
      await pumpAndOpen(tester, loadedWith(const NotificationSettings()));
      expect(find.byKey(const Key('reminders-paused')), findsNothing);
    });

    testWidgets('says when all notifications are paused, and Settings opens them', (tester) async {
      await pumpAndOpen(tester, loadedWith(const NotificationSettings(enabled: false)));

      expect(find.text('All notifications are paused, so none of these will ring.'), findsOneWidget);
      await tester.tap(find.descendant(of: find.byKey(const Key('reminders-paused')), matching: find.text('Settings')));
      await tester.pumpAndSettle();
      expect(find.byType(NotificationSettingsScreen), findsOneWidget);
    });

    testWidgets('says when only meal reminders are off', (tester) async {
      await pumpAndOpen(tester, loadedWith(const NotificationSettings(mealReminders: false)));
      expect(find.text('Meal reminders are turned off, so your meal reminders will not ring.'), findsOneWidget);
    });
  });

  group('changing a reminder time', () {
    Future<RemindersProvider> open(WidgetTester tester, TimeOfDay? picked, FakeReminderService server) async {
      final reminders = RemindersProvider(
        service: server,
        tokenStorage: FakeTokenStorage()..savedToken = 't',
        notifications: FakeReminderNotifications(),
      );
      tester.view.physicalSize = const Size(420, 1600);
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
          child: MaterialApp(home: RemindersScreen(timePicker: (_, _) async => picked)),
        ),
      );
      await tester.pumpAndSettle();
      return reminders;
    }

    testWidgets('tapping a time saves the new one and keeps the list in order', (tester) async {
      final server = FakeReminderService();
      final reminders = await open(tester, const TimeOfDay(hour: 22, minute: 0), server);
      final dinner = reminders.reminders.firstWhere((r) => r.mealType == 'dinner');

      await tester.tap(find.byKey(Key('reminder-time-${dinner.id}')));
      await tester.pumpAndSettle();

      expect(find.text('10:00 PM'), findsOneWidget);
      expect(reminders.reminders.last.mealType, 'dinner');
      expect(server.saved.firstWhere((r) => r.id == dinner.id).hour, 22);
    });

    testWidgets('a failed save keeps the old time and says so', (tester) async {
      final server = FakeReminderService();
      final reminders = await open(tester, const TimeOfDay(hour: 22, minute: 0), server);
      server.failWrites = true;
      final dinner = reminders.reminders.firstWhere((r) => r.mealType == 'dinner');

      await tester.tap(find.byKey(Key('reminder-time-${dinner.id}')));
      await tester.pumpAndSettle();

      expect(find.text('07:30 PM'), findsOneWidget);
      expect(find.text(reminderSaveFailedMessage), findsOneWidget);
    });

    testWidgets('cancelling the picker changes nothing', (tester) async {
      final server = FakeReminderService();
      final reminders = await open(tester, null, server);
      await tester.tap(find.byKey(Key('reminder-time-${reminders.reminders.first.id}')));
      await tester.pumpAndSettle();
      expect(server.writes, 0);
    });
  });
}
