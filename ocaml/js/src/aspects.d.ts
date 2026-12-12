export declare enum AspectType {
  Conjunction = 'conjunction',
  Sextile = 'sextile',
  Square = 'square',
  Trine = 'trine',
  Opposition = 'opposition',
  SemiSextile = 'semi-sextile',
  SemiSquare = 'semi-square',
  Quintile = 'quintile',
  Sesquiquadrate = 'sesquiquadrate',
  Biquintile = 'biquintile',
  Quincunx = 'quincunx',
  Septile = 'septile',
  Novile = 'novile',
  Decile = 'decile',
}
export declare enum PatternType {
  TSquare = 'T-Square',
  GrandTrine = 'Grand Trine',
  GrandCross = 'Grand Cross',
  Yod = 'Yod',
  Kite = 'Kite',
  MysticRectangle = 'Mystic Rectangle',
  Stellium = 'Stellium',
}
export type AspectClassification = 'major' | 'minor';
export type AspectNature = 'harmonious' | 'dynamic' | 'neutral';

export interface AspectDefinition {
  type: AspectType;
  /** Exact angle in degrees, 0–180. */
  angle: number;
  symbol: string;
  defaultOrb: number;
  classification: AspectClassification;
  nature: AspectNature;
  name: string;
  /** 360 / angle (Infinity for the conjunction). */
  harmonic: number;
}
/** A detected aspect between two bodies. */
export interface Aspect {
  body1: string;
  body2: string;
  type: AspectType;
  angle: number;
  /** Shortest-arc separation, 0–180°. */
  separation: number;
  /** |separation − angle|. */
  deviation: number;
  orb: number;
  /** 100 at exact, 0 at the orb's edge (rounded half up). */
  strength: number;
  /** Instantaneous: the deviation is shrinking right now. null without both speeds. */
  isApplying: boolean | null;
  isOutOfSign: boolean;
  symbol: string;
}
export interface AspectConfig {
  /** Default: the five major aspects. */
  aspectTypes?: AspectType[];
  orbs?: Partial<Record<AspectType, number>>;
  includeOutOfSign?: boolean;
  outOfSignPenalty?: number;
  minimumStrength?: number;
  includeApplying?: boolean;
}
export interface AspectBody {
  name: string;
  /** Ecliptic longitude in degrees (any real). */
  longitude: number;
  /** Degrees per day; negative = retrograde. */
  longitudeSpeed?: number;
}
export interface AspectCalculationResult {
  aspects: Aspect[];
  config: AspectConfig;
  bodies: string[];
  pairsChecked: number;
}
export interface AspectPattern {
  type: PatternType;
  /** The input name strings. */
  bodies: string[];
  aspects: Aspect[];
  description: string;
}

export declare const ALL_ASPECTS: AspectType[];
export declare const MAJOR_ASPECTS: AspectType[];
export declare const MINOR_ASPECTS: AspectType[];
export declare const KEPLER_ASPECTS: AspectType[];
export declare const ASPECT_DEFINITIONS: Record<AspectType, AspectDefinition>;
export declare const ASPECT_SIGN_SEPARATIONS: Record<AspectType, number[]>;
export declare const DEFAULT_ORBS: Record<AspectType, number>;

/** Exact reduction to [0, 360). */
export declare function normalizeAngle(angle: number): number;
/** Shortest arc in [0, 180]; below 1e-4° reads as 0. */
export declare function angularSeparation(lon1: number, lon2: number): number;
/** lon2 − lon1 in (−180, 180]; below 1e-4° reads as 0. */
export declare function signedAngle(lon1: number, lon2: number): number;
export declare function anglesAreEqual(angle1: number, angle2: number, epsilon?: number): boolean;
export declare function midpoint(lon1: number, lon2: number): number;
export declare function getSignIndex(longitude: number): number;
export declare function signSeparation(lon1: number, lon2: number): number;

export declare function getOrb(aspectType: AspectType, config?: AspectConfig): number;
export declare function calculateStrength(deviation: number, orb: number): number;
export declare function isWithinOrb(separation: number, aspectAngle: number, orb: number): boolean;
export declare function applyOutOfSignPenalty(
  strength: number,
  isOutOfSign: boolean,
  penalty: number,
): number;
export declare function findMatchingAspect(
  separation: number,
  config?: AspectConfig,
): { aspect: AspectDefinition; deviation: number } | null;
export declare function findAllMatchingAspects(
  separation: number,
  config?: AspectConfig,
): Array<{ aspect: AspectDefinition; deviation: number }>;
export declare function createAspectConfig(partial?: Partial<AspectConfig>): Required<AspectConfig>;

export declare function isOutOfSign(lon1: number, lon2: number, aspectType: AspectType): boolean;
export declare function detectAspect(
  body1: AspectBody,
  body2: AspectBody,
  config?: AspectConfig,
): Aspect | null;
/** Every unordered pair once, strongest first. */
export declare function findAllAspects(bodies: AspectBody[], config?: AspectConfig): Aspect[];
export declare function calculateAspects(
  bodies: AspectBody[],
  config?: AspectConfig,
): AspectCalculationResult;
export declare function getAspectSummary(aspects: Aspect[]): Record<AspectType, number>;
export declare function filterAspectsByType(
  aspects: Aspect[],
  types: AspectType | AspectType[],
): Aspect[];
export declare function filterAspectsByBody(aspects: Aspect[], bodyName: string): Aspect[];
export declare function getStrongestAspect(aspects: Aspect[], bodyName: string): Aspect | null;
export declare function formatAspect(aspect: Aspect): string;

export declare function findPatterns(aspects: Aspect[]): AspectPattern[];
export declare function detectTSquare(aspects: Aspect[]): AspectPattern[];
export declare function detectGrandTrine(aspects: Aspect[]): AspectPattern[];
export declare function detectGrandCross(aspects: Aspect[]): AspectPattern[];
export declare function detectYod(aspects: Aspect[]): AspectPattern[];
export declare function detectKite(aspects: Aspect[]): AspectPattern[];
export declare function detectMysticRectangle(aspects: Aspect[]): AspectPattern[];
export declare function detectStellium(aspects: Aspect[]): AspectPattern[];
export declare function getPatternSummary(patterns: AspectPattern[]): Record<PatternType, number>;
export declare function formatPattern(pattern: AspectPattern): string;
