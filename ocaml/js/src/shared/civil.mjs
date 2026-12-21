// Civil time → UT Julian Date, with a fixed offset (hours east) or an IANA zone (host Intl data).
// Calendar labels follow the library's calendar (Julian before 1582-10-15, Gregorian from then,
// Spec.Time.Calendar); Intl only supplies the zone's UTC offset at an instant.
import { from_julian_date, julian_date } from 'celestine-js/calendar.js';

const formatters = new Map();
/** The UTC offset (seconds east) of an IANA zone at a UNIX second; throws RangeError for an
 * unknown zone. */
export function offsetIn(timeZone) {
  let f = formatters.get(timeZone);
  if (!f) {
    try {
      f = new Intl.DateTimeFormat('en-US-u-ca-gregory-nu-latn', {
        timeZone,
        era: 'short',
        year: 'numeric',
        month: 'numeric',
        day: 'numeric',
        hour: 'numeric',
        minute: 'numeric',
        second: 'numeric',
        hourCycle: 'h23',
      });
    } catch {
      throw new RangeError(`unknown time zone: ${timeZone}`);
    }
    formatters.set(timeZone, f);
  }
  return (sec) => {
    const p = {};
    for (const x of f.formatToParts(Math.round(sec) * 1000)) p[x.type] = x.value;
    const local = new Date(0);
    local.setUTCFullYear(p.era === 'BC' ? 1 - +p.year : +p.year, +p.month - 1, +p.day);
    local.setUTCHours(+p.hour, +p.minute, +p.second);
    return local.getTime() / 1000 - Math.round(sec);
  };
}

/** Whether {year, month, day} is a date of the library's calendar (the reform's skipped days and
 * days past a month's end are not). */
export function isCalendarDate(year, month, day) {
  if (![year, month, day].every(Number.isInteger) || month < 1 || month > 12 || day < 1 || day > 31)
    return false;
  const d = from_julian_date(julian_date(year, month, day, 12, 0, 0, 0));
  return d.year === year && d.month === month && d.day === day;
}

const int = (x, lo, hi, what) => {
  if (!Number.isInteger(x) || x < lo || x > hi)
    throw new RangeError(`${what} must be an integer in ${lo}–${hi}`);
};
const real = (x, lo, hi, what) => {
  if (typeof x !== 'number' || !Number.isFinite(x) || x < lo || x >= hi)
    throw new RangeError(`${what} must be a number in [${lo}, ${hi})`);
};

/** UT Julian Date of a civil moment {year, month, day, hour, minute?, second?, timezone}. A
 * numeric timezone is hours east of UT; a string is an IANA zone, where a local time skipped by a
 * transition throws and a repeated one resolves to its first occurrence. */
export function civilToUT(t, what = 'time') {
  if (t === null || typeof t !== 'object') throw new TypeError(`${what} must be an object`);
  const { year, month, day, hour = 0, minute = 0, second = 0, timezone } = t;
  int(year, -4000, 4000, 'year');
  int(month, 1, 12, 'month');
  int(day, 1, 31, 'day');
  if (!isCalendarDate(year, month, day))
    throw new RangeError(`${year}-${month}-${day} is not a calendar date`);
  real(hour, 0, 24, 'hour');
  real(minute, 0, 60, 'minute');
  real(second, 0, 60, 'second');
  if (typeof timezone === 'number') {
    if (!Number.isFinite(timezone) || timezone < -14 || timezone > 14)
      throw new RangeError('timezone must be hours east of UT in [−14, 14] or an IANA zone name');
    return julian_date(year, month, day, hour, minute, second, timezone);
  }
  if (typeof timezone !== 'string')
    throw new TypeError('timezone must be hours east of UT or an IANA zone name');
  const offset = offsetIn(timezone);
  const naive = julian_date(year, month, day, hour, minute, second, 0);
  const u0 = (naive - 2440587.5) * 86400;
  // every offset lies in [−12 h, +14 h] and transitions are months apart: the instant is u0 − o
  // for the offset o before or after any transition near it
  const a = offset(u0 - 50400),
    b = offset(u0 + 50400);
  // the larger offset gives the earlier instant
  for (const o of a === b ? [a] : [Math.max(a, b), Math.min(a, b)])
    if (offset(u0 - o) === o) return naive - o / 86400;
  throw new RangeError(
    `${year}-${month}-${day} ${hour}:${minute}:${second} does not exist in ${timezone}`,
  );
}
