import 'package:flutter/material.dart';

class MealEntry {
  const MealEntry({
    required this.name,
    required this.icon,
    required this.recommendedKcal,
    this.loggedKcal,
  });

  final String name;
  final IconData icon;
  final int recommendedKcal;
  final int? loggedKcal;

  bool get isLogged => loggedKcal != null;
}
