import 'package:speech_to_text/speech_to_text.dart';

/// Speech-to-text for NutriBot's mic button: the words you say appear in the
/// message box, and you send them like typed text. An interface so widget
/// tests can use a fake (the real one needs the phone's speech service).
abstract class VoiceInput {
  /// Starts listening in Urdu or English. [onText] gets the words so far
  /// ([done] true for the last ones); [onStopped] runs when listening ends
  /// by itself. Returns false when the microphone or speech recognition is
  /// not available (permission refused, or not supported here).
  Future<bool> start({
    required bool urdu,
    required void Function(String text, bool done) onText,
    required void Function() onStopped,
  });

  Future<void> stop();
}

class SpeechVoiceInput implements VoiceInput {
  final SpeechToText _speech = SpeechToText();
  bool _ready = false;
  void Function()? _onStopped;

  @override
  Future<bool> start({
    required bool urdu,
    required void Function(String text, bool done) onText,
    required void Function() onStopped,
  }) async {
    _onStopped = onStopped;
    try {
      if (!_ready) {
        _ready = await _speech.initialize(
          onError: (_) => _onStopped?.call(),
          onStatus: (status) {
            if (status == SpeechToText.doneStatus || status == SpeechToText.notListeningStatus) {
              _onStopped?.call();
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
          listenFor: const Duration(seconds: 30),
          pauseFor: const Duration(seconds: 3),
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
