import 'package:flutter_test/flutter_test.dart';
import 'package:nutrix/models/log_entry.dart';
import 'package:nutrix/services/meal_service.dart';
import 'package:nutrix/utils/history_aggregation.dart';
import 'package:nutrix/utils/pkt_date.dart';

MealLogEntry _meal({
  required String dishName,
  required double calories,
  required DateTime loggedAt,
}) {
  return MealLogEntry(
    id: '$dishName-${loggedAt.toIso8601String()}',
    dishName: dishName,
    portionSize: 'medium',
    estimatedGrams: 250,
    calories: calories,
    protein: 10,
    carbs: 10,
    fats: 10,
    mealType: 'lunch',
    isManuallyAdjusted: false,
    loggedAt: loggedAt,
  );
}

void main() {
  group('buildHistoryData per-day status', () {
    test(
      'every meal on a day whose TOTAL exceeds the goal is "Limit Exceeded", '
      'even if that individual meal alone is well under the goal',
      () {
        final today = todayPktDayKey();
        // Two meals today, neither individually over the 1000 kcal goal,
        // but their sum (1200) is. Bug would have marked each meal
        // "Within target range" because 600 < 1000 on its own.
        final loggedAt = today.add(const Duration(hours: 8)); // 08:00 PKT-ish, well within "today"

        final meals = [
          _meal(dishName: 'Breakfast Dish', calories: 600, loggedAt: loggedAt),
          _meal(dishName: 'Lunch Dish', calories: 600, loggedAt: loggedAt.add(const Duration(hours: 4))),
        ];

        final data = buildHistoryData(
          meals: meals,
          calorieGoal: 1000,
          proteinGoalG: 100,
          carbsGoalG: 250,
          fatsGoalG: 70,
          days: 1,
        );

        expect(data.recentLogs, hasLength(2));
        for (final entry in data.recentLogs) {
          expect(entry.status, LogStatus.limitExceeded);
          expect(entry.statusText, 'Limit Exceeded');
        }
      },
    );

    test('meals on a day whose total stays under goal are not flagged, even if a sibling day is over', () {
      final today = todayPktDayKey();
      final yesterday = today.subtract(const Duration(days: 1));

      final meals = [
        // Yesterday: total 1200, over the 1000 goal.
        _meal(dishName: 'Over Dish', calories: 1200, loggedAt: yesterday.add(const Duration(hours: 8))),
        // Today: total 400, under goal.
        _meal(dishName: 'Under Dish', calories: 400, loggedAt: today.add(const Duration(hours: 8))),
      ];

      final data = buildHistoryData(
        meals: meals,
        calorieGoal: 1000,
        proteinGoalG: 100,
        carbsGoalG: 250,
        fatsGoalG: 70,
        days: 2,
      );

      final overEntry = data.recentLogs.firstWhere((e) => e.dishName == 'Over Dish');
      final underEntry = data.recentLogs.firstWhere((e) => e.dishName == 'Under Dish');

      expect(overEntry.status, LogStatus.limitExceeded);
      expect(underEntry.status, isNot(LogStatus.limitExceeded));
    });
  });
}
