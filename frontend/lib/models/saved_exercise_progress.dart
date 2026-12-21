/// The Exercise tab's saved progress as the backend returns it
/// (`/api/exercise`, `backend/controllers/exerciseController.js`).
/// Exercises are referenced by id (the library stays in the app).
class SavedMonthlyPlan {
  const SavedMonthlyPlan({
    this.level,
    this.startedAt,
    this.completedDays = const {},
    this.effort = 0,
    this.swaps = const {},
    this.partialDay,
    this.partialSets = const {},
  });

  /// PlanLevel name ('light' | 'moderate' | 'heavy'), or null = auto.
  final String? level;
  final DateTime? startedAt;
  final Set<int> completedDays;

  /// -2..2: exercises added to / taken from each day after "Too easy" /
  /// "Too hard".
  final int effort;

  /// [swapKey] -> id of the exercise chosen instead.
  final Map<String, String> swaps;

  /// The plan day left half way, and the sets done per exercise id there.
  final int? partialDay;
  final Map<String, int> partialSets;

  /// Key of the swap of exercise [fromId] on plan [day].
  static String swapKey(int day, String fromId) => '$day:$fromId';

  bool get isEmpty =>
      level == null &&
      startedAt == null &&
      completedDays.isEmpty &&
      effort == 0 &&
      swaps.isEmpty &&
      partialDay == null;

  factory SavedMonthlyPlan.fromJson(Map<String, dynamic>? json) => SavedMonthlyPlan(
    level: json?['level'] as String?,
    startedAt: json?['startedAt'] == null ? null : DateTime.parse(json!['startedAt'] as String),
    completedDays: {for (final d in (json?['completedDays'] as List? ?? const [])) (d as num).toInt()},
    effort: (json?['effort'] as num?)?.toInt() ?? 0,
    swaps: {
      for (final s in (json?['swaps'] as List? ?? const []).cast<Map<String, dynamic>>())
        swapKey((s['day'] as num).toInt(), s['from'] as String): s['to'] as String,
    },
    partialDay: (json?['partial']?['day'] as num?)?.toInt(),
    partialSets: {
      for (final s in (json?['partial']?['sets'] as List? ?? const []).cast<Map<String, dynamic>>())
        s['id'] as String: (s['done'] as num).toInt(),
    },
  );

  Map<String, dynamic> toJson() => {
    'level': level,
    'startedAt': startedAt?.toUtc().toIso8601String(),
    'completedDays': (completedDays.toList()..sort()),
    'effort': effort,
    'swaps': [
      for (final entry in swaps.entries)
        {
          'day': int.parse(entry.key.split(':').first),
          'from': entry.key.split(':').last,
          'to': entry.value,
        },
    ],
    'partial': partialDay == null
        ? null
        : {
            'day': partialDay,
            'sets': [
              for (final entry in partialSets.entries) {'id': entry.key, 'done': entry.value},
            ],
          },
  };
}

/// One workout, saved after every set, so one left half way still counts.
class SavedWorkout {
  const SavedWorkout({
    required this.workoutId,
    this.planDay,
    required this.title,
    required this.minutes,
    required this.kcal,
    required this.exerciseCount,
    this.setsDone = 0,
    this.seconds = 0,
    this.complete = true,
    required this.completedAt,
  });

  final String workoutId;

  /// Day of the 30-day plan, or null for practice from the library.
  final int? planDay;
  final String title;
  final int minutes;

  /// An estimate from the body weight, not a measurement.
  final int kcal;
  /// Exercises fully done.
  final int exerciseCount;
  final int setsDone;

  /// Time spent, for adding to when the workout is continued.
  final int seconds;

  /// False while part of the workout is still left.
  final bool complete;

  /// When something was last done.
  final DateTime completedAt;

  factory SavedWorkout.fromJson(Map<String, dynamic> json) => SavedWorkout(
    workoutId: json['workoutId'] as String,
    planDay: (json['planDay'] as num?)?.toInt(),
    title: json['title'] as String,
    minutes: (json['minutes'] as num).toInt(),
    kcal: (json['kcal'] as num).toInt(),
    exerciseCount: (json['exerciseCount'] as num).toInt(),
    setsDone: (json['setsDone'] as num?)?.toInt() ?? 0,
    seconds: (json['seconds'] as num?)?.toInt() ?? 0,
    complete: json['complete'] as bool? ?? true,
    completedAt: DateTime.parse(json['completedAt'] as String).toUtc(),
  );

  Map<String, dynamic> toJson() => {
    'workoutId': workoutId,
    'planDay': planDay,
    'title': title,
    'minutes': minutes,
    'kcal': kcal,
    'exerciseCount': exerciseCount,
    'setsDone': setsDone,
    'seconds': seconds,
    'complete': complete,
    'completedAt': completedAt.toUtc().toIso8601String(),
  };
}

class SavedExerciseProgress {
  const SavedExerciseProgress({this.monthlyPlan = const SavedMonthlyPlan(), this.workouts = const []});

  final SavedMonthlyPlan monthlyPlan;
  final List<SavedWorkout> workouts;

  factory SavedExerciseProgress.fromJson(Map<String, dynamic> json) => SavedExerciseProgress(
    monthlyPlan: SavedMonthlyPlan.fromJson(json['monthlyPlan'] as Map<String, dynamic>?),
    workouts: (json['workouts'] as List? ?? const [])
        .map((w) => SavedWorkout.fromJson(w as Map<String, dynamic>))
        .toList(),
  );
}
