// Date of birth is a calendar date (no time, no timezone): stored as UTC
// midnight of that date and sent to the app as "YYYY-MM-DD". "Today" is
// the PKT calendar day, like the rest of the app.
const { todayInPkt } = require('./pktDate');

const DATE_ONLY_RE = /^(\d{4})-(\d{2})-(\d{2})$/;

/// "YYYY-MM-DD" -> Date at UTC midnight, or null if it isn't a real date
/// (e.g. 2001-02-30).
const parseDateOnly = (value) => {
  const m = typeof value === 'string' ? DATE_ONLY_RE.exec(value) : null;
  if (!m) return null;
  const [year, month, day] = [Number(m[1]), Number(m[2]), Number(m[3])];
  const date = new Date(Date.UTC(year, month - 1, day));
  if (date.getUTCFullYear() !== year || date.getUTCMonth() !== month - 1 || date.getUTCDate() !== day) return null;
  return date;
};

const toDateOnlyString = (date) => (date ? date.toISOString().slice(0, 10) : null);

/// Whole years from [dob] to [today] ("YYYY-MM-DD", default: today in PKT).
const ageFromDob = (dob, today = todayInPkt()) => {
  const [y, m, d] = today.split('-').map(Number);
  let age = y - dob.getUTCFullYear();
  const beforeBirthday = m < dob.getUTCMonth() + 1 || (m === dob.getUTCMonth() + 1 && d < dob.getUTCDate());
  if (beforeBirthday) age -= 1;
  return age;
};

/// The age to use everywhere: from the date of birth when the user gave
/// one (so it stays right every year), otherwise the age typed at setup.
const effectiveAge = (user) => (user && user.dateOfBirth ? ageFromDob(user.dateOfBirth) : (user?.age ?? null));

/// Error message for a date of birth, or null if it's fine. Same 1-120
/// age range Setup always used for the typed age.
const dateOfBirthError = (value, today = todayInPkt()) => {
  const dob = parseDateOnly(value);
  if (!dob) return 'dateOfBirth must be a real date in YYYY-MM-DD format';
  if (toDateOnlyString(dob) > today) return 'Date of birth cannot be in the future';
  const age = ageFromDob(dob, today);
  if (age < 1 || age > 120) return 'Age from date of birth must be between 1 and 120';
  return null;
};

/// NutriX is for adults only (Gemini's terms need 18+ users). Used when a
/// new account's Setup sends a date of birth; existing accounts keep working.
const MIN_SIGNUP_AGE = 18;
const adultDateOfBirthError = (value, today = todayInPkt()) => {
  const error = dateOfBirthError(value, today);
  if (error) return error;
  if (ageFromDob(parseDateOnly(value), today) < MIN_SIGNUP_AGE) {
    return `NutriX is for people aged ${MIN_SIGNUP_AGE} and older`;
  }
  return null;
};

module.exports = {
  parseDateOnly,
  toDateOnlyString,
  ageFromDob,
  effectiveAge,
  dateOfBirthError,
  adultDateOfBirthError,
  MIN_SIGNUP_AGE,
};
