/**
 * celestine/chart: a chart for one moment and place. Positions of every body at one TT (ΔT from
 * the model applied to the civil time), the angles and cusps from the sidereal time at the place,
 * the aspects and patterns between them, sect, the lots and a summary of the placements.
 *
 * Longitudes are apparent geocentric ecliptic longitudes in the mean equinox of date (mean
 * sidereal time and mean obliquity for the angles), or the true equinox with
 * `includeNutation: true` (apparent sidereal time, true obliquity): one frame for everything.
 */

export type Planet =
  | 'Sun' | 'Moon' | 'Mercury' | 'Venus' | 'Mars' | 'Jupiter' | 'Saturn' | 'Uranus' | 'Neptune' | 'Pluto'
  | 'NorthNode' | 'SouthNode' | 'TrueNorthNode' | 'TrueSouthNode' | 'Lilith' | 'TrueLilith'
  | 'Chiron' | 'Ceres' | 'Pallas' | 'Juno' | 'Vesta';
/** The lunar points: listed in `options.points`, reported in `chart.points`. */
export type Point = 'NorthNode' | 'SouthNode' | 'TrueNorthNode' | 'TrueSouthNode' | 'Lilith' | 'TrueLilith';
export type Body = Exclude<Planet, Point>;
export type HouseSystem = 'placidus' | 'koch' | 'equal' | 'whole-sign' | 'porphyry' | 'regiomontanus' | 'campanus';
export type AspectType =
  | 'conjunction' | 'sextile' | 'square' | 'trine' | 'opposition' | 'semi-sextile' | 'semi-square'
  | 'quintile' | 'sesquiquadrate' | 'biquintile' | 'quincunx' | 'septile' | 'novile' | 'decile';
export type SignName =
  | 'Aries' | 'Taurus' | 'Gemini' | 'Cancer' | 'Leo' | 'Virgo'
  | 'Libra' | 'Scorpio' | 'Sagittarius' | 'Capricorn' | 'Aquarius' | 'Pisces';

/** A civil birth moment and place. */
export interface BirthData {
  year: number;
  month: number;
  day: number;
  /** [0, 24), may be fractional. */
  hour: number;
  minute?: number;
  second?: number;
  /** Hours east of UT (e.g. 2 for CEST, −5 for EST, 0.667 for local mean time at 10° E), or an
   * IANA zone name ('Europe/Berlin'): a local time skipped by a transition throws, a repeated
   * one resolves to its first occurrence. */
  timezone: number | string;
  /** Geodetic latitude in (−90, 90). */
  latitude: number;
  /** East longitude in [−180, 180]. */
  longitude: number;
}
export interface Place {
  latitude: number;
  longitude: number;
}

export interface ChartOptions {
  /** Default 'placidus'. Placidus and Koch become Porphyry inside the polar circles (with a warning). */
  houseSystem?: HouseSystem;
  /** Default DEFAULT_CHART_BODIES. Small bodies of the default set outside their modelled span are
   * left out with a warning; requested ones throw. */
  bodies?: readonly Body[];
  /** Default DEFAULT_CHART_POINTS (true nodes, mean Lilith). */
  points?: readonly Point[];
  /** True equinox of date throughout (default false: mean equinox). */
  includeNutation?: boolean;
  /** TT − UT in seconds instead of the model's ΔT (e.g. to match other software). */
  deltaT?: number;
  /** Aspects between the planets, the points (without the south nodes, whose aspects repeat the
   * north nodes') and the ascendant and midheaven; `false` skips them. */
  aspects?: false | {
    /** Default: the five major aspects. */
    types?: AspectType[];
    /** Orb per aspect type (defaults: celestine/aspects DEFAULT_ORBS). */
    orbs?: Partial<Record<AspectType, number>>;
    includeOutOfSign?: boolean;
    minimumStrength?: number;
    /** Detect patterns (default true). */
    patterns?: boolean;
  };
}

export interface Placement {
  /** Ecliptic longitude, degrees [0, 360). */
  longitude: number;
  sign: number;
  signName: SignName;
  degree: number;
  minute: number;
  second: number;
  /** `D°MM'SS" Sign`. */
  formatted: string;
}
export interface Dignity {
  state: 'Domicile' | 'Exaltation' | 'Peregrine' | 'Detriment' | 'Fall';
  strength: number;
  description: string;
}
export interface ChartBody extends Placement {
  name: Planet;
  /** Ecliptic latitude, degrees. */
  latitude: number;
  /** Geocentric distance, AU. */
  distance: number;
  /** Degrees per day (analytic); negative = retrograde. */
  longitudeSpeed: number;
  isRetrograde: boolean;
  /** 1–12. */
  house: number;
  /** Sun … Pluto; null for the small bodies and the points. */
  dignity: Dignity | null;
}
export interface ChartAngle extends Placement {
  name: 'Ascendant' | 'Midheaven' | 'Descendant' | 'Imum Coeli';
}
export interface ChartLot extends Placement {
  /** Fortune: ASC + Moon − Sun by day, ASC + Sun − Moon by night; Spirit the reverse. */
  name: 'Fortune' | 'Spirit';
  house: number;
}
export interface ChartCusp extends Placement {
  house: number;
  /** Degrees to the next cusp. */
  size: number;
}
export interface ChartAspect {
  body1: string;
  body2: string;
  type: AspectType;
  angle: number;
  separation: number;
  deviation: number;
  orb: number;
  strength: number;
  /** null when one side is an angle (no speed). */
  isApplying: boolean | null;
  isOutOfSign: boolean;
  symbol: string;
}
export interface ChartPattern {
  type: string;
  bodies: string[];
  aspects: ChartAspect[];
  description: string;
}
export interface ChartSummary {
  elements: { fire: string[]; earth: string[]; air: string[]; water: string[] };
  modalities: { cardinal: string[]; fixed: string[]; mutable: string[] };
  polarity: { positive: number; negative: number };
  /** Counts by house: north = houses 1–6 (below the horizon), south = 7–12, east = 10–3, west = 4–9. */
  hemispheres: { north: number; south: number; east: number; west: number };
  quadrants: { first: string[]; second: string[]; third: string[]; fourth: string[] };
  retrograde: string[];
  dignities: { domicile: string[]; exaltation: string[]; detriment: string[]; fall: string[]; peregrine: string[] };
}
export interface Chart {
  /** TT Julian Date of the bodies. */
  jd: number;
  /** UT Julian Date of the Earth's rotation. */
  jdUT: number;
  /** TT − UT, seconds. */
  deltaT: number;
  latitude: number;
  longitude: number;
  frame: 'mean' | 'true';
  /** Local sidereal time (RAMC), degrees: mean, or apparent with nutation. */
  siderealTime: number;
  /** Obliquity of the ecliptic, degrees: mean, or true with nutation. */
  obliquity: number;
  /** The Sun's centre above the horizon. */
  isDaytime: boolean;
  planets: ChartBody[];
  points: ChartBody[];
  lots: ChartLot[];
  angles: { ascendant: ChartAngle; midheaven: ChartAngle; descendant: ChartAngle; imumCoeli: ChartAngle };
  houses: { system: HouseSystem; cusps: ChartCusp[] };
  aspects: ChartAspect[];
  patterns: ChartPattern[];
  /** Over `planets`. */
  summary: ChartSummary;
  warnings: string[];
}

export declare const DEFAULT_CHART_BODIES: readonly Body[];
export declare const DEFAULT_CHART_POINTS: readonly Point[];
export declare const HOUSE_SYSTEMS: readonly HouseSystem[];

/** A chart for a civil birth moment and place. */
export declare function calculateChart(birth: BirthData, options?: ChartOptions): Chart;
/** A chart at a TT Julian Date for a place. */
export declare function calculateChartAt(jd: number, place: Place, options?: ChartOptions): Chart;
