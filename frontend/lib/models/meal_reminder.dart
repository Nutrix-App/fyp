import 'package:flutter/material.dart';

import '../widgets/meal_type_chip.dart' show kMealTypeLabels;

const _mealTypeIcons = <String, IconData>{
  'breakfast': Icons.wb_sunny_rounded,
  'lunch': Icons.lunch_dining_rounded,
  'dinner': Icons.dinner_dining_rounded,
  'snack': Icons.icecream_rounded,
  'workout': Icons.fitness_center_rounded,
};

/// Every kind of reminder: the meal types plus the exercise reminder.
const kReminderTypeLabels = <String, String>{...kMealTypeLabels, 'workout': 'Workout'};

/// One meal or workout reminder, as saved on the backend (`/api/reminders`).
/// [mealType] is the lowercase key (breakfast/lunch/dinner/snack).
class MealReminder {
  const MealReminder({
    required this.id,
    required this.mealType,
    required this.hour,
    required this.minute,
    required this.enabled,
  });

  factory MealReminder.fromJson(Map<String, dynamic> json) => MealReminder(
    id: json['id'] as String,
    mealType: json['mealType'] as String,
    hour: (json['hour'] as num).toInt(),
    minute: (json['minute'] as num).toInt(),
    enabled: json['enabled'] as bool? ?? false,
  );

  /// Multiple reminders can share a meal type, so toggling/removal keys off this.
  final String id;
  final String mealType;
  final int hour;
  final int minute;
  final bool enabled;

  bool get isWorkout => mealType == 'workout';

  String get name => kReminderTypeLabels[mealType] ?? mealType;
  IconData get icon => _mealTypeIcons[mealType] ?? Icons.notifications_rounded;

  /// e.g. "08:30 AM".
  String get timeLabel => formatReminderTime(hour, minute);

  MealReminder copyWith({String? id, bool? enabled, int? hour, int? minute}) => MealReminder(
    id: id ?? this.id,
    mealType: mealType,
    hour: hour ?? this.hour,
    minute: minute ?? this.minute,
    enabled: enabled ?? this.enabled,
  );
}

String formatReminderTime(int hour, int minute) {
  final hour12 = (hour % 12 == 0 ? 12 : hour % 12).toString().padLeft(2, '0');
  final period = hour < 12 ? 'AM' : 'PM';
  return '$hour12:${minute.toString().padLeft(2, '0')} $period';
}

/// Same 5 reminders (all OFF) the backend gives a new account. Used when
/// [RemindersProvider] runs without a service (offline widget tests).
const defaultMealReminders = <MealReminder>[
  MealReminder(id: 'default-breakfast', mealType: 'breakfast', hour: 8, minute: 30, enabled: false),
  MealReminder(id: 'default-lunch', mealType: 'lunch', hour: 13, minute: 0, enabled: false),
  MealReminder(id: 'default-snack', mealType: 'snack', hour: 16, minute: 0, enabled: false),
  MealReminder(id: 'default-workout', mealType: 'workout', hour: 18, minute: 0, enabled: false),
  MealReminder(id: 'default-dinner', mealType: 'dinner', hour: 19, minute: 30, enabled: false),
];
