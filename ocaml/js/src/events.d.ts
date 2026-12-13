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

/** Bodies in the sky (not the lunar points). */
export type SkyBody = Exclude<Planet, 'NorthNode' | 'SouthNode' | 'TrueNorthNode' | 'TrueSouthNode' | 'Lilith' | 'TrueLilith'>;

export type Horizon = 'standard' | 'civil' | 'nautical' | 'astronomical' | number;

export interface RiseSet {
  jd: number;
  jdUT: number;
  body: SkyBody;
  /** 'rise': the centre climbs through the horizon altitude (dawn for twilights); 'set': it sinks (dusk). */
  type: 'rise' | 'set';
  /** Azimuth at the event, degrees north through east. */
  azimuth: number;
}
/**
 * Rises and sets in [startJD, endJD] for an observer. `horizon`: 'standard' (default; the upper
 * limb at the horizon with 34′ of standard refraction, i.e. the centre at −(34′ + semidiameter)),
 * 'civil' | 'nautical' | 'astronomical' (the centre at −6°, −12°, −18°), or a geometric centre
 * altitude in degrees. Circumpolar or never-rising stretches give no events.
 */
export declare function findRiseSet(
  body: SkyBody,
  startJD: number,
  endJD: number,
  observer: Observer,
  options?: { horizon?: Horizon },
): RiseSet[];

export interface Culmination {
  jd: number;
  jdUT: number;
  body: SkyBody;
  /** 'upper': on the meridian above the pole (hour angle 0°); 'lower': below it (180°). */
  type: 'upper' | 'lower';
  /** Airless geometric altitude of the centre, degrees. */
  altitude: number;
  /** Azimuth, degrees north through east. */
  azimuth: number;
}
/** Meridian transits (culminations) in [startJD, endJD] for an observer: topocentric hour angle 0° and 180°. */
export declare function findCulminations(body: SkyBody, startJD: number, endJD: number, observer: Observer): Culmination[];

export type EclipseKind = 'solar' | 'lunar';
interface EclipseBase {
  /** Greatest eclipse, TT. */
  jd: number;
  jdUT: number;
  /** Signed distance of the shadow axis from the Earth's centre (solar) or of the Moon's centre from the shadow axis (lunar), Earth equatorial radii; positive north. */
  gamma: number;
  /** Solar: the Canon's magnitude at greatest eclipse; lunar: umbral magnitude, or penumbral for penumbral eclipses. */
  magnitude: number;
  sunLongitude: number;
  moonLongitude: number;
  sunSign: SignIndex;
  sunSignName: SignName;
  moonSign: SignIndex;
  moonSignName: SignName;
}
export interface SolarEclipse extends EclipseBase {
  kind: 'solar';
  type: 'total' | 'annular' | 'hybrid' | 'partial';
  /** The shadow axis meets the Earth's ellipsoid. */
  central: boolean;
}
export interface LunarEclipse extends EclipseBase {
  kind: 'lunar';
  type: 'total' | 'partial' | 'penumbral';
  umbralMagnitude: number;
  penumbralMagnitude: number;
}
export type Eclipse = SolarEclipse | LunarEclipse;
export interface EclipseOptions extends EventOptions {
  /** Default both. */
  kinds?: EclipseKind[];
}
/** Eclipses with greatest eclipse in [startJD, endJD], in the definitions of NASA's Five Millennium Canons. */
export declare function findEclipses(startJD: number, endJD: number, options?: EclipseOptions): Eclipse[];
/** The first eclipse after a TT Julian Date (within 1200 days). */
export declare function findNextEclipse(jd: number, options?: EclipseOptions): Eclipse;
/** The last eclipse before a TT Julian Date (within 1200 days). */
export declare function findPreviousEclipse(jd: number, options?: EclipseOptions): Eclipse;

export interface Instant {
  jd: number;
  jdUT: number;
}
export interface SolarContact extends Instant {
  /** The Sun's airless topocentric altitude, degrees (negative: below the horizon). */
  sunAltitude: number;
}
export interface SolarEclipseLocal {
  kind: 'solar';
  localType: 'none' | 'partial' | 'annular' | 'total';
  /** The Sun's centre is above the horizon at some instant of the partial phase. */
  visible: boolean;
  maximum: Instant & {
    /** Fraction of the Sun's diameter covered. */
    magnitude: number;
    /** Fraction of the Sun's disc area covered. */
    obscuration: number;
    sunAltitude: number;
    sunAzimuth: number;
  };
  partialBegin: SolarContact | null;
  centralBegin: SolarContact | null;
  centralEnd: SolarContact | null;
  partialEnd: SolarContact | null;
  /** Totality or annularity, seconds; null without a central phase. */
  duration: number | null;
}
/** Local circumstances of a solar eclipse (an event or a TT Julian Date near greatest eclipse) for an observer. */
export declare function getSolarEclipseLocal(eclipse: SolarEclipse | number, observer: Observer): SolarEclipseLocal;

export interface LunarContact extends Instant {
  /** The Moon's airless topocentric altitude, degrees. */
  altitude: number;
}
export interface LunarEclipseLocal {
  kind: 'lunar';
  maximum: Instant;
  moonAltitude: number;
  visibleAtMaximum: boolean;
  /** The Moon's centre is above the horizon at some instant of the umbral phase (false for penumbral eclipses). */
  visibleDuringUmbral: boolean;
  /** … at some instant of the penumbral phase. */
  visibleDuringEclipse: boolean;
  P1: LunarContact | null;
  U1: LunarContact | null;
  U2: LunarContact | null;
  U3: LunarContact | null;
  U4: LunarContact | null;
  P4: LunarContact | null;
  /** Minutes; 0 for phases that do not occur. */
  durations: { penumbral: number; partial: number; total: number };
}
/** Local circumstances of a lunar eclipse (an event or a TT Julian Date near greatest eclipse) for an observer. */
export declare function getLunarEclipseLocal(eclipse: LunarEclipse | number, observer: Observer): LunarEclipseLocal;

export interface AscendantSign {
  sign: SignIndex;
  signName: SignName;
  /** TT; the first interval starts at startJD, later ones when the cusp rises. */
  start: number;
  startUT: number;
  end: number;
  endUT: number;
}
/** Signs on the ascendant over [startJD, endJD] for an observer with |latitude| < 66°: intervals covering the window. */
export declare function findAscendantSigns(startJD: number, endJD: number, observer: Observer, options?: EventOptions): AscendantSign[];

export interface SignsDuring {
  body: Planet;
  startSign: SignIndex;
  startSignName: SignName;
  endSign: SignIndex;
  endSignName: SignName;
  changesSign: boolean;
  ingresses: SignIngress[];
}
/** Each body's (default Sun … Pluto) signs at both ends of [startJD, endJD] and its ingresses between. */
export declare function getSignsDuring(startJD: number, endJD: number, options?: EventOptions & { bodies?: Planet[] }): SignsDuring[];

export interface TransitPass {
  /** Entering the orb (TT), or startJD when clipped. */
  enterJD: number;
  enterJDUT: number;
  /** Leaving the orb (TT), or endJD when clipped. */
  leaveJD: number;
  leaveJDUT: number;
  /** Exact hits within the pass (several with retrograde motion). */
  exact: Instant[];
  durationDays: number;
  /** Some exact hit happens in retrograde motion. */
  retrograde: boolean;
  /** The pass continues beyond the window at that end. */
  clipped: { start: boolean; end: boolean };
}
/**
 * Orb passes of a body over a fixed ecliptic longitude for one aspect (0–180°, both sides):
 * maximal stretches within `orb` of exact that contain an exact hit, clipped to [startJD, endJD].
 */
export declare function findTransitPasses(
  body: Planet,
  longitude: number,
  aspectAngle: number,
  orb: number,
  startJD: number,
  endJD: number,
  options?: EventOptions,
): TransitPass[];

export interface LocalDay {
  /** TT Julian Dates, half-open [start, end): pass them to the searches. */
  start: number;
  end: number;
  startUT: number;
  endUT: number;
  /** 23, 24 or 25 around daylight-saving changes. */
  hours: number;
  /** UTC offsets at both ends, minutes east. */
  startOffset: number;
  endOffset: number;
}
/** Bounds of a local calendar day ({ year, month, day }, astronomical year numbering) in an IANA time zone. */
export declare function localDayBounds(date: { year: number; month: number; day: number }, timeZone: string): LocalDay;
