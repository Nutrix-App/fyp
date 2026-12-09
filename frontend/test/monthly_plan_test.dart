import 'package:flutter_test/flutter_test.dart';
import 'package:nutrix/data/exercise_data.dart';
import 'package:nutrix/providers/exercise_provider.dart';
import 'package:nutrix/utils/monthly_plan.dart';

PlanSuggestion suggest({double h = 175, double w = 70, int age = 28, String act = 'moderate'}) =>
    suggestPlanLevel(heightCm: h, weightKg: w, age: age, activityLevel: act);

List<PlanDay> plan(PlanLevel l, {int age = 28, String goal = 'maintain_weight', double bmi = 22}) =>
    generateMonthlyPlan(level: l, age: age, goal: goal, bmi: bmi);

void main() {
  group('suggestPlanLevel', () {
    test('healthy young + moderate activity -> moderate', () {
      expect(suggest().level, PlanLevel.moderate);
    });
    test('healthy young + active -> heavy', () {
      expect(suggest(act: 'active').level, PlanLevel.heavy);
    });
    test('sedentary -> light', () {
      expect(suggest(act: 'sedentary').level, PlanLevel.light);
    });
    test('obese BMI pulls level down', () {
      expect(suggest(w: 110, act: 'moderate').level, PlanLevel.light);
    });
    test('age 45 pulls active user from heavy to moderate', () {
      expect(suggest(act: 'active', age: 45).level, PlanLevel.moderate);
    });
    test('reasons are explained', () {
      expect(suggest().reasons.length, 3);
    });
  });

  group('generateMonthlyPlan', () {
    for (final l in PlanLevel.values) {
      test('${l.label}: 30 days, right workout-day count, rest days empty', () {
        final p = plan(l);
        expect(p.length, 30);
        final expectedWorkout = List.generate(30, (i) => l.weekPattern.contains(i % 7 + 1)).where((x) => x).length;
        expect(p.where((d) => !d.isRest).length, expectedWorkout);
        for (final d in p) {
          if (!d.isRest) {
            expect(d.exercises, isNotEmpty);
            expect(d.exercises.length, greaterThanOrEqualTo(l.baseExercisesPerDay));
            expect(d.exercises.toSet().length, d.exercises.length, reason: 'no duplicate in a day');
          }
        }
      });
    }

    test('heavy has more workout days than moderate than light', () {
      int n(PlanLevel l) => plan(l).where((d) => !d.isRest).length;
      expect(n(PlanLevel.heavy), greaterThan(n(PlanLevel.moderate)));
      expect(n(PlanLevel.moderate), greaterThan(n(PlanLevel.light)));
    });

    test('week 3+ adds one exercise', () {
      final p = plan(PlanLevel.moderate);
      final w1 = p.firstWhere((d) => !d.isRest);
      final w3 = p.skip(14).firstWhere((d) => !d.isRest);
      expect(w3.exercises.length, w1.exercises.length + 1);
    });

    test('light level uses only low-impact exercises', () {
      for (final d in plan(PlanLevel.light)) {
        expect(d.exercises.every((e) => e.lowImpact), isTrue);
      }
    });

    test('age > 40 or BMI >= 30 forces low-impact even for heavy', () {
      for (final p in [plan(PlanLevel.heavy, age: 50), plan(PlanLevel.heavy, bmi: 33)]) {
        expect(p.expand((d) => d.exercises).every((e) => e.lowImpact), isTrue);
      }
    });

    test('respects age range of exercises', () {
      for (final d in plan(PlanLevel.moderate, age: 60)) {
        expect(d.exercises.every((e) => e.suitableForAge(60)), isTrue);
      }
    });

    test('deterministic', () {
      final a = plan(PlanLevel.heavy, goal: 'lose_weight').map((d) => d.exercises.map((e) => e.name).join()).join();
      final b = plan(PlanLevel.heavy, goal: 'lose_weight').map((d) => d.exercises.map((e) => e.name).join()).join();
      expect(a, b);
    });

    test('all goals produce full plans', () {
      for (final g in ['lose_weight', 'gain_weight', 'maintain_weight']) {
        for (final l in PlanLevel.values) {
          expect(plan(l, goal: g).where((d) => !d.isRest).every((d) => d.exercises.isNotEmpty), isTrue, reason: '$g $l');
        }
      }
    });

    test('exercises come from the real library', () {
      final names = allExercises.map((e) => e.name).toSet();
      expect(plan(PlanLevel.moderate).expand((d) => d.exercises).every((e) => names.contains(e.name)), isTrue);
    });
  });

  group('progress helpers', () {
    test('nextPlanDay skips rest days and finishes', () {
      final p = plan(PlanLevel.light); // workout days: 1,3,5, 8,10,12 ...
      expect(nextPlanDay(p, {}), 1);
      expect(nextPlanDay(p, {1}), 3);
      final all = p.where((d) => !d.isRest).map((d) => d.day).toSet();
      expect(isPlanComplete(p, all), isTrue);
      expect(isPlanComplete(p, {1}), isFalse);
    });
  });

  group('ExerciseProvider monthly state', () {
    test('choose level resets progress, null = auto, reset clears', () {
      final p = ExerciseProvider();
      p.startMonthlyPlan();
      p.completeMonthlyDay(1);
      expect(p.monthlyStarted, isTrue);
      p.chooseMonthlyLevel(PlanLevel.heavy);
      expect(p.monthlyStarted, isFalse);
      expect(p.monthlyCompleted, isEmpty);
      expect(p.effectiveLevel(PlanLevel.light), PlanLevel.heavy);
      p.chooseMonthlyLevel(null);
      expect(p.effectiveLevel(PlanLevel.light), PlanLevel.light);
      p.startMonthlyPlan();
      p.reset();
      expect(p.monthlyStarted, isFalse);
    });
  });
}
