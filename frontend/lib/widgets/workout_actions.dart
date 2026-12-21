import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/saved_exercise_progress.dart';
import '../providers/exercise_provider.dart';
import '../providers/profile_provider.dart';
import '../providers/workout_session_provider.dart';
import '../utils/monthly_plan.dart';
import '../utils/pkt_date.dart';
import 'exercise_save_feedback.dart';

/// What the timer needs to save one run of a workout: where to continue from
/// and what to call as sets are done.
class WorkoutRun {
  const WorkoutRun({this.doneSets = const {}, required this.onProgress, required this.onComplete, this.onFeedback});

  /// Sets already done, by exercise id.
  final Map<String, int> doneSets;

  /// After each set, and when the timer is closed early.
  final ValueChanged<SessionProgress> onProgress;

  /// Once, when everything is done.
  final ValueChanged<SessionProgress> onComplete;

  /// Only plan workouts are rated.
  final ValueChanged<WorkoutFeedback>? onFeedback;
}

/// Starts saving a run of a workout. Call it when the timer is opened.
///
/// Every finished set goes into the history straight away (time, calories,
/// exercises done). For a plan day ([planDay]) the sets are also remembered,
/// so closing the timer and starting again continues where it stopped; when
/// all are done the day is marked done. A plan day has one history entry per
/// date; practice from the library gets its own each time.
WorkoutRun beginWorkout(BuildContext context, {required String title, required String level, int? planDay}) {
  final exercises = context.read<ExerciseProvider>();
  final messenger = ScaffoldMessenger.of(context);
  final weightKg = context.read<ProfileProvider>().profile.weightKg;
  final now = DateTime.now();
  final id = planDay == null
      ? 'practice-${now.microsecondsSinceEpoch}'
      : 'plan-$planDay-${pktDayKey(now).millisecondsSinceEpoch}';
  // What this entry already held before this run.
  final before = exercises.workouts.where((w) => w.workoutId == id).firstOrNull;

  void warnIfNotSaved(Future<bool> saving) {
    saving.then((saved) {
      if (saved || !messenger.mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text(exerciseSaveFailedMessage)));
    });
  }

  void record(SessionProgress done, {required bool complete}) {
    final setsDone = (before?.setsDone ?? 0) + done.newSets;
    if (setsDone == 0) return; // nothing done, nothing to remember
    final seconds = (before?.seconds ?? 0) + done.seconds;
    final minutes = (seconds / 60).ceil().clamp(1, 240);
    warnIfNotSaved(
      exercises.saveWorkout(
        SavedWorkout(
          workoutId: id,
          planDay: planDay,
          title: title,
          minutes: minutes,
          kcal: estimatedKcal(planLevelFor(level), minutes, weightKg),
          exerciseCount: (before?.exerciseCount ?? 0) + done.newExercises,
          setsDone: setsDone,
          seconds: seconds,
          complete: complete || (before?.complete ?? false),
          completedAt: DateTime.now().toUtc(),
        ),
      ),
    );
  }

  return WorkoutRun(
    doneSets: planDay == null ? const {} : exercises.setsDoneOn(planDay),
    onProgress: (done) {
      record(done, complete: false);
      if (planDay != null && !exercises.monthlyCompleted.contains(planDay)) {
        warnIfNotSaved(exercises.savePartialDay(planDay, done.sets));
      }
    },
    onComplete: (done) {
      record(done, complete: true);
      if (planDay != null) warnIfNotSaved(exercises.completeMonthlyDay(planDay));
    },
    onFeedback: planDay == null ? null : (feedback) => warnIfNotSaved(exercises.giveFeedback(feedback)),
  );
}
