export declare const AspectType: {
  readonly Conjunction: 'conjunction';
  readonly Sextile: 'sextile';
  readonly Square: 'square';
  readonly Trine: 'trine';
  readonly Opposition: 'opposition';
  readonly SemiSextile: 'semi-sextile';
  readonly SemiSquare: 'semi-square';
  readonly Quintile: 'quintile';
  readonly Sesquiquadrate: 'sesquiquadrate';
  readonly Biquintile: 'biquintile';
  readonly Quincunx: 'quincunx';
  readonly Septile: 'septile';
  readonly Novile: 'novile';
  readonly Decile: 'decile';
};
export type AspectType = (typeof AspectType)[keyof typeof AspectType];
export declare const PatternType: {
  readonly GrandCross: 'Grand Cross';
  readonly Kite: 'Kite';
  readonly MysticRectangle: 'Mystic Rectangle';
  readonly GrandTrine: 'Grand Trine';
  readonly TSquare: 'T-Square';
  readonly Yod: 'Yod';
  readonly Stellium: 'Stellium';
};
export type PatternType = (typeof PatternType)[keyof typeof PatternType];
export interface AspectBody {
  name: string;
  longitude: number;
  longitudeSpeed?: number;
}
export interface AspectDefinition {
  readonly type: AspectType;
  readonly angle: number;
  readonly symbol: string;
  readonly defaultOrb: number;
}
export declare const aspectDefinitions: readonly AspectDefinition[];
export interface AspectConfig {
  aspectTypes?: readonly AspectType[];
  orbs?: Partial<Record<AspectType, number>>;
  includeOutOfSign?: boolean;
  outOfSignPenalty?: number;
  minimumStrength?: number;
  includeApplying?: boolean;
}
export interface Aspect {
  body1: string;
  body2: string;
  type: AspectType;
  angle: number;
  separation: number;
  deviation: number;
  orb: number;
  strength: number;
  isApplying: boolean | null;
  isOutOfSign: boolean;
  symbol: string;
}
export interface AspectPattern {
  type: PatternType;
  bodies: string[];
  aspects: Aspect[];
  description: string;
}
export declare function detectAspect(
  a: AspectBody,
  b: AspectBody,
  config?: AspectConfig,
): Aspect | null;
export declare function findAllAspects(
  bodies: readonly AspectBody[],
  config?: AspectConfig,
): Aspect[];
export declare function findAspectsBetween(
  left: readonly AspectBody[],
  right: readonly AspectBody[],
  config?: AspectConfig,
): Aspect[];
export declare function calculateAspects(
  bodies: readonly AspectBody[],
  config?: AspectConfig,
): { aspects: Aspect[]; config: Required<AspectConfig>; bodies: string[]; pairsChecked: number };
export declare function findPatterns(aspects: readonly Aspect[]): AspectPattern[];
export declare const detectGrandCross: typeof findPatterns;
export declare const detectKite: typeof findPatterns;
export declare const detectMysticRectangle: typeof findPatterns;
export declare const detectGrandTrine: typeof findPatterns;
export declare const detectTSquare: typeof findPatterns;
export declare const detectYod: typeof findPatterns;
export declare const detectStellium: typeof findPatterns;
export declare function signedAngle(from: number, to: number): number;
export declare function angularSeparation(from: number, to: number): number;
export declare function midpoint(from: number, to: number): number;
export declare function indexAspects(aspects: readonly Aspect[]): {
  byBody: ReadonlyMap<string, readonly Aspect[]>;
  byType: ReadonlyMap<AspectType, readonly Aspect[]>;
};
export interface AspectCandidate {
  type: AspectType;
  angle: number;
  orb: number;
  deviation: number;
}
export declare function findMatchingAspects(
  separation: number,
  config?: AspectConfig,
): AspectCandidate[];
export declare function aspectMatcher(config?: AspectConfig): {
  within(bodies: readonly AspectBody[]): Aspect[];
  between(left: readonly AspectBody[], right: readonly AspectBody[]): Aspect[];
  matching(separation: number): AspectCandidate[];
};
