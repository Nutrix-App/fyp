import 'package:flutter/material.dart';

class MealReminder {
  const MealReminder({
    required this.id,
    required this.name,
    required this.time,
    required this.icon,
    required this.enabled,
  });

  /// Unique per reminder — multiple reminders can share the same [name]
  /// (meal type), so toggling/removal must key off this, not the name.
  final String id;
  final String name;
  final String time;
  final IconData icon;
  final bool enabled;

  MealReminder copyWith({bool? enabled}) {
    return MealReminder(
      id: id,
      name: name,
      time: time,
      icon: icon,
      enabled: enabled ?? this.enabled,
    );
  }
}
