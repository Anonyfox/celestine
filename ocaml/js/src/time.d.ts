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
/** Greenwich mean sidereal time (degrees) at a UT1 Julian Date (IAU 2006-consistent, derived). */
export declare function greenwichMeanSiderealTime(jd: number): number;
/** GMST (degrees) at 0h UT of the civil day containing `jd`. */
export declare function greenwichMeanSiderealTimeAt0h(jd: number): number;
/** Sidereal rotation rate, degrees per UT1 hour. */
export declare function gmstRatePerHour(): number;
/** Local sidereal time (degrees) from a Greenwich sidereal time and an east longitude (degrees). */
export declare function localSiderealTime(gmst: number, longitude: number): number;
/** Earth Rotation Angle (degrees) at a UT1 Julian Date. */
export declare function earthRotationAngle(jd: number): number;
/** Greenwich apparent sidereal time (degrees) at a UT1 Julian Date. */
export declare function greenwichApparentSiderealTime(jd: number): number;
/** Nutation in longitude and obliquity (degrees) at a TT Julian Date. */
export declare function nutation(jd: number): { longitude: number; obliquity: number };
/** True obliquity of the ecliptic (degrees) at a TT Julian Date. */
export declare function trueObliquity(jd: number): number;
