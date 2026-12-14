/**
 * celestine/progressions: secondary, tertiary and minor progressions and solar-arc directions of
 * a natal chart (celestine/chart), at one date or as events over a span of life.
 *
 * Progressed time is p(t) = b + (t − b)/k for birth b: k is the tropical year (secondary), the
 * tropical month (tertiary) or their ratio (minor), both derived from the model's mean motions.
 * Real dates are TT Julian Dates with `jdUT`. The natal chart's frame (mean or true equinox) is
 * used throughout.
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
export interface Placement {
  longitude: number;
  sign: number;
  signName: string;
  degree: number;
  minute: number;
  second: number;
  formatted: string;
}
/** The parts of a celestine/chart chart that progressions read. */
export interface Chart {
  jd: number;
  latitude: number;
  frame: 'mean' | 'true';
  siderealTime: number;
  obliquity: number;
  planets: readonly NamedLongitude[];
  points: readonly NamedLongitude[];
  angles: { ascendant: Longitude; midheaven: Longitude };
}

export type ProgressionType = 'secondary' | 'tertiary' | 'minor' | 'solar-arc';
export type AngleMethod = 'solar-arc' | 'solar-arc-ra' | 'naibod';
export type LunationPhase = 'new' | 'crescent' | 'first-quarter' | 'gibbous' | 'full' | 'disseminating' | 'last-quarter' | 'balsamic';
export interface ProgressionOptions {
  /** Default 'secondary'. */
  type?: ProgressionType;
  /** Progressed angles: natal + solar arc in longitude (default), in right ascension, or Naibod
   * (the RAMC moved by the Sun's mean motion per progressed day). */
  angleMethod?: AngleMethod;
  /** Default DEFAULT_PROGRESSION_BODIES. */
  bodies?: readonly Planet[];
  /** Default: the five major aspects. */
  aspects?: readonly AspectType[];
  /** Orbs per aspect (default DEFAULT_PROGRESSION_ORBS). */
  orbs?: Partial<Record<AspectType, number>>;
  /** One orb for every aspect. */
  orb?: number;
}
export interface ProgressedBody extends Placement {
  name: Planet;
  latitude: number;
  longitudeSpeed: number;
  isRetrograde: boolean;
  natalLongitude: number;
  /** Lifted arc from the natal place, degrees (whole turns counted). */
  arc: number;
  wasRetrograde: boolean;
  signChanged: boolean;
}
export interface ProgressedAspect {
  body: Planet;
  point: string;
  aspect: AspectType;
  angle: number;
  symbol: string;
  separation: number;
  deviation: number;
  orb: number;
  strength: number;
  phase: 'applying' | 'separating';
}
export interface Progression {
  type: ProgressionType;
  natalJD: number;
  jd: number;
  jdUT: number;
  progressedJD: number;
  /** Tropical years since birth. */
  age: number;
  /** λ☉(secondary progressed) − λ☉(natal), degrees. */
  solarArc: number;
  planets: ProgressedBody[];
  angles: { method: AngleMethod; ascendant: Placement; midheaven: Placement; descendant: Placement; imumCoeli: Placement };
  /** The progressed lunation (null for solar arc). */
  moon: { elongation: number; phase: LunationPhase } | null;
  /** To the natal planets, points, ascendant and midheaven. */
  aspects: ProgressedAspect[];
}
export interface Instant {
  jd: number;
  jdUT: number;
}
export type ProgressionEvent =
  | (Instant & { kind: 'ingress'; body: Planet; sign: number; signName: string; previousSign: number; previousSignName: string; retrograde: boolean })
  | (Instant & { kind: 'station'; body: Planet; direction: 'retrograde' | 'direct'; longitude: number })
  | (Instant & { kind: 'lunation'; phase: LunationPhase; elongation: number })
  | (Instant & {
      kind: 'aspect'; body: Planet; point: string; aspect: AspectType; angle: number; orb: number;
      enterJD: number; enterJDUT: number; leaveJD: number; leaveJDUT: number;
      exact: (Instant & { retrograde: boolean })[]; retrograde: boolean; clipped: { start: boolean; end: boolean };
    });

export declare const PROGRESSION_TYPES: readonly ProgressionType[];
export declare const ANGLE_METHODS: readonly AngleMethod[];
/** Days: 360° over the Sun's mean motion of date (module 4). */
export declare const TROPICAL_YEAR: number;
/** Days: 360° over the Moon's mean motion of date (module 4). */
export declare const TROPICAL_MONTH: number;
export declare const DEFAULT_PROGRESSION_BODIES: readonly Planet[];
export declare const DEFAULT_PROGRESSION_ORBS: Readonly<Record<AspectType, number>>;
export declare const LUNATION_PHASES: readonly LunationPhase[];
/** The progressed date (TT) that real date `jd` reads. */
export declare function progressedJD(natalJD: number, jd: number, type?: ProgressionType): number;
/** Real days per progressed day. */
export declare function progressionRate(type?: ProgressionType): number;
export declare function calculateProgression(natal: Chart, jd: number, options?: ProgressionOptions): Progression;
/** Events in [startJD, endJD] in time order; for 'solar-arc', directed aspects and ingresses. */
export declare function findProgressionEvents(natal: Chart, startJD: number, endJD: number, options?: ProgressionOptions): ProgressionEvent[];
