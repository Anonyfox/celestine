// celestine/chart: thin binding over the Melange output of ocaml/lib/chart.ml (Spec.Chart), which
// composes time, frames, the ephemeris, houses and aspects at one instant. The engine returns the
// numbers; this file validates input, places each longitude in the zodiac and builds the objects.
import { find_all_aspects, find_patterns } from 'celestine/aspects.js';
import { compute_at, system_names } from 'celestine/chart.js';
import { delta_t, to_ut } from 'celestine/delta_t.js';
import { body_names, domain_at } from 'celestine/ephemeris.js';
import { ecliptic_to_zodiac, element, modality, planet_index, planetary_dignity, polarity } from 'celestine/zodiac.js';
import { civilToUT } from './shared/civil.mjs';

const index = /* @__PURE__ */ Object.fromEntries(body_names.map((n, i) => [n, i]));
const SMALL = new Set(['Chiron', 'Ceres', 'Pallas', 'Juno', 'Vesta']);
const POINTS = new Set(['NorthNode', 'SouthNode', 'TrueNorthNode', 'TrueSouthNode', 'Lilith', 'TrueLilith']);
// the south nodes are the north nodes + 180°: their aspects repeat the north nodes'
const DERIVED = new Set(['SouthNode', 'TrueSouthNode']);

/** Sun … Pluto, Chiron and the four asteroids. */
export const DEFAULT_CHART_BODIES = /* @__PURE__ */ Object.freeze(['Sun', 'Moon', 'Mercury', 'Venus', 'Mars', 'Jupiter', 'Saturn', 'Uranus', 'Neptune', 'Pluto', 'Chiron', 'Ceres', 'Pallas', 'Juno', 'Vesta']);
/** The true nodes and mean Lilith. */
export const DEFAULT_CHART_POINTS = /* @__PURE__ */ Object.freeze(['TrueNorthNode', 'TrueSouthNode', 'Lilith']);
export const HOUSE_SYSTEMS = /* @__PURE__ */ Object.freeze(system_names.slice());

const finite = (x, what) => {
  if (typeof x !== 'number' || !Number.isFinite(x)) throw new TypeError(`${what} must be a finite number`);
};
const place = (p) => {
  if (p === null || typeof p !== 'object') throw new TypeError('expected a place { latitude, longitude }');
  finite(p.latitude, 'latitude');
  finite(p.longitude, 'longitude');
  if (!(Math.abs(p.latitude) < 90)) throw new RangeError('latitude must lie in (−90, 90): the ascendant is undefined at the poles');
  if (Math.abs(p.longitude) > 180) throw new RangeError('longitude must lie in [−180, 180] (east positive)');
};

const placed = (lon) => {
  const z = ecliptic_to_zodiac(lon);
  return { longitude: z.longitude, sign: z.sign, signName: z.signName, degree: z.degree, minute: z.minute, second: z.second, formatted: z.formatted };
};
const bodyOf = (name, p, house) => {
  const z = ecliptic_to_zodiac(p.longitude);
  const k = planet_index(name);
  return {
    name, longitude: z.longitude, latitude: p.latitude, distance: p.distance, longitudeSpeed: p.longitudeSpeed, isRetrograde: p.isRetrograde,
    sign: z.sign, signName: z.signName, degree: z.degree, minute: z.minute, second: z.second, formatted: z.formatted, house,
    dignity: k < 0 ? null : (({ state, strength, description }) => ({ state, strength, description }))(planetary_dignity(name, k, z.sign, undefined)),
  };
};

const list = (xs, what) => {
  if (!Array.isArray(xs)) throw new TypeError(`${what} must be an array of body names`);
  for (const x of xs) if (index[x] === undefined) throw new RangeError(`unknown body: ${x}`);
  return xs;
};

/** Placements by element, modality, polarity, hemisphere and quadrant (houses), retrograde
 * bodies and dignities, over the chart's planets. */
function summarize(planets) {
  const s = {
    elements: { fire: [], earth: [], air: [], water: [] },
    modalities: { cardinal: [], fixed: [], mutable: [] },
    polarity: { positive: 0, negative: 0 },
    hemispheres: { north: 0, south: 0, east: 0, west: 0 },
    quadrants: { first: [], second: [], third: [], fourth: [] },
    retrograde: [],
    dignities: { domicile: [], exaltation: [], detriment: [], fall: [], peregrine: [] },
  };
  const q = ['first', 'second', 'third', 'fourth'];
  for (const p of planets) {
    s.elements[element(p.sign).toLowerCase()].push(p.name);
    s.modalities[modality(p.sign).toLowerCase()].push(p.name);
    s.polarity[polarity(p.sign).toLowerCase()]++;
    // houses 1–6 lie below the horizon (north), 10–3 east of the meridian
    s.hemispheres[p.house <= 6 ? 'north' : 'south']++;
    s.hemispheres[p.house >= 10 || p.house <= 3 ? 'east' : 'west']++;
    s.quadrants[q[(p.house - 1) / 3 | 0]].push(p.name);
    if (p.isRetrograde) s.retrograde.push(p.name);
    if (p.dignity) s.dignities[p.dignity.state.toLowerCase()].push(p.name);
  }
  return s;
}

function build(jd, jdUT, where, options) {
  const o = options ?? {};
  const system = system_names.indexOf(o.houseSystem ?? 'placidus');
  if (system < 0) throw new RangeError(`unknown house system: ${o.houseSystem} (one of ${system_names.join(', ')})`);
  const warnings = [];
  const explicit = o.bodies !== undefined;
  let bodies = list(o.bodies ?? DEFAULT_CHART_BODIES, 'bodies');
  const points = list(o.points ?? DEFAULT_CHART_POINTS, 'points');
  for (const b of bodies) if (POINTS.has(b)) throw new RangeError(`${b} is a point: pass it in options.points`);
  for (const b of points) if (!POINTS.has(b)) throw new RangeError(`${b} is not a point: pass it in options.bodies`);
  // bodies outside their modelled span: the small bodies of the default set are left out with a
  // warning; anything requested explicitly throws
  bodies = bodies.filter((b) => {
    const [lo, hi] = domain_at(POINTS.has(b) || b === 'Moon' ? index.Sun : index[b]);
    if (jd >= lo && jd <= hi) return true;
    if (!explicit && SMALL.has(b)) {
      warnings.push(`${b} is modelled for JD ${lo}–${hi} (TT) and is left out`);
      return false;
    }
    throw new RangeError(`${b} is modelled for JD ${lo}–${hi} (TT); the chart's date lies outside it`);
  });
  const all = bodies.concat(points);
  const c = compute_at(all.map((b) => index[b]), jd, jdUT, where.latitude, where.longitude, system, o.includeNutation === true);
  if (c.system !== system)
    warnings.push(`${system_names[system]} houses are undefined inside the polar circles (|latitude| ≥ ${(90 - c.obliquity).toFixed(2)}°); porphyry is used`);
  const planets = [], pts = [];
  for (let k = 0; k < all.length; k++) (k < bodies.length ? planets : pts).push(bodyOf(all[k], c.positions[k], c.houses[k]));
  const cusps = c.cusps;
  const houses = {
    system: system_names[c.system],
    cusps: Array.from(cusps, (x, i) => {
      const next = cusps[(i + 1) % 12];
      return { house: i + 1, ...placed(x), size: ((next - x) % 360 + 360) % 360 };
    }),
  };
  const ascendant = c.ascendant, midheaven = c.midheaven;
  const angles = {
    ascendant: { name: 'Ascendant', ...placed(ascendant) },
    midheaven: { name: 'Midheaven', ...placed(midheaven) },
    descendant: { name: 'Descendant', ...placed(ascendant + 180) },
    imumCoeli: { name: 'Imum Coeli', ...placed(midheaven + 180) },
  };
  const lots = ['Fortune', 'Spirit'].map((name, k) => ({ name, ...placed(c.lots[k]), house: c.lot_houses[k] }));
  let aspects = [], patterns = [];
  if (o.aspects !== false) {
    const subjects = [];
    for (const p of planets) subjects.push({ name: p.name, longitude: p.longitude, longitudeSpeed: p.longitudeSpeed });
    for (const p of pts) if (!DERIVED.has(p.name)) subjects.push({ name: p.name, longitude: p.longitude, longitudeSpeed: p.longitudeSpeed });
    subjects.push({ name: 'Ascendant', longitude: ascendant }, { name: 'Midheaven', longitude: midheaven });
    const a = o.aspects ?? {};
    aspects = find_all_aspects(null, subjects, { aspectTypes: a.types, orbs: a.orbs, includeOutOfSign: a.includeOutOfSign, minimumStrength: a.minimumStrength });
    if (a.patterns !== false) patterns = find_patterns(aspects);
  }
  return {
    jd, jdUT, deltaT: (jd - jdUT) * 86400,
    latitude: where.latitude, longitude: where.longitude,
    frame: o.includeNutation === true ? 'true' : 'mean',
    siderealTime: c.lst, obliquity: c.obliquity, isDaytime: c.day,
    planets, points: pts, lots, angles, houses, aspects, patterns,
    summary: summarize(planets),
    warnings,
  };
}

/** A chart for a civil birth moment and place: { year, month, day, hour, minute?, second?,
 * timezone (hours east of UT, or an IANA zone), latitude, longitude (east positive) }. ΔT from the
 * model unless `options.deltaT` (seconds) is given. */
export function calculateChart(birth, options) {
  const jdUT = civilToUT(birth, 'birth');
  place(birth);
  const dt = options?.deltaT;
  if (dt !== undefined) finite(dt, 'deltaT');
  return build(jdUT + (dt === undefined ? delta_t(jdUT) : dt) / 86400, jdUT, birth, options);
}

/** A chart at a TT Julian Date for a place { latitude, longitude }. */
export function calculateChartAt(jd, where, options) {
  finite(jd, 'jd');
  place(where);
  const dt = options?.deltaT;
  if (dt !== undefined) finite(dt, 'deltaT');
  return build(jd, dt === undefined ? to_ut(jd) : jd - dt / 86400, where, options);
}
