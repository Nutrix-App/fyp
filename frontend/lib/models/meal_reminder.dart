import 'package:flutter/material.dart';

class MealReminder {
  const MealReminder({
    required this.name,
    required this.time,
    required this.icon,
    required this.enabled,
  });

  final String name;
  final String time;
  final IconData icon;
  final bool enabled;

  MealReminder copyWith({bool? enabled}) {
    return MealReminder(
      name: name,
      time: time,
      icon: icon,
      enabled: enabled ?? this.enabled,
    );
  }
}
