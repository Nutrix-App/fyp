import 'package:shared_preferences/shared_preferences.dart';

import '../models/analysis_result.dart';

/// Remembers, per dish, whether the user last answered "Katori ya Plate?"
/// with katori or plate. The question is asked on every meal; this only
/// decides which side is pre-selected (Part C2 of the 47-class prompt).
abstract class PortionPreferences {
  /// The container last confirmed for [dish], or null with no history.
  Future<PortionUnit?> lastContainer(String dish);

  Future<void> saveContainer(String dish, PortionUnit container);
}

/// Device-local storage via shared_preferences. Any storage error is
/// swallowed: a missing memory only means the dish's default container is
/// used.
class SharedPrefsPortionPreferences implements PortionPreferences {
  const SharedPrefsPortionPreferences();

  static String _key(String dish) => 'portion_container_v1_$dish';

  @override
  Future<PortionUnit?> lastContainer(String dish) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      switch (prefs.getString(_key(dish))) {
        case 'katori':
          return PortionUnit.katori;
        case 'plate':
          return PortionUnit.plate;
      }
    } catch (_) {
      // Storage unavailable — fall back to the default container.
    }
    return null;
  }

  @override
  Future<void> saveContainer(String dish, PortionUnit container) async {
    if (container != PortionUnit.katori && container != PortionUnit.plate) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key(dish), container.name);
    } catch (_) {
      // Not critical — next time the default container is pre-selected.
    }
  }
}
