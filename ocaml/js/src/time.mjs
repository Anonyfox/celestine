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
