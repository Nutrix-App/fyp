import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/data/dummy_food_data.dart';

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

  group('dummy data integrity', () {
    test('every food has a known category', () {
      for (final f in dummyFoods) {
        expect(foodCategories, contains(f.category), reason: f.name);
      }
    });

    test('every category has at least one food', () {
      for (final cat in foodCategories) {
        expect(dummyFoods.any((f) => f.category == cat), isTrue, reason: cat);
      }
    });

    test('quick-add + suggestion names all resolve to a real food', () {
      final names = {
        ...recentlyLoggedNames,
        ...frequentlyUsedNames,
        for (final slot in ['breakfast', 'lunch', 'dinner', 'snack'])
          ...suggestionsForSlot(slot).map((f) => f.name),
      };
      for (final n in names) {
        expect(() => foodByName(n), returnsNormally, reason: n);
      }
    });

    test('suggestionsForSlot returns 2-3 items per slot', () {
      for (final slot in ['breakfast', 'lunch', 'dinner', 'snack']) {
        expect(suggestionsForSlot(slot).length, inInclusiveRange(2, 3), reason: slot);
      }
    });
  });

  group('per-portion math + mealTotalsFor', () {
    final biryani = foodByName('Chicken Biryani'); // 165/100g, 300g plate
    final gulab = foodByName('Gulab Jamun'); // 320/100g, 40g piece

    test('caloriesPerPortion = per100g * grams / 100', () {
      expect(biryani.caloriesPerPortion, (165 * 300 / 100).round()); // 495
      expect(gulab.caloriesPerPortion, (320 * 40 / 100).round()); // 128
    });

    test('a CartLine scales by quantity', () {
      final line = CartLine(biryani, 2);
      expect(line.calories, 495 * 2);
    });

    test('mealTotalsFor sums every line', () {
      final totals = mealTotalsFor([CartLine(biryani, 2), CartLine(gulab, 3)]);
      expect(totals.calories, 495 * 2 + 128 * 3);
      expect(
        totals.proteinG,
        (biryani.proteinPerPortion * 2 + gulab.proteinPerPortion * 3).round(),
      );
    });

    test('empty cart totals to zero', () {
      final totals = mealTotalsFor(const []);
      expect(totals.calories, 0);
      expect(totals.carbsG, 0);
    });
  });
}
