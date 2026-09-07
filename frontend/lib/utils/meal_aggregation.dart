import 'package:flutter/material.dart';

import '../models/meal_entry.dart';
import '../services/meal_service.dart';

/// GET /api/meals returns a flat list of individual dish-level logs, but
/// the Home Dashboard's "Today's Meals" section shows one card per meal
/// TYPE (Breakfast/Lunch/Dinner/Snack) — this buckets the former into the
/// latter.
///
/// [recommendedKcal] per meal-type isn't a real backend concept (there's
/// no per-meal-type calorie-budget endpoint) — it's a fixed proportional
/// split of the day's overall [calorieGoal], using the same 20/30/35/15%
/// breakdown the original dummy data used (400/600/700/300 of a 2000
/// dummy goal).
const _mealTypeOrder = ['breakfast', 'lunch', 'dinner', 'snack'];

const _mealTypeLabels = {
  'breakfast': 'Breakfast',
  'lunch': 'Lunch',
  'dinner': 'Dinner',
  'snack': 'Snack',
};

const _mealTypeIcons = {
  'breakfast': Icons.free_breakfast_rounded,
  'lunch': Icons.lunch_dining_rounded,
  'dinner': Icons.dinner_dining_rounded,
  'snack': Icons.icecream_rounded,
};

const _mealTypeRecommendedFraction = {
  'breakfast': 0.20,
  'lunch': 0.30,
  'dinner': 0.35,
  'snack': 0.15,
};

List<MealEntry> aggregateMealCards({
  required List<MealLogEntry> meals,
  required int calorieGoal,
}) {
  return [
    for (final type in _mealTypeOrder)
      _cardFor(type: type, meals: meals, calorieGoal: calorieGoal),
  ];
}

MealEntry _cardFor({
  required String type,
  required List<MealLogEntry> meals,
  required int calorieGoal,
}) {
  final loggedForType = meals.where((meal) => meal.mealType == type);
  final hasLogged = loggedForType.isNotEmpty;
  final loggedKcal = hasLogged
      ? loggedForType.fold<double>(0, (sum, meal) => sum + meal.calories).round()
      : null;

  return MealEntry(
    name: _mealTypeLabels[type]!,
    mealType: type,
    icon: _mealTypeIcons[type]!,
    recommendedKcal: (calorieGoal * _mealTypeRecommendedFraction[type]!).round(),
    loggedKcal: loggedKcal,
  );
}
