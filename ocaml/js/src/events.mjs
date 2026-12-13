// celestine/events: thin binding over the Melange output of ocaml/lib/events.ml (Spec.Events), the
// certified search kernels of Spec.Search on the ephemeris. Inputs are TT Julian Dates; every event
// carries `jd` (TT) and `jdUT` (UT1 via ΔT). Longitudes are apparent, mean ecliptic and equinox of
// date unless `includeNutation: true` (true equinox).
import { body_names, domain_at } from 'celestine/ephemeris.js';
import { aspects_at, ingresses_at, lunar_phases_at, moon_phase_at, seasons_at, stations_at, to_ut, void_at } from 'celestine/events.js';
import { position_at } from 'celestine/ephemeris.js';
import { sign_names } from 'celestine/zodiac.js';

const index = /* @__PURE__ */ Object.fromEntries(body_names.map((n, i) => [n, i]));
const POINTS = new Set(['NorthNode', 'SouthNode', 'TrueNorthNode', 'TrueSouthNode', 'Lilith', 'TrueLilith']);

const finite = (x, what) => {
  if (typeof x !== 'number' || !Number.isFinite(x)) throw new TypeError(`${what} must be a finite number`);
};
const bodyIndex = (body) => {
  const i = index[body];
  if (i === undefined) throw new RangeError(`unknown body: ${body}`);
  return i;
};
// a window inside every body's modelled span (positions are NaN outside it)
const window = (startJD, endJD, ...bodies) => {
  finite(startJD, 'startJD');
  finite(endJD, 'endJD');
  if (!(startJD <= endJD)) throw new RangeError('expected startJD <= endJD');
  for (const b of bodies) {
    const [lo, hi] = domain_at(POINTS.has(b) || b === 'Moon' ? index.Sun : index[b]);
    if (startJD < lo || endJD > hi)
      throw new RangeError(`${b} is modelled for JD ${lo}–${hi} (TT); the window lies outside it`);
  }
};
const nutation = (o) => o !== undefined && o.includeNutation === true;
const sign = (lon) => Math.floor((((lon % 360) + 360) % 360) / 30) % 12;

/** Stations (retrograde and direct) of a planet, Pluto, Chiron or an asteroid. */
export function findStations(body, startJD, endJD, options) {
  const i = bodyIndex(body);
  if (body === 'Sun' || body === 'Moon' || POINTS.has(body))
    throw new RangeError(`${body} has no stations (the true points' speed flickers through zero within hours)`);
  window(startJD, endJD, body);
  const ev = stations_at(i, startJD, endJD, nutation(options));
  return ev.times.map((jd, k) => {
    const longitude = ev.values[k], s = sign(longitude);
    return { jd, jdUT: to_ut(jd), body, type: ev.directions[k] < 0 ? 'retrograde' : 'direct', longitude, sign: s, signName: sign_names[s] };
  });
}

/** Sign ingresses: every crossing of a sign boundary, forward or retrograde. */
export function findSignIngresses(body, startJD, endJD, options) {
  const i = bodyIndex(body);
  window(startJD, endJD, body);
  const ev = ingresses_at(i, startJD, endJD, nutation(options));
  return ev.times.map((jd, k) => {
    const boundary = ev.targets[k], retrograde = ev.directions[k] < 0;
    const s = retrograde ? (boundary + 11) % 12 : boundary, p = retrograde ? boundary : (boundary + 11) % 12;
    return { jd, jdUT: to_ut(jd), body, sign: s, signName: sign_names[s], previousSign: p, previousSignName: sign_names[p], retrograde };
  });
}

const PHASES = ['new-moon', 'first-quarter', 'full-moon', 'last-quarter'];
/** New moon, first quarter, full moon and last quarter (or a subset): the Moon–Sun elongation at
 * 0, 90, 180, 270°. */
export function findLunarPhases(startJD, endJD, options) {
  window(startJD, endJD, 'Moon', 'Sun');
  const wanted = options?.phases ?? PHASES;
  const angles = [...new Set(wanted.map((p) => {
    const k = PHASES.indexOf(p);
    if (k < 0) throw new RangeError(`unknown phase: ${p}`);
    return 90 * k;
  }))].sort((a, b) => a - b);
  const nut = nutation(options);
  const ev = lunar_phases_at(startJD, endJD, angles, nut);
  const moon = index.Moon, sun = index.Sun;
  return ev.times.map((jd, k) => ({
    jd, jdUT: to_ut(jd), phase: PHASES[angles[ev.targets[k]] / 90],
    moonLongitude: position_at(moon, jd, false, nut).longitude, sunLongitude: position_at(sun, jd, false, nut).longitude,
  }));
}

const NAMES = ['new-moon', 'waxing-crescent', 'first-quarter', 'waxing-gibbous', 'full-moon', 'waning-gibbous', 'last-quarter', 'waning-crescent'];
/** The Moon's phase at a TT Julian Date, geocentric or for an observer: ecliptic elongation from
 * the Sun (0–360°, defines the lunation; topocentric with an observer), phase angle and illuminated fraction (3-D geometry),
 * waxing, the nearest principal phase and the eight-fold phase name. */
export function getMoonPhase(jd, observer) {
  window(jd, jd, 'Moon');
  const has = observer !== undefined;
  if (has) { finite(observer.latitude, 'observer.latitude'); finite(observer.longitude, 'observer.longitude'); }
  const p = moon_phase_at(jd, has, has ? observer.latitude : 0, has ? observer.longitude : 0, has ? (observer.elevation ?? 0) : 0);
  const e = p.elongation;
  return {
    elongation: e, phaseAngle: p.phaseAngle, illumination: p.illumination, waxing: e < 180,
    phase: PHASES[Math.floor((e + 45) / 90) % 4], phaseName: NAMES[Math.floor((e + 22.5) / 45) % 8],
  };
}

const SEASONS = ['march-equinox', 'june-solstice', 'september-equinox', 'december-solstice'];
/** Equinoxes and solstices: the Sun's apparent longitude in the true equinox of date at 0, 90,
 * 180, 270° (the USNO definition). */
export function findSeasons(startJD, endJD) {
  window(startJD, endJD, 'Sun');
  const ev = seasons_at(startJD, endJD);
  return ev.times.map((jd, k) => ({ jd, jdUT: to_ut(jd), type: SEASONS[ev.targets[k]] }));
}

/** Exact aspects of a body to another body or a fixed longitude: the separation λ_body − λ_target
 * reaches ±angle. `increasing`: the unsigned separation grows after the event (separating). */
export function findAspectTimes(body, target, startJD, endJD, options) {
  const i = bodyIndex(body);
  const fixed = typeof target === 'number';
  if (fixed) finite(target, 'target');
  const j = fixed ? -1 : bodyIndex(target);
  window(startJD, endJD, body, ...(fixed ? [] : [target]));
  const angles = [...new Set(options?.angles ?? [0, 60, 90, 120, 180])];
  for (const a of angles) { finite(a, 'angle'); if (a < 0 || a > 180) throw new RangeError('angles must lie in [0, 180]'); }
  const targets = [...new Set(angles.flatMap((a) => [a % 360, (360 - a) % 360]))].sort((a, b) => a - b);
  const ev = aspects_at(i, j, fixed ? ((target % 360) + 360) % 360 : 0, startJD, endJD, targets, nutation(options));
  return ev.times.map((jd, k) => {
    const t = targets[ev.targets[k]];
    // unsigned separation |λ_body − λ_target| ∈ [0, 180] just after the event: away from 0 and
    // 180 it follows the signed difference (mirrored past 180); it always grows from 0 and shrinks from 180
    const increasing = t === 0 ? true : t === 180 ? false : (ev.directions[k] > 0) === (t < 180);
    return { jd, jdUT: to_ut(jd), body, target, angle: t > 180 ? 360 - t : t, increasing };
  });
}

const TRADITIONAL = ['Sun', 'Mercury', 'Venus', 'Mars', 'Jupiter', 'Saturn'];
/** Void-of-course Moon: from its last exact Ptolemaic aspect (0, 60, 90, 120, 180°; no orbs) to
 * one of `bodies` (default: the six traditional ones) within a sign until its next ingress; with
 * no aspect the whole stay is void. Complete periods overlapping the window. */
export function findVoidOfCourseMoon(startJD, endJD, options) {
  const partners = options?.bodies ?? TRADITIONAL;
  window(startJD - 4, endJD + 4, 'Moon', ...partners);
  const vs = void_at(startJD, endJD, partners.map(bodyIndex), nutation(options));
  return vs.map((v) => ({
    start: v.v_start, startUT: to_ut(v.v_start), end: v.v_end, endUT: to_ut(v.v_end),
    sign: v.v_sign, signName: sign_names[v.v_sign], nextSign: (v.v_sign + 1) % 12, nextSignName: sign_names[(v.v_sign + 1) % 12],
    lastAspect: v.v_body < 0 ? null : { body: body_names[v.v_body], angle: v.v_angle, jd: v.v_time, jdUT: to_ut(v.v_time) },
  }));
}
