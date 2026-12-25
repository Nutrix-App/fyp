import 'package:flutter_test/flutter_test.dart';
import 'package:nutrix/utils/barcode_confirm.dart';

void main() {
  group('isValidProductBarcode', () {
    test('real EAN-13, UPC-A and EAN-8 codes pass', () {
      expect(isValidProductBarcode('8964002345656'), isTrue); // Lay's French Cheese (Pakistan)
      expect(isValidProductBarcode('5000159484695'), isTrue);
      expect(isValidProductBarcode('036000291452'), isTrue); // UPC-A
      expect(isValidProductBarcode('96385074'), isTrue); // EAN-8
    });

    test('a misread (wrong check digit), letters or a wrong length fail', () {
      expect(isValidProductBarcode('8964002345657'), isFalse);
      expect(isValidProductBarcode('896400234565A'), isFalse);
      expect(isValidProductBarcode('12345'), isFalse);
      expect(isValidProductBarcode(''), isFalse);
    });
  });

  group('BarcodeConfirmer', () {
    final t0 = DateTime(2026, 12, 25, 12);
    Duration ms(int n) => Duration(milliseconds: n);

    test('needs the same code 3 times in a row', () {
      final c = BarcodeConfirmer();
      expect(c.add('8964002345656', t0), isNull);
      expect(c.progress, closeTo(1 / 3, 0.001));
      expect(c.add('8964002345656', t0.add(ms(250))), isNull);
      expect(c.add('8964002345656', t0.add(ms(500))), '8964002345656');
      expect(c.candidate, isNull, reason: 'resets after a confirmed code');
    });

    test('a different code starts the count again', () {
      final c = BarcodeConfirmer();
      c.add('8964002345656', t0);
      c.add('8964002345656', t0.add(ms(250)));
      expect(c.add('5000159484695', t0.add(ms(500))), isNull);
      expect(c.candidate, '5000159484695');
      expect(c.add('5000159484695', t0.add(ms(750))), isNull);
      expect(c.add('5000159484695', t0.add(ms(1000))), '5000159484695');
    });

    test('a long pause between reads starts the count again', () {
      final c = BarcodeConfirmer();
      c.add('8964002345656', t0);
      c.add('8964002345656', t0.add(ms(250)));
      expect(c.add('8964002345656', t0.add(ms(3000))), isNull);
      expect(c.progress, closeTo(1 / 3, 0.001));
    });
  });
}
