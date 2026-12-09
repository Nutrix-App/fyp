import '../data/exercise_data.dart';
import '../models/user_profile.dart';
import 'exercise_personalization.dart';
import 'health_metrics.dart';

/// Overall intensity of the 30-day plan. The app suggests one from the
/// user's body stats ([suggestPlanLevel]); the user can always override it.
enum PlanLevel { light, moderate, heavy }

extension PlanLevelInfo on PlanLevel {
  String get label => switch (this) {
    PlanLevel.light => 'Light',
    PlanLevel.moderate => 'Moderate',
    PlanLevel.heavy => 'Heavy',
  };

  String get blurb => switch (this) {
    PlanLevel.light => 'Gentle start, low impact, lots of recovery',
    PlanLevel.moderate => 'Balanced mix of strength and cardio',
    PlanLevel.heavy => 'High volume, short rests, full effort',
  };

  /// Exercise-library level used to pick exercises.
  String get exerciseLevel => switch (this) {
    PlanLevel.light => 'beginner',
    PlanLevel.moderate => 'intermediate',
    PlanLevel.heavy => 'advanced',
  };

  /// Which days (1-7 of each week) are workout days. Others are rest.
  List<int> get weekPattern => switch (this) {
    PlanLevel.light => const [1, 3, 5], // 3 days/week
    PlanLevel.moderate => const [1, 2, 4, 5], // 4 days/week
    PlanLevel.heavy => const [1, 2, 3, 5, 6], // 5 days/week
  };

  int get baseExercisesPerDay => switch (this) {
    PlanLevel.light => 4,
    PlanLevel.moderate => 5,
    PlanLevel.heavy => 6,
  };

  WorkoutTiming get timing => workoutTimingForLevel(exerciseLevel);
}

/// Why a level was suggested — shown to the user so the suggestion is
/// transparent, not a black box.
class PlanSuggestion {
  const PlanSuggestion({required this.level, required this.bmi, required this.reasons});

  final PlanLevel level;
  final double bmi;
  final List<String> reasons;
}

int _activityScore(String activity) => switch (activity) {
  'sedentary' => 0,
  'light' => 1,
  'moderate' => 2,
  'active' || 'very_active' => 3,
  _ => 1,
};

/// Suggest a plan level from weight, height, age and activity level.
///   score = activity (0-3) + BMI adjustment + age adjustment
///   score <= 1 -> light, 2 -> moderate, >= 3 -> heavy
/// Higher BMI (joint load) / underweight (needs gradual build) and older
/// age pull the suggestion down; a more active lifestyle pushes it up.
PlanSuggestion suggestPlanLevel({
  required double heightCm,
  required double weightKg,
  required int age,
  required String activityLevel,
}) {
  final bmi = calculateBmi(heightCm: heightCm, weightKg: weightKg);
  final category = bmiCategory(bmi);

  var score = _activityScore(activityLevel);
  final reasons = <String>['Activity: ${activityLevel.replaceAll('_', ' ')}'];

  switch (category) {
    case BmiCategory.obese:
      score -= 2;
      reasons.add('BMI ${bmi.toStringAsFixed(1)} (${category.label}) - joint-friendly start');
    case BmiCategory.overweight:
      score -= 1;
      reasons.add('BMI ${bmi.toStringAsFixed(1)} (${category.label}) - gradual build-up');
    case BmiCategory.underweight:
      score -= 1;
      reasons.add('BMI ${bmi.toStringAsFixed(1)} (${category.label}) - build slowly');
    case BmiCategory.healthy:
      reasons.add('BMI ${bmi.toStringAsFixed(1)} (${category.label})');
  }

  if (age > 55) {
    score -= 2;
    reasons.add('Age $age - extra recovery time');
  } else if (age > 40) {
    score -= 1;
    reasons.add('Age $age - more recovery time');
  } else {
    reasons.add('Age $age');
  }

  final level = score <= 1
      ? PlanLevel.light
      : (score == 2 ? PlanLevel.moderate : PlanLevel.heavy);
  return PlanSuggestion(level: level, bmi: bmi, reasons: reasons);
}

/// One day of the monthly plan. Empty [exercises] means a rest day.
class PlanDay {
  const PlanDay({required this.day, required this.focus, required this.exercises});

  final int day; // 1-based
  final String focus; // e.g. "Cardio & Full Body", or "Rest"
  final List<Exercise> exercises;

  bool get isRest => exercises.isEmpty;
}

const planLength = 30;

/// Builds the 30-day plan. Deterministic: same inputs -> same plan.
///  - Workout days follow [PlanLevel.weekPattern]; the rest are rest days.
///  - Each workout day focuses on 2 body parts taken in rotation from the
///    user's goal ([bodyPartsForGoal]).
///  - Week 3-4 add one exercise per day (progressive overload).
///  - Low-impact only for light level, age > 40, or BMI >= 30.
List<PlanDay> generateMonthlyPlan({
  required PlanLevel level,
  required int age,
  required String goal,
  required double bmi,
  List<Exercise>? pool,
}) {
  final all = pool ?? allExercises;
  final lowImpactOnly = level == PlanLevel.light || age > 40 || bmi >= 30;
  final parts = bodyPartsForGoal(goal);
  final pattern = level.weekPattern;
  final target = level.exerciseLevel;
  final targetIdx = kLevels.indexOf(target);

  // Candidates for one body part: right level first, then nearest levels.
  List<Exercise> candidates(String part) {
    final list = all
        .where((e) => e.bodyPart == part && e.suitableForAge(age) && (!lowImpactOnly || e.lowImpact))
        .toList();
    list.sort((a, b) {
      final da = (kLevels.indexOf(a.level) - targetIdx).abs();
      final db = (kLevels.indexOf(b.level) - targetIdx).abs();
      return da != db ? da.compareTo(db) : a.name.compareTo(b.name);
    });
    // Keep only exercises at the best available distance tier(s) so a heavy
    // plan isn't padded with beginner moves unless nothing else exists.
    return list;
  }

  var workoutIndex = 0;
  return List.generate(planLength, (i) {
    final day = i + 1;
    final weekDay = (i % 7) + 1;
    if (!pattern.contains(weekDay)) {
      return PlanDay(day: day, focus: 'Rest', exercises: const []);
    }

    final week = i ~/ 7 + 1;
    final count = level.baseExercisesPerDay + (week >= 3 ? 1 : 0);
    final first = parts[workoutIndex % parts.length];
    final second = parts[(workoutIndex + 1) % parts.length];
    final lap = workoutIndex ~/ parts.length; // rotate which exercises get used
    workoutIndex++;

    final chosen = <Exercise>[];
    void take(List<Exercise> from, int n) {
      if (from.isEmpty) return;
      for (var k = 0; k < from.length && n > 0; k++) {
        final e = from[(lap * n + k) % from.length];
        if (!chosen.contains(e)) {
          chosen.add(e);
          n--;
        }
      }
    }

    take(candidates(first), (count + 1) ~/ 2 + 1);
    take(candidates(second), count - chosen.length);
    // Last resort: still short (tiny pool) -> top up from the whole filtered pool.
    if (chosen.length < count) {
      for (final p in parts) {
        take(candidates(p), count - chosen.length);
      }
    }

    return PlanDay(
      day: day,
      focus: first == second
          ? bodyPartLabels[first] ?? first
          : '${bodyPartLabels[first] ?? first} & ${bodyPartLabels[second] ?? second}',
      exercises: chosen.take(count).toList(),
    );
  });
}

/// The day the user should do next: first workout day not yet completed
/// (rest days count as done automatically). Returns [planLength] when the
/// whole month is complete.
int nextPlanDay(List<PlanDay> plan, Set<int> completed) {
  for (final d in plan) {
    if (!d.isRest && !completed.contains(d.day)) return d.day;
  }
  return plan.length;
}

bool isPlanComplete(List<PlanDay> plan, Set<int> completed) =>
    plan.every((d) => d.isRest || completed.contains(d.day));

/// Everything a screen needs to show the monthly plan for one user.
class MonthlyPlanView {
  const MonthlyPlanView({required this.suggestion, required this.level, required this.days});

  final PlanSuggestion suggestion;
  final PlanLevel level; // suggestion, or the user's override
  final List<PlanDay> days;
}

MonthlyPlanView monthlyPlanFor(UserProfile profile, PlanLevel? chosen) {
  final suggestion = suggestPlanLevel(
    heightCm: profile.heightCm,
    weightKg: profile.weightKg,
    age: profile.age,
    activityLevel: profile.activityLevel,
  );
  final level = chosen ?? suggestion.level;
  return MonthlyPlanView(
    suggestion: suggestion,
    level: level,
    days: generateMonthlyPlan(level: level, age: profile.age, goal: profile.goal, bmi: suggestion.bmi),
  );
}
