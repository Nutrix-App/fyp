/// Date-of-birth helpers. A date of birth is a calendar date only; these
/// work on year/month/day and ignore the time of day.
library;

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// Same 1-120 range Setup always used for the typed age.
const minAgeYears = 1;

/// NutriX is for adults only (Gemini's terms need 18+ users). Checked when a
/// new account is set up; existing accounts keep working.
const minSignupAgeYears = 18;
const maxAgeYears = 120;

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Whole years from [dob] to [today]. A 29 February birthday counts from
/// 1 March in years without one (same rule as the backend's utils/age.js).
int ageOn(DateTime dob, DateTime today) {
  var age = today.year - dob.year;
  final beforeBirthday = today.month < dob.month || (today.month == dob.month && today.day < dob.day);
  if (beforeBirthday) age -= 1;
  return age;
}

bool _isLeapYear(int y) => (y % 4 == 0 && y % 100 != 0) || y % 400 == 0;

/// The (month, day) the birthday is celebrated in [year] — 29 February
/// moves to 28 February when [year] has no 29th.
(int, int) birthdayInYear(DateTime dob, int year) =>
    dob.month == 2 && dob.day == 29 && !_isLeapYear(year) ? (2, 28) : (dob.month, dob.day);

bool isBirthdayOn(DateTime dob, DateTime day) {
  final (month, d) = birthdayInYear(dob, day.year);
  return day.month == month && day.day == d;
}

/// Error for a picked date of birth, or null if it's fine.
String? dateOfBirthError(DateTime? dob, DateTime today) {
  if (dob == null) return 'Date of birth is required';
  if (dateOnly(dob).isAfter(dateOnly(today))) return 'Date of birth cannot be in the future';
  final age = ageOn(dob, today);
  if (age < minAgeYears || age > maxAgeYears) return 'Enter a date of birth for an age between 1 and 120';
  return null;
}

/// Setup-only: a new account must be 18 or older.
String? signupAgeError(DateTime? dob, DateTime today) {
  final error = dateOfBirthError(dob, today);
  if (error != null) return error;
  if (ageOn(dob!, today) < minSignupAgeYears) return 'NutriX is for people aged 18 and older';
  return null;
}

/// "14 Dec 2000".
String formatDateOfBirth(DateTime dob) => '${dob.day} ${_months[dob.month - 1]} ${dob.year}';

/// "2000-12-14", what the backend takes.
String toDateOnlyString(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Parses the backend's "YYYY-MM-DD" (null if absent or malformed).
DateTime? parseDateOnly(Object? value) {
  if (value is! String) return null;
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
  if (m == null) return null;
  return DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
}

/// Hour of the day the birthday wish is shown.
const birthdayWishHour = 9;

/// When the next birthday wish is due: [birthdayWishHour]:00 on the next
/// birthday after [now] (today, if today is the birthday and it's not 9 yet).
DateTime nextBirthdayWishAt(DateTime dob, DateTime now) {
  for (var year = now.year; ; year++) {
    final (month, day) = birthdayInYear(dob, year);
    final at = DateTime(year, month, day, birthdayWishHour);
    if (at.isAfter(now)) return at;
  }
}

/// True for a 29 February birthday — its date changes between years, so
/// it can't be a plain yearly-repeating notification.
bool isLeapDayBirthday(DateTime dob) => dob.month == 2 && dob.day == 29;

/// First name for greetings ("Scheeza Ahmad" -> "Scheeza").
String firstNameOf(String name) {
  final parts = name.trim().split(RegExp(r'\s+'));
  return parts.first;
}
