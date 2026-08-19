import 'package:flutter/foundation.dart';

import '../models/meal_reminder.dart';
import '../models/user_profile.dart';

/// Holds the Profile & Settings data. Seeded with dummy values for now —
/// Phase 4 replaces the source with real API calls (GET/PUT /api/users/me
/// and friends) and calls these setters with the response instead.
class ProfileProvider extends ChangeNotifier {
  UserProfile _profile = UserProfile.dummy();

  UserProfile get profile => _profile;

  void updateStats({double? heightCm, double? weightKg, double? targetWeightKg}) {
    _profile = _profile.copyWith(
      heightCm: heightCm,
      weightKg: weightKg,
      targetWeightKg: targetWeightKg,
    );
    notifyListeners();
  }

  /// Called once from User Setup's "Complete Setup" — the demographic
  /// inputs (gender/age/activityLevel/goal) needed for BMR/calorie-goal math.
  void updateSetupInfo({
    required String gender,
    required int age,
    required String activityLevel,
    required String goal,
  }) {
    _profile = _profile.copyWith(
      gender: gender,
      age: age,
      activityLevel: activityLevel,
      goal: goal,
    );
    notifyListeners();
  }

  /// Profile -> Edit Stats' "Automatic" / "Custom" calorie-goal toggle.
  void setCalorieGoalOverride({required bool useCustom, double? customKcal}) {
    _profile = _profile.copyWith(
      useCustomCalorieGoal: useCustom,
      customCalorieGoalKcal: customKcal,
      clearCustomCalorieGoal: !useCustom,
    );
    notifyListeners();
  }

  void updateEmail(String newEmail) {
    _profile = _profile.copyWith(email: newEmail);
    notifyListeners();
  }

  void setDarkTheme(bool value) {
    _profile = _profile.copyWith(darkTheme: value);
    notifyListeners();
  }

  void setTwoFactorEnabled(bool value) {
    _profile = _profile.copyWith(twoFactorEnabled: value);
    notifyListeners();
  }

  void setBiometricsEnabled(bool value) {
    _profile = _profile.copyWith(biometricsEnabled: value);
    notifyListeners();
  }

  void setReminderEnabled(String id, bool value) {
    _profile = _profile.copyWith(
      reminders: [
        for (final reminder in _profile.reminders)
          if (reminder.id == id) reminder.copyWith(enabled: value) else reminder,
      ],
    );
    notifyListeners();
  }

  /// Adds a new reminder to the end of the list — used by Reminders'
  /// "Add Reminder" sheet. Multiple reminders can share the same meal-type
  /// name (e.g. two separate Breakfast reminders), since they're keyed by
  /// [MealReminder.id], not name.
  void addReminder(MealReminder reminder) {
    _profile = _profile.copyWith(reminders: [..._profile.reminders, reminder]);
    notifyListeners();
  }
}
