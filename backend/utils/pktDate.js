// Meal logs need to bucket by "calendar day" the way a Pakistan-based user
// experiences it, not by UTC's day boundary (which would put anything
// logged after 7pm PKT into "tomorrow"). Pakistan Standard Time is a fixed
// UTC+5 offset with no DST, so this is a constant rather than a real
// timezone-database lookup.
const PKT_OFFSET_MS = 5 * 60 * 60 * 1000;

const DATE_STRING_RE = /^\d{4}-\d{2}-\d{2}$/;

/// Today's date as a YYYY-MM-DD string, in PKT — the server host's own
/// timezone is irrelevant/arbitrary, so this must not use `new Date()`'s
/// local-time getters.
const todayInPkt = () => {
  const nowPkt = new Date(Date.now() + PKT_OFFSET_MS);
  return nowPkt.toISOString().slice(0, 10);
};

/// [start, end) UTC instants bounding the given PKT calendar day (e.g.
/// "2026-08-20" -> 2026-08-19T19:00:00.000Z .. 2026-08-20T19:00:00.000Z).
/// Throws if `dateStr` isn't a plain YYYY-MM-DD string.
const pktDayRange = (dateStr) => {
  if (!DATE_STRING_RE.test(dateStr)) {
    throw new Error(`Invalid date "${dateStr}" — expected YYYY-MM-DD`);
  }
  const start = new Date(`${dateStr}T00:00:00+05:00`);
  if (Number.isNaN(start.getTime())) {
    throw new Error(`Invalid date "${dateStr}" — expected YYYY-MM-DD`);
  }
  const end = new Date(start.getTime() + 24 * 60 * 60 * 1000);
  return { start, end };
};

/// [start, end) UTC instants covering the last [days] PKT calendar days
/// up to and including today (e.g. days=7 -> the 7-day window ending
/// tonight's PKT midnight).
const pktLastNDaysRange = (days) => {
  const today = pktDayRange(todayInPkt());
  const start = new Date(today.start.getTime() - (days - 1) * 24 * 60 * 60 * 1000);
  return { start, end: today.end };
};

/// The PKT calendar-day (YYYY-MM-DD) a given UTC instant falls in —
/// the write-side counterpart to pktDayRange, used to bucket a flat list
/// of meals (each with its own `loggedAt`) back into PKT days.
const pktDateStringFor = (date) => {
  const pktInstant = new Date(date.getTime() + PKT_OFFSET_MS);
  return pktInstant.toISOString().slice(0, 10);
};

module.exports = {
  todayInPkt,
  pktDayRange,
  pktLastNDaysRange,
  pktDateStringFor,
  PKT_OFFSET_MS,
};
