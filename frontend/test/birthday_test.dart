import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/utils/birthday.dart';

void main() {
  group('ageOn', () {
    test('counts whole years, one less before the birthday', () {
      final dob = DateTime(2000, 6, 15);
      expect(ageOn(dob, DateTime(2026, 6, 14)), 25);
      expect(ageOn(dob, DateTime(2026, 6, 15)), 26);
      expect(ageOn(dob, DateTime(2026, 12, 14)), 26);
    });

    test('a 29 Feb birthday counts from 1 Mar in other years (same as the backend)', () {
      final dob = DateTime(2004, 2, 29);
      expect(ageOn(dob, DateTime(2025, 2, 28)), 20);
      expect(ageOn(dob, DateTime(2025, 3, 1)), 21);
      expect(ageOn(dob, DateTime(2028, 2, 29)), 24);
    });
  });

  group('birthday dates', () {
    test('isBirthdayOn matches month and day of any year', () {
      final dob = DateTime(1999, 12, 14);
      expect(isBirthdayOn(dob, DateTime(2026, 12, 14, 18)), isTrue);
      expect(isBirthdayOn(dob, DateTime(2026, 12, 15)), isFalse);
    });

    test('a 29 Feb birthday is celebrated on 28 Feb in non-leap years', () {
      final dob = DateTime(2004, 2, 29);
      expect(isBirthdayOn(dob, DateTime(2027, 2, 28)), isTrue);
      expect(isBirthdayOn(dob, DateTime(2028, 2, 28)), isFalse);
      expect(isBirthdayOn(dob, DateTime(2028, 2, 29)), isTrue);
      expect(isLeapDayBirthday(dob), isTrue);
      expect(isLeapDayBirthday(DateTime(2004, 3, 1)), isFalse);
    });

    test('nextBirthdayWishAt is 9:00 on the next birthday', () {
      final dob = DateTime(2000, 12, 14);
      expect(nextBirthdayWishAt(dob, DateTime(2026, 12, 14, 8)), DateTime(2026, 12, 14, 9));
      expect(nextBirthdayWishAt(dob, DateTime(2026, 12, 14, 10)), DateTime(2027, 12, 14, 9));
      expect(nextBirthdayWishAt(dob, DateTime(2026, 1, 1)), DateTime(2026, 12, 14, 9));
      expect(nextBirthdayWishAt(DateTime(2004, 2, 29), DateTime(2026, 3, 1)), DateTime(2027, 2, 28, 9));
    });
  });

  group('dateOfBirthError', () {
    final today = DateTime(2026, 12, 14);

    test('requires a date, rejects the future and ages outside 1-120', () {
      expect(dateOfBirthError(null, today), 'Date of birth is required');
      expect(dateOfBirthError(DateTime(2026, 12, 15), today), 'Date of birth cannot be in the future');
      expect(dateOfBirthError(DateTime(2026, 6, 1), today), 'Enter a date of birth for an age between 1 and 120');
      expect(dateOfBirthError(DateTime(1900, 1, 1), today), 'Enter a date of birth for an age between 1 and 120');
    });

    test('accepts a normal date of birth', () {
      expect(dateOfBirthError(DateTime(2000, 12, 14), today), isNull);
      expect(dateOfBirthError(DateTime(2025, 12, 14), today), isNull); // exactly 1
    });
  });

  test('format / parse round trip and first name', () {
    expect(formatDateOfBirth(DateTime(2000, 12, 4)), '4 Dec 2000');
    expect(toDateOnlyString(DateTime(2000, 1, 4)), '2000-01-04');
    expect(parseDateOnly('2000-01-04'), DateTime(2000, 1, 4));
    expect(parseDateOnly('2000-1-4'), isNull);
    expect(parseDateOnly(null), isNull);
    expect(firstNameOf('  Scheeza   Ahmad '), 'Scheeza');
  });
}
