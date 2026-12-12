/** Branded Julian dates erase to plain numbers. Use asUT/asTT only when the
 * source already specifies that scale. toTT/toUT apply the ΔT model. */
declare const scale: unique symbol;
export type JulianDateUT = number & { readonly [scale]: 'UT' };
export type JulianDateTT = number & { readonly [scale]: 'TT' };
export declare function asUT(jd: number): JulianDateUT;
export declare function asTT(jd: number): JulianDateTT;
export interface CalendarDateTime {
  year: number;
  month: number;
  day: number;
  hour: number;
  minute: number;
  second: number;
  timezone?: number;
}

export interface JulianDate {
  jd: number;
}
export interface JulianCenturies {
  T: number;
}
export interface SiderealTime {
  degrees: number;
  hours?: number;
}
export type TimeSystem = 'UT' | 'UTC' | 'TT' | 'local';
export type TimeContext = {
  calendar: CalendarDateTime;
  T: number;
  gmst?: number;
  lst?: number;
} & (
  | { system: 'UT'; jd: JulianDateUT }
  | { system: 'TT'; jd: JulianDateTT }
  | { system: 'UTC' | 'local'; jd: number }
);
export interface ValidationResult {
  valid: boolean;
  errors: string[];
}

export declare const J2000_EPOCH: 2451545.0;
export declare const DAYS_PER_CENTURY: 36525;
export declare const MJD_EPOCH: 2400000.5;
export declare const UNIX_EPOCH_JD: 2440587.5;
export declare const SECONDS_PER_DAY: 86400;
export declare const MINUTES_PER_DAY: 1440;
export declare const HOURS_PER_DAY: 24;
export declare const MINUTES_PER_HOUR: 60;
export declare const SECONDS_PER_MINUTE: 60;
export declare const SECONDS_PER_HOUR: 3600;
export declare const DEGREES_PER_HOUR: 15;
export declare const DEGREES_PER_CIRCLE: 360;
export declare const ARCMINUTES_PER_DEGREE: 60;
export declare const ARCSECONDS_PER_DEGREE: 3600;
export declare const SIDEREAL_DAY_RATIO: 0.99726957;
export declare const SIDEREAL_DAY_IN_DAYS: 0.99726957;
export declare const SOLAR_DAY_IN_SIDEREAL_DAYS: 1.00273791;
export declare const GREGORIAN_REFORM_JD: 2299160.5;
export declare const MONTH_NAMES: string[];
export declare const DAYS_IN_MONTH: number[];
export declare const DAYS_IN_MONTH_LEAP: number[];
export declare function fromJulianDate(jdUT: JulianDateUT): CalendarDateTime;
export declare function calendarDate(jdUT: JulianDateUT): CalendarDateTime;
export declare function deltaTAt(jdUT: JulianDateUT): number;
export declare function toTT(jdUT: JulianDateUT): JulianDateTT;
export declare function toUT(jdTT: JulianDateTT): JulianDateUT;
export declare function deltaT(year: number, month: number): number;
export declare function ttToUT(jdTT: JulianDateTT, year: number, month: number): JulianDateUT;
export declare function utToTT(jdUT: JulianDateUT, year: number, month: number): JulianDateTT;
export declare function toJulianCenturies(jd: number): number;
export declare function fromJulianCenturies(T: number): number;
export declare function toJulianDate(date: CalendarDateTime): JulianDateUT;
export declare function julianDate(
  year: number,
  month: number,
  day: number,
  hour?: number,
  minute?: number,
  second?: number,
): JulianDateUT;
export declare function localSiderealTime(gmst: number, longitude: number): number;
export declare function greenwichMeanSiderealTime(jdUT: JulianDateUT): number;
export declare function greenwichMeanSiderealTimeAt0h(jdUT: JulianDateUT): number;
export declare function gmstRatePerHour(): number;
export declare function normalizeAngle(degrees: number): number;
export declare function degreesToHours(degrees: number): number;
export declare function hoursToDegrees(hours: number): number;
export declare function fractionOfDayToTime(fraction: number): {
  hour: number;
  minute: number;
  second: number;
};
export declare function timeToFractionOfDay(hour: number, minute: number, second: number): number;
export declare function formatJulianDate(jd: number): string;
export declare function formatSiderealTime(degrees: number): string;
export declare function isLeapYear(year: number): boolean;
export declare function daysInMonth(year: number, month: number): number;
export declare function isValidDate(year: number, month: number, day: number): boolean;
export declare function isValidTime(hour: number, minute: number, second: number): boolean;
export declare function validateCalendarDateTime(date: CalendarDateTime): ValidationResult;
export interface Instant {
  readonly ut: JulianDateUT;
  readonly tt: JulianDateTT;
  readonly deltaTSeconds: number;
}
export declare function resolveInstant(
  ut: JulianDateUT,
  deltaT?: number | ((ut: JulianDateUT) => number),
): Instant;

/** Half-open UT bounds of a proleptic Gregorian local date. Returned offsets are minutes east of UTC.
 * An offset callback supplies integral seconds east of UTC within ±86400, with at most one
 * transition in the two-day window centered on each nominal midnight. */
export declare function localDayToUT(date: {year: number; month: number; day: number}, zone: string | ((unixSecond: number) => number)): {
  startJD: JulianDateUT; endJD: JulianDateUT; hours: number; startOffset: number; endOffset: number;
};
/** Decode caller-supplied IANA TZif bytes into seconds east of UTC at Unix seconds. */
export declare function zoneFromTZif(bytes: Uint8Array): (unixSecond: number) => number;
