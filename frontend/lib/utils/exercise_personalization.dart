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

/// [bodyPartsForGoal] widened by gender emphasis — used by the 30-day plan. Gender only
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
