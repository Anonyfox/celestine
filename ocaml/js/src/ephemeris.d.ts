/** Supported bodies and lunar points (main's names; True* are the osculating points). */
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
  readonly NorthNode: 'NorthNode';
  readonly SouthNode: 'SouthNode';
  readonly TrueNorthNode: 'TrueNorthNode';
  readonly TrueSouthNode: 'TrueSouthNode';
  readonly Lilith: 'Lilith';
  readonly TrueLilith: 'TrueLilith';
  readonly Chiron: 'Chiron';
  readonly Ceres: 'Ceres';
  readonly Pallas: 'Pallas';
  readonly Juno: 'Juno';
  readonly Vesta: 'Vesta';
};
export type Planet = (typeof Planet)[keyof typeof Planet];

export declare const DEFAULT_BODIES: readonly Planet[];

/**
 * Geocentric apparent position (light time and annual aberration applied) in the mean ecliptic
 * and equinox of date, or the true equinox with `includeNutation`. Every field is NaN outside the
 * body's span: 1000–3000 CE (Sun, Moon, planets, Pluto), 1600–2500 CE (Chiron, Ceres, Pallas, Juno, Vesta).
 */
export interface PlanetPosition {
  /** Ecliptic longitude, degrees [0, 360). */
  longitude: number;
  /** Ecliptic latitude, degrees. */
  latitude: number;
  /** Distance from Earth, AU. */
  distance: number;
  /** Rate of change of longitude, degrees/day (analytic; 0 with `includeSpeed: false`). */
  longitudeSpeed: number;
  /** Apparent retrograde motion: exactly `longitudeSpeed < 0` (false with `includeSpeed: false`). */
  isRetrograde: boolean;
}

export interface EphemerisOptions {
  /** Compute `longitudeSpeed` and `isRetrograde` (default true). */
  includeSpeed?: boolean;
  /** Refer longitudes to the true equinox of date (IAU 2000B-equivalent nutation; default false). */
  includeNutation?: boolean;
}

export type PlanetPositions = Map<Planet, PlanetPosition>;

/** @param jd Julian Date, TT. */
export declare function getSunPosition(jd: number, options?: EphemerisOptions): PlanetPosition;
/** Apparent geocentric Moon (distance in AU). */
export declare function getMoonPosition(jd: number, options?: EphemerisOptions): PlanetPosition;
export declare function getMercuryPosition(jd: number, options?: EphemerisOptions): PlanetPosition;
export declare function getVenusPosition(jd: number, options?: EphemerisOptions): PlanetPosition;
export declare function getMarsPosition(jd: number, options?: EphemerisOptions): PlanetPosition;
export declare function getJupiterPosition(jd: number, options?: EphemerisOptions): PlanetPosition;
export declare function getSaturnPosition(jd: number, options?: EphemerisOptions): PlanetPosition;
export declare function getUranusPosition(jd: number, options?: EphemerisOptions): PlanetPosition;
export declare function getNeptunePosition(jd: number, options?: EphemerisOptions): PlanetPosition;
export declare function getPlutoPosition(jd: number, options?: EphemerisOptions): PlanetPosition;
export declare function getChironPosition(jd: number, options?: EphemerisOptions): PlanetPosition;
export declare function getCeresPosition(jd: number, options?: EphemerisOptions): PlanetPosition;
export declare function getPallasPosition(jd: number, options?: EphemerisOptions): PlanetPosition;
export declare function getJunoPosition(jd: number, options?: EphemerisOptions): PlanetPosition;
export declare function getVestaPosition(jd: number, options?: EphemerisOptions): PlanetPosition;
export declare function getPosition(body: Planet, jd: number, options?: EphemerisOptions): PlanetPosition;
export declare function getAllPositions(
  jd: number,
  bodies?: readonly Planet[],
  options?: EphemerisOptions,
): PlanetPositions;
export declare function getAllPositionsObject(
  jd: number,
  bodies?: readonly Planet[],
  options?: EphemerisOptions,
): Record<string, PlanetPosition>;
export declare function isRetrograde(body: Planet, jd: number, options?: EphemerisOptions): boolean;

/** Lunar nodes: longitudes (degrees, mean ecliptic and equinox of date), rate (degrees/day). */
export interface LunarNodePosition {
  northNode: number;
  southNode: number;
  speed: number;
  isRetrograde: boolean;
}
/** Black Moon Lilith (lunar apogee): longitude (degrees), rate (degrees/day). */
export interface LilithPosition {
  longitude: number;
  speed: number;
  isRetrograde: boolean;
}
/** Mean node: module 4's Delaunay polynomial Ω, derived from the oracle. */
export declare function getMeanNode(jd: number): LunarNodePosition;
/** True node: the ascending node of the Moon's osculating geocentric orbit, exact rate. */
export declare function getTrueNode(jd: number): LunarNodePosition;
/** As in main: the true node. */
export declare function getNorthNode(jd: number): LunarNodePosition;
export declare function getMeanNodeLongitude(jd: number): number;
export declare function getTrueNodeLongitude(jd: number): number;
/** As in main: the true south node. */
export declare function getSouthNodeLongitude(jd: number): number;
/** Mean Lilith: mean apogee ϖ + 180°, ϖ = F + Ω − l from module 4's Delaunay polynomials. */
export declare function getMeanLilith(jd: number): LilithPosition;
/** True Lilith: the apogee of the Moon's osculating geocentric orbit, exact rate. */
export declare function getTrueLilith(jd: number): LilithPosition;
/** As in main: mean Lilith. */
export declare function getLilith(jd: number): LilithPosition;
export declare function getMeanLilithLongitude(jd: number): number;
export declare function getTrueLilithLongitude(jd: number): number;

/** An observer: geodetic latitude and east longitude in degrees, height above the WGS84 ellipsoid in metres. */
export interface Observer {
  latitude: number;
  longitude: number;
  elevation?: number;
}
/** Topocentric apparent place: RA and Dec (true equator and equinox of date), airless geometric
 * altitude, azimuth north through east, west-positive hour angle in [−180, 180] (degrees), and
 * the geometric topocentric range (AU). */
export interface TopocentricPlace {
  rightAscension: number;
  declination: number;
  azimuth: number;
  altitude: number;
  hourAngle: number;
  distance: number;
}
/** Elongation from the Sun and phase angle (degrees), illuminated fraction in [0, 1], waxing. */
export interface Phase {
  elongation: number;
  phaseAngle: number;
  illumination: number;
  waxing: boolean;
}
export type Horizon = 'sunrise' | 'moonrise' | 'civil' | 'nautical' | 'astronomical' | number;
/** Topocentric apparent place of a body for an observer at a UT Julian Date (bodies at UT + ΔT). */
export declare function observe(body: Planet, jdUT: number, observer: Observer): TopocentricPlace;
/** Phase of a body at a UT Julian Date, geocentric or for an observer. */
export declare function getPhase(body: Planet, jdUT: number, observer?: Observer): Phase;
export declare function getMoonPhase(jdUT: number, observer?: Observer): Phase;
/** Apparent angular separation of two bodies (degrees) at a UT Julian Date, geocentric or for an observer. */
export declare function getAngularSeparation(a: Planet, b: Planet, jdUT: number, observer?: Observer): number;
/** Apparent semidiameter (degrees) of a body's disk; NaN for bodies without a radius. */
export declare function getDiskRadius(body: Planet, jdUT: number, observer?: Observer): number;
/** Geometric centre altitude (degrees) marking a horizon event at a topocentric distance (AU):
 * rise/set of the upper limb with 34′ refraction, the Sun's centre at −6°, −12°, −18°, or a given altitude. */
export declare function horizonAltitude(body: Planet, horizon: Horizon, distance: number): number;
