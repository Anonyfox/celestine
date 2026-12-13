// celestine/ephemeris: thin binding over the Melange output of ocaml/lib/ephemeris.ml
// (Spec.Ephemeris). Geocentric apparent positions (light time, annual aberration) in the mean
// ecliptic and equinox of date, optionally the true equinox (nutation). Input: Julian Date TT.
// Outside a body's derived span (1000–3000 CE; small bodies 1600–2500) every field is NaN.
import {
  body_names, mean_lilith_of, mean_node_of, position_at, positions_at, true_lilith_of, true_node_of,
} from 'celestine/ephemeris.js';

/** Bodies, as main's `Planet` string enum (bodies of later modules join as they land). */
export const Planet = /* @__PURE__ */ Object.freeze(
  Object.fromEntries(body_names.map((n) => [n, n])),
);
const index = /* @__PURE__ */ Object.fromEntries(body_names.map((n, i) => [n, i]));

/** Main's default set: Sun … Pluto, mean nodes, mean Lilith, the small bodies. */
export const DEFAULT_BODIES = /* @__PURE__ */ Object.freeze(
  body_names.filter((n) => n !== 'TrueNorthNode' && n !== 'TrueSouthNode' && n !== 'TrueLilith'),
);

const at = (i, jd, o) =>
  position_at(i, jd, o === undefined || o.includeSpeed !== false, o !== undefined && o.includeNutation === true);

const check = (jd) => {
  if (typeof jd !== 'number' || !Number.isFinite(jd)) throw new TypeError('jd must be a finite number');
};

export function getSunPosition(jd, options) { check(jd); return at(index.Sun, jd, options); }
export function getMoonPosition(jd, options) { check(jd); return at(index.Moon, jd, options); }
export function getMercuryPosition(jd, options) { check(jd); return at(index.Mercury, jd, options); }
export function getVenusPosition(jd, options) { check(jd); return at(index.Venus, jd, options); }
export function getMarsPosition(jd, options) { check(jd); return at(index.Mars, jd, options); }
export function getJupiterPosition(jd, options) { check(jd); return at(index.Jupiter, jd, options); }
export function getSaturnPosition(jd, options) { check(jd); return at(index.Saturn, jd, options); }
export function getUranusPosition(jd, options) { check(jd); return at(index.Uranus, jd, options); }
export function getNeptunePosition(jd, options) { check(jd); return at(index.Neptune, jd, options); }
export function getPlutoPosition(jd, options) { check(jd); return at(index.Pluto, jd, options); }
export function getChironPosition(jd, options) { check(jd); return at(index.Chiron, jd, options); }
export function getCeresPosition(jd, options) { check(jd); return at(index.Ceres, jd, options); }
export function getPallasPosition(jd, options) { check(jd); return at(index.Pallas, jd, options); }
export function getJunoPosition(jd, options) { check(jd); return at(index.Juno, jd, options); }
export function getVestaPosition(jd, options) { check(jd); return at(index.Vesta, jd, options); }

/** Position of any supported body by name. */
export function getPosition(body, jd, options) {
  check(jd);
  const i = index[body];
  if (i === undefined) throw new RangeError(`unknown body: ${body}`);
  return at(i, jd, options);
}

const indices = (bodies) =>
  bodies.map((b) => {
    const i = index[b];
    if (i === undefined) throw new RangeError(`unknown body: ${b}`);
    return i;
  });

// several bodies at one date share Earth's state and the frame of date
const many = (jd, bodies, o) =>
  positions_at(indices(bodies), jd, o === undefined || o.includeSpeed !== false, o !== undefined && o.includeNutation === true);

/** Positions of several bodies at one date, as a Map keyed by body name. */
export function getAllPositions(jd, bodies = DEFAULT_BODIES, options) {
  check(jd);
  const ps = many(jd, bodies, options);
  const out = new Map();
  for (let k = 0; k < bodies.length; k++) out.set(bodies[k], ps[k]);
  return out;
}

/** Same as getAllPositions, as a plain object. */
export function getAllPositionsObject(jd, bodies = DEFAULT_BODIES, options) {
  check(jd);
  const ps = many(jd, bodies, options);
  const out = {};
  for (let k = 0; k < bodies.length; k++) out[bodies[k]] = ps[k];
  return out;
}

/** True if the body is in apparent retrograde motion at jd. */
export function isRetrograde(body, jd, options) {
  return getPosition(body, jd, { ...options, includeSpeed: true }).isRetrograde;
}

// ---- lunar points (main's names). Mean: module 4's Delaunay polynomials; true: the osculating
// node and apogee of the Moon's geocentric orbit, with exact rates (Spec.Moon).

/** Mean lunar node (ascending and descending). */
export function getMeanNode(jd) { check(jd); return mean_node_of(jd); }
/** True (osculating) lunar node. */
export function getTrueNode(jd) { check(jd); return true_node_of(jd); }
/** The North Node, as main defines it: the true node. */
export function getNorthNode(jd) { return getTrueNode(jd); }
export function getMeanNodeLongitude(jd) { check(jd); return mean_node_of(jd).northNode; }
export function getTrueNodeLongitude(jd) { check(jd); return true_node_of(jd).northNode; }
/** South node of the true node, as main defines it. */
export function getSouthNodeLongitude(jd) { check(jd); return true_node_of(jd).southNode; }
/** Mean Black Moon Lilith: the mean lunar apogee. */
export function getMeanLilith(jd) { check(jd); return mean_lilith_of(jd); }
/** True (osculating) Black Moon Lilith: the apogee of the Moon's osculating orbit. */
export function getTrueLilith(jd) { check(jd); return true_lilith_of(jd); }
/** Lilith as most astrologers use it: the mean apogee. */
export function getLilith(jd) { return getMeanLilith(jd); }
export function getMeanLilithLongitude(jd) { check(jd); return mean_lilith_of(jd).longitude; }
export function getTrueLilithLongitude(jd) { check(jd); return true_lilith_of(jd).longitude; }

// ---- observation (Spec.Observe): UT Julian Dates (the observer's clock); bodies at UT + ΔT ----
import { disk_radius_at, horizon_altitude_at, observe_at, phase_at, separation_at } from 'celestine/observe.js';

const POINTS = new Set(['NorthNode', 'SouthNode', 'TrueNorthNode', 'TrueSouthNode', 'Lilith', 'TrueLilith']);
const physical = (body) => {
  const i = index[body];
  if (i === undefined || POINTS.has(body)) throw new RangeError(`not an observable body: ${body}`);
  return i;
};
const finite = (x, what) => {
  if (typeof x !== 'number' || !Number.isFinite(x)) throw new TypeError(`${what} must be a finite number`);
  return x;
};
const site = (o) => {
  if (o === null || typeof o !== 'object') throw new TypeError('observer must be { latitude, longitude, elevation? }');
  return [finite(o.latitude, 'observer.latitude'), finite(o.longitude, 'observer.longitude'), o.elevation === undefined ? 0 : finite(o.elevation, 'observer.elevation')];
};
const maybe = (o) => (o === undefined ? [false, 0, 0, 0] : [true, ...site(o)]);

/** Topocentric apparent place of a body for an observer at a UT Julian Date. */
export function observe(body, jdUT, observer) {
  check(jdUT);
  const [lat, lon, h] = site(observer);
  return observe_at(physical(body), jdUT, lat, lon, h);
}
/** Elongation, phase angle, illuminated fraction and waxing of a body (geocentric, or for an observer). */
export function getPhase(body, jdUT, observer) {
  check(jdUT);
  const i = physical(body);
  if (body === 'Sun') throw new RangeError('the Sun has no phase');
  const [has, lat, lon, h] = maybe(observer);
  return phase_at(i, jdUT, has, lat, lon, h);
}
/** The Moon's phase (geocentric, or for an observer). */
export function getMoonPhase(jdUT, observer) { return getPhase('Moon', jdUT, observer); }
/** Apparent angular separation of two bodies in degrees (geocentric, or for an observer). */
export function getAngularSeparation(a, b, jdUT, observer) {
  check(jdUT);
  const [has, lat, lon, h] = maybe(observer);
  return separation_at(physical(a), physical(b), jdUT, has, lat, lon, h);
}
/** Apparent semidiameter of a body's disk in degrees (geocentric, or for an observer); NaN for bodies without a radius. */
export function getDiskRadius(body, jdUT, observer) {
  check(jdUT);
  const [has, lat, lon, h] = maybe(observer);
  return disk_radius_at(physical(body), jdUT, has, lat, lon, h);
}
const HORIZON = { sunrise: 0, moonrise: 1, civil: 2, nautical: 3, astronomical: 4 };
/** Geometric centre altitude (degrees) marking a horizon event at a topocentric distance (AU). */
export function horizonAltitude(body, horizon, distance) {
  const i = physical(body);
  finite(distance, 'distance');
  if (typeof horizon === 'number') return horizon_altitude_at(i, 5, finite(horizon, 'horizon'), distance);
  const k = HORIZON[horizon];
  if (k === undefined) throw new RangeError(`unknown horizon: ${horizon}`);
  return horizon_altitude_at(i, k, 0, distance);
}
