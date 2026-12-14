/**
 * celestine/transits: moving bodies against a natal chart. Snapshots at one instant, orb passes
 * over a span (one certified sweep per body covers every natal point, aspect and orb edge),
 * house ingresses, retrograde periods with their shadows, and the next exact hit.
 *
 * Inputs are Julian Dates in TT; every time carries `jd` (TT) and `jdUT`. Longitudes are
 * apparent, mean ecliptic and equinox of date unless `includeNutation: true`.
 */
export type Planet =
  | 'Sun' | 'Moon' | 'Mercury' | 'Venus' | 'Mars' | 'Jupiter' | 'Saturn' | 'Uranus' | 'Neptune' | 'Pluto'
  | 'NorthNode' | 'SouthNode' | 'TrueNorthNode' | 'TrueSouthNode' | 'Lilith' | 'TrueLilith'
  | 'Chiron' | 'Ceres' | 'Pallas' | 'Juno' | 'Vesta';
export type AspectType =
  | 'conjunction' | 'sextile' | 'square' | 'trine' | 'opposition' | 'semi-sextile' | 'semi-square'
  | 'quintile' | 'sesquiquadrate' | 'biquintile' | 'quincunx' | 'septile' | 'novile' | 'decile';
interface Longitude { longitude: number }
interface NamedLongitude { name: string; longitude: number }
/** The parts of a celestine/chart chart that transits read. */
export interface Chart {
  planets: readonly NamedLongitude[];
  points: readonly NamedLongitude[];
  angles: { ascendant: Longitude; midheaven: Longitude };
  houses: { cusps: readonly Longitude[] };
}

export type NatalPointKind = 'luminary' | 'planet' | 'angle' | 'point' | 'lot' | 'asteroid';
export interface NatalPoint {
  name: string;
  /** Ecliptic longitude, degrees. */
  longitude: number;
  /** For the orb rule; inferred from the name when missing (Sun, Moon: luminary; the angles: angle). */
  kind?: NatalPointKind;
}
export interface TransitOptions {
  /** Default DEFAULT_TRANSIT_BODIES. */
  bodies?: readonly Planet[];
  /** Default: the five major aspects. */
  aspects?: readonly AspectType[];
  /** Base orbs per aspect (default DEFAULT_TRANSIT_ORBS), extended by `transitOrb`'s rule. */
  orbs?: Partial<Record<AspectType, number>>;
  /** One orb for every pair, or a function of the pair (replaces the rule). */
  orb?: number | ((pair: { body: Planet; point: NatalPoint; aspect: AspectType }) => number);
  includeNutation?: boolean;
}
export interface Transit {
  body: Planet;
  point: string;
  aspect: AspectType;
  angle: number;
  symbol: string;
  longitude: number;
  longitudeSpeed: number;
  isRetrograde: boolean;
  separation: number;
  deviation: number;
  orb: number;
  /** 100 at exact, 0 at the orb's edge. */
  strength: number;
  /** The sign of the deviation's rate. */
  phase: 'applying' | 'separating';
  isOutOfSign: boolean;
}
export interface Instant {
  jd: number;
  jdUT: number;
}
export interface TransitPass {
  body: Planet;
  point: string;
  aspect: AspectType;
  angle: number;
  orb: number;
  enterJD: number;
  enterJDUT: number;
  leaveJD: number;
  leaveJDUT: number;
  /** Exact hits in time order (several when the body turns retrograde over the point). */
  exact: (Instant & { retrograde: boolean })[];
  durationDays: number;
  retrograde: boolean;
  /** The pass runs past the window's start or end. */
  clipped: { start: boolean; end: boolean };
}
export interface HouseIngress extends Instant {
  body: Planet;
  house: number;
  previousHouse: number;
  retrograde: boolean;
}
export interface Station extends Instant {
  longitude: number;
  sign: number;
  signName: string;
}
export interface RetrogradePeriod {
  body: Planet;
  stationRetrograde: Station;
  stationDirect: Station;
  durationDays: number;
  /** From the last time at the direct station's longitude before the retrograde station to the
   * first return to the retrograde station's longitude after the direct one; `from`–`to` is the
   * zodiac arc covered three times. */
  shadow: { start: Instant; end: Instant; from: number; to: number };
}
export interface RetrogradeProgress {
  period: RetrogradePeriod;
  phase: 'pre-shadow' | 'retrograde' | 'post-shadow' | 'outside';
  /** Fraction of the retrograde motion done: 0 until the station, 1 after the direct station. */
  progress: number;
}

export declare const DEFAULT_TRANSIT_BODIES: readonly Planet[];
export declare const DEFAULT_TRANSIT_ORBS: Readonly<Record<AspectType, number>>;
/** The default orb: base orb, +1 for a transiting Sun or Moon, +1 for a natal luminary, +1 for a
 * natal angle, +0.5 for Jupiter … Pluto and Chiron. */
export declare function transitOrb(body: Planet, point: NatalPoint | string, aspect: AspectType, orbs?: Partial<Record<AspectType, number>>): number;
/** Planets, points (without the south nodes), ascendant and midheaven of a chart. */
export declare function chartToNatalPoints(chart: Chart): NatalPoint[];
export declare function getTransits(natal: readonly NatalPoint[] | Chart, jd: number, options?: TransitOptions): Transit[];
export declare function searchTransits(natal: readonly NatalPoint[] | Chart, startJD: number, endJD: number, options?: TransitOptions): TransitPass[];
export declare function findNextTransit(body: Planet, longitude: number, aspectAngle: number, fromJD: number, options?: { maxDays?: number; includeNutation?: boolean }): (Instant & { retrograde: boolean }) | null;
export declare function findHouseIngresses(body: Planet, cusps: readonly number[] | Chart, startJD: number, endJD: number, options?: { includeNutation?: boolean }): HouseIngress[];
export declare function findRetrogradePeriods(body: Planet, startJD: number, endJD: number, options?: { includeNutation?: boolean }): RetrogradePeriod[];
export declare function getRetrogradeProgress(body: Planet, jd: number, options?: { includeNutation?: boolean }): RetrogradeProgress | null;

/** Main's station shape (compatibility; prefer celestine/events `findStations`). */
export interface StationPoint {
  body: Planet;
  type: 'station-retrograde' | 'station-direct';
  jd: number;
  jdUT: number;
  longitude: number;
}
/** Main's `findStationPoints` (compatibility): [] for bodies without stations or an empty window. */
export declare function findStationPoints(body: Planet, startJD: number, endJD: number, options?: { includeNutation?: boolean }): StationPoint[];
/** Main's `estimateNextAspect` (compatibility): the next exact hit's TT Julian Date, or null. */
export declare function estimateNextAspect(body: Planet, natalLongitude: number, aspectAngle: number, fromJD: number): number | null;
