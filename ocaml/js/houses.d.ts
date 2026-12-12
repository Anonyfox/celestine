import type { JulianDateUT } from 'celestine/time';
export declare function houseAngles(
  ut: JulianDateUT,
  location: { latitude: number; longitude: number },
): { ascendant: number; descendant: number; imumCoeli: number; midheaven: number };
export type HouseSystem =
  | 'equal'
  | 'whole-sign'
  | 'porphyry'
  | 'placidus'
  | 'koch'
  | 'regiomontanus'
  | 'campanus';
export interface HouseDivision {
  readonly requested: HouseSystem;
  readonly system: HouseSystem;
  readonly angles: { ascendant: number; descendant: number; imumCoeli: number; midheaven: number };
  readonly cusps: readonly number[];
  readonly decreasing: boolean;
}
export declare const houseSystems: readonly HouseSystem[];
export declare function calculateHouses(
  ut: JulianDateUT,
  location: { latitude: number; longitude: number },
  system?: HouseSystem,
): HouseDivision;
export declare function calculateMultipleSystems(
  ut: JulianDateUT,
  location: { latitude: number; longitude: number },
): HouseDivision[];
export declare function housesFromSidereal(
  armc: number,
  latitude: number,
  obliquity: number,
  system?: HouseSystem,
): HouseDivision;
export declare function getHousePosition(division: HouseDivision, longitude: number): number;
export declare function housesAtInstant(instant:import('celestine/time').Instant, location:{latitude:number;longitude:number},system?:HouseSystem):HouseDivision;
export declare function cuspWidth(division:HouseDivision, house:number):number;
