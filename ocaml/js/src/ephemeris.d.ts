/** Supported bodies (the Moon, lunar nodes and Lilith join with modules 6–7). */
export declare const Planet: {
  readonly Sun: 'Sun';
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
};
export type Planet = (typeof Planet)[keyof typeof Planet];

export declare const DEFAULT_BODIES: readonly Planet[];

/**
 * Geocentric apparent position (light time and annual aberration applied) in the mean ecliptic
 * and equinox of date, or the true equinox with `includeNutation`. Every field is NaN outside the
 * body's span: 1000–3000 CE (Sun, planets, Pluto), 1600–2500 CE (Chiron, Ceres, Pallas, Juno, Vesta).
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
