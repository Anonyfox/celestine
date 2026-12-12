/** The four angles, ecliptic longitudes in degrees [0, 360). */
export interface Angles {
  ascendant: number;
  midheaven: number;
  descendant: number;
  imumCoeli: number;
}
/** Twelve cusps, houses 1–12, ecliptic longitudes in degrees [0, 360). */
export interface HouseCusps {
  cusps: [number, number, number, number, number, number, number, number, number, number, number, number];
}
/** MC from local sidereal time and obliquity (degrees). */
export declare function calculateMidheaven(lst: number, obliquity: number): number;
/**
 * ASC from local sidereal time, obliquity and latitude (degrees). Outside the polar circles it is
 * the rising point; inside them, where cos ε + tan φ sin ε sin(lst) < 0, the setting point (main's
 * and ERFA's convention). Throws at |latitude| ≥ 90.
 */
export declare function calculateAscendant(lst: number, obliquity: number, latitude: number): number;
/** ASC, MC, DSC = ASC + 180°, IC = MC + 180°. Throws at |latitude| ≥ 90. */
export declare function calculateAngles(lst: number, obliquity: number, latitude: number): Angles;
export declare function equalHouses(ascendant: number): HouseCusps;
export declare function wholeSignHouses(ascendant: number): HouseCusps;
export declare function porphyryHouses(ascendant: number, midheaven: number): HouseCusps;
/** Porphyry at |latitude| ≥ 90 − obliquity. */
export declare function placidusHouses(
  ascendant: number,
  midheaven: number,
  latitude: number,
  obliquity: number,
): HouseCusps;
/** Porphyry at |latitude| ≥ 90 − obliquity. */
export declare function kochHouses(
  ascendant: number,
  midheaven: number,
  latitude: number,
  obliquity: number,
): HouseCusps;
export declare function regiomontanusHouses(
  ascendant: number,
  midheaven: number,
  latitude: number,
  obliquity: number,
): HouseCusps;
export declare function campanusHouses(
  ascendant: number,
  midheaven: number,
  latitude: number,
  obliquity: number,
): HouseCusps;
/** Mean obliquity of the ecliptic in degrees at T Julian centuries (TT) from J2000. */
export declare function meanObliquity(T: number): number;
/** Mean obliquity of the ecliptic in degrees at a TT Julian Date. */
export declare function obliquityOfEcliptic(jd: number): number;
