/// Profile -> Notifications, saved on the account with the meal reminders
/// (`/api/reminders`, `settings`).
///
/// Turning a switch off only PAUSES: each meal reminder keeps its own on/off
/// and time, so turning it back on brings everything back as it was.
class NotificationSettings {
  const NotificationSettings({
    this.enabled = true,
    this.mealReminders = true,
    this.birthdayWish = true,
    this.workoutReminders = true,
  });

  /// Missing keys (an older backend) read as on.
  factory NotificationSettings.fromJson(Map<String, dynamic>? json) => NotificationSettings(
    enabled: json?['notificationsEnabled'] as bool? ?? true,
    mealReminders: json?['mealReminders'] as bool? ?? true,
    birthdayWish: json?['birthdayWish'] as bool? ?? true,
    workoutReminders: json?['workoutReminders'] as bool? ?? true,
  );

  /// The master switch.
  final bool enabled;
  final bool mealReminders;
  final bool birthdayWish;
  final bool workoutReminders;

  /// Whether meal reminders may ring on the phone.
  bool get mealRemindersActive => enabled && mealReminders;

  /// Whether workout reminders may ring.
  bool get workoutRemindersActive => enabled && workoutReminders;

  /// Whether the yearly birthday wish may show.
  bool get birthdayWishActive => enabled && birthdayWish;

  NotificationSettings copyWith({bool? enabled, bool? mealReminders, bool? birthdayWish, bool? workoutReminders}) => NotificationSettings(
    enabled: enabled ?? this.enabled,
    workoutReminders: workoutReminders ?? this.workoutReminders,
    mealReminders: mealReminders ?? this.mealReminders,
    birthdayWish: birthdayWish ?? this.birthdayWish,
  );

  @override
  bool operator ==(Object other) =>
      other is NotificationSettings &&
      other.enabled == enabled &&
      other.mealReminders == mealReminders &&
      other.birthdayWish == birthdayWish &&
      other.workoutReminders == workoutReminders;

  @override
  int get hashCode => Object.hash(enabled, mealReminders, birthdayWish, workoutReminders);
}
