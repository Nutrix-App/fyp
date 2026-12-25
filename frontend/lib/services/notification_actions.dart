import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// What the app should open after the user tapped a reminder notification.
enum NotificationIntent {
  /// The workout reminder itself was tapped: open the Exercise tab.
  openExercise,

  /// Its "Start workout" button: open the Exercise tab and start today's
  /// workout straight away.
  startWorkout,
}

/// Set when a notification is tapped; Home picks it up (also after a cold
/// start, once the user is signed in and Home has loaded) and clears it.
final ValueNotifier<NotificationIntent?> pendingNotificationIntent = ValueNotifier(null);

/// Payload and action ids of the workout reminder.
const workoutPayload = 'workout';
const startWorkoutActionId = 'start_workout';
const snoozeActionId = 'snooze';
const workoutCategoryId = 'workout';
const workoutSnoozeNotificationId = 1002;
const snoozeMinutes = 10;

/// Android: the white NutriX mark for the status bar (a colour icon shows
/// as a plain white blob there), the brand green, and the full-colour logo
/// beside the text.
const notificationSmallIcon = 'ic_stat_nutrix';
const notificationColor = Color(0xFF12805C);

const workoutReminderTitle = 'Time for your workout';
const workoutReminderBody =
    "Today's NutriX workout is ready. A few minutes now keeps your streak going, and no equipment is needed.";

/// The workout reminder: its own channel, Start workout and Snooze buttons.
NotificationDetails workoutNotificationDetails() => const NotificationDetails(
  android: AndroidNotificationDetails(
    'workout_reminders',
    'Workout reminders',
    channelDescription: "A daily reminder to do today's workout",
    importance: Importance.high,
    priority: Priority.high,
    icon: notificationSmallIcon,
    color: notificationColor,
    largeIcon: DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
    category: AndroidNotificationCategory.reminder,
    styleInformation: BigTextStyleInformation(
      workoutReminderBody,
      contentTitle: workoutReminderTitle,
      summaryText: 'Workout',
    ),
    actions: [
      AndroidNotificationAction(startWorkoutActionId, 'Start workout', showsUserInterface: true),
      AndroidNotificationAction(snoozeActionId, 'Snooze $snoozeMinutes min'),
    ],
  ),
  iOS: DarwinNotificationDetails(categoryIdentifier: workoutCategoryId),
);

/// The iOS buttons for the workout reminder (registered once, at start-up).
final workoutDarwinCategory = DarwinNotificationCategory(
  workoutCategoryId,
  actions: [
    DarwinNotificationAction.plain(
      startWorkoutActionId,
      'Start workout',
      options: {DarwinNotificationActionOption.foreground},
    ),
    DarwinNotificationAction.plain(snoozeActionId, 'Snooze $snoozeMinutes min'),
  ],
);

/// What a tap on a notification (or one of its buttons) means for the app.
/// Null: nothing to open (a meal reminder, or Snooze).
NotificationIntent? intentFor(NotificationResponse response) {
  if (response.payload != workoutPayload) return null;
  return switch (response.actionId) {
    startWorkoutActionId => NotificationIntent.startWorkout,
    snoozeActionId => null,
    _ => NotificationIntent.openExercise,
  };
}

/// Called while the app is running (or when a tap opened it).
void handleNotificationResponse(NotificationResponse response) {
  if (response.payload == workoutPayload && response.actionId == snoozeActionId) {
    // The app is running, so the plugin is already set up (setting it up
    // again would drop these tap handlers).
    snoozeWorkoutReminder(initialize: false);
    return;
  }
  final intent = intentFor(response);
  if (intent != null) pendingNotificationIntent.value = intent;
}

/// Called on a background isolate for buttons that don't open the app
/// (Snooze), even when the app is closed.
@pragma('vm:entry-point')
void handleBackgroundNotificationResponse(NotificationResponse response) {
  if (response.payload == workoutPayload && response.actionId == snoozeActionId) {
    snoozeWorkoutReminder();
  }
}

/// Shows the workout reminder again in about [snoozeMinutes] minutes.
/// [initialize]: set the plugin up first (true on the background isolate).
Future<void> snoozeWorkoutReminder({bool initialize = true}) async {
  final notifications = FlutterLocalNotificationsPlugin();
  WidgetsFlutterBinding.ensureInitialized();
  tz_data.initializeTimeZones();
  if (initialize) {
    await notifications.initialize(
      settings: InitializationSettings(
        android: const AndroidInitializationSettings(notificationSmallIcon),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
          notificationCategories: [workoutDarwinCategory],
        ),
      ),
    );
  }
  await notifications.zonedSchedule(
    id: workoutSnoozeNotificationId,
    title: workoutReminderTitle,
    body: workoutReminderBody,
    scheduledDate: tz.TZDateTime.now(tz.UTC).add(const Duration(minutes: snoozeMinutes)),
    notificationDetails: workoutNotificationDetails(),
    androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    payload: workoutPayload,
  );
}
