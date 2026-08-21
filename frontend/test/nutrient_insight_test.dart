import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/models/daily_calorie_entry.dart';
import 'package:nutrix/utils/nutrient_insight.dart';

DailyCalorieEntry _day({int proteinG = 0, int carbsG = 0, int fatsG = 0}) {
  return DailyCalorieEntry(
    dayLabel: 'M',
    calories: 2000,
    exceededGoal: false,
    proteinG: proteinG,
    carbsG: carbsG,
    fatsG: fatsG,
  );
}

void main() {
  group('calculateWeeklyNutrientAverages', () {
    test('averages each macro across all days', () {
      final days = [
        _day(proteinG: 60, carbsG: 240, fatsG: 65),
        _day(proteinG: 70, carbsG: 250, fatsG: 68),
      ];

      final averages = calculateWeeklyNutrientAverages(
        days: days,
        proteinGoalG: 120,
        carbsGoalG: 250,
        fatsGoalG: 70,
      );

      final protein = averages.firstWhere((a) => a.label == 'Protein');
      expect(protein.averageG, 65.0);
      expect(protein.goalG, 120);

      final carbs = averages.firstWhere((a) => a.label == 'Carbs');
      expect(carbs.averageG, 245.0);

      final fats = averages.firstWhere((a) => a.label == 'Fats');
      expect(fats.averageG, 66.5);
    });

    test('empty days averages to 0g for every nutrient', () {
      final averages = calculateWeeklyNutrientAverages(
        days: const [],
        proteinGoalG: 120,
        carbsGoalG: 250,
        fatsGoalG: 70,
      );

      for (final a in averages) {
        expect(a.averageG, 0);
      }
    });
  });

  group('NutrientAverage.isLow', () {
    test('flags averages under 80% of goal', () {
      const justUnder = NutrientAverage(label: 'Protein', averageG: 95, goalG: 120); // 79.2%
      const justOver = NutrientAverage(label: 'Protein', averageG: 97, goalG: 120); // 80.8%
      expect(justUnder.isLow, isTrue);
      expect(justOver.isLow, isFalse);
    });

    test('a goal of 0g never counts as low (avoids divide-by-zero)', () {
      const average = NutrientAverage(label: 'Fats', averageG: 0, goalG: 0);
      expect(average.ratioOfGoal, 1.0);
      expect(average.isLow, isFalse);
    });
  });

  group('nutrientInsightMessage', () {
    test('returns null when nothing is low', () {
      const averages = [
        NutrientAverage(label: 'Protein', averageG: 115, goalG: 120),
        NutrientAverage(label: 'Carbs', averageG: 245, goalG: 250),
        NutrientAverage(label: 'Fats', averageG: 68, goalG: 70),
      ];
      expect(nutrientInsightMessage(averages, loggedDaysCount: 7), isNull);
    });

    test('single low nutrient produces the documented message shape', () {
      const averages = [
        NutrientAverage(label: 'Protein', averageG: 65, goalG: 120),
        NutrientAverage(label: 'Carbs', averageG: 245, goalG: 250),
        NutrientAverage(label: 'Fats', averageG: 68, goalG: 70),
      ];
      expect(
        nutrientInsightMessage(averages, loggedDaysCount: 7),
        'Protein intake was a bit low this week — 65g average vs 120g target.',
      );
    });

    test('multiple low nutrients are both named in the message', () {
      const averages = [
        NutrientAverage(label: 'Protein', averageG: 65, goalG: 120),
        NutrientAverage(label: 'Carbs', averageG: 245, goalG: 250),
        NutrientAverage(label: 'Fats', averageG: 30, goalG: 70),
      ];
      final message = nutrientInsightMessage(averages, loggedDaysCount: 7)!;
      expect(message, contains('Protein'));
      expect(message, contains('Fats'));
      expect(message, isNot(contains('Carbs')));
    });

    test('withheld when fewer than minLoggedDaysForInsight days have any logged meals', () {
      const averages = [
        NutrientAverage(label: 'Protein', averageG: 65, goalG: 120),
        NutrientAverage(label: 'Carbs', averageG: 245, goalG: 250),
        NutrientAverage(label: 'Fats', averageG: 30, goalG: 70),
      ];
      expect(nutrientInsightMessage(averages, loggedDaysCount: 2), isNull);
      expect(nutrientInsightMessage(averages, loggedDaysCount: 3), isNotNull);
    });
  });
}
