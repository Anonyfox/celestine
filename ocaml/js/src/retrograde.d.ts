/** celestine/retrograde (compatibility): `getRetrogradeProgress` of celestine/transits. */
export type Planet =
  | 'Sun' | 'Moon' | 'Mercury' | 'Venus' | 'Mars' | 'Jupiter' | 'Saturn' | 'Uranus' | 'Neptune' | 'Pluto'
  | 'NorthNode' | 'SouthNode' | 'TrueNorthNode' | 'TrueSouthNode' | 'Lilith' | 'TrueLilith'
  | 'Chiron' | 'Ceres' | 'Pallas' | 'Juno' | 'Vesta';
export interface Instant {
  jd: number;
  jdUT: number;
}
export interface Station extends Instant {
  longitude: number;
  sign: number;
  signName: string;
}
export interface RetrogradePeriod {
  body: Planet;
  stationRetrograde: Station;
  stationDirect: Station;
  durationDays: number;
  shadow: { start: Instant; end: Instant; from: number; to: number };
}
export interface RetrogradeProgress {
  period: RetrogradePeriod;
  phase: 'pre-shadow' | 'retrograde' | 'post-shadow' | 'outside';
  progress: number;
}
export declare function getRetrogradeProgress(body: Planet, jd: number, options?: { includeNutation?: boolean }): RetrogradeProgress | null;
