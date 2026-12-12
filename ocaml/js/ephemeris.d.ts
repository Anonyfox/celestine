import type { JulianDateTT } from 'celestine/time';
/** Apparent geocentric angles in degrees, distance in AU, longitudeSpeed in degrees/day. */
export interface PlanetPosition {
  longitude: number;
  latitude: number;
  distance: number;
  longitudeSpeed: number;
  isRetrograde: boolean;
}
export interface EphemerisOptions {
  /** Defaults to true. Disabling speed returns 0 and isRetrograde=false. */
  includeSpeed?: boolean;
  /** Use the true equinox of date. Defaults to the mean equinox of date. */
  includeNutation?: boolean;
  /** Accepted for compatibility. The planetary models include annual aberration. */
  includeAberration?: boolean;
  /** Accepted for compatibility. The planetary models include light time. */
  includeLightTime?: boolean;
}
export declare function getSunPosition(
  jdTT: JulianDateTT,
  options?: EphemerisOptions,
): PlanetPosition;
export declare function getMercuryPosition(
  jdTT: JulianDateTT,
  options?: EphemerisOptions,
): PlanetPosition;
/** Share immutable Earth calculations across bodies at the same TT instant. */
export declare function atTT(
  jdTT: JulianDateTT,
  options?: EphemerisOptions,
): {
  position(body: CelestialBody): PlanetPosition;
  sun(): PlanetPosition;
  mercury(): PlanetPosition;
};

export declare const CelestialBody: {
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
  readonly Chiron: 'Chiron';
  readonly Ceres: 'Ceres';
  readonly Pallas: 'Pallas';
  readonly Juno: 'Juno';
  readonly Vesta: 'Vesta';
  readonly NorthNode: 'NorthNode';
  readonly SouthNode: 'SouthNode';
  readonly TrueNorthNode: 'TrueNorthNode';
  readonly TrueSouthNode: 'TrueSouthNode';
  readonly Lilith: 'Lilith';
  readonly TrueLilith: 'TrueLilith';
};
export type CelestialBody = keyof typeof CelestialBody;
/** Bodies with a physical distance for topocentric observation. */
export type PhysicalBody = Exclude<CelestialBody, 'NorthNode' | 'SouthNode' | 'TrueNorthNode' | 'TrueSouthNode' | 'Lilith' | 'TrueLilith'>;
export declare const DEFAULT_BODIES: readonly CelestialBody[];
/** Small bodies use fitted positions from JD 2378497 through 2524594 TT,
 * inclusive, and Keplerian positions outside. Named and batch calls agree. */
export declare function getPosition(
  body: CelestialBody,
  tt: JulianDateTT,
  options?: EphemerisOptions,
): PlanetPosition;
export declare function getAllPositions(
  tt: JulianDateTT,
  bodies?: readonly CelestialBody[],
  options?: EphemerisOptions,
): Map<CelestialBody, PlanetPosition>;
export declare const getMoonPosition: typeof getSunPosition;
export declare const getVenusPosition: typeof getSunPosition;
export declare const getMarsPosition: typeof getSunPosition;
export declare const getJupiterPosition: typeof getSunPosition;
export declare const getSaturnPosition: typeof getSunPosition;
export declare const getUranusPosition: typeof getSunPosition;
export declare const getNeptunePosition: typeof getSunPosition;
export declare const getPlutoPosition: typeof getSunPosition;
export declare const getChironPosition: typeof getSunPosition;
export declare const getCeresPosition: typeof getSunPosition;
export declare const getPallasPosition: typeof getSunPosition;
export declare const getJunoPosition: typeof getSunPosition;
export declare const getVestaPosition: typeof getSunPosition;
export interface LunarNodePosition {
  northNode: number;
  southNode: number;
  speed: number;
  isRetrograde: boolean;
}
export interface LilithPosition {
  longitude: number;
  speed: number;
  isRetrograde: boolean;
}
export declare function getMeanNode(tt: JulianDateTT): LunarNodePosition;
export declare function getTrueNode(tt: JulianDateTT): LunarNodePosition;
export { getTrueNode as getNorthNode };
export declare function getMeanLilith(tt: JulianDateTT): LilithPosition;
export declare function getTrueLilith(tt: JulianDateTT): LilithPosition;
export { getMeanLilith as getLilith };
export declare function getMeanNodeLongitude(tt: JulianDateTT): number;
export declare function getTrueNodeLongitude(tt: JulianDateTT): number;
export declare function getSouthNodeLongitude(tt: JulianDateTT): number;
export declare function getMeanLilithLongitude(tt: JulianDateTT): number;
export declare function getTrueLilithLongitude(tt: JulianDateTT): number;
export declare function getAllPositionsObject(
  tt: JulianDateTT,
  bodies?: readonly CelestialBody[],
  options?: EphemerisOptions,
): Partial<Record<CelestialBody, PlanetPosition>>;

export interface Vector {
  x: number;
  y: number;
  z: number;
}
export interface Observer {
  latitude: number;
  longitude: number;
  elevation?: number;
}
export interface Horizontal {
  vector: Vector;
  distance: number;
  altitude: number;
  azimuth: number;
  /** Topocentric hour angle in degrees, west positive, from −180 to +180. */
  hourAngle: number;
}
export interface MoonPhase {
  elongation: number;
  phaseAngle: number;
  illumination: number;
  waxing: boolean;
}
export declare function meanObliquity(tt: JulianDateTT): number;
export declare const trueObliquity: typeof meanObliquity, nutationInLongitude: typeof meanObliquity;
export declare function equatorialVector(
  obliquityDegrees: number,
  position: PlanetPosition,
): Vector;
export declare function observeBody(
  body: CelestialBody,
  tt: JulianDateTT,
  observer: Observer,
): Horizontal;
export declare function getMoonPhase(tt: JulianDateTT): MoonPhase;
export declare function lunarOrbit(tt: JulianDateTT): { ascendingNode: number; apogee: number };
export declare function observerAtInstant(
  instant: import('celestine/time').Instant,
  observer: Observer,
): (body: CelestialBody) => Horizontal;

/** Apparent centre separation in degrees. Omit the site for geocentric geometry. */
export declare function angularSeparation(first: PhysicalBody, second: PhysicalBody, tt: JulianDateTT, observer?: Observer): number;
