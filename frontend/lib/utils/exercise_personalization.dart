import '../data/exercise_data.dart';

/// Age-based intensity mapping. ACSM guidance on exercise programming
/// generally supports higher-intensity/plyometric work for younger,
/// lower-injury-risk populations, moderate intensity through the 25-40
/// range, and joint-friendly, lower-impact programming past 40 (reduced
/// recovery capacity / higher joint-loading risk).
///   age < 25   -> advanced (higher intensity allowed)
///   25-40      -> intermediate (moderate intensity)
///   age > 40   -> beginner (joint-friendly, lower impact)
String intensityLevelForAge(int age) {
  if (age < 25) return 'advanced';
  if (age <= 40) return 'intermediate';
  return 'beginner';
}

/// Per-exercise-interval timing, keyed by level — matches the task's
/// specified work/rest bands (beginner 20-30s/30s rest is represented by
/// its midpoint, 25s, for a single concrete value to drive the timer).
class WorkoutTiming {
  const WorkoutTiming({required this.workSeconds, required this.restSeconds});

  final int workSeconds;
  final int restSeconds;
}

const Map<String, WorkoutTiming> _timingByLevel = {
  'beginner': WorkoutTiming(workSeconds: 25, restSeconds: 30),
  'intermediate': WorkoutTiming(workSeconds: 40, restSeconds: 20),
  'advanced': WorkoutTiming(workSeconds: 60, restSeconds: 15),
};

WorkoutTiming workoutTimingForLevel(String level) =>
    _timingByLevel[level] ?? _timingByLevel['beginner']!;

/// Which body parts get emphasized for a given weight goal.
///   gain_weight   -> strength/hypertrophy: compound multi-joint moves
///                    across chest/back/legs/arms/shoulders (ACSM
///                    resistance-training guidance for muscle gain).
///   lose_weight   -> HIIT + cardio-dominant body parts.
///   maintain      -> balanced full-body/cardio/core mix.
List<String> bodyPartsForGoal(String goal) {
  switch (goal) {
    case 'gain_weight':
      return ['chest', 'back', 'legs', 'arms', 'shoulders'];
    case 'lose_weight':
      return ['cardio', 'full_body', 'abs'];
    default: // maintain_weight
      return ['full_body', 'cardio', 'legs', 'abs'];
  }
}

/// [bodyPartsForGoal] widened by gender emphasis — used by both "Your Plan
/// Today" and the 30-day monthly plan so they stay consistent. Gender only
/// ADDS a body part (female -> legs for glute/core work, male -> chest for
/// upper-body compound work); it never removes one.
List<String> emphasizedBodyParts({required String goal, required String gender}) {
  var parts = bodyPartsForGoal(goal);
  if (gender == 'female' && !parts.contains('legs')) {
    parts = [...parts, 'legs'];
  }
  if (gender == 'male' && !parts.contains('chest')) {
    parts = [...parts, 'chest'];
  }
  return parts;
}

/// Weight-goal -> exercise-tag mapping used to filter [Exercise.goal].
String workoutGoalTagFor(String profileGoal) {
  switch (profileGoal) {
    case 'gain_weight':
      return 'build_muscle';
    case 'lose_weight':
      return 'burn_fat';
    default:
      return 'keep_fit';
  }
}

/// Builds the "Your Plan Today" exercise list for a user, from their
/// profile (gender/age/goal) — read from HealthMetrics/ProfileProvider by
/// the caller, never hardcoded here.
///
/// Gender is used only to widen which body parts get emphasized (more
/// glute/core work included for female users, more upper-body/compound
/// work included for male users) — it never excludes an exercise outright.
/// No-equipment bodyweight training recommendations are not gender-
/// specific per ACSM; every exercise in the library has `suitableGender`
/// including 'all'.
List<Exercise> personalizedPlanToday({
  required List<Exercise> pool,
  required String gender,
  required int age,
  required String goal,
  int count = 5,
}) {
  final level = intensityLevelForAge(age);
  final goalTag = workoutGoalTagFor(goal);

  final bodyParts = emphasizedBodyParts(goal: goal, gender: gender);

  bool matchesAge(Exercise e) => e.suitableForAge(age);
  bool matchesGoal(Exercise e) => e.goal == goalTag || e.goal == 'all';
  bool matchesBodyPart(Exercise e) => bodyParts.contains(e.bodyPart);

  List<Exercise> filtered(bool Function(Exercise) extra) => pool
      .where((e) => matchesBodyPart(e) && matchesGoal(e) && matchesAge(e) && extra(e))
      .toList();

  // Strict level match first; widen to any level if that leaves too few
  // exercises to fill the plan (small pools for niche goal/body-part
  // combinations).
  var candidates = filtered((e) => e.level == level);
  if (candidates.length < count) {
    candidates = filtered((_) => true);
  }

  // Age > 40: prefer low-impact/joint-friendly options where enough exist.
  if (age > 40) {
    final lowImpact = candidates.where((e) => e.lowImpact).toList();
    if (lowImpact.length >= count) candidates = lowImpact;
  }

  if (candidates.isEmpty) {
    candidates = pool.where(matchesAge).toList();
  }

  candidates.sort((a, b) => a.name.compareTo(b.name)); // deterministic order
  return candidates.take(count).toList();
}
