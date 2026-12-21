// The `progressions` module: thin binding over the Melange output of ocaml/lib/progressions.ml
// (Spec.Progressions): secondary, tertiary and minor progressions and solar-arc directions of a
// natal chart (the `chart` module), at one date or as events over a span of life. Real times are TT
// Julian Dates with `jdUT`; the year and month are the tropical ones derived from the model.
import {
  angles as aspect_angles,
  calculate_strength,
  symbols,
  type_index,
  type_names,
} from 'celestine-js/aspects.js';
import { to_ut } from 'celestine-js/events.js';
import {
  directed_ingresses_at,
  directed_passes_at,
  ingresses_at,
  lunar_phases_at,
  month_days,
  passes_at,
  prog_at,
  rate_at,
  state_at,
  stations_at,
  year_days,
} from 'celestine-js/progressions.js';
import { snapshot_at } from 'celestine-js/transits.js';
import { sign_names } from 'celestine-js/zodiac.js';
import {
  at,
  finite,
  index,
  ingressSigns,
  norm,
  placed,
  STATIONARY,
  span,
} from './shared/bodies.mjs';

export const PROGRESSION_TYPES = /* @__PURE__ */ Object.freeze([
  'secondary',
  'tertiary',
  'minor',
  'solar-arc',
]);
export const ANGLE_METHODS = /* @__PURE__ */ Object.freeze(['solar-arc', 'solar-arc-ra', 'naibod']);
/** Tropical year and tropical month in days (360° over the mean motions of module 4). */
export const TROPICAL_YEAR = year_days;
export const TROPICAL_MONTH = month_days;
/** Sun … Pluto. */
export const DEFAULT_PROGRESSION_BODIES = /* @__PURE__ */ Object.freeze([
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
]);
/** Orbs (degrees) for progressed and directed aspects to the natal chart. */
export const DEFAULT_PROGRESSION_ORBS = /* @__PURE__ */ Object.freeze({
  conjunction: 1,
  opposition: 1,
  square: 1,
  trine: 1,
  sextile: 1,
  quincunx: 0.5,
  'semi-sextile': 0.5,
  'semi-square': 0.5,
  sesquiquadrate: 0.5,
  quintile: 0.5,
  biquintile: 0.5,
  septile: 0.3,
  novile: 0.3,
  decile: 0.3,
});
/** The eight phases of the progressed lunation cycle, from each 45° of elongation. */
export const LUNATION_PHASES = /* @__PURE__ */ Object.freeze([
  'new',
  'crescent',
  'first-quarter',
  'gibbous',
  'full',
  'disseminating',
  'last-quarter',
  'balsamic',
]);

const kindOf = (o) => {
  const k = PROGRESSION_TYPES.indexOf(o?.type ?? 'secondary');
  if (k < 0)
    throw new RangeError(
      `unknown progression type: ${o.type} (one of ${PROGRESSION_TYPES.join(', ')})`,
    );
  return k;
};
const natalOf = (chart) => {
  if (!chart || typeof chart.jd !== 'number' || !chart.angles || !Array.isArray(chart.planets))
    throw new TypeError('natal must be a chart (calculateChart)');
  return chart;
};
const nutationOf = (chart) => chart.frame === 'true';
// a body's or point's natal longitude, undefined when the chart lacks it
const natalLongitude = (chart, name) =>
  (chart.planets.find((x) => x.name === name) ?? chart.points.find((x) => x.name === name))
    ?.longitude;
const bodiesOf = (o) => {
  const bs = o?.bodies ?? DEFAULT_PROGRESSION_BODIES;
  for (const b of bs) if (index[b] === undefined) throw new RangeError(`unknown body: ${b}`);
  return bs;
};
// every progressed time inside each body's modelled span
const inside = (bodies, qs) => {
  for (const b of bodies.concat('Sun')) {
    const [lo, hi] = span(b);
    for (const q of qs)
      if (q < lo || q > hi)
        throw new RangeError(
          `${b} is modelled for JD ${lo}–${hi} (TT); the progressed date ${q} lies outside it`,
        );
  }
};
// the natal chart's longitudes that progressed bodies aspect: planets, north nodes and other points,
// the ascendant and the midheaven
const targetsOf = (chart) => {
  const out = [];
  for (const p of chart.planets) out.push([p.name, p.longitude]);
  for (const p of chart.points)
    if (p.name !== 'SouthNode' && p.name !== 'TrueSouthNode') out.push([p.name, p.longitude]);
  out.push(
    ['Ascendant', chart.angles.ascendant.longitude],
    ['Midheaven', chart.angles.midheaven.longitude],
  );
  return out;
};
const aspectSetup = (o, targets) => {
  const types = o?.aspects ?? type_names.slice(0, 5);
  for (const t of types) if (type_index(t) < 0) throw new RangeError(`unknown aspect: ${t}`);
  const angles = types.map((t) => aspect_angles[type_index(t)]);
  const orbs = [];
  for (let j = 0; j < targets.length; j++)
    for (const t of types) {
      const x = typeof o?.orb === 'number' ? o.orb : (o?.orbs?.[t] ?? DEFAULT_PROGRESSION_ORBS[t]);
      if (!(x > 0) || !Number.isFinite(x))
        throw new RangeError(`orb must be a positive number (${t})`);
      orbs.push(x);
    }
  return { types, angles, orbs };
};

/** The progressed date (TT) that a real date `jd` reads for a natal date and a progression type. */
export function progressedJD(natalJD, jd, type = 'secondary') {
  finite(natalJD, 'natalJD');
  finite(jd, 'jd');
  return prog_at(natalJD, kindOf({ type }), jd);
}

/** A progressed (or directed) chart at the real date `jd` (TT): positions with their arcs from
 * the natal places (lifted, so the progressed Moon's whole turns count), the solar arc, the
 * angles by `angleMethod` ('solar-arc' in longitude, 'solar-arc-ra' in right ascension, 'naibod'),
 * the progressed lunation phase and the aspects to the natal chart within the progression orbs. */
export function calculateProgression(natal, jd, options) {
  const chart = natalOf(natal);
  finite(jd, 'jd');
  const kind = kindOf(options);
  const method = ANGLE_METHODS.indexOf(options?.angleMethod ?? 'solar-arc');
  if (method < 0)
    throw new RangeError(
      `unknown angle method: ${options.angleMethod} (one of ${ANGLE_METHODS.join(', ')})`,
    );
  const bodies = bodiesOf(options);
  const nut = nutationOf(chart);
  const q = prog_at(chart.jd, kind, jd);
  inside(bodies, [chart.jd, q, prog_at(chart.jd, 0, jd)]);
  const s = state_at(
    bodies.map((b) => index[b]),
    chart.jd,
    jd,
    kind,
    chart.siderealTime,
    chart.obliquity,
    chart.latitude,
    method,
    nut,
  );
  const natalLon = (b, k) => natalLongitude(chart, b) ?? s.positions[k].longitude - s.arcs[k];
  const planets = bodies.map((name, k) => {
    const p = s.positions[k];
    const n = norm(natalLon(name, k));
    return {
      name,
      ...placed(p.longitude),
      latitude: p.latitude,
      longitudeSpeed: p.longitudeSpeed,
      isRetrograde: p.isRetrograde,
      natalLongitude: n,
      arc: s.arcs[k],
      wasRetrograde: s.natal_retrograde[k],
      signChanged: Math.floor(n / 30) !== Math.floor(p.longitude / 30),
    };
  });
  const angles = {
    method: ANGLE_METHODS[method],
    ascendant: placed(s.asc),
    midheaven: placed(s.mc),
    descendant: placed(s.asc + 180),
    imumCoeli: placed(s.mc + 180),
  };
  let moon = null;
  const sun = planets.find((p) => p.name === 'Sun'),
    mo = planets.find((p) => p.name === 'Moon');
  if (kind !== 3 && sun && mo) {
    const elongation = norm(mo.longitude - sun.longitude);
    moon = { elongation, phase: LUNATION_PHASES[Math.floor(elongation / 45) % 8] };
  }
  const targets = targetsOf(chart);
  const { types, angles: as, orbs } = aspectSetup(options, targets);
  const lons = targets.map((t) => norm(t[1]));
  const aspects = [];
  planets.forEach((p) => {
    for (const r of snapshot_at(p.longitude, p.longitudeSpeed, lons, as, orbs)) {
      const j = r[0],
        k = r[1],
        orb = orbs[j * types.length + k];
      aspects.push({
        body: p.name,
        point: targets[j][0],
        aspect: types[k],
        angle: as[k],
        symbol: symbols[type_index(types[k])],
        separation: r[2],
        deviation: r[3],
        orb,
        strength: calculate_strength(r[3], orb),
        // directions move with the Sun's arc, which only grows
        phase:
          kind === 3
            ? applyingDirected(p.longitude, lons[j], as[k])
              ? 'applying'
              : 'separating'
            : r[4] === 1
              ? 'applying'
              : 'separating',
      });
    }
  });
  aspects.sort((a, b) => b.strength - a.strength || a.deviation - b.deviation);
  return {
    type: PROGRESSION_TYPES[kind],
    natalJD: chart.jd,
    jd,
    jdUT: to_ut(jd),
    progressedJD: s.q,
    age: (jd - chart.jd) / year_days,
    solarArc: s.solar_arc,
    planets,
    angles,
    moon,
    aspects,
  };
}
// a directed body moves forward with the arc: applying iff the deviation shrinks as x grows
function applyingDirected(x, l, angle) {
  const y = ((((l - x) % 360) + 540) % 360) - 180;
  const sep = Math.abs(y);
  // d sep / dx = −sign(y); d |sep − φ| / dx = sign(sep − φ) · (−sign(y))
  return Math.sign(sep - angle) * -Math.sign(y) < 0;
}

// a pass without the exact hits `keep` rejects, or null when none is left
const trimmed = (p, keep) => {
  const ks = [];
  p.exact.forEach((jd, k) => {
    if (keep(jd)) ks.push(k);
  });
  if (ks.length === p.exact.length) return p;
  if (ks.length === 0) return null;
  return {
    ...p,
    exact: ks.map((k) => p.exact[k]),
    exact_retrograde: ks.map((k) => p.exact_retrograde[k]),
  };
};
// a body stands on its own natal place at birth: that trivial exact hit is not an event
const selfHit = (body, point, natalJD) => (jd) =>
  !(body === point && Math.abs(jd - natalJD) < 1e-5);
const passObject = (kind, body, point, types, angles, orbs, np, p, startJD, endJD) => ({
  kind,
  body,
  point,
  aspect: types[p.aspect],
  angle: angles[p.aspect],
  orb: orbs[np * types.length + p.aspect],
  ...at(p.exact[0]),
  enterJD: p.enter,
  enterJDUT: to_ut(p.enter),
  leaveJD: p.leave,
  leaveJDUT: to_ut(p.leave),
  exact: Array.from(p.exact, (jd, k) => ({ ...at(jd), retrograde: p.exact_retrograde[k] })),
  retrograde: p.exact_retrograde.some((x) => x),
  clipped: { start: p.enter === startJD, end: p.leave === endJD },
});

/** Events of a progression or direction between two real dates (TT), in time order: sign
 * ingresses ('ingress'), stations of progressed bodies ('station'), the phases of the progressed
 * lunation ('lunation'), and aspect passes to the natal chart ('aspect', with the exact hits and
 * the stretch in orb). Each progressed event is a certified event of the progressed sky mapped to
 * the date of life it falls on. */
export function findProgressionEvents(natal, startJD, endJD, options) {
  const chart = natalOf(natal);
  finite(startJD, 'startJD');
  finite(endJD, 'endJD');
  if (!(startJD <= endJD)) throw new RangeError('expected startJD <= endJD');
  const kind = kindOf(options);
  const bodies = bodiesOf(options);
  const nut = nutationOf(chart);
  const b = chart.jd;
  const k = kind === 3 ? 0 : kind;
  inside(bodies, [prog_at(b, k, startJD), prog_at(b, k, endJD)]);
  const targets = targetsOf(chart);
  const { types, angles, orbs } = aspectSetup(options, targets);
  const lons = targets.map((t) => norm(t[1]));
  const out = [];
  if (kind === 3) {
    // directions: every directed body and natal target pair is one synthetic point of the Sun
    const natalLons = bodies.map((n) => {
      const l = natalLongitude(chart, n);
      if (l === undefined) throw new RangeError(`${n} is not in the natal chart`);
      return l;
    });
    const synthOrbs = [];
    for (let i = 0; i < bodies.length; i++) for (const o of orbs) synthOrbs.push(o);
    for (const p of directed_passes_at(
      b,
      natalLons,
      lons,
      angles,
      synthOrbs,
      startJD,
      endJD,
      nut,
    )) {
      const i = Math.floor(p.point / lons.length),
        j = p.point % lons.length;
      const q = trimmed(p, selfHit(bodies[i], targets[j][0], b));
      if (q)
        out.push(
          passObject('aspect', bodies[i], targets[j][0], types, angles, orbs, j, q, startJD, endJD),
        );
    }
    for (const r of directed_ingresses_at(b, natalLons, startJD, endJD, nut)) {
      const s = r[2],
        prev = r[3] > 0 ? (s + 11) % 12 : (s + 1) % 12;
      out.push({
        kind: 'ingress',
        ...at(r[0]),
        body: bodies[r[1]],
        sign: s,
        signName: sign_names[s],
        previousSign: prev,
        previousSignName: sign_names[prev],
        retrograde: r[3] < 0,
      });
    }
  } else {
    for (const body of bodies) {
      const i = index[body];
      const ev = ingresses_at(i, b, kind, startJD, endJD, nut);
      ev.times.forEach((jd, e) => {
        const {
          sign: s,
          previous: prev,
          retrograde,
        } = ingressSigns(ev.targets[e], ev.directions[e]);
        out.push({
          kind: 'ingress',
          ...at(jd),
          body,
          sign: s,
          signName: sign_names[s],
          previousSign: prev,
          previousSignName: sign_names[prev],
          retrograde,
        });
      });
      if (!STATIONARY.has(body)) {
        const st = stations_at(i, b, kind, startJD, endJD, nut);
        st.times.forEach((jd, e) => {
          out.push({
            kind: 'station',
            ...at(jd),
            body,
            type: st.directions[e] < 0 ? 'retrograde' : 'direct',
            longitude: st.values[e],
          });
        });
      }
      for (const p of passes_at(i, b, kind, lons, angles, orbs, startJD, endJD, nut)) {
        const q = trimmed(p, selfHit(body, targets[p.point][0], b));
        if (q)
          out.push(
            passObject(
              'aspect',
              body,
              targets[p.point][0],
              types,
              angles,
              orbs,
              p.point,
              q,
              startJD,
              endJD,
            ),
          );
      }
    }
    if (bodies.includes('Sun') && bodies.includes('Moon')) {
      const ev = lunar_phases_at(
        b,
        kind,
        startJD,
        endJD,
        [0, 45, 90, 135, 180, 225, 270, 315],
        nut,
      );
      ev.times.forEach((jd, e) => {
        out.push({
          kind: 'lunation',
          ...at(jd),
          phase: LUNATION_PHASES[ev.targets[e]],
          elongation: 45 * ev.targets[e],
        });
      });
    }
  }
  return out.sort((x, y) => x.jd - y.jd);
}

/** Real days per progressed day for a progression type. */
export const progressionRate = (type = 'secondary') => rate_at(kindOf({ type }));
