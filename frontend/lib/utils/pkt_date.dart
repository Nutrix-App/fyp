/// Pakistan Standard Time is a fixed UTC+5 offset with no DST — mirrors
/// backend/utils/pktDate.js so the History screen buckets meals into the
/// same PKT calendar days the backend itself groups by.
const _pktOffset = Duration(hours: 5);

const _weekdayLabels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
const _weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const _monthAbbreviations = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// The PKT calendar-day a UTC instant falls in, as a plain DateTime at
/// that day's PKT midnight (still tagged UTC internally — only used as an
/// opaque day-key, never displayed directly).
DateTime pktDayKey(DateTime utcInstant) {
  final pkt = utcInstant.toUtc().add(_pktOffset);
  return DateTime.utc(pkt.year, pkt.month, pkt.day);
}

/// Single-letter weekday label (M/T/W/T/F/S/S) for a PKT day-key.
String pktDayLabel(DateTime dayKey) => _weekdayLabels[dayKey.weekday - 1];

/// "Monday, May 15" style label for a PKT day-key.
String pktFullDateLabel(DateTime dayKey) =>
    '${_weekdayNames[dayKey.weekday - 1]}, ${_monthAbbreviations[dayKey.month - 1]} ${dayKey.day}';

/// "1:45 PM" — the PKT clock time of a UTC instant (when a meal was logged).
String pktTimeLabel(DateTime utcInstant) {
  final pkt = utcInstant.toUtc().add(_pktOffset);
  final hour12 = pkt.hour % 12 == 0 ? 12 : pkt.hour % 12;
  final minute = pkt.minute.toString().padLeft(2, '0');
  return '$hour12:$minute ${pkt.hour < 12 ? 'AM' : 'PM'}';
}

/// Today's PKT calendar-day, as a day-key comparable with [pktDayKey].
DateTime todayPktDayKey() => pktDayKey(DateTime.now().toUtc());
