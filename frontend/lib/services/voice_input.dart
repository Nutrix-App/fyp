import 'package:speech_to_text/speech_to_text.dart';

/// Speech-to-text for NutriBot's mic button: the words you say appear in the
/// message box, and you send them like typed text. An interface so widget
/// tests can use a fake (the real one needs the phone's speech service).
abstract class VoiceInput {
  /// Starts listening in Urdu or English. [onText] gets the words so far
  /// ([done] true for the last ones); [onStopped] runs when the phone stops
  /// listening by itself: [canResume] is true for a pause in speech (the chat
  /// starts listening again), false for a real problem (no permission, no
  /// microphone). Returns false when the microphone or speech recognition is
  /// not available (permission refused, or not supported here).
  Future<bool> start({
    required bool urdu,
    required void Function(String text, bool done) onText,
    required void Function(bool canResume) onStopped,
  });

  Future<void> stop();
}

/// Errors after which listening again would only fail again. Everything else
/// (no speech heard, a pause, a busy recognizer) is a normal stop: Android
/// reports even "no speech" as a permanent error, so the flag can't be used.
const _hardErrors = {
  'error_permission',
  'error_insufficient_permissions',
  'error_audio_error',
  'error_language_not_supported',
  'error_language_unavailable',
  // Chrome / web
  'not-allowed',
  'service-not-allowed',
  'audio-capture',
  'language-not-supported',
};

class SpeechVoiceInput implements VoiceInput {
  final SpeechToText _speech = SpeechToText();
  bool _ready = false;
  bool _hardError = false;
  void Function(bool canResume)? _onStopped;

  @override
  Future<bool> start({
    required bool urdu,
    required void Function(String text, bool done) onText,
    required void Function(bool canResume) onStopped,
  }) async {
    _onStopped = onStopped;
    _hardError = false;
    try {
      if (!_ready) {
        _ready = await _speech.initialize(
          onError: (error) {
            _hardError = _hardErrors.contains(error.errorMsg);
            _onStopped?.call(!_hardError);
          },
          onStatus: (status) {
            if (status == SpeechToText.doneStatus || status == SpeechToText.notListeningStatus) {
              _onStopped?.call(!_hardError);
            }
          },
        );
      }
      if (!_ready) return false;

      // The phone's own Urdu or English, if it has one (names differ: ur_PK, ur-PK...).
      final wanted = urdu ? 'ur' : 'en';
      String? localeId;
      for (final locale in await _speech.locales()) {
        if (locale.localeId.toLowerCase().startsWith(wanted)) {
          localeId = locale.localeId;
          break;
        }
      }

      await _speech.listen(
        onResult: (result) => onText(result.recognizedWords, result.finalResult),
        listenOptions: SpeechListenOptions(
          partialResults: true,
          listenMode: ListenMode.dictation,
          localeId: localeId,
          // Long limits: the chat itself decides when to stop (when you tap
          // the mic or send). The phone may still stop on its own after a
          // silence; the chat then starts listening again.
          listenFor: const Duration(minutes: 2),
          pauseFor: const Duration(seconds: 20),
        ),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _speech.stop();
    } catch (_) {}
  }
}
