import type { JulianDateUT } from 'celestine/time';
import type { CelestialBody, MoonPhase } from 'celestine/ephemeris';
export type Method = 'Secondary' | 'Minor' | 'Tertiary' | 'SolarArc';
export interface Placement {
  body: CelestialBody;
  longitude: number;
  natalLongitude: number;
  /** Degrees per symbolic TT day. Solar-arc placements follow the directed Sun. */
  degreesPerSymbolicDay: number;
  /** Degrees per target UT day. */
  degreesPerTargetDay: number;
  isRetrograde: boolean;
  wasRetrograde: boolean;
}
export declare function symbolicDate(
  method: Method,
  birth: JulianDateUT,
  target: JulianDateUT,
): JulianDateUT;
/** Inverse of symbolicDate. Convert a symbolic TT event using toUT first. */
export declare function targetDate(method: Method, birth: JulianDateUT, symbolicUT: JulianDateUT): JulianDateUT;
export declare function getProgressedPositions(
  method: Method,
  birth: JulianDateUT,
  target: JulianDateUT,
  bodies: readonly CelestialBody[],
): Placement[];
export declare function getProgressedMoonPhase(
  method: Method,
  birth: JulianDateUT,
  target: JulianDateUT,
): MoonPhase;
import type { CalendarDateTime } from 'celestine/time';
export declare function getProgressedBodyFromDates(
  method: Method,
  body: CelestialBody,
  birth: Omit<CalendarDateTime, 'second'> & { second?: number },
  target: Pick<CalendarDateTime, 'year' | 'month' | 'day'> & Partial<CalendarDateTime>,
): Placement;
import type { AspectConfig, Aspect } from 'celestine/aspects';
export declare function progressedAspects(
  m: Method,
  birth: JulianDateUT,
  target: JulianDateUT,
  bodies: readonly CelestialBody[],
  relation?: 'natal' | 'progressed',
  config?: AspectConfig,
): Aspect[];

import type { JulianDateTT } from 'celestine/time';
import type { HouseDivision, HouseSystem } from 'celestine/houses';
export interface ProgressionOptions {
  method?: Method;
  angleMethod?: 'solar-arc' | 'symbolic-time';
  houseSystem?: HouseSystem;
  bodies?: readonly CelestialBody[];
  aspects?: AspectConfig;
}
export interface ProgressedChart {
  method: Method;
  angleMethod: NonNullable<ProgressionOptions['angleMethod']>;
  birthUT: JulianDateUT;
  targetUT: JulianDateUT;
  symbolicUT: JulianDateUT;
  symbolicTT: JulianDateTT;
  solarArc: number;
  angles: HouseDivision['angles'];
  natalHouses: HouseDivision;
  planets: {
    position: Placement;
    zodiac: ReturnType<typeof import('celestine/zodiac').eclipticToZodiac>;
    natalHouse: number;
  }[];
  moonPhase: MoonPhase;
  natalAspects: Aspect[];
  progressedAspects: Aspect[];
}
export declare function calculateProgression(
  birth: JulianDateUT,
  target: JulianDateUT,
  location: { latitude: number; longitude: number },
  options?: ProgressionOptions,
): ProgressedChart;

export declare function prepareProgression(
  birth: JulianDateUT,
  location: { latitude: number; longitude: number },
  options?: ProgressionOptions,
): (target: JulianDateUT) => ProgressedChart;
