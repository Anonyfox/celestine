// Types shared by the module declarations (bundled with them; not a module of its own).

/** Every body and lunar point (string values). */
export type Planet =
  | 'Sun'
  | 'Moon'
  | 'Mercury'
  | 'Venus'
  | 'Mars'
  | 'Jupiter'
  | 'Saturn'
  | 'Uranus'
  | 'Neptune'
  | 'Pluto'
  | 'NorthNode'
  | 'SouthNode'
  | 'TrueNorthNode'
  | 'TrueSouthNode'
  | 'Lilith'
  | 'TrueLilith'
  | 'Chiron'
  | 'Ceres'
  | 'Pallas'
  | 'Juno'
  | 'Vesta';
/** The lunar points. */
export type Point =
  | 'NorthNode'
  | 'SouthNode'
  | 'TrueNorthNode'
  | 'TrueSouthNode'
  | 'Lilith'
  | 'TrueLilith';
/** The bodies in the sky (everything but the lunar points). */
export type Body = Exclude<Planet, Point>;
export type AspectType =
  | 'conjunction'
  | 'sextile'
  | 'square'
  | 'trine'
  | 'opposition'
  | 'semi-sextile'
  | 'semi-square'
  | 'quintile'
  | 'sesquiquadrate'
  | 'biquintile'
  | 'quincunx'
  | 'septile'
  | 'novile'
  | 'decile';
export type SignName =
  | 'Aries'
  | 'Taurus'
  | 'Gemini'
  | 'Cancer'
  | 'Leo'
  | 'Virgo'
  | 'Libra'
  | 'Scorpio'
  | 'Sagittarius'
  | 'Capricorn'
  | 'Aquarius'
  | 'Pisces';
/** Sign index: 0 = Aries … 11 = Pisces. */
export type SignIndex = 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11;
/** A TT Julian Date with its UT (UT1 = TT − ΔT). */
export interface Instant {
  jd: number;
  jdUT: number;
}
/** An observer: geodetic latitude and east longitude in degrees, height above the WGS84 ellipsoid in metres. */
export interface Observer {
  latitude: number;
  longitude: number;
  elevation?: number;
}
/** A longitude placed in the zodiac. */
export interface Placement {
  /** Ecliptic longitude, degrees [0, 360). */
  longitude: number;
  sign: SignIndex;
  signName: SignName;
  degree: number;
  minute: number;
  second: number;
  /** `D°MM'SS" Sign`. */
  formatted: string;
}
/** 'standard': the upper limb at the horizon with 34′ of refraction; the twilights of the Sun's
 * centre at −6°, −12°, −18°; or a geometric centre altitude in degrees. */
export type Horizon = 'standard' | 'civil' | 'nautical' | 'astronomical' | number;
