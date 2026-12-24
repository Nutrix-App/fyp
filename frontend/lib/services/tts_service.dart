/// Spoken cues from the workout session (start, cheering, countdown, end).
///
/// The app itself no longer speaks them: the coach is a recorded track
/// (see `workout_audio.dart`). Tests pass a fake to check when each cue
/// comes.
abstract class TtsService {
  Future<void> speak(String text);
  Future<void> stop();
}
