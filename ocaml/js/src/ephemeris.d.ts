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

/** Sun … Pluto, the mean nodes and Lilith, Chiron and the four large asteroids. */
export declare const DEFAULT_BODIES: readonly [
  'Sun',
  'Moon',
  'Mercury',
  'Venus',
  'Mars',
  'Jupiter',
  'Saturn',
  'Uranus',
  'Neptune',
  'Pluto',
  'NorthNode',
  'SouthNode',
  'Lilith',
  'Chiron',
  'Ceres',
  'Pallas',
  'Juno',
  'Vesta',
];

/**
 * Geocentric apparent position (light time and annual aberration applied) in the mean ecliptic
 * and equinox of date, or the true equinox with `includeNutation`. Every field is NaN outside the
 * body's span: 1000–3000 CE (Sun, Moon, planets, Pluto), 1800–2200 CE (Chiron, Ceres, Pallas, Juno, Vesta).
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

/** Positions keyed by body name, in the order asked. */
export type PlanetPositions<B extends Planet = Planet> = { [K in B]: PlanetPosition };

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
export declare function getPosition(
  body: Planet,
  jd: number,
  options?: EphemerisOptions,
): PlanetPosition;
/** Several bodies at one date (one shared Earth state and frame), keyed by name:
 * `const { Sun, Moon } = getAllPositions(jd, ['Sun', 'Moon'])`. */
export declare function getAllPositions<const B extends Planet = (typeof DEFAULT_BODIES)[number]>(
  jd: number,
  bodies?: readonly B[],
  options?: EphemerisOptions,
): PlanetPositions<B>;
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
/** Mean Lilith: mean apogee ϖ + 180°, ϖ = F + Ω − l from module 4's Delaunay polynomials. */
export declare function getMeanLilith(jd: number): LilithPosition;
/** True Lilith: the apogee of the Moon's osculating geocentric orbit, exact rate. */
export declare function getTrueLilith(jd: number): LilithPosition;

import type { Horizon, Observer } from './shared/types.js';

export type { Horizon, Observer } from './shared/types.js';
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
/** Topocentric apparent place of a body for an observer at a TT Julian Date (Earth rotation at UT1 = TT − ΔT). */
export declare function observe(body: Planet, jd: number, observer: Observer): TopocentricPlace;
/** Phase of a body at a TT Julian Date, geocentric or for an observer. */
export declare function getPhase(body: Planet, jd: number, observer?: Observer): Phase;
/** Apparent angular separation of two bodies (degrees) at a TT Julian Date, geocentric or for an observer. */
export declare function getAngularSeparation(
  a: Planet,
  b: Planet,
  jd: number,
  observer?: Observer,
): number;
/** Apparent semidiameter (degrees) of a body's disk; NaN for bodies without a radius. */
export declare function getDiskRadius(body: Planet, jd: number, observer?: Observer): number;
/** Geometric centre altitude (degrees) marking a horizon event at a topocentric distance (AU):
 * rise/set of the upper limb with 34′ refraction, the Sun's centre at −6°, −12°, −18°, or a given altitude. */
export declare function horizonAltitude(body: Planet, horizon: Horizon, distance: number): number;

/** A heliocentric body: the planets, Earth, Pluto and the small bodies. */
export type HeliocentricBody =
  | Exclude<
      Planet,
      | 'Sun'
      | 'Moon'
      | 'NorthNode'
      | 'SouthNode'
      | 'TrueNorthNode'
      | 'TrueSouthNode'
      | 'Lilith'
      | 'TrueLilith'
    >
  | 'Earth';
export interface HeliocentricPosition {
  /** Ecliptic longitude in degrees [0, 360). */
  longitude: number;
  /** Ecliptic latitude in degrees. */
  latitude: number;
  /** Distance from the Sun in AU. */
  distance: number;
}
/** Heliocentric geometric position in the mean ecliptic and equinox of date (default) or of J2000. */
export declare function getHeliocentricPosition(
  body: HeliocentricBody,
  jd: number,
  options?: { frame?: 'date' | 'j2000' },
): HeliocentricPosition;
/** Mean orbital elements in this model (mean ecliptic and equinox of J2000). */
export interface OrbitalElements {
  semiMajorAxis: number;
  eccentricity: number;
  inclination: number;
  ascendingNode: number;
  longitudeOfPerihelion: number;
  argumentOfPerihelion: number;
  meanLongitude: number;
  meanAnomaly: number;
  /** Degrees per day. */
  meanDailyMotion: number;
  /** Days. */
  period: number;
  /** Days between oppositions or conjunctions seen from Earth (Infinity for Earth). */
  synodicPeriod: number;
  perihelionDistance: number;
  aphelionDistance: number;
}
export declare function getOrbitalElements(body: HeliocentricBody, jd: number): OrbitalElements;
/** The Moon's mean arguments (degrees, mean ecliptic and equinox of date). */
export interface LunarArguments {
  meanLongitude: number;
  elongation: number;
  sunMeanAnomaly: number;
  moonMeanAnomaly: number;
  argumentOfLatitude: number;
  ascendingNode: number;
  perigee: number;
}
export declare function getLunarArguments(jd: number): LunarArguments;
/** Kepler's equation: eccentric and true anomaly (degrees) and radius / semi-major axis. */
export declare function keplerAnomalies(
  meanAnomaly: number,
  eccentricity: number,
): { eccentricAnomaly: number; trueAnomaly: number; radiusRatio: number };
/** The modelled Julian Date span (TT) of a body; positions outside it are NaN. */
export declare function getSupportedRange(body: Planet | 'Earth'): { start: number; end: number };

/** Main's name for the body enum (compatibility). */
export declare const CelestialBody: typeof Planet;
export type CelestialBody = Planet;
/** Main's `getNorthNode`: the true node (compatibility; prefer `getTrueNode`). */
export declare function getNorthNode(jd: number): LunarNodePosition;
