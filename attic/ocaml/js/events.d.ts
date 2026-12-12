import type { JulianDateTT, JulianDateUT } from 'celestine/time';
import type { CelestialBody, PhysicalBody } from 'celestine/ephemeris';
export interface Crossing {
  jd: JulianDateTT;
  jdUT: JulianDateUT;
  target: number;
  /** Direction on a crossing, false for a stationary touch. On a station, direction after the event. */
  retrograde: boolean;
}
export interface Eclipse {
  jd: JulianDateTT;
  jdUT: JulianDateUT;
  kind: 'Solar' | 'Lunar';
  classification: 'partial' | 'total' | 'annular' | 'penumbral' | 'hybrid';
  magnitude: number;
  gamma: number;
}
export declare function findCrossings(
  body: CelestialBody,
  targets: readonly number[],
  start: JulianDateTT,
  end: JulianDateTT,
  options?: { relativeTo?: CelestialBody; includeNutation?: boolean },
): Crossing[];
export declare function findSignIngresses(
  body: CelestialBody,
  start: JulianDateTT,
  end: JulianDateTT,
  options?: { includeNutation?: boolean },
): Crossing[];
export declare const findStations: typeof findSignIngresses;
export declare function findLunarPhases(start: JulianDateTT, end: JulianDateTT): Crossing[];
export declare const findSeasons: typeof findLunarPhases;
export declare function findEclipses(start: JulianDateTT, end: JulianDateTT): Eclipse[];
import type { Observer } from 'celestine/ephemeris';
export interface Contact {
  jd: JulianDateTT;
  jdUT: JulianDateUT;
  altitude: number;
}
export interface SolarLocal {
  maximum: Contact;
  azimuth: number;
  classification: 'none' | 'partial' | 'total' | 'annular';
  magnitude: number;
  obscuration: number;
  partial?: [Contact, Contact];
  central?: [Contact, Contact];
  visible: boolean;
}
export interface LunarLocal {
  maximum: Contact;
  penumbral?: [Contact, Contact];
  umbral?: [Contact, Contact];
  total?: [Contact, Contact];
  visible: boolean;
  visibleUmbral: boolean;
}
export declare function getSolarEclipseLocal(tt: JulianDateTT, observer: Observer): SolarLocal;
export declare function getLunarEclipseLocal(tt: JulianDateTT, observer: Observer): LunarLocal;
export declare function moonPhaseName(
  tt: JulianDateTT,
):
  | 'New'
  | 'WaxingCrescent'
  | 'FirstQuarter'
  | 'WaxingGibbous'
  | 'Full'
  | 'WaningGibbous'
  | 'LastQuarter'
  | 'WaningCrescent';

import type { AspectType } from 'celestine/aspects';
/** Half-open TT interval [start,end), mean equinox by default. */
export interface SearchInterval {
  start: JulianDateTT;
  end: JulianDateTT;
  includeNutation?: boolean;
}
export interface AspectQuery {
  moving: CelestialBody;
  target: CelestialBody | { readonly longitude: number };
  aspect: AspectType | number;
}
export interface AspectPass {
  queryIndex: number;
  start: JulianDateTT;
  end: JulianDateTT;
  exact: Crossing[];
}
export declare function findAspectTimes(query: AspectQuery, interval: SearchInterval): Crossing[];
export declare function findAspectPasses(
  queries: readonly (AspectQuery & { orb: number })[],
  interval: SearchInterval,
): AspectPass[];
import type { HouseDivision } from 'celestine/houses';
export interface HouseIngress {
  at: Crossing;
  fromHouse: number;
  toHouse: number;
}
export interface RetrogradePeriod {
  begins: Crossing;
  ends: Crossing;
  shadowStart?: JulianDateTT;
  shadowEnd?: JulianDateTT;
}
export declare function findHouseIngresses(
  body: CelestialBody,
  division: HouseDivision,
  interval: SearchInterval,
): HouseIngress[];
export declare function findRetrogradePeriods(
  body: CelestialBody,
  interval: SearchInterval,
): RetrogradePeriod[];

export interface ProgressedHit {
  targetUT: JulianDateUT;
  symbolicTT: JulianDateTT;
  retrograde: boolean;
}
export interface TargetInterval { start: JulianDateUT; end: JulianDateUT }
type ProgressionMethod = import('celestine/progressions').Method;
/** All progressed searches select events in the half-open target UT interval. */
export declare function findProgressedSignIngresses(method: ProgressionMethod, birth: JulianDateUT,
  body: CelestialBody, interval: TargetInterval): (ProgressedHit & {sign: number})[];
/** Oriented Moon-minus-Sun elongation. A common solar arc has no isolated phase events. */
export declare function findProgressedLunarPhases(method: ProgressionMethod, birth: JulianDateUT,
  interval: TargetInterval): (ProgressedHit & {angle: 0 | 90 | 180 | 270})[];
export declare function findProgressedAspectTimes(
  method: ProgressionMethod,
  birth: JulianDateUT,
  query: AspectQuery,
  interval: TargetInterval,
): ProgressedHit[];

interface IntervalOptions {
  includeNutation?: boolean;
  bodies?: readonly CelestialBody[];
}
/** TT boundaries, zero-based zodiac sign. Shared boundaries belong to the following span. */
export interface SignSpan {
  sign: number;
  start: JulianDateTT;
  end: JulianDateTT;
}
export interface SignReport {
  body: CelestialBody;
  startSign: number;
  endSign: number;
  ingresses: Crossing[];
  spans: SignSpan[];
}
export interface VoidPeriod extends SignSpan {
  lastAspect?: { body: CelestialBody; angle: number; jd: JulianDateTT };
}
export declare function getSignsDuring(
  start: JulianDateTT,
  end: JulianDateTT,
  options?: IntervalOptions,
): SignReport[];
export declare function findAscendantSigns(
  start: JulianDateTT,
  end: JulianDateTT,
  latitude: number,
  longitude: number,
  options?: { includeNutation?: boolean },
): SignSpan[];
/** Complete, unclipped void periods overlapping the inclusive search window. */
export declare function findVoidOfCourseMoon(
  start: JulianDateTT,
  end: JulianDateTT,
  options?: IntervalOptions,
): VoidPeriod[];

export interface RetrogradeProgress {
  period: RetrogradePeriod;
  phase: 'pre_shadow' | 'retrograde' | 'post_shadow' | 'outside' | 'unknown';
  midpointTT: JulianDateTT;
  midpointUT: JulianDateUT;
  percentDone: number;
}
/** Classify an instant against a previously computed period without any ephemeris search. */
export declare function getRetrogradeProgress(period: RetrogradePeriod, tt: JulianDateTT): RetrogradeProgress;
/** Active station pair, then observed shadow, then next complete station pair in the window. */
export declare function getRetrogradeProgress(body: CelestialBody, tt: JulianDateTT, interval?: SearchInterval): RetrogradeProgress | undefined;

/** Numeric thresholds use geometric centre altitude in degrees, default 0.
 * Solar/lunar upper limbs include 34′ of refraction and a distance-dependent
 * semidiameter. Solar twilight uses centre altitudes of −6°, −12° or −18°. */
export type Horizon<B extends PhysicalBody = PhysicalBody> =
  | number
  | (B extends 'Sun' ? 'sunrise' | 'civil' | 'nautical' | 'astronomical' : never)
  | (B extends 'Moon' ? 'moonrise' : never);
export interface HorizonEvent<K extends 'rise' | 'set' | 'touch' | 'upper' | 'lower'> {
  jd: JulianDateTT;
  jdUT: JulianDateUT;
  kind: K;
}
export interface AltitudeCrossings {
  initial: 'above' | 'below' | 'on';
  events: HorizonEvent<'rise' | 'set' | 'touch'>[];
}
/** Events in [start, end). At zero duration only the initial state is reported.
 * The horizon is locally level. Elevation changes parallax, with no terrain or dip correction. */
export declare function findAltitudeCrossings<B extends PhysicalBody>(
  body: B,
  observer: Observer,
  start: JulianDateTT,
  end: JulianDateTT,
  horizon?: Horizon<B>,
): AltitudeCrossings;
/** Crossings of topocentric hour angle 0° (upper) and 180° (lower), in [start, end).
 * At the geographic poles the observer's longitude defines the reference meridian. */
export declare function findMeridianPassages(
  body: PhysicalBody, observer: Observer, start: JulianDateTT, end: JulianDateTT
): HorizonEvent<'upper' | 'lower'>[];

export interface CloseApproach { jd: JulianDateTT; jdUT: JulianDateUT; separation: number }
export interface OccultationEvent extends CloseApproach {
  kind: 'externalIngress' | 'internalIngress' | 'closest' | 'internalEgress' | 'externalEgress' | 'externalGraze' | 'internalGraze';
  /** Unrefracted target-centre altitude in degrees. */
  altitude: number;
}
/** Local minima in [start, end). Separations are degrees. */
export declare function findClosestApproaches(first: PhysicalBody, second: PhysicalBody, start: JulianDateTT, end: JulianDateTT, observer?: import('celestine/ephemeris').Observer): CloseApproach[];
/** Each contact or closest approach appears in the window containing its own TT instant. */
export declare function findLunarOccultations(target: Exclude<PhysicalBody, 'Moon'>, observer: import('celestine/ephemeris').Observer, start: JulianDateTT, end: JulianDateTT): OccultationEvent[];

export interface ProgressedAngleQuery {
  axis: keyof HouseDivision['angles'];
  angleMethod: NonNullable<import('celestine/progressions').ProgressionOptions['angleMethod']>;
  latitude: number;
  longitude: number;
}
/** Geometric axis crossings in [start, end), with the entered zero-based sign. */
export declare function findProgressedAngleIngresses(method: ProgressionMethod, birth: JulianDateUT,
  query: ProgressedAngleQuery, interval: TargetInterval): (ProgressedHit & {sign: number})[];
export declare function findProgressedAngleAspectTimes(method: ProgressionMethod, birth: JulianDateUT,
  query: ProgressedAngleQuery & {natalLongitude: number; aspect: AspectType | number},
  interval: TargetInterval): ProgressedHit[];
