import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/models/meal_reminder.dart';
import 'package:nutrix/providers/reminders_provider.dart';

import 'support/fake_reminder_service.dart';
import 'support/fake_token_storage.dart';

void main() {
  late FakeReminderService server;
  late FakeReminderNotifications phone;
  late FakeTokenStorage tokens;
  late RemindersProvider provider;

  setUp(() {
    server = FakeReminderService();
    phone = FakeReminderNotifications();
    tokens = FakeTokenStorage()..savedToken = 'tok';
    provider = RemindersProvider(service: server, tokenStorage: tokens, notifications: phone);
  });

  test('without a service it starts with the 4 defaults, all off', () {
    final local = RemindersProvider();
    expect(local.reminders.length, 4);
    expect(local.reminders.every((r) => !r.enabled), isTrue);
  });

  test('load fetches the account list and re-schedules the phone', () async {
    server = FakeReminderService(initial: [
      const MealReminder(id: 'x', mealType: 'lunch', hour: 13, minute: 0, enabled: true),
    ]);
    provider = RemindersProvider(service: server, tokenStorage: tokens, notifications: phone);

    await provider.load();

    expect(provider.reminders.single.mealType, 'lunch');
    expect(phone.scheduled!.single.mealType, 'lunch');
    expect(server.tokensSeen, ['tok']);
  });

  test('ensureLoaded fetches only once', () async {
    await provider.ensureLoaded();
    await provider.ensureLoaded();
    expect(server.reads, 1);
  });

  test('no token: load fails with a message', () async {
    tokens.savedToken = null;
    await provider.load();
    expect(provider.loadError, 'Please log in again.');
  });

  test('turning on asks for permission and schedules only enabled ones', () async {
    await provider.load();
    final dinner = provider.reminders.firstWhere((r) => r.mealType == 'dinner');

    final result = await provider.setEnabled(dinner.id, true);

    expect(result, ReminderSaveResult.saved);
    expect(phone.permissionRequests, 1);
    expect(phone.scheduled!.map((r) => r.mealType), ['dinner']);
  });

  test('turning off does not ask for permission', () async {
    await provider.load();
    final id = provider.reminders.first.id;
    await provider.setEnabled(id, true);
    await provider.setEnabled(id, false);

    expect(phone.permissionRequests, 1);
    expect(phone.scheduled, isEmpty);
  });

  test('a failed save is undone and reported', () async {
    await provider.load();
    server.failWrites = true;
    final id = provider.reminders.first.id;

    expect(await provider.setEnabled(id, true), ReminderSaveResult.failed);
    expect(provider.reminders.first.enabled, isFalse);

    expect(await provider.remove(id), ReminderSaveResult.failed);
    expect(provider.reminders.length, 4);

    expect(await provider.add(mealType: 'snack', hour: 22, minute: 0), ReminderSaveResult.failed);
    expect(provider.reminders.length, 4);
  });

  test('add uses the server id and keeps the list sorted by time', () async {
    await provider.load();
    await provider.add(mealType: 'breakfast', hour: 7, minute: 0);

    expect(provider.reminders.first.hour, 7);
    expect(provider.reminders.first.id, startsWith('srv-'));
    expect(provider.reminders.length, 5);
  });

  test('permission refused: still saved, but reported', () async {
    phone.permissionGranted = false;
    await provider.load();
    final result = await provider.setEnabled(provider.reminders.first.id, true);

    expect(result, ReminderSaveResult.savedButNotificationsBlocked);
    expect(server.saved.where((r) => r.enabled).length, 1);
  });

  test('reset clears the list and cancels the phone notifications', () async {
    await provider.load();
    await provider.setEnabled(provider.reminders.first.id, true);

    await provider.reset();

    expect(provider.reminders, isEmpty);
    expect(phone.cancelAllCalls, 1);
    await provider.ensureLoaded();
    expect(server.reads, 2); // loads again for the next account
  });

  group('birthday wish', () {
    test('Home sync schedules it without asking for permission', () async {
      final ok = await provider.syncBirthday(dateOfBirth: DateTime(2000, 12, 14), name: 'Jane Doe');

      expect(ok, isTrue);
      expect(phone.permissionRequests, 0);
      expect(phone.birthday!.dateOfBirth, DateTime(2000, 12, 14));
      expect(phone.birthday!.name, 'Jane Doe');
    });

    test('asks for permission when the user just entered the date', () async {
      phone.permissionGranted = false;

      final ok = await provider.syncBirthday(
        dateOfBirth: DateTime(2000, 12, 14),
        name: 'Jane',
        askPermission: true,
      );

      expect(ok, isFalse);
      expect(phone.permissionRequests, 1);
      expect(phone.birthday!.dateOfBirth, DateTime(2000, 12, 14)); // still scheduled for later
    });

    test('no date of birth cancels it and never asks', () async {
      await provider.syncBirthday(dateOfBirth: DateTime(2000, 12, 14), name: 'Jane');
      final ok = await provider.syncBirthday(dateOfBirth: null, name: 'Jane', askPermission: true);

      expect(ok, isTrue);
      expect(phone.permissionRequests, 0);
      expect(phone.birthday!.dateOfBirth, isNull);
    });

    test('rebuilding meal reminders leaves it alone; reset removes it', () async {
      await provider.syncBirthday(dateOfBirth: DateTime(2000, 12, 14), name: 'Jane');
      await provider.load();
      await provider.setEnabled(provider.reminders.first.id, true);
      expect(phone.birthday, isNotNull);

      await provider.reset();
      expect(phone.birthday, isNull);
    });
  });

  test('formatReminderTime handles midnight and noon', () {
    expect(formatReminderTime(0, 5), '12:05 AM');
    expect(formatReminderTime(12, 0), '12:00 PM');
    expect(formatReminderTime(23, 59), '11:59 PM');
  });
}
