import 'dart:async';

import 'package:audioplayers/audioplayers.dart';

import '../data/exercise_motion.dart';
import '../providers/workout_session_provider.dart' show CoachCue;

/// The music loop that plays under the whole workout (a 24 s, 120 bpm stretch
/// of the user's music track, repeated; see tool/coach_audio).
const String workoutBedAsset = 'audio/workout_bed.mp3';

/// The voice the coach speaks in: the male figure gets the male coach, the
/// female figure the female coach.
String coachVoiceFolder(MotionFigure figure) => figure == MotionFigure.male ? 'male' : 'female';

/// The clip (under `assets/`) for [cue] in [figure]'s coach voice.
String coachClipAsset(MotionFigure figure, CoachCue cue) {
  final name = switch (cue) {
    CoachCue.go => 'go',
    CoachCue.rhythm => 'rhythm',
    CoachCue.halfway => 'halfway',
    CoachCue.lastStretch => 'last_stretch',
    CoachCue.five => 'five',
    CoachCue.four => 'four',
    CoachCue.three => 'three',
    CoachCue.two => 'two',
    CoachCue.one => 'one',
    CoachCue.rest => 'rest',
  };
  return 'audio/coach/${coachVoiceFolder(figure)}/$name.mp3';
}

/// The music takes the phone's audio focus, so another app's music pauses
/// when a workout starts.
final AudioContext workoutMusicContext = AudioContextConfig(focus: AudioContextConfigFocus.gain).build();

/// The coach's lines play over the music without asking for the audio focus.
/// On Android a player that asks for focus makes our own music player stop
/// for good, so with the default focus the music went quiet at the coach's
/// first line and never came back (only the music inside the voice clips was
/// left).
final AudioContext coachVoiceContext = AudioContextConfig(
  focus: AudioContextConfigFocus.mixWithOthers,
).build();

/// What plays during a workout: music, and the coach's lines on cue.
abstract class WorkoutMusic {
  Future<void> start();
  Future<void> pause();
  Future<void> resume();
  Future<void> stop();
  Future<void> dispose();

  /// Says [cue] now.
  Future<void> cue(CoachCue cue);

  /// The workout is over: the music ends, a line already playing finishes.
  Future<void> finish();
}

/// The recorded coach: the music loop underneath, and the coach's clip for
/// each cue on top. While the coach speaks the music dips, as it does in the
/// original recording.
class RecordedWorkoutCoach implements WorkoutMusic {
  RecordedWorkoutCoach({required this.figure});

  final MotionFigure figure;

  /// Music level, and its level while the coach speaks.
  static const double musicVolume = 0.5;
  static const double musicUnderVoice = 0.28;
  static const double voiceVolume = 1.0;

  AudioPlayer? _bed;
  final Map<CoachCue, AudioPlayer> _voices = {};
  AudioPlayer? _speaking;
  final List<StreamSubscription<void>> _subs = [];
  bool _stopped = false;

  @override
  Future<void> start() async {
    _stopped = false;
    try {
      final bed = _bed ??= AudioPlayer();
      await bed.setAudioContext(workoutMusicContext);
      await bed.setReleaseMode(ReleaseMode.loop);
      await bed.play(AssetSource(workoutBedAsset), volume: musicVolume);
    } catch (_) {
      // No sound is better than a broken workout.
    }
    // Load every line now so each one starts on its second, without a delay.
    for (final cue in CoachCue.values) {
      if (_voices.containsKey(cue)) continue;
      try {
        final player = AudioPlayer();
        _voices[cue] = player;
        await player.setAudioContext(coachVoiceContext);
        await player.setReleaseMode(ReleaseMode.stop);
        await player.setVolume(voiceVolume);
        _subs.add(player.onPlayerComplete.listen((_) => _voiceEnded(player)));
        await player.setSource(AssetSource(coachClipAsset(figure, cue)));
      } catch (_) {}
    }
  }

  void _voiceEnded(AudioPlayer player) {
    if (!identical(_speaking, player)) return;
    _speaking = null;
    if (!_stopped) _setBed(musicVolume);
  }

  Future<void> _setBed(double volume) async {
    try {
      await _bed?.setVolume(volume);
    } catch (_) {}
  }

  @override
  Future<void> cue(CoachCue cue) async {
    if (_stopped) return;
    final player = _voices[cue];
    if (player == null) return;
    try {
      // A new line cuts off one still playing.
      final previous = _speaking;
      if (previous != null && !identical(previous, player)) await previous.stop();
      _speaking = player;
      await _setBed(musicUnderVoice);
      await player.seek(Duration.zero);
      await player.resume();
    } catch (_) {}
  }

  @override
  Future<void> pause() async {
    try {
      await _bed?.pause();
      await _speaking?.pause();
    } catch (_) {}
  }

  @override
  Future<void> resume() async {
    try {
      await _bed?.resume();
      await _speaking?.resume();
    } catch (_) {}
  }

  @override
  Future<void> finish() async {
    try {
      await _bed?.stop();
    } catch (_) {}
  }

  @override
  Future<void> stop() async {
    _stopped = true;
    _speaking = null;
    try {
      await _bed?.stop();
      for (final player in _voices.values) {
        await player.stop();
      }
    } catch (_) {}
  }

  @override
  Future<void> dispose() async {
    _stopped = true;
    for (final sub in _subs) {
      await sub.cancel();
    }
    _subs.clear();
    try {
      await _bed?.dispose();
      for (final player in _voices.values) {
        await player.dispose();
      }
    } catch (_) {}
    _bed = null;
    _voices.clear();
  }
}
