// JS handles optional object properties and ECMAScript number formatting.
import * as core from 'celestine/time.js';
import { month_lengths, names } from 'celestine/calendar_tables.js';
import { iter_fields } from 'celestine/calendar_validation.js';
export {
  to_julian_centuries as toJulianCenturies,
  from_julian_centuries as fromJulianCenturies,
  delta_t as deltaT,
  delta_t_at as deltaTAt,
  to_tt as toTT,
  to_ut as toUT,
  ut_to_tt as utToTT,
  tt_to_ut as ttToUT,
  degrees_to_hours as degreesToHours,
  hours_to_degrees as hoursToDegrees,
  normalize_angle as normalizeAngle,
  local_sidereal_time as localSiderealTime,
  gmst_rate_per_hour as gmstRatePerHour,
  fraction_of_day_to_time as fractionOfDayToTime,
  time_to_fraction_of_day as timeToFractionOfDay,
  from_julian_date as fromJulianDate,
  is_leap_year as isLeapYear,
  is_valid_time as isValidTime,
  from_julian_date as calendarDate,
  greenwich_mean_sidereal_time_at_0h as greenwichMeanSiderealTimeAt0h,
} from 'celestine/time.js';
export { asUT, asTT } from 'melange-entry';
export { greenwich_mean_sidereal_time as greenwichMeanSiderealTime } from 'celestine/time.js';
export {
  j2000_epoch as J2000_EPOCH,
  days_per_century as DAYS_PER_CENTURY,
  mjd_epoch as MJD_EPOCH,
  unix_epoch_jd as UNIX_EPOCH_JD,
  seconds_per_day as SECONDS_PER_DAY,
  minutes_per_day as MINUTES_PER_DAY,
  hours_per_day as HOURS_PER_DAY,
  minutes_per_hour as MINUTES_PER_HOUR,
  seconds_per_minute as SECONDS_PER_MINUTE,
  seconds_per_hour as SECONDS_PER_HOUR,
  degrees_per_hour as DEGREES_PER_HOUR,
  degrees_per_circle as DEGREES_PER_CIRCLE,
  arcminutes_per_degree as ARCMINUTES_PER_DEGREE,
  arcseconds_per_degree as ARCSECONDS_PER_DEGREE,
  sidereal_day_ratio as SIDEREAL_DAY_RATIO,
  sidereal_day_in_days as SIDEREAL_DAY_IN_DAYS,
  solar_day_in_sidereal_days as SOLAR_DAY_IN_SIDEREAL_DAYS,
  gregorian_reform_jd as GREGORIAN_REFORM_JD,
} from 'celestine/time_constants.js';

export const DAYS_IN_MONTH = /* @__PURE__ */ month_lengths.slice();
export const DAYS_IN_MONTH_LEAP = /* @__PURE__ */ month_lengths.map((n, m) => m === 2 ? 29 : n);
export const MONTH_NAMES = /* @__PURE__ */ names.slice();

export function toJulianDate(date) {
  return core.to_julian_date(date.timezone, date);
}

export function julianDate(year, month, day, hour = 0, minute = 0, second = 0) {
  return core.to_julian_date(0, { year, month, day, hour, minute, second });
}

const isInteger = /* @__PURE__ */ (() => Number.isInteger)();
export function daysInMonth(year, month) {
  return isInteger(month) ? core.days_in_month(year, month) : 0;
}

export function isValidDate(year, month, day) {
  return isInteger(year) && isInteger(month) && isInteger(day) && core.is_valid_date(year, month, day);
}

function addText(errors, text) { errors.push(text); }
function addNumber(errors, prefix, value) { errors.push(prefix + value); }
function addOffset(errors, prefix, value, suffix) { errors.push(prefix + value + suffix); }

function requireInteger(errors, key, value) {
  if (!Number.isInteger(value)) errors.push(`${key} must be an integer, got ${value}`);
}


export function validateCalendarDateTime({ year, month, day, hour, minute, second, timezone }) {
  const errors = [];
  iter_fields(addNumber, addNumber, addOffset, addText, errors,
    year, month, day, hour, minute, second, timezone ?? 0);
  requireInteger(errors, 'year', year);
  requireInteger(errors, 'month', month);
  requireInteger(errors, 'day', day);
  return { valid: errors.length === 0, errors };
}

export function formatJulianDate(jd) {
  return `JD ${jd.toFixed(6)}`;
}

export function formatSiderealTime(degrees) {
  return `${degrees.toFixed(6)}° (${core.degrees_to_hours(degrees).toFixed(6)}h)`;
}

export function resolveInstant(ut, deltaT) {
  return core.instant(typeof deltaT === 'function' ? deltaT(ut) : deltaT, ut);
}

import { local_day_to_ut } from 'celestine/time.js';
// Cache only the most recently used zone. ICU supplies historical offsets,
// including offsets with seconds, without introducing a runtime dependency.
let lastZone, lastFormatter;
export function localDayToUT({ year, month, day }, zone) {
  if (![year, month, day].every(Number.isInteger) || year < -271820 || year > 275759)
    throw new RangeError('Invalid local date or zone');
  if (typeof zone === 'function') return local_day_to_ut(zone, year, month, day);
  if (typeof zone !== 'string' || !zone) throw new RangeError('Invalid time zone');
  if (zone !== lastZone) {
    lastFormatter = new Intl.DateTimeFormat('en', { timeZone: zone, timeZoneName: 'longOffset' });
    lastZone = zone;
  }
  const formatter = lastFormatter;
  const offset = (t) => {
    const name = formatter.formatToParts(t * 1000).find((p) => p.type === 'timeZoneName').value;
    const seconds = name.slice(4, 6) * 3600 + name.slice(7, 9) * 60 + (+name.slice(10, 12));
    return name[3] === '-' ? -seconds : seconds;
  };
  return local_day_to_ut(offset, year, month, day);
}

import { of_byte_reader } from 'zoneinfo-kernel';
/** Decode a caller-supplied zone once. No filesystem, network or host tzdata access. */
export function zoneFromTZif(bytes) {
  return of_byte_reader(bytes.length, i => bytes[i]);
}
