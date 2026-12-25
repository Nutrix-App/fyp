import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models/meal_reminder.dart';
import 'notification_actions.dart';
import '../utils/birthday.dart';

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

  /// Schedules the yearly birthday wish for [dateOfBirth] (9:00 on the
  /// birthday), replacing any earlier one. Null cancels it.
  Future<void> scheduleBirthday({required DateTime? dateOfBirth, required String name});

  /// One reminder to finish the profile setup at [at], replacing any
  /// earlier one. Null cancels it (setup done).
  Future<void> scheduleSetupReminder(DateTime? at);

  /// Removes every scheduled notification, meal reminders and the birthday
  /// wish (sign-out / account deletion).
  Future<void> cancelAll();
}

/// Meal reminders use notification ids 0..19 (the backend allows at most 20
/// reminders); the birthday wish has its own id so rebuilding the meal
/// reminders never removes it.
const maxReminderNotifications = 20;
const birthdayNotificationId = 1000;
const setupReminderNotificationId = 1001;

/// Real notifications via flutter_local_notifications, on Android and iOS
/// only. On web and desktop every call does nothing.
class LocalReminderNotifications implements ReminderNotifications {
  LocalReminderNotifications({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  Future<void>? _init;

  static const _channelId = 'meal_reminders';
  static NotificationDetails _mealDetails(String body) => NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      'Meal reminders',
      channelDescription: 'Daily reminders to log your meals',
      importance: Importance.high,
      priority: Priority.high,
      icon: notificationSmallIcon,
      color: notificationColor,
      largeIcon: const DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
      category: AndroidNotificationCategory.reminder,
      styleInformation: BigTextStyleInformation(body),
    ),
    iOS: const DarwinNotificationDetails(),
  );
  static const _birthdayDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'birthday',
      'Birthday wishes',
      channelDescription: 'A wish from NutriX on your birthday',
      importance: Importance.high,
      priority: Priority.high,
      icon: notificationSmallIcon,
      color: notificationColor,
      largeIcon: DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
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
      settings: InitializationSettings(
        android: const AndroidInitializationSettings(notificationSmallIcon),
        // Permission is asked only when the user turns a reminder on.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
          notificationCategories: [workoutDarwinCategory],
        ),
      ),
      onDidReceiveNotificationResponse: handleNotificationResponse,
      onDidReceiveBackgroundNotificationResponse: handleBackgroundNotificationResponse,
    );
    // A tap on a notification (or its Start workout button) opened the app.
    try {
      final launch = await _plugin.getNotificationAppLaunchDetails();
      final response = launch?.notificationResponse;
      if ((launch?.didNotificationLaunchApp ?? false) && response != null) {
        handleNotificationResponse(response);
      }
    } catch (_) {}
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
    // Only the meal-reminder ids, so the birthday wish stays scheduled.
    for (var id = 0; id < maxReminderNotifications; id++) {
      await _plugin.cancel(id: id);
    }
    await _plugin.cancel(id: workoutSnoozeNotificationId);
    final enabled = reminders.where((r) => r.enabled).take(maxReminderNotifications).toList();
    for (var i = 0; i < enabled.length; i++) {
      final r = enabled[i];
      final mealBody = 'Log your ${r.name.toLowerCase()} in NutriX to stay on track.';
      await _plugin.zonedSchedule(
        id: i,
        title: r.isWorkout ? workoutReminderTitle : 'Time for ${r.name.toLowerCase()}',
        body: r.isWorkout ? workoutReminderBody : mealBody,
        scheduledDate: _nextInstanceOf(r.hour, r.minute),
        notificationDetails: r.isWorkout ? workoutNotificationDetails() : _mealDetails(mealBody),
        payload: r.isWorkout ? workoutPayload : null,
        // Inexact: no special "exact alarm" permission needed; Android may
        // deliver it a few minutes late to save battery.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time, // repeats daily
      );
    }
  }

  @override
  Future<void> scheduleBirthday({required DateTime? dateOfBirth, required String name}) async {
    if (!_supported) return;
    await _ensureInitialized();
    await _plugin.cancel(id: birthdayNotificationId);
    if (dateOfBirth == null) return;
    final at = nextBirthdayWishAt(dateOfBirth, DateTime.now());
    await _plugin.zonedSchedule(
      id: birthdayNotificationId,
      title: 'Happy Birthday, ${firstNameOf(name)}!',
      body: 'Wishing you a healthy and happy year ahead. From all of us at NutriX.',
      scheduledDate: tz.TZDateTime(tz.local, at.year, at.month, at.day, at.hour),
      notificationDetails: _birthdayDetails,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      // Repeats every year on the same date. A 29 February birthday is
      // scheduled once (28 Feb in other years); the app reschedules it
      // every time it opens, so it moves on to the next year by itself.
      matchDateTimeComponents: isLeapDayBirthday(dateOfBirth) ? null : DateTimeComponents.dateAndTime,
    );
  }

  static const _setupDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'setup',
      'Finish your setup',
      channelDescription: 'A reminder when your NutriX profile is not finished',
      importance: Importance.high,
      priority: Priority.high,
      icon: notificationSmallIcon,
      color: notificationColor,
      largeIcon: DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
    ),
    iOS: DarwinNotificationDetails(),
  );

  @override
  Future<void> scheduleSetupReminder(DateTime? at) async {
    if (!_supported) return;
    await _ensureInitialized();
    await _plugin.cancel(id: setupReminderNotificationId);
    if (at == null) return;
    await _plugin.zonedSchedule(
      id: setupReminderNotificationId,
      title: 'Finish setting up NutriX',
      body: "Your profile is almost done. Add the rest and we'll work out your daily calorie goal.",
      scheduledDate: tz.TZDateTime.from(at, tz.local),
      notificationDetails: _setupDetails,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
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
