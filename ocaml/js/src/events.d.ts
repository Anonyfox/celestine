/**
 * celestine/events: when things happen. Every search is certified complete on its window (no
 * event between samples is missed: the step follows from a proven bound on the longitude's
 * curvature) and refines each event to 1e-6 day.
 *
 * Inputs are Julian Dates in TT (Terrestrial Time). Every event carries `jd` (TT) and `jdUT`
 * (UT1 = TT − ΔT). Longitudes are apparent geocentric ecliptic longitudes in the mean equinox of
 * date, or the true equinox with `includeNutation: true`.
 */

/** Bodies and lunar points (as in `celestine/ephemeris`). */
export type Planet =
  | 'Sun' | 'Moon' | 'Mercury' | 'Venus' | 'Mars' | 'Jupiter' | 'Saturn' | 'Uranus' | 'Neptune' | 'Pluto'
  | 'NorthNode' | 'SouthNode' | 'TrueNorthNode' | 'TrueSouthNode' | 'Lilith' | 'TrueLilith'
  | 'Chiron' | 'Ceres' | 'Pallas' | 'Juno' | 'Vesta';

/** Bodies that station: Mercury … Pluto, Chiron and the four asteroids. */
export type StationingBody = Exclude<Planet, 'Sun' | 'Moon' | 'NorthNode' | 'SouthNode' | 'TrueNorthNode' | 'TrueSouthNode' | 'Lilith' | 'TrueLilith'>;

export type SignName =
  | 'Aries' | 'Taurus' | 'Gemini' | 'Cancer' | 'Leo' | 'Virgo'
  | 'Libra' | 'Scorpio' | 'Sagittarius' | 'Capricorn' | 'Aquarius' | 'Pisces';

/** Sign index: 0 = Aries … 11 = Pisces. */
export type SignIndex = 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11;

export interface EventOptions {
  /** Use the true equinox of date (nutation in longitude) instead of the mean one (default false). */
  includeNutation?: boolean;
}

/** An observer: geodetic latitude and east longitude in degrees, height above the WGS84 ellipsoid in metres. */
export interface Observer {
  latitude: number;
  longitude: number;
  elevation?: number;
}

export interface Station {
  jd: number;
  jdUT: number;
  body: StationingBody;
  /** `retrograde`: the longitude reaches a maximum and turns back; `direct`: a minimum. */
  type: 'retrograde' | 'direct';
  /** Ecliptic longitude at the station, degrees [0, 360). */
  longitude: number;
  sign: SignIndex;
  signName: SignName;
}
/** Stations of a body in [startJD, endJD]. Throws for the Sun, the Moon and the lunar points. */
export declare function findStations(body: StationingBody, startJD: number, endJD: number, options?: EventOptions): Station[];

export interface SignIngress {
  jd: number;
  jdUT: number;
  body: Planet;
  /** The sign entered. */
  sign: SignIndex;
  signName: SignName;
  /** The sign left. */
  previousSign: SignIndex;
  previousSignName: SignName;
  /** The crossing happens in retrograde motion (into the preceding sign). */
  retrograde: boolean;
}
/** Every sign-boundary crossing of a body in [startJD, endJD], forward or retrograde. */
export declare function findSignIngresses(body: Planet, startJD: number, endJD: number, options?: EventOptions): SignIngress[];

export type LunarPhase = 'new-moon' | 'first-quarter' | 'full-moon' | 'last-quarter';
export interface LunarPhaseEvent {
  jd: number;
  jdUT: number;
  phase: LunarPhase;
  moonLongitude: number;
  sunLongitude: number;
}
/** Principal lunar phases in [startJD, endJD]: the Moon's longitude minus the Sun's reaches 0, 90, 180, 270°. */
export declare function findLunarPhases(
  startJD: number,
  endJD: number,
  options?: EventOptions & { phases?: LunarPhase[] },
): LunarPhaseEvent[];

export type MoonPhaseName =
  | 'new-moon' | 'waxing-crescent' | 'first-quarter' | 'waxing-gibbous'
  | 'full-moon' | 'waning-gibbous' | 'last-quarter' | 'waning-crescent';
export interface MoonPhase {
  /** The Moon's longitude minus the Sun's, degrees [0, 360): 0 new, 180 full. */
  elongation: number;
  /** Sun–Moon–observer angle, degrees [0, 180]. */
  phaseAngle: number;
  /** Illuminated fraction of the disk, [0, 1]. */
  illumination: number;
  /** `elongation < 180`. */
  waxing: boolean;
  /** Nearest principal phase. */
  phase: LunarPhase;
  /** Eight 45° sectors centred on the principal and intermediate phases. */
  phaseName: MoonPhaseName;
}
/** The Moon's phase at a TT Julian Date, geocentric or for an observer (phase angle and illumination topocentric). */
export declare function getMoonPhase(jd: number, observer?: Observer): MoonPhase;

export type Season = 'march-equinox' | 'june-solstice' | 'september-equinox' | 'december-solstice';
export interface SeasonEvent {
  jd: number;
  jdUT: number;
  type: Season;
}
/** Equinoxes and solstices in [startJD, endJD]: the Sun's apparent longitude (true equinox) at 0, 90, 180, 270°. */
export declare function findSeasons(startJD: number, endJD: number): SeasonEvent[];

export interface AspectTime {
  jd: number;
  jdUT: number;
  body: Planet;
  target: Planet | number;
  /** The aspect, degrees [0, 180]. */
  angle: number;
  /** The unsigned separation (0–180°) grows after the event: the aspect separates. Always true at
   * 0° (bodies part after a conjunction), always false at 180°. */
  increasing: boolean;
}
/**
 * Times in [startJD, endJD] when λ_body − λ_target equals ±angle exactly, for each of `angles`
 * (degrees in [0, 180], default 0, 60, 90, 120, 180). `target` is a body or a fixed ecliptic longitude.
 */
export declare function findAspectTimes(
  body: Planet,
  target: Planet | number,
  startJD: number,
  endJD: number,
  options?: EventOptions & { angles?: number[] },
): AspectTime[];

export interface VoidOfCourse {
  /** Start of the void (TT): the last exact aspect, or the ingress when there is none. */
  start: number;
  startUT: number;
  /** End of the void (TT): the Moon's ingress into the next sign. */
  end: number;
  endUT: number;
  sign: SignIndex;
  signName: SignName;
  nextSign: SignIndex;
  nextSignName: SignName;
  /** The aspect that opens the void, or null if the Moon made none in this sign. */
  lastAspect: { body: Planet; angle: 0 | 60 | 90 | 120 | 180; jd: number; jdUT: number } | null;
}
/**
 * Void-of-course Moon periods overlapping [startJD, endJD] (complete, not clipped): from the Moon's
 * last exact Ptolemaic aspect (0, 60, 90, 120, 180°) to one of `bodies` (default Sun, Mercury,
 * Venus, Mars, Jupiter, Saturn) within a sign until its next ingress.
 */
export declare function findVoidOfCourseMoon(
  startJD: number,
  endJD: number,
  options?: EventOptions & { bodies?: Planet[] },
): VoidOfCourse[];
