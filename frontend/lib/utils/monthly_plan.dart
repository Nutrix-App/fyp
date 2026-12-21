import '../data/exercise_data.dart';
import '../models/saved_exercise_progress.dart';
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

/// The level [exerciseLevel] belongs to ('beginner' -> light).
PlanLevel planLevelFor(String exerciseLevel) =>
    PlanLevel.values.firstWhere((l) => l.exerciseLevel == exerciseLevel, orElse: () => PlanLevel.light);

/// The user's answer after a plan workout; [effortChange] exercises are
/// added to (or taken from) the coming days.
enum WorkoutFeedback {
  easy(1, 'Too easy'),
  good(0, 'Just right'),
  hard(-1, 'Too hard');

  const WorkoutFeedback(this.effortChange, this.label);
  final int effortChange;
  final String label;
}

const minEffort = -2;
const maxEffort = 2;

/// Joint-friendly moves only for the light level, age > 40 or BMI >= 30.
bool needsLowImpact({required PlanLevel level, required int age, required double bmi}) =>
    level == PlanLevel.light || age > 40 || bmi >= 30;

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
  const PlanDay({required this.day, required this.focus, required this.exercises, this.originalIds = const []});

  final int day; // 1-based
  final String focus; // e.g. "Cardio & Full Body", or "Rest"
  final List<Exercise> exercises;

  /// The ids the plan picked, before the user's swaps — same order as
  /// [exercises].
  final List<String> originalIds;

  bool get isRest => exercises.isEmpty;
}

const planLength = 30;

/// Builds the 30-day plan. Deterministic: same inputs -> same plan.
///  - Workout days follow [PlanLevel.weekPattern]; the rest are rest days.
///  - Each workout day trains 2 body parts, rotating through
///    [emphasizedBodyParts] (goal + gender emphasis, same source as "Your
///    Plan Today") so the month stays consistent with the rest of the tab.
///  - Exercises at the plan's own level are always preferred; the next
///    level is only used when that runs out, and never two levels away
///    (no advanced moves in Light, no beginner moves in Heavy).
///  - Week 3-4 add one exercise per day (progressive overload).
///  - Low-impact only for light level, age > 40, or BMI >= 30.
List<PlanDay> generateMonthlyPlan({
  required PlanLevel level,
  required int age,
  required String goal,
  required double bmi,
  String gender = 'other',
  List<Exercise>? pool,
  int effort = 0,
  Map<String, String> swaps = const {},
}) {
  final all = pool ?? allExercises;
  final byId = {for (final e in all) e.id: e};
  final lowImpactOnly = needsLowImpact(level: level, age: age, bmi: bmi);
  final parts = emphasizedBodyParts(goal: goal, gender: gender);
  final pattern = level.weekPattern;
  final targetIdx = kLevels.indexOf(level.exerciseLevel);

  // One body part's exercises, grouped by distance from the plan's level
  // (0 = exact level first), each group rotated by [lap] so repeated visits
  // to the same body part bring in different exercises.
  List<Exercise> ordered(String part, int lap) {
    final byDistance = <int, List<Exercise>>{};
    for (final e in all) {
      if (e.bodyPart != part || isStretch(e) || !e.suitableForAge(age) || (lowImpactOnly && !e.lowImpact)) {
        continue;
      }
      final d = (kLevels.indexOf(e.level) - targetIdx).abs();
      if (d > 1) continue; // never beginner moves in Heavy, never advanced in Light
      byDistance.putIfAbsent(d, () => []).add(e);
    }
    final result = <Exercise>[];
    for (final d in byDistance.keys.toList()..sort()) {
      final group = byDistance[d]!..sort((x, y) => x.name.compareTo(y.name));
      final shift = (lap * 2) % group.length;
      result.addAll([...group.skip(shift), ...group.take(shift)]);
    }
    return result;
  }

  var workoutIndex = 0;
  return List.generate(planLength, (i) {
    final day = i + 1;
    if (!pattern.contains(i % 7 + 1)) {
      return PlanDay(day: day, focus: 'Rest', exercises: const []);
    }

    final count = (level.baseExercisesPerDay + (i ~/ 7 >= 2 ? 1 : 0) + effort).clamp(3, 8);
    final first = parts[workoutIndex % parts.length];
    final second = parts[(workoutIndex + 1) % parts.length];
    final lap = workoutIndex ~/ parts.length;
    workoutIndex++;

    final chosen = <Exercise>[];
    void take(List<Exercise> from, int n) {
      for (final e in from) {
        if (n <= 0) break;
        if (!chosen.contains(e)) {
          chosen.add(e);
          n--;
        }
      }
    }

    take(ordered(first, lap), (count + 1) ~/ 2);
    take(ordered(second, lap), count - chosen.length);
    for (final p in parts) {
      if (chosen.length >= count) break;
      take(ordered(p, lap), count - chosen.length); // tiny pools only
    }

    return PlanDay(
      day: day,
      focus: first == second
          ? bodyPartLabels[first] ?? first
          : '${bodyPartLabels[first] ?? first} · ${bodyPartLabels[second] ?? second}',
      exercises: _applySwaps(day, chosen, swaps, byId, age: age, lowImpactOnly: lowImpactOnly),
      originalIds: [for (final e in chosen) e.id],
    );
  });
}

/// [chosen] with the user's swaps for [day] applied. A swap that no longer
/// fits (e.g. the user's age or weight changed) is ignored.
List<Exercise> _applySwaps(
  int day,
  List<Exercise> chosen,
  Map<String, String> swaps,
  Map<String, Exercise> byId, {
  required int age,
  required bool lowImpactOnly,
}) {
  final result = [...chosen];
  for (var i = 0; i < result.length; i++) {
    final to = byId[swaps[SavedMonthlyPlan.swapKey(day, result[i].id)]];
    if (to == null || result.contains(to) || !to.suitableForAge(age)) continue;
    if (lowImpactOnly && !to.lowImpact) continue;
    result[i] = to;
  }
  return result;
}

/// Exercises that can replace number [index] of [day]: safe for this user,
/// at most one level away and not already in the day. Only exercises of the
/// same muscle group (see [swapGroup]), never another one, so the list can be
/// empty. Those working the same muscles come first, then the closest level.
List<Exercise> swapOptions({
  required PlanDay day,
  required int index,
  required PlanLevel level,
  required int age,
  required double bmi,
  List<Exercise>? pool,
}) {
  final current = day.exercises[index];
  final target = kLevels.indexOf(level.exerciseLevel);
  final lowImpactOnly = needsLowImpact(level: level, age: age, bmi: bmi);
  int distance(Exercise e) => (kLevels.indexOf(e.level) - target).abs();
  int sharedMuscles(Exercise e) => e.musclesWorked.where(current.musclesWorked.contains).length;
  return (pool ?? allExercises)
      .where(
        (e) =>
            swapGroup(e) == swapGroup(current) &&
            !isStretch(e) &&
            !day.exercises.contains(e) &&
            e.suitableForAge(age) &&
            (!lowImpactOnly || e.lowImpact) &&
            distance(e) <= 1,
      )
      .toList()
    ..sort((a, b) {
      if (sharedMuscles(a) != sharedMuscles(b)) return sharedMuscles(b) - sharedMuscles(a);
      if (distance(a) != distance(b)) return distance(a) - distance(b);
      return a.name.compareTo(b.name);
    });
}

/// The muscle group an exercise can be swapped within. Full Body and Cardio
/// are one group: both work the whole body (burpees, bear crawls, jumping
/// jacks), and between them they have too few exercises to swap otherwise.
String swapGroup(Exercise e) => e.bodyPart == 'cardio' ? 'full_body' : e.bodyPart;

/// Stretch/mobility moves (Cat-Cow, Child's Pose, stretch flows). They
/// belong on rest days as recovery, not as the main work of a workout day.
bool isStretch(Exercise e) =>
    RegExp(r'stretch|pose|flow', caseSensitive: false).hasMatch(e.name);

/// Minutes for one session, matching how [WorkoutSessionProvider] actually
/// runs it: every exercise done for 3 sets of work + rest at this level.
int estimatedMinutes(PlanLevel level, int exerciseCount) {
  final t = level.timing;
  final seconds = exerciseCount * 3 * (t.workSeconds + t.restSeconds);
  return (seconds / 60).ceil();
}

/// Rough calories burned, from body weight: kcal = MET x kg x hours.
/// METs from the Compendium of Physical Activities for calisthenics
/// (light 2.8, moderate 3.8, vigorous 8.0). An estimate, not a measurement.
int estimatedKcal(PlanLevel level, int minutes, double weightKg) {
  final met = switch (level) {
    PlanLevel.light => 2.8,
    PlanLevel.moderate => 3.8,
    PlanLevel.heavy => 8.0,
  };
  return (met * weightKg * minutes / 60).round();
}

/// Optional gentle stretches suggested on rest days (active recovery).
List<Exercise> recoveryStretches({required int age, int count = 3}) {
  final list = allExercises
      .where((e) => isStretch(e) && e.lowImpact && e.suitableForAge(age))
      .toList()
    ..sort((a, b) => a.name.compareTo(b.name));
  return list.take(count).toList();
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

MonthlyPlanView monthlyPlanFor(
  UserProfile profile,
  PlanLevel? chosen, {
  int effort = 0,
  Map<String, String> swaps = const {},
}) {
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
    days: generateMonthlyPlan(
      level: level,
      age: profile.age,
      goal: profile.goal,
      gender: profile.gender,
      bmi: suggestion.bmi,
      effort: effort,
      swaps: swaps,
    ),
  );
}
