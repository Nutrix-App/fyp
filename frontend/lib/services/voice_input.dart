import 'package:speech_to_text/speech_to_text.dart';
import 'package:speech_to_text/speech_recognition_result.dart' show ResultType;

/// Speech-to-text for NutriBot's mic button: the words you say appear in the
/// message box, and you send them like typed text. An interface so widget
/// tests can use a fake (the real one needs the phone's speech service).
abstract class VoiceInput {
  /// Starts listening in Urdu or English. [onText] gets the words of the
  /// piece of speech being heard ([done] true once that piece is finished:
  /// the words after it may come as a new piece, without the earlier ones;
  /// [DictationJoiner] puts the pieces together); [onStopped] runs when the phone stops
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
        // Android sends a long dictation in pieces: a piece ends with an
        // "intermediate" result, and the next results hold only the new words.
        onResult: (result) => onText(
          result.recognizedWords,
          result.finalResult || result.resultTypeValue == ResultType.intermediate,
        ),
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

/// Puts what the mic heard together into one message.
///
/// Phones send a long dictation in pieces: after a pause the recognizer may
/// start again with only the new words (a new run after it stopped, or a new
/// piece inside the same run). Each result of a piece replaces the earlier
/// results of that piece (they are corrections); a new piece is added after
/// the pieces before it, so the start of a long message is never lost.
class DictationJoiner {
  DictationJoiner([String prefix = '']) : _committed = prefix.trim();

  String _committed; // finished pieces (and what was in the box before)
  String _current = ''; // the piece being heard
  bool _currentDone = false;
  String _lastPiece = '';

  /// The whole message so far.
  String get text => _join(_committed, _current);

  /// The phone starts listening again: what was heard so far stays.
  void startRun() => _commit();

  /// The words of the piece being heard; [done] once the phone says it ended.
  void add(String words, {required bool done}) {
    var piece = words.trim();
    if (piece.isEmpty) return;
    if (_current.isNotEmpty && _isNewPiece(piece)) _commit();
    if (_current.isEmpty) piece = _withoutRepeat(piece);
    if (piece.isEmpty) return;
    _current = piece;
    _currentDone = done;
  }

  /// A new piece, not a better version of the one being heard: the piece had
  /// ended and these words don't carry it on, or they are much shorter and
  /// begin differently (a recognizer that restarted without saying so).
  bool _isNewPiece(String piece) {
    final now = _words(_current);
    final next = _words(piece);
    final carriesOn = _startsWith(next, now);
    if (_currentDone) return !carriesOn;
    if (carriesOn || next.isEmpty || now.isEmpty) return false;
    return next.first != now.first && next.length * 10 < now.length * 6;
  }

  /// Some recognizers repeat the piece before when they start again.
  String _withoutRepeat(String piece) {
    final last = _words(_lastPiece);
    final next = piece.split(RegExp(r'\s+'));
    if (last.isEmpty || !_startsWith(_words(piece), last)) return piece;
    return next.skip(last.length).join(' ');
  }

  void _commit() {
    if (_current.isEmpty) return;
    _committed = _join(_committed, _current);
    _lastPiece = _current;
    _current = '';
    _currentDone = false;
  }

  static String _join(String a, String b) => a.isEmpty ? b : (b.isEmpty ? a : '$a $b');

  static List<String> _words(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r"[^\p{L}\p{N}\s']", unicode: true), ' ')
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();

  static bool _startsWith(List<String> words, List<String> prefix) {
    if (prefix.length > words.length) return false;
    for (var i = 0; i < prefix.length; i++) {
      if (words[i] != prefix[i]) return false;
    }
    return true;
  }
}
