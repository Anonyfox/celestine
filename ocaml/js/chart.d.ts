import type { JulianDateUT } from 'celestine/time';
import type { CelestialBody, EphemerisOptions, PlanetPosition } from 'celestine/ephemeris';
export declare function planetPositions(
  ut: JulianDateUT,
  bodies?: readonly CelestialBody[],
  options?: EphemerisOptions,
): PlanetPosition[];
export declare function calculateLots(
  ascendant: number,
  sun: number,
  moon: number,
  day: boolean,
): { fortune: number; spirit: number };
import type { JulianDateTT } from 'celestine/time';
import type { HouseDivision, HouseSystem } from 'celestine/houses';
export declare function chartSnapshot(
  ut: JulianDateUT,
  location: { latitude: number; longitude: number },
  system?: HouseSystem,
): {
  houses: HouseDivision;
  tt: JulianDateTT;
  angles: { ascendant: number; descendant: number; imumCoeli: number; midheaven: number };
  planets: {
    body: CelestialBody;
    position: PlanetPosition;
    sign: string;
    degree: number;
    house: number;
  }[];
  lots: { fortune: number; spirit: number };
};
import type { AspectConfig, Aspect } from 'celestine/aspects';
export declare function chartAspects(
  snapshot: ReturnType<typeof chartSnapshot>,
  config?: AspectConfig,
): Aspect[];
import type { Instant } from 'celestine/time';
import type { ZodiacPosition, Dignity } from 'celestine/zodiac';
import type { AspectType, AspectPattern } from 'celestine/aspects';
export interface BirthData {
  year: number;
  month: number;
  day: number;
  hour: number;
  minute: number;
  second?: number;
  timezone: number;
  latitude: number;
  longitude: number;
}
export interface ChartOptions {
  houseSystem?: HouseSystem;
  includeChiron?: boolean;
  includeAsteroids?: boolean;
  includeLots?: boolean;
  includePatterns?: boolean;
  includeNodes?: 'mean' | 'true' | 'both' | false;
  includeLilith?: 'mean' | 'true' | 'both' | false;
  aspectTypes?: readonly AspectType[];
  aspectOrbs?: Partial<Record<AspectType, number>>;
  minimumAspectStrength?: number;
  deltaT?: number | ((ut: JulianDateUT) => number);
}
export interface ChartPlanet extends ZodiacPosition, PlanetPosition {
  body: CelestialBody;
  name: string;
  house: number;
  dignity: Pick<Dignity, 'state' | 'strength' | 'description'>;
}
export interface ChartPoint extends ZodiacPosition {
  house: number;
  name: string;
  type: 'True' | 'Mean';
  longitudeSpeed: number;
}
export interface ChartLot extends ZodiacPosition {
  house: number;
  name: string;
  formula: string;
}
export interface ChartAngle extends ZodiacPosition {
  name: string;
  abbrev: 'ASC' | 'MC' | 'DSC' | 'IC';
}
export interface Chart {
  input: Required<BirthData>;
  options: Required<Omit<ChartOptions, 'deltaT'>> & Pick<ChartOptions, 'deltaT'>;
  calculated: Instant & {
    julianDate: JulianDateUT;
    julianCenturies: number;
    localSiderealTime: number;
    greenwichSiderealTime: number;
    obliquity: number;
    utcDateTime: Pick<Required<BirthData>, 'year' | 'month' | 'day' | 'hour' | 'minute' | 'second'>;
    isDaytime: boolean;
  };
  planets: ChartPlanet[];
  nodes: ChartPoint[];
  lilith: ChartPoint[];
  lots: ChartLot[];
  houses: {
    system: HouseSystem;
    requested: HouseSystem;
    systemName: string;
    cusps: (ZodiacPosition & { house: number; size: number })[];
  };
  angles: Record<'ascendant' | 'midheaven' | 'descendant' | 'imumCoeli', ChartAngle>;
  aspects: {
    all: Aspect[];
    byBody: Partial<Record<string, Aspect[]>>;
    byType: Partial<Record<AspectType, Aspect[]>>;
    count: number;
    summary: Record<
      'conjunctions' | 'trines' | 'squares' | 'sextiles' | 'oppositions' | 'minor',
      number
    >;
  };
  patterns: AspectPattern[];
  summary: {
    elements: Record<'fire' | 'earth' | 'air' | 'water', string[]>;
    modalities: Record<'cardinal' | 'fixed' | 'mutable', string[]>;
    quadrants: Record<'first' | 'second' | 'third' | 'fourth', string[]>;
    hemispheres: Record<'north' | 'south' | 'east' | 'west', number>;
    polarity: Record<'positive' | 'negative', number>;
    retrograde: string[];
    dignified: Record<'domicile' | 'exalted' | 'detriment' | 'fall' | 'peregrine', string[]>;
    patterns: string[];
  };
}
export declare function calculateChart(birth: BirthData, options?: ChartOptions): Chart;
export declare const DEFAULT_OPTIONS: Readonly<Chart['options']>;
export declare function getAvailableHouseSystems(
  latitude: number,
  tt?: JulianDateTT,
): HouseSystem[];
export declare function validateBirth(
  b: BirthData,
):
  | { valid: true; errors: []; warnings: string[]; normalized: Required<BirthData> }
  | {
      valid: false;
      errors: { field: string; message: string; value: unknown }[];
      warnings: string[];
    };

export declare function getBodyHouse(
  division: HouseDivision,
  body: CelestialBody,
  tt: JulianDateTT,
): number;
export declare function houseChange(
  division: HouseDivision,
  previous: number,
  current: number,
): [number, number] | undefined;
export declare function transitAspects(
  tt: JulianDateTT,
  bodies: readonly CelestialBody[],
  natal: readonly { name: string; longitude: number; role?: 'angle' | 'luminary' | 'ordinary' }[],
  config?: AspectConfig,
): Aspect[];

export interface TransitSnapshot {
  tt: JulianDateTT;
  moving: { body: CelestialBody; position: PlanetPosition; house: number }[];
  /** body1 is moving and body2 is fixed at its natal longitude. */
  aspects: Aspect[];
}
/** Default moving bodies are Sun and Mercury–Pluto. Targets are natal planets, nodes, ASC and MC. */
export declare function transitsAt(
  chart: Chart,
  tt: JulianDateTT,
  options?: { bodies?: readonly CelestialBody[]; aspects?: AspectConfig },
): TransitSnapshot;
