import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/models/daily_calorie_entry.dart';
import 'package:nutrix/utils/weekly_consistency.dart';

/// A day with [calories] total against a 2000 kcal goal — [exceededGoal]
/// is set the same way utils/history_aggregation.dart does it.
DailyCalorieEntry day(int calories, {int goal = 2000}) => DailyCalorieEntry(
  dayLabel: 'M',
  calories: calories,
  exceededGoal: calories > goal,
  proteinG: 0,
  carbsG: 0,
  fatsG: 0,
);

void main() {
  group('per-day level (heatmap colours)', () {
    List<ConsistencyLevel> levels(List<int> calories) => buildWeeklyConsistency(
      days: [for (final c in calories) day(c)],
      calorieGoal: 2000,
    ).levels;

    test('nothing logged that day -> noLog (grey)', () {
      expect(levels([0]), [ConsistencyLevel.noLog]);
    });

    test('at or under the goal -> withinRange (green)', () {
      expect(levels([1500]), [ConsistencyLevel.withinRange]);
      expect(levels([2000]), [ConsistencyLevel.withinRange]); // exactly on goal
    });

    test('up to +10% over the goal -> slightlyOver (amber)', () {
      expect(levels([2001]), [ConsistencyLevel.slightlyOver]);
      expect(levels([2200]), [ConsistencyLevel.slightlyOver]); // 2000 * 1.10
    });

    test('more than +10% over the goal -> muchOver (red)', () {
      expect(levels([2201]), [ConsistencyLevel.muchOver]);
      expect(levels([3000]), [ConsistencyLevel.muchOver]);
    });

    test('a mixed week maps each day independently', () {
      expect(
        levels([0, 1800, 2000, 2100, 2600, 0, 1900]),
        [
          ConsistencyLevel.noLog,
          ConsistencyLevel.withinRange,
          ConsistencyLevel.withinRange,
          ConsistencyLevel.slightlyOver,
          ConsistencyLevel.muchOver,
          ConsistencyLevel.noLog,
          ConsistencyLevel.withinRange,
        ],
      );
    });

    test('with no usable goal, any logged day is the harsher over level', () {
      // exceededGoal comes through as true from buildHistoryData when
      // goal is 0; without a goal to scale against we can\'t call it "a
      // little" over.
      final result = buildWeeklyConsistency(
        days: [day(500, goal: 0)],
        calorieGoal: 0,
      );
      expect(result.levels, [ConsistencyLevel.muchOver]);
    });
  });

  group('within-range count + percentage', () {
    test('counts only the green days over the whole window', () {
      final result = buildWeeklyConsistency(
        days: [for (final c in [1800, 2000, 2100, 0, 1900, 3000, 1700]) day(c)],
        calorieGoal: 2000,
      );
      expect(result.withinRangeDays, 4); // 1800, 2000, 1900, 1700
      expect(result.totalDays, 7);
      expect(result.percentWithinRange, 57); // round(4 / 7 * 100)
    });

    test('an empty window is 0% rather than dividing by zero', () {
      final result = buildWeeklyConsistency(days: const [], calorieGoal: 2000);
      expect(result.totalDays, 0);
      expect(result.percentWithinRange, 0);
      expect(result.streak, 0);
    });
  });

  group('streak (consecutive within-range days, counting back from today)', () {
    int streakOf(List<int> calories) => buildWeeklyConsistency(
      days: [for (final c in calories) day(c)],
      calorieGoal: 2000,
    ).streak;

    test('all 7 days within range -> streak of 7', () {
      expect(streakOf([1500, 1600, 1700, 1800, 1900, 1500, 1600]), 7);
    });

    test('counts back from the last (most recent) day only', () {
      // First 3 days good, then a bad day, then the last 3 good.
      expect(streakOf([1500, 1500, 1500, 3000, 1800, 1900, 1700]), 3);
    });

    test('an over-goal most-recent day means no streak', () {
      expect(streakOf([1500, 1500, 1500, 1500, 1500, 1500, 2600]), 0);
    });

    test('a no-log most-recent day also breaks the streak', () {
      expect(streakOf([1800, 1800, 1800, 1800, 1800, 1800, 0]), 0);
    });

    test('a slightly-over day breaks the streak just like a big overshoot', () {
      expect(streakOf([1800, 1800, 1800, 1800, 1800, 2100, 1900]), 1);
    });

    test('a no-log day mid-week stops the count there', () {
      expect(streakOf([1800, 1800, 0, 1800, 1900, 1700, 1600]), 4);
    });
  });
}
