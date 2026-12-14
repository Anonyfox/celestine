// celestine/transits: thin binding over the Melange output of ocaml/lib/transits.ml
// (Spec.Transits): moving bodies against fixed natal longitudes, on the certified crossings of
// module 11. Inputs are TT Julian Dates; every time carries `jd` (TT) and `jdUT`. Longitudes are
// apparent, mean ecliptic and equinox of date unless `includeNutation: true`.
import { angles as aspect_angles, calculate_strength, is_out_of_sign, symbols, type_index, type_names } from 'celestine/aspects.js';
import { body_names, domain_at, position_at, positions_at } from 'celestine/ephemeris.js';
import { stations_at, to_ut } from 'celestine/events.js';
import { house_ingresses_at, next_exact_at, passes_at, retrograde_periods_at, snapshot_at } from 'celestine/transits.js';
import { sign_names } from 'celestine/zodiac.js';

const index = /* @__PURE__ */ Object.fromEntries(body_names.map((n, i) => [n, i]));
const POINTS = new Set(['NorthNode', 'SouthNode', 'TrueNorthNode', 'TrueSouthNode', 'Lilith', 'TrueLilith']);
const STATIONARY = new Set(['Sun', 'Moon', ...POINTS]);

/** Main's transiting set: Sun, Mercury … Pluto (the Moon adds a pass every few days). */
export const DEFAULT_TRANSIT_BODIES = /* @__PURE__ */ Object.freeze(['Sun', 'Mercury', 'Venus', 'Mars', 'Jupiter', 'Saturn', 'Uranus', 'Neptune', 'Pluto']);
/** Base orbs by aspect (degrees), before the extensions of `transitOrb`. */
export const DEFAULT_TRANSIT_ORBS = /* @__PURE__ */ Object.freeze({
  conjunction: 3, opposition: 3, square: 2, trine: 2, sextile: 1.5,
  quincunx: 1, 'semi-sextile': 1, 'semi-square': 1, sesquiquadrate: 1,
  quintile: 0.5, biquintile: 0.5, septile: 0.5, novile: 0.5, decile: 0.5,
});
const SLOW = new Set(['Jupiter', 'Saturn', 'Uranus', 'Neptune', 'Pluto', 'Chiron']);
const ANGLES = new Set(['Ascendant', 'Midheaven', 'Descendant', 'Imum Coeli']);

const finite = (x, what) => {
  if (typeof x !== 'number' || !Number.isFinite(x)) throw new TypeError(`${what} must be a finite number`);
};
const bodyIndex = (body) => {
  const i = index[body];
  if (i === undefined) throw new RangeError(`unknown body: ${body}`);
  return i;
};
const span = (b) => domain_at(POINTS.has(b) || b === 'Moon' ? index.Sun : index[b]);
const window = (startJD, endJD, bodies) => {
  finite(startJD, 'startJD');
  finite(endJD, 'endJD');
  if (!(startJD <= endJD)) throw new RangeError('expected startJD <= endJD');
  for (const b of bodies) {
    const [lo, hi] = span(b);
    if (startJD < lo || endJD > hi) throw new RangeError(`${b} is modelled for JD ${lo}–${hi} (TT); the window lies outside it`);
  }
};
const nutation = (o) => o !== undefined && o.includeNutation === true;
const at = (jd) => ({ jd, jdUT: to_ut(jd) });
const norm = (x) => ((x % 360) + 360) % 360;

/** The kind of a natal point: luminary, angle, or the default planet. */
const kindOf = (p) => p.kind ?? (p.name === 'Sun' || p.name === 'Moon' ? 'luminary' : ANGLES.has(p.name) ? 'angle' : 'planet');

/** The default orb of a transit: the aspect's base orb (DEFAULT_TRANSIT_ORBS or `orbs`), +1 when
 * the transiting body is the Sun or the Moon, +1 for a natal luminary, +1 for a natal angle,
 * +0.5 for the slow bodies (Jupiter … Pluto, Chiron). */
export function transitOrb(body, point, aspect, orbs) {
  let o = orbs?.[aspect] ?? DEFAULT_TRANSIT_ORBS[aspect];
  if (o === undefined) throw new RangeError(`unknown aspect: ${aspect}`);
  if (body === 'Sun' || body === 'Moon') o += 1;
  const k = typeof point === 'string' ? kindOf({ name: point }) : kindOf(point);
  if (k === 'luminary') o += 1;
  if (k === 'angle') o += 1;
  if (SLOW.has(body)) o += 0.5;
  return o;
}

/** Natal points of a chart (celestine/chart): its planets, its points except the south nodes
 * (their aspects repeat the north nodes'), the ascendant and the midheaven. */
export function chartToNatalPoints(chart) {
  const out = [];
  for (const p of chart.planets) out.push({ name: p.name, longitude: p.longitude, kind: p.name === 'Sun' || p.name === 'Moon' ? 'luminary' : 'planet' });
  for (const p of chart.points) if (p.name !== 'SouthNode' && p.name !== 'TrueSouthNode') out.push({ name: p.name, longitude: p.longitude, kind: 'point' });
  out.push({ name: 'Ascendant', longitude: chart.angles.ascendant.longitude, kind: 'angle' });
  out.push({ name: 'Midheaven', longitude: chart.angles.midheaven.longitude, kind: 'angle' });
  return out;
}

const naturals = (natal) => {
  const pts = Array.isArray(natal) ? natal : natal && natal.planets ? chartToNatalPoints(natal) : null;
  if (!pts) throw new TypeError('natal must be an array of { name, longitude } or a chart');
  for (const p of pts) {
    if (p === null || typeof p !== 'object' || typeof p.name !== 'string') throw new TypeError('each natal point needs a name');
    finite(p.longitude, `longitude of ${p.name}`);
  }
  return pts;
};
const aspectList = (o) => {
  const types = o?.aspects ?? type_names.slice(0, 5);
  for (const t of types) if (type_index(t) < 0) throw new RangeError(`unknown aspect: ${t}`);
  return types;
};
// orbs per (point, aspect) for one body, flat point-major
const orbTable = (body, pts, types, o) => {
  const out = new Array(pts.length * types.length).fill(0);
  for (let j = 0; j < pts.length; j++)
    for (let k = 0; k < types.length; k++) {
      const x = typeof o?.orb === 'number' ? o.orb
        : typeof o?.orb === 'function' ? o.orb({ body, point: pts[j], aspect: types[k] })
        : transitOrb(body, pts[j], types[k], o?.orbs);
      if (!(x > 0) || !Number.isFinite(x)) throw new RangeError(`orb must be a positive number (${body}, ${pts[j].name}, ${types[k]})`);
      out[j * types.length + k] = x;
    }
  return out;
};

/** Transits at one instant: for each transiting body and natal point the closest aspect within
 * its orb, with the deviation, strength (100 at exact, 0 at the orb), applying or separating (the
 * sign of the deviation's rate) and whether the pair is out of sign. Sorted by strength. */
export function getTransits(natal, jd, options) {
  finite(jd, 'jd');
  const pts = naturals(natal);
  const bodies = options?.bodies ?? DEFAULT_TRANSIT_BODIES;
  for (const b of bodies) bodyIndex(b);
  window(jd, jd, bodies);
  const types = aspectList(options);
  const angles = Array.from(types, (t) => aspect_angles[type_index(t)]);
  const lons = Array.from(pts, (p) => norm(p.longitude));
  const ps = positions_at(bodies.map((b) => index[b]), jd, true, nutation(options));
  const out = [];
  for (let i = 0; i < bodies.length; i++) {
    const body = bodies[i], p = ps[i];
    const orbs = orbTable(body, pts, types, options);
    for (const r of snapshot_at(p.longitude, p.longitudeSpeed, lons, angles, orbs)) {
      const j = r[0], k = r[1], type = types[k], orb = orbs[j * types.length + k];
      out.push({
        body, point: pts[j].name, aspect: type, angle: angles[k], symbol: symbols[type_index(type)],
        longitude: p.longitude, longitudeSpeed: p.longitudeSpeed, isRetrograde: p.isRetrograde,
        separation: r[2], deviation: r[3], orb, strength: calculate_strength(r[3], orb),
        phase: r[4] === 1 ? 'applying' : 'separating', isOutOfSign: is_out_of_sign(p.longitude, lons[j], type),
      });
    }
  }
  return out.sort((a, b) => b.strength - a.strength || a.deviation - b.deviation);
}

/** Orb passes of transiting bodies over natal points in [startJD, endJD]: maximal stretches in
 * orb that contain an exact hit, each with its exact hits (several when retrograde motion brings
 * the body back) and the clipping at the window's ends. One certified sweep per body covers every
 * point, aspect and orb edge. Sorted by the first exact hit. */
export function searchTransits(natal, startJD, endJD, options) {
  const pts = naturals(natal);
  const bodies = options?.bodies ?? DEFAULT_TRANSIT_BODIES;
  for (const b of bodies) bodyIndex(b);
  window(startJD, endJD, bodies);
  const types = aspectList(options);
  const angles = Array.from(types, (t) => aspect_angles[type_index(t)]);
  const lons = Array.from(pts, (p) => norm(p.longitude));
  const out = [];
  for (const body of bodies) {
    const orbs = orbTable(body, pts, types, options);
    for (const p of passes_at(index[body], lons, angles, orbs, startJD, endJD, nutation(options))) {
      const type = types[p.aspect];
      out.push({
        body, point: pts[p.point].name, aspect: type, angle: angles[p.aspect], orb: orbs[p.point * types.length + p.aspect],
        enterJD: p.enter, enterJDUT: to_ut(p.enter), leaveJD: p.leave, leaveJDUT: to_ut(p.leave),
        exact: Array.from(p.exact, (jd, k) => ({ jd, jdUT: to_ut(jd), retrograde: p.exact_retrograde[k] })),
        durationDays: p.leave - p.enter, retrograde: p.exact_retrograde.some((x) => x),
        clipped: { start: p.enter === startJD, end: p.leave === endJD },
      });
    }
  }
  return out.sort((a, b) => a.exact[0].jd - b.exact[0].jd);
}

/** The next exact aspect of a body to a fixed longitude after `fromJD` (both orientations of
 * the aspect), within `maxDays` (default 3660), or null. */
export function findNextTransit(body, longitude, aspectAngle, fromJD, options) {
  const i = bodyIndex(body);
  finite(longitude, 'longitude');
  finite(aspectAngle, 'aspectAngle');
  finite(fromJD, 'fromJD');
  if (aspectAngle < 0 || aspectAngle > 180) throw new RangeError('aspectAngle must lie in [0, 180]');
  window(fromJD, fromJD, [body]);
  const max = options?.maxDays ?? 3660;
  finite(max, 'maxDays');
  const jd = next_exact_at(i, norm(longitude), aspectAngle, fromJD, max, nutation(options));
  if (Number.isNaN(jd)) return null;
  return { ...at(jd), retrograde: position_at(i, jd, true, nutation(options)).isRetrograde };
}

const cuspsOf = (cusps) => {
  const cs = Array.isArray(cusps) ? cusps : cusps?.houses?.cusps?.map((c) => c.longitude);
  if (!cs || cs.length !== 12) throw new TypeError('cusps must be 12 longitudes or a chart');
  for (const c of cs) finite(c, 'cusp');
  return Array.from(cs, norm);
};

/** House ingresses of a body over fixed natal cusps (12 longitudes or a chart): each crossing of
 * a cusp with the house entered and left; a retrograde crossing re-enters the previous house. */
export function findHouseIngresses(body, cusps, startJD, endJD, options) {
  const i = bodyIndex(body);
  const cs = cuspsOf(cusps);
  window(startJD, endJD, [body]);
  return Array.from(house_ingresses_at(i, cs, startJD, endJD, nutation(options)), (r) => ({
    ...at(r[0]), body, house: r[1], previousHouse: r[2], retrograde: r[3] === 1,
  }));
}

const station = (jd, longitude) => {
  const s = Math.floor(norm(longitude) / 30) % 12;
  return { jd, jdUT: to_ut(jd), longitude, sign: s, signName: sign_names[s] };
};
const periodOf = (body, p) => ({
  body,
  stationRetrograde: station(p.r_jd, p.r_lon),
  stationDirect: station(p.d_jd, p.d_lon),
  durationDays: p.d_jd - p.r_jd,
  shadow: {
    start: at(p.pre), end: at(p.post),
    // the zodiac arc covered three times: from the direct station's longitude to the retrograde one's
    from: p.d_lon, to: p.r_lon,
  },
});
const retrograding = (body) => {
  const i = bodyIndex(body);
  if (STATIONARY.has(body)) throw new RangeError(`${body} has no retrograde periods`);
  return i;
};

/** Retrograde periods overlapping [startJD, endJD] (station retrograde ≤ endJD, station direct ≥
 * startJD), with the stations and the shadow: from the last time the body stood at the direct
 * station's longitude before turning retrograde to the first time it regains the retrograde
 * station's longitude after turning direct. */
export function findRetrogradePeriods(body, startJD, endJD, options) {
  const i = retrograding(body);
  window(startJD, endJD, [body]);
  return Array.from(retrograde_periods_at(i, startJD, endJD, nutation(options)), (p) => periodOf(body, p));
}

/** Where a body stands in its retrograde cycle at `jd`: the period whose shadow contains `jd` (else
 * the next one), the phase ('pre-shadow' | 'retrograde' | 'post-shadow' | 'outside') and the
 * fraction of the retrograde motion done (0 before the station, 1 after the direct station). */
export function getRetrogradeProgress(body, jd, options) {
  const i = retrograding(body);
  finite(jd, 'jd');
  window(jd, jd, [body]);
  const [lo, hi] = span(body);
  // shadows last under a year for every body with stations
  const ps = retrograde_periods_at(i, Math.max(lo, jd - 400), Math.min(hi, jd + 800), nutation(options));
  const p = ps.find((x) => jd >= x.pre && jd <= x.post) ?? ps.find((x) => x.pre > jd);
  if (!p) return null;
  const period = periodOf(body, p);
  const phase = jd < p.pre || jd > p.post ? 'outside' : jd < p.r_jd ? 'pre-shadow' : jd <= p.d_jd ? 'retrograde' : 'post-shadow';
  return { period, phase, progress: Math.min(1, Math.max(0, (jd - p.r_jd) / (p.d_jd - p.r_jd))) };
}

// ---- compatibility (AGENTS.md consumer contract; REWRITE.md module 13) ----

/** Main's `findStationPoints`: stations as { body, type: 'station-retrograde' | 'station-direct',
 * jd, jdUT, longitude } in [startJD, endJD]; [] for bodies without stations or an empty window
 * (prefer celestine/events `findStations`). */
export function findStationPoints(body, startJD, endJD, options) {
  const i = index[body];
  if (i === undefined || STATIONARY.has(body) || !Number.isFinite(startJD) || !Number.isFinite(endJD) || startJD > endJD) return [];
  window(startJD, endJD, [body]);
  const ev = stations_at(i, startJD, endJD, nutation(options));
  return ev.times.map((jd, k) => ({
    body, type: ev.directions[k] < 0 ? 'station-retrograde' : 'station-direct', jd, jdUT: to_ut(jd), longitude: ev.values[k],
  }));
}

/** Main's `estimateNextAspect`: the TT Julian Date of the next exact aspect, now searched exactly
 * (main extrapolated one mean motion), or null within ten years (prefer `findNextTransit`). */
export function estimateNextAspect(body, natalLongitude, aspectAngle, fromJD) {
  const hit = findNextTransit(body, natalLongitude, aspectAngle, fromJD);
  return hit === null ? null : hit.jd;
}
