/// The Exercise tab's saved progress as the backend returns it
/// (`/api/exercise`, `backend/controllers/exerciseController.js`).
/// Exercises are referenced by id; [ExerciseProvider] maps them back to
/// the local exercise library.
class SavedChallenge {
  const SavedChallenge({required this.challengeId, required this.startedAt, required this.completedDays});

  final String challengeId;
  final DateTime startedAt;
  final Set<int> completedDays;

  factory SavedChallenge.fromJson(Map<String, dynamic> json) => SavedChallenge(
    challengeId: json['challengeId'] as String,
    startedAt: DateTime.parse(json['startedAt'] as String),
    completedDays: _days(json['completedDays']),
  );
}

class SavedCustomPlan {
  const SavedCustomPlan({
    required this.planId,
    required this.title,
    required this.bodyParts,
    required this.level,
    required this.durationMinutes,
    required this.exerciseIds,
    required this.createdAt,
  });

  final String planId;
  final String title;
  final List<String> bodyParts;
  final String level;
  final int durationMinutes;
  final List<String> exerciseIds;
  final DateTime createdAt;

  factory SavedCustomPlan.fromJson(Map<String, dynamic> json) => SavedCustomPlan(
    planId: json['planId'] as String,
    title: json['title'] as String,
    bodyParts: List<String>.from(json['bodyParts'] as List? ?? const []),
    level: json['level'] as String,
    durationMinutes: (json['durationMinutes'] as num).toInt(),
    exerciseIds: List<String>.from(json['exerciseIds'] as List? ?? const []),
    createdAt: DateTime.parse(json['createdAt'] as String),
  );

  Map<String, dynamic> toJson() => {
    'planId': planId,
    'title': title,
    'bodyParts': bodyParts,
    'level': level,
    'durationMinutes': durationMinutes,
    'exerciseIds': exerciseIds,
    'createdAt': createdAt.toUtc().toIso8601String(),
  };
}

class SavedMonthlyPlan {
  const SavedMonthlyPlan({this.level, this.startedAt, this.completedDays = const {}});

  /// PlanLevel name ('light' | 'moderate' | 'heavy'), or null = auto.
  final String? level;
  final DateTime? startedAt;
  final Set<int> completedDays;

  bool get isEmpty => level == null && startedAt == null && completedDays.isEmpty;

  factory SavedMonthlyPlan.fromJson(Map<String, dynamic>? json) => SavedMonthlyPlan(
    level: json?['level'] as String?,
    startedAt: json?['startedAt'] == null ? null : DateTime.parse(json!['startedAt'] as String),
    completedDays: _days(json?['completedDays']),
  );

  Map<String, dynamic> toJson() => {
    'level': level,
    'startedAt': startedAt?.toUtc().toIso8601String(),
    'completedDays': (completedDays.toList()..sort()),
  };
}

class SavedExerciseProgress {
  const SavedExerciseProgress({
    this.challenges = const [],
    this.customPlans = const [],
    this.monthlyPlan = const SavedMonthlyPlan(),
  });

  final List<SavedChallenge> challenges;
  final List<SavedCustomPlan> customPlans;
  final SavedMonthlyPlan monthlyPlan;

  factory SavedExerciseProgress.fromJson(Map<String, dynamic> json) => SavedExerciseProgress(
    challenges: (json['challenges'] as List? ?? const [])
        .map((c) => SavedChallenge.fromJson(c as Map<String, dynamic>))
        .toList(),
    customPlans: (json['customPlans'] as List? ?? const [])
        .map((p) => SavedCustomPlan.fromJson(p as Map<String, dynamic>))
        .toList(),
    monthlyPlan: SavedMonthlyPlan.fromJson(json['monthlyPlan'] as Map<String, dynamic>?),
  );
}

Set<int> _days(Object? raw) => {for (final d in (raw as List? ?? const [])) (d as num).toInt()};
