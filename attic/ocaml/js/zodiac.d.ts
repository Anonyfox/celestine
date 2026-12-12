export declare function sign(longitude: number): Sign;
export declare function signName(longitude: number): string;
export declare function degreeInSign(longitude: number): number;
export declare enum Sign {
  Aries = 0,
  Taurus = 1,
  Gemini = 2,
  Cancer = 3,
  Leo = 4,
  Virgo = 5,
  Libra = 6,
  Scorpio = 7,
  Sagittarius = 8,
  Capricorn = 9,
  Aquarius = 10,
  Pisces = 11,
}
export declare const Element: {
  readonly Fire: 'Fire';
  readonly Earth: 'Earth';
  readonly Air: 'Air';
  readonly Water: 'Water';
};
export type Element = (typeof Element)[keyof typeof Element];
export declare const Modality: {
  readonly Cardinal: 'Cardinal';
  readonly Fixed: 'Fixed';
  readonly Mutable: 'Mutable';
};
export type Modality = (typeof Modality)[keyof typeof Modality];
export declare const Polarity: {
  readonly Positive: 'Positive';
  readonly Negative: 'Negative';
};
export type Polarity = (typeof Polarity)[keyof typeof Polarity];
export declare const Planet: {
  readonly Sun: 'Sun';
  readonly Moon: 'Moon';
  readonly Mercury: 'Mercury';
  readonly Venus: 'Venus';
  readonly Mars: 'Mars';
  readonly Jupiter: 'Jupiter';
  readonly Saturn: 'Saturn';
  readonly Uranus: 'Uranus';
  readonly Neptune: 'Neptune';
  readonly Pluto: 'Pluto';
};
export type Planet = (typeof Planet)[keyof typeof Planet];
export declare const DignityState: {
  readonly Domicile: 'Domicile';
  readonly Exaltation: 'Exaltation';
  readonly Peregrine: 'Peregrine';
  readonly Detriment: 'Detriment';
  readonly Fall: 'Fall';
};
export type DignityState = (typeof DignityState)[keyof typeof DignityState];
export interface ZodiacPosition {
  sign: Sign;
  signName: string;
  longitude: number;
  degreeInSign: number;
  degree: number;
  minute: number;
  second: number;
  formatted: string;
}
export interface SignInfo {
  sign: Sign;
  name: string;
  symbol: string;
  element: Element;
  modality: Modality;
  polarity: Polarity;
  ruler: Planet;
  traditionalRuler: Planet;
  modernRuler?: Planet;
  startDegree: number;
  endDegree: number;
}
export interface Dignity {
  planet: Planet;
  sign: Sign;
  state: DignityState;
  strength: number;
  description: string;
  exaltationDegree?: number;
}
export interface ExaltationData {
  sign: Sign;
  degree: number;
}
export interface FormatOptions {
  includeSeconds?: boolean;
  includeSign?: boolean;
  useSymbol?: boolean;
  decimalDegrees?: boolean;
}
export declare function eclipticToZodiac(longitude: number): ZodiacPosition;
export declare function formatZodiacPosition(
  position: ZodiacPosition,
  options?: FormatOptions,
): string;
export declare function getSignInfo(sign: Sign): Readonly<SignInfo>;
export declare function getSignName(sign: Sign): string;
export declare function getSignSymbol(sign: Sign): string;
export declare function getPlanetaryDignity(planet: Planet, sign: Sign, degree?: number): Dignity;
export declare function isRuler(planet: Planet, sign: Sign): boolean;
export declare function isDetriment(planet: Planet, sign: Sign): boolean;
export declare function isExalted(planet: Planet, sign: Sign): boolean;
export declare function isFall(planet: Planet, sign: Sign): boolean;
export declare const SIGN_DATA: Readonly<Record<Sign, Readonly<SignInfo>>>;
export declare const PLANETARY_RULERSHIPS: Readonly<Record<Planet, readonly Sign[]>>;
export declare const EXALTATIONS: Readonly<Record<Planet, Readonly<ExaltationData> | undefined>>;
export declare const PLANET_SYMBOLS: Readonly<Record<Planet, string>>;
export declare const DIGNITY_STRENGTH: Readonly<Record<Uppercase<DignityState>, number>>;
