import 'package:nutrix/models/analysis_result.dart';
import 'package:nutrix/services/portion_preferences.dart';

/// In-memory [PortionPreferences] for widget tests (no shared_preferences
/// platform channel). [saved] records every saveContainer() call.
class FakePortionPreferences implements PortionPreferences {
  FakePortionPreferences([Map<String, PortionUnit>? initial]) : stored = {...?initial};

  final Map<String, PortionUnit> stored;
  final List<MapEntry<String, PortionUnit>> saved = [];

  @override
  Future<PortionUnit?> lastContainer(String dish) async => stored[dish];

  @override
  Future<void> saveContainer(String dish, PortionUnit container) async {
    stored[dish] = container;
    saved.add(MapEntry(dish, container));
  }
}
