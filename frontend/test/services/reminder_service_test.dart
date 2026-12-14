import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:nutrix/services/auth_service.dart' show AuthException;
import 'package:nutrix/models/notification_settings.dart';
import 'package:nutrix/services/reminder_service.dart';

void main() {
  const listJson = {
    'reminders': [
      {'id': 'a1', 'mealType': 'breakfast', 'hour': 8, 'minute': 30, 'enabled': false},
      {'id': 'b2', 'mealType': 'snack', 'hour': 16, 'minute': 5, 'enabled': true},
    ],
  };

  late List<http.Request> sent;
  ReminderService serviceReturning(int status, Object body) {
    sent = [];
    return ReminderService(
      baseUrl: 'http://localhost:5000',
      client: MockClient((request) async {
        sent.add(request);
        return http.Response(jsonEncode(body), status);
      }),
    );
  }

  test('GET /api/reminders with the Bearer token, parsed', () async {
    final service = serviceReturning(200, listJson);
    final list = await service.getReminders(token: 't');

    expect(sent.single.method, 'GET');
    expect(sent.single.url.toString(), 'http://localhost:5000/api/reminders');
    expect(sent.single.headers['Authorization'], 'Bearer t');
    expect(list.map((r) => r.id), ['a1', 'b2']);
    expect(list.last.name, 'Snack');
    expect(list.last.timeLabel, '04:05 PM');
    expect(list.last.enabled, isTrue);
  });

  test('add posts the meal type and time and returns the new id', () async {
    final service = serviceReturning(201, {...listJson, 'createdId': 'b2'});
    final result = await service.addReminder(token: 't', mealType: 'snack', hour: 16, minute: 5);

    expect(sent.single.method, 'POST');
    expect(jsonDecode(sent.single.body), {'mealType': 'snack', 'hour': 16, 'minute': 5, 'enabled': true});
    expect(result.createdId, 'b2');
    expect(result.reminders.length, 2);
  });

  test('toggle is a PATCH and delete is a DELETE on the reminder', () async {
    final service = serviceReturning(200, listJson);
    await service.setEnabled(token: 't', id: 'a1', enabled: true);
    await service.deleteReminder(token: 't', id: 'b2');

    expect(sent[0].method, 'PATCH');
    expect(sent[0].url.path, '/api/reminders/a1');
    expect(jsonDecode(sent[0].body), {'enabled': true});
    expect(sent[1].method, 'DELETE');
    expect(sent[1].url.path, '/api/reminders/b2');
  });

  test('server errors become AuthException with the message and status', () async {
    final service = serviceReturning(400, {'message': 'You can have at most 20 reminders.'});
    expect(
      () => service.addReminder(token: 't', mealType: 'lunch', hour: 1, minute: 0),
      throwsA(isA<AuthException>()
          .having((e) => e.message, 'message', 'You can have at most 20 reminders.')
          .having((e) => e.statusCode, 'statusCode', 400)),
    );
  });

  test('no connection gives a readable message', () async {
    final service = ReminderService(
      client: MockClient((_) async => throw http.ClientException('down')),
    );
    expect(
      () => service.getReminders(token: 't'),
      throwsA(isA<AuthException>().having((e) => e.message, 'message', contains('Could not connect'))),
    );
  });

  group('notification settings', () {
    test('getAll returns the reminders and the switches; missing switches read as on', () async {
      final withSettings = await serviceReturning(200, {
        ...listJson,
        'settings': {'notificationsEnabled': false, 'mealReminders': true, 'birthdayWish': false},
      }).getAll(token: 't');
      expect(withSettings.reminders, hasLength(2));
      expect(withSettings.settings, const NotificationSettings(enabled: false, birthdayWish: false));

      final old = await serviceReturning(200, listJson).getAll(token: 't');
      expect(old.settings, const NotificationSettings());
    });

    test('updateSettings PUTs only the switches given', () async {
      final service = serviceReturning(200, {
        ...listJson,
        'settings': {'notificationsEnabled': true, 'mealReminders': false, 'birthdayWish': true},
      });

      final saved = await service.updateSettings(token: 't', mealReminders: false);

      expect(sent.single.method, 'PUT');
      expect(sent.single.url.toString(), 'http://localhost:5000/api/reminders/settings');
      expect(sent.single.headers['Authorization'], 'Bearer t');
      expect(jsonDecode(sent.single.body), {'mealReminders': false});
      expect(saved.mealReminders, isFalse);
      expect(saved.mealRemindersActive, isFalse);
    });

    test('updateSettings surfaces a server error', () async {
      final service = serviceReturning(500, {'message': 'Server error'});
      expect(
        () => service.updateSettings(token: 't', enabled: false),
        throwsA(isA<AuthException>().having((e) => e.statusCode, 'statusCode', 500)),
      );
    });
  });
}
