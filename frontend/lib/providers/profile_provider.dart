import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/user_profile.dart';
import '../services/user_service.dart';
import '../utils/units.dart';

// v2 (2026-12-26): the app now follows the phone's theme until the user
// picks one, so an older saved choice (the old key) is not used.
const String _kDarkThemePrefsKey = 'nutrix_dark_theme_v2';
const String _kOldDarkThemePrefsKey = 'nutrix_dark_theme';

/// Holds the Profile & Settings data. Seeded with dummy values for now —
/// Phase 4 replaces the source with real API calls (GET/PUT /api/users/me
/// and friends) and calls these setters with the response instead.
class ProfileProvider extends ChangeNotifier {
  UserProfile _profile = UserProfile.dummy();

  UserProfile get profile => _profile;

  /// Profile photo, saved on the account (`/api/users/me/photo`). Home
  /// fetches it once per session ([photoFetched]); the Profile screen sets
  /// or clears it after the backend has saved the change.
  Uint8List? _photoBytes;
  Uint8List? get photoBytes => _photoBytes;
  bool _photoFetched = false;
  bool get photoFetched => _photoFetched;

  void setProfilePhoto(Uint8List bytes) {
    _photoBytes = bytes;
    _photoFetched = true;
    notifyListeners();
  }

  /// The account has no photo (removed, or none saved).
  void clearProfilePhoto() {
    _photoBytes = null;
    _photoFetched = true;
    notifyListeners();
  }

  /// Sign-out: drop this user's photo so the next login fetches its own.
  void forgetProfilePhoto() {
    _photoBytes = null;
    _photoFetched = false;
    notifyListeners();
  }

  /// Loads the persisted dark-theme preference (added 2026-08-22) —
  /// call once at app startup (see main.dart) before first frame if
  /// possible, or immediately after construction. Safe to call multiple
  /// times; only touches the `darkTheme` field.
  Future<void> loadPersistedTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      unawaited(prefs.remove(_kOldDarkThemePrefsKey));
      final stored = prefs.getBool(_kDarkThemePrefsKey);
      if (stored != null && stored != _profile.darkTheme) {
        _profile = _profile.copyWith(darkTheme: stored);
        notifyListeners();
      }
    } catch (_) {
      // shared_preferences unavailable (e.g. some test environments) —
      // fall back silently to the in-memory default (the phone's theme).
    }
  }

  /// GET /api/users/me and PUT /api/users/setup responses both use this
  /// shape — call it whenever fresh backend data comes in. Null fields on
  /// [data] (e.g. a profile that hasn't been through Setup yet) leave the
  /// existing value untouched, same as every other setter here.
  void applyBackendProfile(UserProfileData data) {
    _profile = _profile.copyWith(
      name: data.name,
      email: data.email,
      heightCm: data.heightCm,
      weightKg: data.weightKg,
      age: data.age,
      // Always the account's own value (null too), so a previous user's
      // birthday on this phone never carries over.
      dateOfBirth: data.dateOfBirth,
      clearDateOfBirth: data.dateOfBirth == null,
      gender: data.gender,
      activityLevel: data.activityLevel,
      goal: data.goal,
      targetWeightKg: data.targetWeightKg,
      heightUnit: data.heightUnit,
      weightUnit: data.weightUnit,
      // The account's own calorie goal setting (AUTO when null).
      useCustomCalorieGoal: data.customCalorieGoal != null,
      customCalorieGoalKcal: data.customCalorieGoal?.toDouble(),
      clearCustomCalorieGoal: data.customCalorieGoal == null,
    );
    notifyListeners();
  }

  /// Setup / Edit Stats / Profile -> Units.
  void setUnits({HeightUnit? heightUnit, WeightUnit? weightUnit}) {
    _profile = _profile.copyWith(heightUnit: heightUnit, weightUnit: weightUnit);
    notifyListeners();
  }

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
    DateTime? dateOfBirth,
    required String activityLevel,
    required String goal,
  }) {
    _profile = _profile.copyWith(
      gender: gender,
      age: age,
      dateOfBirth: dateOfBirth,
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
    // Fire-and-forget persistence — the switch itself isn't gated on I/O.
    SharedPreferences.getInstance()
        .then((prefs) => prefs.setBool(_kDarkThemePrefsKey, value))
        .catchError((_) => false);
  }

  /// Wipes back to placeholder data — called on account deletion so a
  /// stale (deleted) account's data can't linger in memory if the same
  /// app instance goes on to sign up/log in as someone else.
  void reset() {
    // The theme belongs to the phone, not the account: it stays.
    _profile = UserProfile.dummy().copyWith(darkTheme: _profile.darkTheme);
    _photoBytes = null;
    _photoFetched = false;
    notifyListeners();
  }
}
