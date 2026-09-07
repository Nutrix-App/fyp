import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/services/meal_service.dart';
import 'package:nutrix/utils/meal_aggregation.dart';

void main() {
  MealLogEntry mealFixture({
    required String mealType,
    required double calories,
    String id = 'x',
  }) {
    return MealLogEntry(
      id: id,
      dishName: 'Test Dish',
      portionSize: 'small',
      estimatedGrams: 100,
      calories: calories,
      protein: 0,
      carbs: 0,
      fats: 0,
      mealType: mealType,
      isManuallyAdjusted: false,
      loggedAt: DateTime(2026, 8, 20),
    );
  }

  test('returns exactly 4 cards, one per meal type, in breakfast/lunch/dinner/snack order', () {
    final cards = aggregateMealCards(meals: const [], calorieGoal: 2000);

    expect(cards, hasLength(4));
    expect(cards[0].name, 'Breakfast');
    expect(cards[1].name, 'Lunch');
    expect(cards[2].name, 'Dinner');
    expect(cards[3].name, 'Snack');
  });

  test('each card carries its lowercase mealType key (for the "+" quick-add)', () {
    final cards = aggregateMealCards(meals: const [], calorieGoal: 2000);

    expect(cards.map((c) => c.mealType).toList(), ['breakfast', 'lunch', 'dinner', 'snack']);
  });

  test('a meal-type with no logged meals shows as not-logged (null loggedKcal)', () {
    final cards = aggregateMealCards(meals: const [], calorieGoal: 2000);

    for (final card in cards) {
      expect(card.loggedKcal, isNull);
      expect(card.isLogged, isFalse);
    }
  });

  test('sums calories for a meal-type with one logged meal', () {
    final cards = aggregateMealCards(
      meals: [mealFixture(mealType: 'lunch', calories: 495)],
      calorieGoal: 2000,
    );

    final lunch = cards.firstWhere((c) => c.name == 'Lunch');
    expect(lunch.loggedKcal, 495);
    expect(lunch.isLogged, isTrue);

    final breakfast = cards.firstWhere((c) => c.name == 'Breakfast');
    expect(breakfast.loggedKcal, isNull);
  });

  test('sums calories across multiple meals of the same type', () {
    final cards = aggregateMealCards(
      meals: [
        mealFixture(mealType: 'snack', calories: 96, id: 'a'),
        mealFixture(mealType: 'snack', calories: 150, id: 'b'),
      ],
      calorieGoal: 2000,
    );

    final snack = cards.firstWhere((c) => c.name == 'Snack');
    expect(snack.loggedKcal, 246);
  });

  test('recommendedKcal is a fixed proportional split of calorieGoal (20/30/35/15%)', () {
    final cards = aggregateMealCards(meals: const [], calorieGoal: 2000);

    expect(cards.firstWhere((c) => c.name == 'Breakfast').recommendedKcal, 400);
    expect(cards.firstWhere((c) => c.name == 'Lunch').recommendedKcal, 600);
    expect(cards.firstWhere((c) => c.name == 'Dinner').recommendedKcal, 700);
    expect(cards.firstWhere((c) => c.name == 'Snack').recommendedKcal, 300);
  });

  test('recommendedKcal scales with a different calorieGoal', () {
    final cards = aggregateMealCards(meals: const [], calorieGoal: 1000);

    expect(cards.firstWhere((c) => c.name == 'Breakfast').recommendedKcal, 200);
    expect(cards.firstWhere((c) => c.name == 'Lunch').recommendedKcal, 300);
  });
}
