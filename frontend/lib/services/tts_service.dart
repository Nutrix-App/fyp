import 'package:flutter_tts/flutter_tts.dart';

/// Abstraction over text-to-speech — lets [WorkoutSessionProvider] be unit
/// tested without touching the real `flutter_tts` platform channel (not
/// available under `flutter test`), same injectable-interface pattern as
/// [TokenStorage].
abstract class TtsService {
  Future<void> speak(String text);
  Future<void> stop();
}

class RealTtsService implements TtsService {
  final FlutterTts _tts = FlutterTts();

  @override
  Future<void> speak(String text) async {
    // Stop first so overlapping cues (e.g. a countdown tick firing before
    // the previous phrase finished) don't queue up and speak late.
    await _tts.stop();
    await _tts.speak(text);
  }

  @override
  Future<void> stop() => _tts.stop();
}
