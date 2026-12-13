import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models/meal_reminder.dart';

/// Shows the daily meal reminders as phone notifications. An interface so
/// widget tests use a fake instead of the real plugin (which needs a
/// platform channel that `flutter test` doesn't have).
abstract class ReminderNotifications {
  /// Asks the phone for permission to show notifications. Returns false if
  /// the user said no (or the phone has them blocked for NutriX).
  Future<bool> requestPermission();

  /// Replaces every scheduled reminder with one daily notification per
  /// enabled reminder in [reminders].
  Future<void> scheduleAll(List<MealReminder> reminders);

  /// Removes every scheduled reminder (sign-out / account deletion).
  Future<void> cancelAll();
}

/// Real notifications via flutter_local_notifications, on Android and iOS
/// only. On web and desktop every call does nothing.
class LocalReminderNotifications implements ReminderNotifications {
  LocalReminderNotifications({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  Future<void>? _init;

  static const _channelId = 'meal_reminders';
  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      'Meal reminders',
      channelDescription: 'Daily reminders to log your meals',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(),
  );

  bool get _supported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> _ensureInitialized() => _init ??= _initialize();

  Future<void> _initialize() async {
    tz_data.initializeTimeZones();
    try {
      final local = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(local.identifier));
    } catch (_) {
      // Unknown zone name: the app is built for Pakistan, so use PKT.
      tz.setLocalLocation(tz.getLocation('Asia/Karachi'));
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        // Permission is asked only when the user turns a reminder on.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
  }

  @override
  Future<bool> requestPermission() async {
    if (!_supported) return true;
    await _ensureInitialized();
    if (defaultTargetPlatform == TargetPlatform.android) {
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      return await android?.requestNotificationsPermission() ?? true;
    }
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    return await ios?.requestPermissions(alert: true, badge: true, sound: true) ?? true;
  }

  @override
  Future<void> scheduleAll(List<MealReminder> reminders) async {
    if (!_supported) return;
    await _ensureInitialized();
    await _plugin.cancelAll();
    final enabled = reminders.where((r) => r.enabled).toList();
    for (var i = 0; i < enabled.length; i++) {
      final r = enabled[i];
      await _plugin.zonedSchedule(
        id: i,
        title: 'Time for ${r.name.toLowerCase()}',
        body: 'Log your ${r.name.toLowerCase()} in NutriX to stay on track.',
        scheduledDate: _nextInstanceOf(r.hour, r.minute),
        notificationDetails: _details,
        // Inexact: no special "exact alarm" permission needed; Android may
        // deliver it a few minutes late to save battery.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time, // repeats daily
      );
    }
  }

  @override
  Future<void> cancelAll() async {
    if (!_supported) return;
    await _ensureInitialized();
    await _plugin.cancelAll();
  }

  tz.TZDateTime _nextInstanceOf(int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var next = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (!next.isAfter(now)) next = next.add(const Duration(days: 1));
    return next;
  }
}
