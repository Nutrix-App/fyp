import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrix/services/notification_actions.dart';

NotificationResponse _tap({String? payload, String? action}) => NotificationResponse(
  notificationResponseType: action == null
      ? NotificationResponseType.selectedNotification
      : NotificationResponseType.selectedNotificationAction,
  payload: payload,
  actionId: action,
);

void main() {
  tearDown(() => pendingNotificationIntent.value = null);

  test('the workout reminder has Start workout and Snooze buttons, the NutriX icon and colour', () {
    final android = workoutNotificationDetails().android!;
    expect(android.actions!.map((a) => a.id), [startWorkoutActionId, snoozeActionId]);
    expect(android.actions!.map((a) => a.title), ['Start workout', 'Snooze 10 min']);
    expect(android.actions!.first.showsUserInterface, isTrue, reason: 'Start workout opens the app');
    expect(android.actions!.last.showsUserInterface, isFalse, reason: 'Snooze stays in the background');
    expect(android.icon, notificationSmallIcon);
    expect(android.color, notificationColor);
    expect(android.channelId, 'workout_reminders');
    expect(workoutNotificationDetails().iOS!.categoryIdentifier, workoutCategoryId);
  });

  test('what a tap means', () {
    expect(intentFor(_tap(payload: workoutPayload)), NotificationIntent.openExercise);
    expect(intentFor(_tap(payload: workoutPayload, action: startWorkoutActionId)), NotificationIntent.startWorkout);
    expect(intentFor(_tap(payload: workoutPayload, action: snoozeActionId)), isNull);
    expect(intentFor(_tap()), isNull, reason: 'a meal reminder just opens the app');
  });

  test('a tap on Start workout is passed on to Home', () {
    handleNotificationResponse(_tap(payload: workoutPayload, action: startWorkoutActionId));
    expect(pendingNotificationIntent.value, NotificationIntent.startWorkout);
  });
}
