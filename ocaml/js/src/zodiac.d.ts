/** Tropical signs, 0 = Aries (0°–30°) … 11 = Pisces (330°–360°). */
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
export declare enum Element {
  Fire = 'Fire',
  Earth = 'Earth',
  Air = 'Air',
  Water = 'Water',
}
export declare enum Modality {
  Cardinal = 'Cardinal',
  Fixed = 'Fixed',
  Mutable = 'Mutable',
}
export declare enum Polarity {
  Positive = 'Positive',
  Negative = 'Negative',
}
/** The ten traditional and modern planets of dignities (string values, as in the `ephemeris` module). */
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
  | 'Pluto';
export declare const Planet: { readonly [P in Planet]: P };
export declare enum DignityState {
  Domicile = 'Domicile',
  Exaltation = 'Exaltation',
  Peregrine = 'Peregrine',
  Detriment = 'Detriment',
  Fall = 'Fall',
}

/** A longitude split into sign, degree, minute and second. */
export interface ZodiacPosition {
  sign: Sign;
  signName: string;
  /** Normalised longitude in [0, 360). */
  longitude: number;
  /** Degrees inside the sign, [0, 30). */
  degreeInSign: number;
  /** 0–29. */
  degree: number;
  /** 0–59. */
  minute: number;
  /** 0–59: rounded half up, 60 clamped to 59 so the sign is never crossed. */
  second: number;
  /** `D°MM'SS" Sign`. */
  formatted: string;
}
export interface SignInfo {
  sign: Sign;
  name: string;
  symbol: string;
  element: Element;
  modality: Modality;
  polarity: Polarity;
  /** Modern ruler where one exists, else the traditional one. */
  ruler: Planet;
  traditionalRuler: Planet;
  /** Scorpio, Aquarius and Pisces only. */
  modernRuler?: Planet;
  startDegree: number;
  endDegree: number;
}
export interface Dignity {
  planet: Planet;
  sign: Sign;
  state: DignityState;
  /** +5, +4, 0, −4, −5. */
  strength: number;
  description: string;
  /** Present in the exaltation state only. */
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

export declare const SIGN_DATA: Record<Sign, SignInfo>;
export declare const PLANETARY_RULERSHIPS: Record<Planet, Sign[]>;
export declare const EXALTATIONS: Record<Planet, ExaltationData | undefined>;
export declare const PLANET_SYMBOLS: Record<Planet, string>;
export declare const DIGNITY_STRENGTH: {
  readonly DOMICILE: 5;
  readonly EXALTATION: 4;
  readonly PEREGRINE: 0;
  readonly DETRIMENT: -5;
  readonly FALL: -4;
};

/** Zodiac position of an ecliptic longitude in degrees (any finite value; throws otherwise). */
export declare function eclipticToZodiac(longitude: number): ZodiacPosition;
export declare function formatZodiacPosition(
  position: ZodiacPosition,
  options?: FormatOptions,
): string;
/** Throws for a sign outside 0–11. */
export declare function getSignInfo(sign: Sign): SignInfo;
export declare function getSignName(sign: Sign): string;
export declare function getSignSymbol(sign: Sign): string;
/** Precedence: domicile, detriment, exaltation, fall, peregrine. */
export declare function getPlanetaryDignity(planet: Planet, sign: Sign, degree?: number): Dignity;
export declare function isRuler(planet: Planet, sign: Sign): boolean;
export declare function isExalted(planet: Planet, sign: Sign): boolean;
export declare function isDetriment(planet: Planet, sign: Sign): boolean;
export declare function isFall(planet: Planet, sign: Sign): boolean;
