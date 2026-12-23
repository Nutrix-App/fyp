import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/manual_food.dart';

/// The foods picked most recently in Manual Log, newest first, kept on this
/// phone (the "Recent" chips). Only foods from the list (with an id) are kept.
class RecentFoods {
  RecentFoods({this.max = 6});

  static const _key = 'recent_manual_foods_v1';

  final int max;

  Future<List<ManualFood>> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_key) ?? const [];
      return raw.map((s) => ManualFood.fromJson(jsonDecode(s) as Map<String, dynamic>)).toList();
    } catch (_) {
      return const []; // no storage (tests) or an old format: start empty
    }
  }

  /// Puts [food] first (once), keeping at most [max]. Returns the new list.
  Future<List<ManualFood>> add(ManualFood food) async {
    if (food.id == null) return load();
    final list = [food, ...(await load()).where((f) => f.id != food.id)].take(max).toList();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_key, list.map((f) => jsonEncode(f.toJson())).toList());
    } catch (_) {
      // Not saved; the chips just won't show it next time.
    }
    return list;
  }

  /// Sign-out: the next person on this phone starts with no recent foods.
  Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key);
    } catch (_) {}
  }
}
