/** celestine/precise: the small bodies (compatibility; the same functions as celestine/ephemeris). */
export interface PlanetPosition {
  longitude: number;
  latitude: number;
  distance: number;
  longitudeSpeed: number;
  isRetrograde: boolean;
}
export interface EphemerisOptions {
  includeSpeed?: boolean;
  includeNutation?: boolean;
}
export declare const PRECISE_RANGE: { readonly startJD: number; readonly endJD: number };
export declare function getChironPosition(jd: number, options?: EphemerisOptions): PlanetPosition;
export declare function getCeresPosition(jd: number, options?: EphemerisOptions): PlanetPosition;
export declare function getPallasPosition(jd: number, options?: EphemerisOptions): PlanetPosition;
export declare function getJunoPosition(jd: number, options?: EphemerisOptions): PlanetPosition;
export declare function getVestaPosition(jd: number, options?: EphemerisOptions): PlanetPosition;
