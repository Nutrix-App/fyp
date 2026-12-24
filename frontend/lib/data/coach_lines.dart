/// The cues of a workout session (start, cheering halfway through a set,
/// countdown, rest, next, end), passed to a [TtsService] when one is given.
/// The app's real coach is the recorded track (`workout_audio.dart`); these
/// keep the cue timing testable.
class CoachLine {
  const CoachLine(this.id, this.english, this.romanUrdu);

  /// File name of its recording (without `.mp3`).
  final String id;
  final String english;
  final String romanUrdu;
}

class CoachLines {
  CoachLines._();

  static const start = CoachLine('start', "Get ready! Let's do this.", 'Chalo, tayyar ho jao! Shuru karte hain.');
  static const go = CoachLine('go', 'Go!', 'Shuru!');
  static const rest = CoachLine('rest', 'Great job! Take a short rest.', 'Shabash! Ab thora sa aaram karo.');
  /// The phone's voice adds the exercise's name ("Next up: Squats"); the
  /// recording can't, so it says "next exercise".
  static const nextUp = CoachLine('next', 'Next up', 'Agli exercise, tayyar ho jao.');
  static const finish = CoachLine(
    'finish',
    'Amazing work! Workout complete. Well done!',
    'Shabash! Workout mukammal. Aap ne kamaal kar diya!',
  );

  /// Said halfway through a set; a different one each set.
  static const motivation = [
    CoachLine('push1', 'Halfway there, keep pushing!', 'Aadha ho gaya, lage raho!'),
    CoachLine('push2', "You're doing great, don't stop!", 'Bohat acha kar rahe ho, rukna nahi!'),
    CoachLine('push3', 'Stay strong, keep breathing!', 'Himmat rakho, saans lete raho!'),
    CoachLine('push4', 'Nice form, keep it up!', 'Zabardast, isi tarah karte raho!'),
    CoachLine('push5', 'Almost there, you can do it!', 'Bas thora sa aur, aap kar sakte ho!'),
  ];

  /// The last five seconds of each interval.
  static const countdown = {
    5: CoachLine('count5', '5', 'Paanch'),
    4: CoachLine('count4', '4', 'Chaar'),
    3: CoachLine('count3', '3', 'Teen'),
    2: CoachLine('count2', '2', 'Do'),
    1: CoachLine('count1', '1', 'Ek'),
  };

  static List<CoachLine> get all => [start, go, ...motivation, ...countdown.values, rest, nextUp, finish];

  /// The line whose English is [text], if any.
  static CoachLine? byEnglish(String text) {
    if (text.startsWith(nextUp.english)) return nextUp;
    for (final line in all) {
      if (line.english == text) return line;
    }
    return null;
  }
}
