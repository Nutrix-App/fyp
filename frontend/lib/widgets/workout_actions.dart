import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/saved_exercise_progress.dart';
import '../providers/exercise_provider.dart';
import '../providers/profile_provider.dart';
import '../utils/monthly_plan.dart';
import 'exercise_save_feedback.dart';

/// What happens when a workout is finished: it is saved to the history and,
/// for a plan day, the day is marked done and the user can rate it.
///
/// Build it when the workout is opened and pass [onComplete] / [onFeedback]
/// to the timer.
class WorkoutActions {
  WorkoutActions._(this._exercises, this._messenger, this._weightKg, this._title, this._count, this._level, this.planDay);

  factory WorkoutActions.of(
    BuildContext context, {
    required String title,
    required int exerciseCount,
    required String level,
    int? planDay,
  }) => WorkoutActions._(
    context.read<ExerciseProvider>(),
    ScaffoldMessenger.of(context),
    context.read<ProfileProvider>().profile.weightKg,
    title,
    exerciseCount,
    level,
    planDay,
  );

  final ExerciseProvider _exercises;
  final ScaffoldMessengerState _messenger;
  final double _weightKg;
  final String _title;
  final int _count;
  final String _level;

  /// Null for practice from the library.
  final int? planDay;

  void _warnIfNotSaved(Future<bool> saving) {
    saving.then((saved) {
      if (saved || !_messenger.mounted) return;
      _messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text(exerciseSaveFailedMessage)));
    });
  }

  void onComplete(int seconds) {
    final minutes = (seconds / 60).ceil().clamp(1, 240);
    _warnIfNotSaved(
      _exercises.finishWorkout(
        SavedWorkout(
          workoutId: DateTime.now().microsecondsSinceEpoch.toString(),
          planDay: planDay,
          title: _title,
          minutes: minutes,
          kcal: estimatedKcal(planLevelFor(_level), minutes, _weightKg),
          exerciseCount: _count,
          completedAt: DateTime.now().toUtc(),
        ),
      ),
    );
  }

  /// Only plan workouts are rated.
  ValueChanged<WorkoutFeedback>? get onFeedback =>
      planDay == null ? null : (feedback) => _warnIfNotSaved(_exercises.giveFeedback(feedback));
}
