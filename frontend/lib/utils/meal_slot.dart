/// The meal type a manual log defaults to when none is given, from the
/// time of day: 04:00-10:59 breakfast, 11:00-15:59 lunch, 16:00-21:59
/// dinner, otherwise snack. (Moved unchanged from the old
/// dummy_food_data.dart.)
String suggestedMealSlot(DateTime now) {
  final h = now.hour;
  if (h >= 4 && h < 11) return 'breakfast';
  if (h >= 11 && h < 16) return 'lunch';
  if (h >= 16 && h < 22) return 'dinner';
  return 'snack';
}
