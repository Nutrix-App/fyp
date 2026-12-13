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
  Future<SavedExerciseProgress> startChallenge({required String token, required String challengeId}) async =>
      _write(token, (s) {
        if (s.challenges.any((c) => c.challengeId == challengeId)) return s;
        return _with(s, challenges: [
          ...s.challenges,
          SavedChallenge(challengeId: challengeId, startedAt: DateTime.utc(2026, 12, 1), completedDays: const {}),
        ]);
      });

  @override
  Future<SavedExerciseProgress> completeChallengeDay({
    required String token,
    required String challengeId,
    required int day,
  }) async => _write(token, (s) {
    final existing = s.challenges.where((c) => c.challengeId == challengeId).firstOrNull;
    final updated = SavedChallenge(
      challengeId: challengeId,
      startedAt: existing?.startedAt ?? DateTime.utc(2026, 12, 1),
      completedDays: {...?existing?.completedDays, day},
    );
    return _with(s, challenges: [...s.challenges.where((c) => c.challengeId != challengeId), updated]);
  });

  @override
  Future<SavedExerciseProgress> saveCustomPlan({required String token, required SavedCustomPlan plan}) async =>
      _write(token, (s) => _with(s, customPlans: [...s.customPlans.where((p) => p.planId != plan.planId), plan]));

  @override
  Future<SavedExerciseProgress> deleteCustomPlan({required String token, required String planId}) async =>
      _write(token, (s) => _with(s, customPlans: s.customPlans.where((p) => p.planId != planId).toList()));

  @override
  Future<SavedExerciseProgress> saveMonthlyPlan({required String token, required SavedMonthlyPlan plan}) async =>
      _write(token, (s) => _with(s, monthlyPlan: plan));

  static SavedExerciseProgress _with(
    SavedExerciseProgress s, {
    List<SavedChallenge>? challenges,
    List<SavedCustomPlan>? customPlans,
    SavedMonthlyPlan? monthlyPlan,
  }) => SavedExerciseProgress(
    challenges: challenges ?? s.challenges,
    customPlans: customPlans ?? s.customPlans,
    monthlyPlan: monthlyPlan ?? s.monthlyPlan,
  );
}
