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
          for (final age in [20, 50, 65]) {
            for (final bmi in [22.0, 33.0]) {
              for (final gender in ['male', 'female', 'other']) {
                final p = generateMonthlyPlan(level: l, age: age, goal: g, bmi: bmi, gender: gender);
                for (final d in p.where((d) => !d.isRest)) {
                  expect(d.exercises.length, greaterThanOrEqualTo(l.baseExercisesPerDay),
                      reason: '$g $l age $age bmi $bmi $gender day ${d.day}');
                }
              }
            }
          }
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

  group('level-first selection', () {
    test('heavy days always include advanced work, light days never go to advanced', () {
      for (final d in plan(PlanLevel.heavy).where((d) => !d.isRest)) {
        expect(d.exercises.any((e) => e.level == 'beginner'), isFalse, reason: 'day ${d.day}');
      }
      for (final d in plan(PlanLevel.heavy).where((d) => !d.isRest)) {
        expect(d.exercises.any((e) => e.level == 'advanced'), isTrue, reason: 'day ${d.day}');
      }
      for (final d in plan(PlanLevel.light).where((d) => !d.isRest)) {
        expect(d.exercises.any((e) => e.level == 'advanced'), isFalse, reason: 'day ${d.day}');
      }
    });

    test('exact-level exercises come before other levels', () {
      final d = plan(PlanLevel.moderate).firstWhere((d) => !d.isRest);
      expect(d.exercises.first.level, 'intermediate');
    });

    test('repeated body-part days rotate exercises (not the same list every time)', () {
      final days = plan(PlanLevel.moderate).where((d) => !d.isRest).toList();
      final firstLists = days.map((d) => d.exercises.map((e) => e.name).join(',')).toSet();
      expect(firstLists.length, greaterThan(days.length ~/ 2));
    });

    test('gender emphasis matches "Your Plan Today" (male adds chest for lose_weight)', () {
      final male = generateMonthlyPlan(level: PlanLevel.moderate, age: 28, goal: 'lose_weight', bmi: 22, gender: 'male');
      final other = generateMonthlyPlan(level: PlanLevel.moderate, age: 28, goal: 'lose_weight', bmi: 22);
      bool hasChest(List<PlanDay> p) => p.expand((d) => d.exercises).any((e) => e.bodyPart == 'chest');
      expect(hasChest(male), isTrue);
      expect(hasChest(other), isFalse);
    });
  });

  group('workout content', () {
    test('workout days never use stretches as main exercises', () {
      for (final l in PlanLevel.values) {
        for (final g in ['lose_weight', 'gain_weight', 'maintain_weight']) {
          final all = plan(l, goal: g).expand((d) => d.exercises);
          expect(all.any(isStretch), isFalse, reason: '$l $g');
        }
      }
    });
  });

  group('swapOptions', () {
    List<Exercise> options(PlanDay d, int i, PlanLevel l, {int age = 28, double bmi = 22, List<Exercise>? pool}) =>
        swapOptions(day: d, index: i, level: l, age: age, bmi: bmi, pool: pool);

    test('only offers exercises of the same body part, never another muscle group', () {
      for (final l in PlanLevel.values) {
        for (final d in plan(l).where((d) => !d.isRest)) {
          for (var i = 0; i < d.exercises.length; i++) {
            for (final o in options(d, i, l)) {
              expect(swapGroup(o), swapGroup(d.exercises[i]), reason: '${l.label} day ${d.day}: ${o.name}');
              expect(d.exercises, isNot(contains(o)));
              expect(isStretch(o), isFalse);
            }
          }
        }
      }
    });

    test('exercises that work the same muscles come first', () {
      final d = plan(PlanLevel.moderate).firstWhere((d) => !d.isRest);
      final current = d.exercises.first;
      int shared(Exercise e) => e.musclesWorked.where(current.musclesWorked.contains).length;
      final o = options(d, 0, PlanLevel.moderate);
      expect(o, isNotEmpty);
      for (var i = 1; i < o.length; i++) {
        expect(shared(o[i - 1]), greaterThanOrEqualTo(shared(o[i])));
      }
    });

    test('is empty, not another body part, when no other safe one is left', () {
      final d = plan(PlanLevel.moderate).firstWhere((d) => !d.isRest);
      final onlyOtherParts = allExercises.where((e) => swapGroup(e) != swapGroup(d.exercises.first)).toList();
      expect(options(d, 0, PlanLevel.moderate, pool: onlyOtherParts), isEmpty);
    });
  });

  group('estimates', () {
    test('minutes follow the timer: exercises x 3 sets x (work + rest)', () {
      expect(estimatedMinutes(PlanLevel.moderate, 5), 15); // 5*3*(40+20)=900s
      expect(estimatedMinutes(PlanLevel.light, 4), 11); // 4*3*(25+30)=660s
    });

    test('kcal scales with body weight (MET x kg x hours)', () {
      expect(estimatedKcal(PlanLevel.light, 30, 70), 98); // 2.8*70*0.5
      expect(estimatedKcal(PlanLevel.heavy, 30, 90), greaterThan(estimatedKcal(PlanLevel.heavy, 30, 60)));
    });

    test('rest days have gentle stretches to suggest', () {
      final list = recoveryStretches(age: 30);
      expect(list, isNotEmpty);
      expect(list.every((e) => e.lowImpact && isStretch(e)), isTrue);
    });
  });

  group('monthly progress', () {
    // Saving to the account is tested in exercise_provider_test.dart.
    test('completing a day starts the plan automatically', () {
      final p = ExerciseProvider();
      p.completeMonthlyDay(1);
      expect(p.monthlyStarted, isTrue);
    });
  });
}
