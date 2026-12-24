import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/services/voice_input.dart';

void main() {
  group('DictationJoiner', () {
    test('results of one piece replace each other (they are corrections)', () {
      final j = DictationJoiner()
        ..add('lunch main', done: false)
        ..add('lunch mein 2 roti', done: false)
        ..add('lunch mein 2 roti aur daal', done: true);
      expect(j.text, 'lunch mein 2 roti aur daal');
    });

    test('Android: after a finished piece, the next words are added, not put in its place', () {
      final j = DictationJoiner()
        ..add('aaj lunch mein maine', done: false)
        ..add('aaj lunch mein maine biryani khayi', done: true) // the piece ends
        ..add('aur', done: false) // only the new words come now
        ..add('aur do gulab jamun', done: false)
        ..add('aur do gulab jamun bhi', done: true)
        ..add('dinner mein daal', done: true);
      expect(j.text, 'aaj lunch mein maine biryani khayi aur do gulab jamun bhi dinner mein daal');
    });

    test('a finished piece that the next result carries on is replaced, not repeated', () {
      final j = DictationJoiner()
        ..add('lunch mein biryani', done: true)
        ..add('lunch mein biryani aur raita', done: false);
      expect(j.text, 'lunch mein biryani aur raita');
    });

    test('a recognizer that starts again without saying so: the start is kept', () {
      final j = DictationJoiner()
        ..add('mera aaj ka lunch bohat heavy tha biryani aur korma', done: false)
        ..add('raita bhi', done: false);
      expect(j.text, 'mera aaj ka lunch bohat heavy tha biryani aur korma raita bhi');
    });

    test('a new run (the phone listened again after a pause) adds to what was heard', () {
      final j = DictationJoiner('Hi')..add('lunch mein biryani', done: true);
      j.startRun();
      j.add('aur raita', done: false);
      expect(j.text, 'Hi lunch mein biryani aur raita');
    });

    test('a run that repeats the piece before does not write it twice', () {
      final j = DictationJoiner()..add('lunch mein biryani', done: true);
      j.startRun();
      j.add('Lunch mein biryani aur raita', done: false);
      expect(j.text, 'lunch mein biryani aur raita');
    });

    test('empty results change nothing', () {
      final j = DictationJoiner('2 roti')
        ..add('', done: false)
        ..add('   ', done: true);
      expect(j.text, '2 roti');
    });
  });
}
