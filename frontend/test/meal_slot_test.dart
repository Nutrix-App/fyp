import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/utils/meal_slot.dart';

void main() {
  group('suggestedMealSlot', () {
    DateTime at(int hour) => DateTime(2026, 1, 1, hour, 30);

    test('morning hours -> breakfast', () {
      for (final h in [4, 7, 10]) {
        expect(suggestedMealSlot(at(h)), 'breakfast', reason: 'hour $h');
      }
    });

    test('midday hours -> lunch', () {
      for (final h in [11, 13, 15]) {
        expect(suggestedMealSlot(at(h)), 'lunch', reason: 'hour $h');
      }
    });

    test('evening hours -> dinner', () {
      for (final h in [16, 19, 21]) {
        expect(suggestedMealSlot(at(h)), 'dinner', reason: 'hour $h');
      }
    });

    test('late-night / pre-dawn hours -> snack', () {
      for (final h in [22, 23, 0, 2, 3]) {
        expect(suggestedMealSlot(at(h)), 'snack', reason: 'hour $h');
      }
    });

    test('boundaries land on the later slot', () {
      expect(suggestedMealSlot(DateTime(2026, 1, 1, 4, 0)), 'breakfast');
      expect(suggestedMealSlot(DateTime(2026, 1, 1, 11, 0)), 'lunch');
      expect(suggestedMealSlot(DateTime(2026, 1, 1, 16, 0)), 'dinner');
      expect(suggestedMealSlot(DateTime(2026, 1, 1, 22, 0)), 'snack');
    });
  });
}
