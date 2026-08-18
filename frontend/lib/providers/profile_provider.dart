import 'package:flutter/foundation.dart';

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

  void setReminderEnabled(String name, bool value) {
    _profile = _profile.copyWith(
      reminders: [
        for (final reminder in _profile.reminders)
          if (reminder.name == name) reminder.copyWith(enabled: value) else reminder,
      ],
    );
    notifyListeners();
  }
}
