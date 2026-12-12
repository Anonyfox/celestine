/** Civil date-time. `timezone` is hours east of UT (e.g. -5 for EST); hours may exceed 24. */
export interface CalendarDateTime {
  year: number;
  month: number;
  day: number;
  hour: number;
  minute: number;
  second: number;
  timezone?: number;
}
/** Calendar date-time in UT (no timezone). */
export interface CalendarDate {
  year: number;
  month: number;
  day: number;
  hour: number;
  minute: number;
  second: number;
}
/** UT Julian Date. Julian calendar through 1582-10-04, Gregorian from 1582-10-15. */
export declare function toJulianDate(date: CalendarDateTime): number;
export declare function julianDate(
  year: number,
  month: number,
  day: number,
  hour?: number,
  minute?: number,
  second?: number,
  timezone?: number,
): number;
/** Inverse of {@link toJulianDate} at timezone 0. */
export declare function fromJulianDate(jd: number): CalendarDate;
export declare function calendarDate(jd: number): CalendarDate;
/** Julian centuries of 36525 days since J2000.0 (JD 2451545). */
export declare function toJulianCenturies(jd: number): number;
export declare function fromJulianCenturies(t: number): number;
/** ΔT = TT − UT1 in seconds at a UT Julian Date. */
export declare function deltaTAt(jdUT: number): number;
/** UT1 Julian Date → TT Julian Date. */
export declare function toTT(jdUT: number): number;
/** TT Julian Date → UT1 Julian Date (proven two-step inverse of {@link toTT}). */
export declare function toUT(jdTT: number): number;
