// celestine/time: thin binding over the Melange output of ocaml/lib/calendar.ml and delta_t.ml
// (Spec.Time). Renaming re-exports cost nothing at runtime.
import { julian_date } from 'celestine/calendar.js';

/** UT Julian Date of a civil date-time; `timezone` in hours east of UT. Hours ≥ 24 are exact. */
export function toJulianDate(d) {
  return julian_date(d.year, d.month, d.day, d.hour, d.minute, d.second, d.timezone ?? 0);
}

export function julianDate(year, month, day, hour = 0, minute = 0, second = 0, timezone = 0) {
  return julian_date(year, month, day, hour, minute, second, timezone);
}

export {
  from_julian_date as calendarDate,
  from_julian_centuries as fromJulianCenturies,
  from_julian_date as fromJulianDate,
  julian_centuries as toJulianCenturies,
} from 'celestine/calendar.js';
export { delta_t as deltaTAt, to_tt as toTT, to_ut as toUT } from 'celestine/delta_t.js';

// Sidereal time, Earth rotation and nutation (module 4, Spec.Frames), all in degrees.
import { gmst, local_sidereal_time } from 'celestine/frames.js';

/** Greenwich mean sidereal time at a UT1 Julian Date. */
export const greenwichMeanSiderealTime = gmst;

/** GMST at 0h UT of the civil day containing `jd`. */
export function greenwichMeanSiderealTimeAt0h(jd) {
  return gmst(Math.floor(jd - 0.5) + 0.5);
}

/** Sidereal rotation rate in degrees per UT1 hour (from the Earth rotation angle's definition). */
export function gmstRatePerHour() {
  return (360 * 1.00273781191135448) / 24;
}

/** Local sidereal time from a Greenwich sidereal time and an east longitude (degrees). */
export const localSiderealTime = local_sidereal_time;

export {
  earth_rotation_angle as earthRotationAngle,
  gast as greenwichApparentSiderealTime,
  nutation,
  true_obliquity as trueObliquity,
} from 'celestine/frames.js';
