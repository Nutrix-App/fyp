import 'package:nutrix/models/saved_exercise_progress.dart';
import 'package:nutrix/services/auth_service.dart' show AuthException;
import 'package:nutrix/services/exercise_service.dart';

/// In-memory stand-in for the `/api/exercise` backend. Set [failWrites] /
/// [failReads] to simulate a lost connection.
class FakeExerciseService extends ExerciseService {
  FakeExerciseService({SavedExerciseProgress? initial}) : _state = initial ?? const SavedExerciseProgress();

  SavedExerciseProgress _state;
  SavedExerciseProgress get state => _state;

  bool failWrites = false;
  bool failReads = false;
  int writes = 0;
  int reads = 0;
  final List<String> tokensSeen = [];

  static const _offline = AuthException('Could not connect to the server. Check your connection and try again.');

  SavedExerciseProgress _write(String token, SavedExerciseProgress Function(SavedExerciseProgress s) change) {
    tokensSeen.add(token);
    if (failWrites) throw _offline;
    writes += 1;
    _state = change(_state);
    return _state;
  }

  @override
  Future<SavedExerciseProgress> getProgress({required String token}) async {
    tokensSeen.add(token);
    if (failReads) throw _offline;
    reads += 1;
    return _state;
  }

  @override
  Future<SavedExerciseProgress> saveMonthlyPlan({required String token, required SavedMonthlyPlan plan}) async =>
      _write(token, (s) => SavedExerciseProgress(monthlyPlan: plan, workouts: s.workouts));

  @override
  Future<SavedExerciseProgress> addWorkout({required String token, required SavedWorkout workout}) async =>
      _write(token, (s) => SavedExerciseProgress(
        monthlyPlan: s.monthlyPlan,
        workouts: [...s.workouts.where((w) => w.workoutId != workout.workoutId), workout],
      ));
}
