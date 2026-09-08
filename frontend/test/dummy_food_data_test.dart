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

  group('plate-size tiers + grams math', () {
    final biryani = foodByName('Chicken Biryani'); // 165/100g, medium 300g plate

    test('Small/Medium/Large derive from the medium weight', () {
      expect(biryani.mediumG, 300);
      expect(biryani.smallG, (300 * 0.6).round()); // 180
      expect(biryani.largeG, (300 * 1.6).round()); // 480
      expect(biryani.gramsForSize('small'), biryani.smallG);
      expect(biryani.gramsForSize('large'), biryani.largeG);
      expect(biryani.gramsForSize('anything else'), biryani.mediumG);
    });

    test('caloriesForGrams / caloriesPerPortion', () {
      expect(biryani.caloriesForGrams(300), (165 * 300 / 100).round()); // 495
      expect(biryani.caloriesPerPortion, biryani.caloriesForGrams(biryani.mediumG));
    });

    test('a CartLine defaults to Medium and scales with its grams', () {
      final line = CartLine(biryani);
      expect(line.size, 'medium');
      expect(line.grams, 300);
      expect(line.calories, 495);

      line.grams = 600;
      expect(line.calories, biryani.caloriesForGrams(600)); // 990
    });

    test('mealTotalsFor sums every line by grams', () {
      final a = CartLine(biryani, 'small'); // 180g
      final b = CartLine(biryani, 'large'); // 480g
      final totals = mealTotalsFor([a, b]);
      expect(totals.calories, a.calories + b.calories);
      expect(totals.proteinG, (a.proteinG + b.proteinG).round());
    });

    test('empty cart totals to zero', () {
      final totals = mealTotalsFor(const []);
      expect(totals.calories, 0);
      expect(totals.carbsG, 0);
    });
  });

  group('portionFitForGrams', () {
    final f = foodByName('Chicken Biryani'); // small 180 / medium 300 / large 480, largeMax 660

    test('each tier weight classifies as its own size', () {
      expect(portionFitForGrams(f, f.smallG), PortionFit.small);
      expect(portionFitForGrams(f, f.mediumG), PortionFit.medium);
      expect(portionFitForGrams(f, f.largeG), PortionFit.large);
    });

    test('a between-tier value snaps to the nearer tier', () {
      // sMid = (180+300)/2 = 240 ; mMid = (300+480)/2 = 390
      expect(portionFitForGrams(f, 200), PortionFit.small); // < 240
      expect(portionFitForGrams(f, 260), PortionFit.medium); // 240..390
      expect(portionFitForGrams(f, 400), PortionFit.large); // >= 390
    });

    test('past largeMaxG it is exceedsLarge', () {
      expect(f.largeMaxG, (300 * 2.2).round()); // 660
      expect(portionFitForGrams(f, 700), PortionFit.exceedsLarge);
      expect(portionFitForGrams(f, f.largeMaxG), isNot(PortionFit.exceedsLarge));
    });
  });
}
