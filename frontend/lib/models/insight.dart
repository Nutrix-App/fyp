/// One rule-based nutrition suggestion from `GET /api/insights`.
///
/// Shape mirrors `backend/utils/insightRules.js`:
/// `{ id, type, nutrient, message }`. There is no ML here — the backend
/// derives these from the user's logged meals vs. their calorie/macro
/// goals with plain threshold rules.
enum InsightType {
  /// Something to correct today (e.g. calories well over goal).
  warning,

  /// A gentle nudge (e.g. low on protein — add a protein source).
  suggestion,

  /// Positive reinforcement (e.g. protein goal met).
  positive,

  /// A call to log more data (e.g. no meals logged today).
  prompt,
}

InsightType insightTypeFromString(String? value) {
  switch (value) {
    case 'warning':
      return InsightType.warning;
    case 'positive':
      return InsightType.positive;
    case 'prompt':
      return InsightType.prompt;
    case 'suggestion':
    default:
      return InsightType.suggestion;
  }
}

class Insight {
  const Insight({
    required this.id,
    required this.type,
    required this.message,
    this.nutrient,
  });

  /// Stable rule id (e.g. `protein-low`, `calories-over`) — used as a
  /// list key and to keep messages testable.
  final String id;
  final InsightType type;
  final String message;

  /// `calories` | `protein` | `carbs` | `fats`, or null for cards that
  /// aren't about a specific nutrient (setup / logging prompts).
  final String? nutrient;

  factory Insight.fromJson(Map<String, dynamic> json) => Insight(
        id: json['id'] as String? ?? '',
        type: insightTypeFromString(json['type'] as String?),
        message: json['message'] as String? ?? '',
        nutrient: json['nutrient'] as String?,
      );
}

/// Daily targets the insights were computed against — mirrors
/// `goalsForUser()` in `backend/utils/healthMetrics.js`. Null on the
/// wire when the user's profile setup is incomplete.
class NutritionGoals {
  const NutritionGoals({
    required this.calorieGoal,
    required this.carbsGoalG,
    required this.proteinGoalG,
    required this.fatsGoalG,
  });

  final int calorieGoal;
  final int carbsGoalG;
  final int proteinGoalG;
  final int fatsGoalG;

  factory NutritionGoals.fromJson(Map<String, dynamic> json) => NutritionGoals(
        calorieGoal: (json['calorieGoal'] as num?)?.round() ?? 0,
        carbsGoalG: (json['carbsGoalG'] as num?)?.round() ?? 0,
        proteinGoalG: (json['proteinGoalG'] as num?)?.round() ?? 0,
        fatsGoalG: (json['fatsGoalG'] as num?)?.round() ?? 0,
      );
}

class NutritionTotals {
  const NutritionTotals({
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fats,
  });

  final double calories;
  final double protein;
  final double carbs;
  final double fats;

  factory NutritionTotals.fromJson(Map<String, dynamic> json) => NutritionTotals(
        calories: (json['calories'] as num?)?.toDouble() ?? 0,
        protein: (json['protein'] as num?)?.toDouble() ?? 0,
        carbs: (json['carbs'] as num?)?.toDouble() ?? 0,
        fats: (json['fats'] as num?)?.toDouble() ?? 0,
      );
}

/// The whole `GET /api/insights` payload: the cards plus the goal /
/// consumption context they were derived from.
class InsightsResult {
  const InsightsResult({
    required this.insights,
    required this.goals,
    required this.todayTotals,
  });

  final List<Insight> insights;
  final NutritionGoals? goals;
  final NutritionTotals todayTotals;

  bool get isSetupIncomplete => goals == null;

  factory InsightsResult.fromJson(Map<String, dynamic> json) {
    final list = json['insights'] as List<dynamic>? ?? const [];
    return InsightsResult(
      insights:
          list.map((e) => Insight.fromJson(e as Map<String, dynamic>)).toList(),
      goals: json['goals'] == null
          ? null
          : NutritionGoals.fromJson(json['goals'] as Map<String, dynamic>),
      todayTotals: NutritionTotals.fromJson(
        json['todayTotals'] as Map<String, dynamic>? ?? const {},
      ),
    );
  }
}
