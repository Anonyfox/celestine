// celestine/ephemeris: thin binding over the Melange output of ocaml/lib/ephemeris.ml
// (Spec.Ephemeris). Geocentric apparent positions (light time, annual aberration) in the mean
// ecliptic and equinox of date, optionally the true equinox (nutation). Input: Julian Date TT.
// Outside a body's derived span (1000–3000 CE; small bodies 1600–2500) every field is NaN.
import { body_names, position_at, positions_at } from 'celestine/ephemeris.js';

/** Bodies, as main's `Planet` string enum (bodies of later modules join as they land). */
export const Planet = /* @__PURE__ */ Object.freeze(
  Object.fromEntries(body_names.map((n) => [n, n])),
);
const index = /* @__PURE__ */ Object.fromEntries(body_names.map((n, i) => [n, i]));

export const DEFAULT_BODIES = /* @__PURE__ */ Object.freeze(body_names.slice());

const at = (i, jd, o) =>
  position_at(i, jd, o === undefined || o.includeSpeed !== false, o !== undefined && o.includeNutation === true);

const check = (jd) => {
  if (typeof jd !== 'number' || !Number.isFinite(jd)) throw new TypeError('jd must be a finite number');
};

export function getSunPosition(jd, options) { check(jd); return at(0, jd, options); }
export function getMercuryPosition(jd, options) { check(jd); return at(1, jd, options); }
export function getVenusPosition(jd, options) { check(jd); return at(2, jd, options); }
export function getMarsPosition(jd, options) { check(jd); return at(3, jd, options); }
export function getJupiterPosition(jd, options) { check(jd); return at(4, jd, options); }
export function getSaturnPosition(jd, options) { check(jd); return at(5, jd, options); }
export function getUranusPosition(jd, options) { check(jd); return at(6, jd, options); }
export function getNeptunePosition(jd, options) { check(jd); return at(7, jd, options); }
export function getPlutoPosition(jd, options) { check(jd); return at(8, jd, options); }
export function getChironPosition(jd, options) { check(jd); return at(9, jd, options); }
export function getCeresPosition(jd, options) { check(jd); return at(10, jd, options); }
export function getPallasPosition(jd, options) { check(jd); return at(11, jd, options); }
export function getJunoPosition(jd, options) { check(jd); return at(12, jd, options); }
export function getVestaPosition(jd, options) { check(jd); return at(13, jd, options); }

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
