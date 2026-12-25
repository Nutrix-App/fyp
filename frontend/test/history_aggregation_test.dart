import 'package:flutter_test/flutter_test.dart';
import 'package:nutrix/models/log_entry.dart';
import 'package:nutrix/services/meal_service.dart';
import 'package:nutrix/utils/history_aggregation.dart';
import 'package:nutrix/utils/pkt_date.dart';

MealLogEntry _meal({
  required String dishName,
  required double calories,
  required DateTime loggedAt,
  String mealType = 'lunch',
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
    mealType: mealType,
    isManuallyAdjusted: false,
    loggedAt: loggedAt,
  );
}

void main() {
  group('buildHistoryData per-meal "Limit Exceeded" (chronological running total)', () {
    test('the meal that crosses the goal, and every meal logged after it that day, are red', () {
      final today = todayPktDayKey();
      final t0 = today.add(const Duration(hours: 7));
      // Goal 1000. Running totals: 300, 600, 1100 (crosses), 1300.
      final meals = [
        _meal(dishName: 'Meal 1', calories: 300, loggedAt: t0),
        _meal(dishName: 'Meal 2', calories: 300, loggedAt: t0.add(const Duration(hours: 3))),
        _meal(dishName: 'Meal 3', calories: 500, loggedAt: t0.add(const Duration(hours: 6))),
        _meal(dishName: 'Meal 4', calories: 200, loggedAt: t0.add(const Duration(hours: 9))),
      ];

      final data = buildHistoryData(
        meals: meals,
        calorieGoal: 1000,
        proteinGoalG: 100,
        carbsGoalG: 250,
        fatsGoalG: 70,
        days: 1,
      );

      LogStatus statusOf(String dish) =>
          data.recentLogs.firstWhere((e) => e.dishName == dish).status;

      expect(statusOf('Meal 1'), isNot(LogStatus.limitExceeded)); // before crossing -> normal
      expect(statusOf('Meal 2'), isNot(LogStatus.limitExceeded));
      expect(statusOf('Meal 3'), LogStatus.limitExceeded); // this one crossed the goal
      expect(statusOf('Meal 4'), LogStatus.limitExceeded); // logged while already over
      expect(
        data.recentLogs.firstWhere((e) => e.dishName == 'Meal 3').statusText,
        'Limit Exceeded',
      );
    });

    test('a single meal that alone exceeds the goal is red', () {
      final today = todayPktDayKey();
      final meals = [
        _meal(dishName: 'Huge Plate', calories: 1400, loggedAt: today.add(const Duration(hours: 8))),
      ];

      final data = buildHistoryData(
        meals: meals,
        calorieGoal: 1000,
        proteinGoalG: 100,
        carbsGoalG: 250,
        fatsGoalG: 70,
        days: 1,
      );

      expect(data.recentLogs.single.status, LogStatus.limitExceeded);
    });

    test('a day that never crosses the goal has no red meals', () {
      final today = todayPktDayKey();
      final t0 = today.add(const Duration(hours: 8));
      final meals = [
        _meal(dishName: 'A', calories: 300, loggedAt: t0),
        _meal(dishName: 'B', calories: 300, loggedAt: t0.add(const Duration(hours: 3))),
      ];

      final data = buildHistoryData(
        meals: meals,
        calorieGoal: 1000,
        proteinGoalG: 100,
        carbsGoalG: 250,
        fatsGoalG: 70,
        days: 1,
      );

      for (final entry in data.recentLogs) {
        expect(entry.status, isNot(LogStatus.limitExceeded));
      }
    });

    test('out-of-order loggedAt is still processed chronologically', () {
      final today = todayPktDayKey();
      final t0 = today.add(const Duration(hours: 6));
      // Passed newest-first; the earlier one (500) should be counted first,
      // so the 700 is the crossing meal, not the 500.
      final meals = [
        _meal(dishName: 'Later 700', calories: 700, loggedAt: t0.add(const Duration(hours: 5))),
        _meal(dishName: 'Earlier 500', calories: 500, loggedAt: t0),
      ];

      final data = buildHistoryData(
        meals: meals,
        calorieGoal: 1000,
        proteinGoalG: 100,
        carbsGoalG: 250,
        fatsGoalG: 70,
        days: 1,
      );

      LogStatus statusOf(String dish) =>
          data.recentLogs.firstWhere((e) => e.dishName == dish).status;

      expect(statusOf('Earlier 500'), isNot(LogStatus.limitExceeded)); // running 500
      expect(statusOf('Later 700'), LogStatus.limitExceeded); // running 1200 -> crosses
    });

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

  group('Recent Logs: meal type and time eaten', () {
    test('pktTimeLabel shows the Pakistan clock time', () {
      expect(pktTimeLabel(DateTime.utc(2026, 12, 25, 0, 30)), '5:30 AM');
      expect(pktTimeLabel(DateTime.utc(2026, 12, 25, 7, 0)), '12:00 PM');
      expect(pktTimeLabel(DateTime.utc(2026, 12, 25, 8, 45)), '1:45 PM');
      expect(pktTimeLabel(DateTime.utc(2026, 12, 25, 19, 5)), '12:05 AM'); // just after PKT midnight
    });

    test('each entry carries its meal type and PKT time', () {
      final today = todayPktDayKey();
      // 08:45 UTC = 1:45 PM PKT; 15:10 UTC = 8:10 PM PKT.
      final lunchAt = DateTime.utc(today.year, today.month, today.day, 8, 45);
      final snackAt = DateTime.utc(today.year, today.month, today.day, 15, 10);
      final data = buildHistoryData(
        meals: [
          _meal(dishName: 'Biryani', calories: 500, loggedAt: lunchAt),
          _meal(dishName: 'Samosa', calories: 250, loggedAt: snackAt, mealType: 'snack'),
        ],
        calorieGoal: 2000,
        proteinGoalG: 100,
        carbsGoalG: 250,
        fatsGoalG: 67,
      );
      final biryani = data.recentLogs.firstWhere((e) => e.dishName == 'Biryani');
      final samosa = data.recentLogs.firstWhere((e) => e.dishName == 'Samosa');
      expect(biryani.mealType, 'lunch');
      expect(biryani.timeLabel, '1:45 PM');
      expect(samosa.mealType, 'snack');
      expect(samosa.timeLabel, '8:10 PM');
    });
  });
}
