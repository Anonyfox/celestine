// The `events` module: thin binding over the Melange output of ocaml/lib/events.ml (Spec.Events), the
// certified search kernels of Spec.Search on the ephemeris. Inputs are TT Julian Dates; every event
// carries `jd` (TT) and `jdUT` (UT1 via ΔT). Longitudes are apparent, mean ecliptic and equinox of
// date unless `includeNutation: true` (true equinox).

import { julian_date } from 'celestine-js/calendar.js';
import { above_at, find_at, lunar_contacts_at, solar_local_at } from 'celestine-js/eclipses.js';
import { body_names, position_at } from 'celestine-js/ephemeris.js';
import {
  ascendant_signs_at,
  aspects_at,
  culminations_at,
  ingresses_at,
  lunar_phases_at,
  moon_phase_at,
  rise_set_at,
  seasons_at,
  stations_at,
  to_tt,
  to_ut,
  void_at,
} from 'celestine-js/events.js';
import { observe_at } from 'celestine-js/observe.js';
import { passes_at } from 'celestine-js/transits.js';
import { sign_names } from 'celestine-js/zodiac.js';
import {
  bodyIndex,
  finite,
  index,
  ingressSigns,
  inSpan,
  nutation,
  observerOf,
  POINTS,
} from './shared/bodies.mjs';
import { isCalendarDate, offsetIn } from './shared/civil.mjs';

// a window inside every body's modelled span (positions are NaN outside it)
const within = (startJD, endJD, ...bodies) => inSpan(startJD, endJD, bodies);
const sign = (lon) => Math.floor((((lon % 360) + 360) % 360) / 30) % 12;

/** Stations (retrograde and direct) of a planet, Pluto, Chiron or an asteroid. */
export function findStations(body, startJD, endJD, options) {
  const i = bodyIndex(body);
  if (body === 'Sun' || body === 'Moon' || POINTS.has(body))
    throw new RangeError(
      `${body} has no stations (the true points' speed flickers through zero within hours)`,
    );
  within(startJD, endJD, body);
  const ev = stations_at(i, startJD, endJD, nutation(options));
  return ev.times.map((jd, k) => {
    const longitude = ev.values[k],
      s = sign(longitude);
    return {
      jd,
      jdUT: to_ut(jd),
      body,
      type: ev.directions[k] < 0 ? 'retrograde' : 'direct',
      longitude,
      sign: s,
      signName: sign_names[s],
    };
  });
}

/** Sign ingresses: every crossing of a sign boundary, forward or retrograde. */
export function findSignIngresses(body, startJD, endJD, options) {
  const i = bodyIndex(body);
  within(startJD, endJD, body);
  const ev = ingresses_at(i, startJD, endJD, nutation(options));
  return ev.times.map((jd, k) => {
    const { sign: s, previous: p, retrograde } = ingressSigns(ev.targets[k], ev.directions[k]);
    return {
      jd,
      jdUT: to_ut(jd),
      body,
      sign: s,
      signName: sign_names[s],
      previousSign: p,
      previousSignName: sign_names[p],
      retrograde,
    };
  });
}

const PHASES = ['new-moon', 'first-quarter', 'full-moon', 'last-quarter'];
/** New moon, first quarter, full moon and last quarter (or a subset): the Moon–Sun elongation at
 * 0, 90, 180, 270°. */
export function findLunarPhases(startJD, endJD, options) {
  within(startJD, endJD, 'Moon', 'Sun');
  const wanted = options?.phases ?? PHASES;
  const angles = [
    ...new Set(
      wanted.map((p) => {
        const k = PHASES.indexOf(p);
        if (k < 0) throw new RangeError(`unknown phase: ${p}`);
        return 90 * k;
      }),
    ),
  ].sort((a, b) => a - b);
  const nut = nutation(options);
  const ev = lunar_phases_at(startJD, endJD, angles, nut);
  const moon = index.Moon,
    sun = index.Sun;
  return ev.times.map((jd, k) => ({
    jd,
    jdUT: to_ut(jd),
    phase: PHASES[angles[ev.targets[k]] / 90],
    moonLongitude: position_at(moon, jd, false, nut).longitude,
    sunLongitude: position_at(sun, jd, false, nut).longitude,
  }));
}

const NAMES = [
  'new-moon',
  'waxing-crescent',
  'first-quarter',
  'waxing-gibbous',
  'full-moon',
  'waning-gibbous',
  'last-quarter',
  'waning-crescent',
];
/** The Moon's phase at a TT Julian Date, geocentric or for an observer: ecliptic elongation from
 * the Sun (0–360°, defines the lunation; topocentric with an observer), phase angle and illuminated fraction (3-D geometry),
 * waxing, the nearest principal phase and the eight-fold phase name. */
export function getMoonPhase(jd, observer) {
  within(jd, jd, 'Moon');
  const has = observer !== undefined;
  if (has) observerOf(observer);
  const p = moon_phase_at(
    jd,
    has,
    has ? observer.latitude : 0,
    has ? observer.longitude : 0,
    has ? (observer.elevation ?? 0) : 0,
  );
  const e = p.elongation;
  return {
    elongation: e,
    phaseAngle: p.phaseAngle,
    illumination: p.illumination,
    waxing: e < 180,
    phase: PHASES[Math.floor((e + 45) / 90) % 4],
    phaseName: NAMES[Math.floor((e + 22.5) / 45) % 8],
  };
}

const SEASONS = ['march-equinox', 'june-solstice', 'september-equinox', 'december-solstice'];
/** Equinoxes and solstices: the Sun's apparent longitude in the true equinox of date at 0, 90,
 * 180, 270° (the USNO definition). */
export function findSeasons(startJD, endJD) {
  within(startJD, endJD, 'Sun');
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
  within(startJD, endJD, body, ...(fixed ? [] : [target]));
  const angles = [...new Set(options?.angles ?? [0, 60, 90, 120, 180])];
  for (const a of angles) {
    finite(a, 'angle');
    if (a < 0 || a > 180) throw new RangeError('angles must lie in [0, 180]');
  }
  const targets = [...new Set(angles.flatMap((a) => [a % 360, (360 - a) % 360]))].sort(
    (a, b) => a - b,
  );
  const ev = aspects_at(
    i,
    j,
    fixed ? ((target % 360) + 360) % 360 : 0,
    startJD,
    endJD,
    targets,
    nutation(options),
  );
  return ev.times.map((jd, k) => {
    const t = targets[ev.targets[k]];
    // unsigned separation |λ_body − λ_target| ∈ [0, 180] just after the event: away from 0 and
    // 180 it follows the signed difference (mirrored past 180); it always grows from 0 and shrinks from 180
    const increasing = t === 0 ? true : t === 180 ? false : ev.directions[k] > 0 === t < 180;
    return { jd, jdUT: to_ut(jd), body, target, angle: t > 180 ? 360 - t : t, increasing };
  });
}

const TRADITIONAL = ['Sun', 'Mercury', 'Venus', 'Mars', 'Jupiter', 'Saturn'];
/** Void-of-course Moon: from its last exact Ptolemaic aspect (0, 60, 90, 120, 180°; no orbs) to
 * one of `bodies` (default: the six traditional ones) within a sign until its next ingress; with
 * no aspect the whole stay is void. Complete periods overlapping the window. */
export function findVoidOfCourseMoon(startJD, endJD, options) {
  const partners = options?.bodies ?? TRADITIONAL;
  within(startJD - 4, endJD + 4, 'Moon', ...partners);
  const vs = void_at(startJD, endJD, partners.map(bodyIndex), nutation(options));
  return vs.map((v) => ({
    start: v.v_start,
    startUT: to_ut(v.v_start),
    end: v.v_end,
    endUT: to_ut(v.v_end),
    sign: v.v_sign,
    signName: sign_names[v.v_sign],
    nextSign: (v.v_sign + 1) % 12,
    nextSignName: sign_names[(v.v_sign + 1) % 12],
    lastAspect:
      v.v_body < 0
        ? null
        : { body: body_names[v.v_body], angle: v.v_angle, jd: v.v_time, jdUT: to_ut(v.v_time) },
  }));
}

const site = observerOf;
const physical = (body) => {
  const i = bodyIndex(body);
  if (POINTS.has(body)) throw new RangeError(`${body} is a point, not a body in the sky`);
  return i;
};
const HORIZONS = { standard: 0, civil: 2, nautical: 3, astronomical: 4 };

/** Rise and set of a body for an observer: its centre crosses the horizon altitude. `horizon`:
 * 'standard' (default: the upper limb with 34′ of refraction, −(34′ + semidiameter)), 'civil',
 * 'nautical', 'astronomical' (the centre at −6°, −12°, −18°: dawn is a 'rise', dusk a 'set'), or a
 * geometric centre altitude in degrees. No events while the body stays above or below. */
export function findRiseSet(body, startJD, endJD, observer, options) {
  const i = physical(body);
  const [lat, lon, h] = site(observer);
  within(startJD, endJD, body);
  const hz = options?.horizon ?? 'standard';
  let k = 5,
    value = 0;
  if (typeof hz === 'number') {
    finite(hz, 'horizon');
    value = hz;
  } else if (hz in HORIZONS) k = HORIZONS[hz];
  else throw new RangeError(`unknown horizon: ${hz}`);
  const ev = rise_set_at(i, lat, lon, h, k, value, startJD, endJD);
  return ev.times.map((jd, n) => ({
    jd,
    jdUT: to_ut(jd),
    body,
    type: ev.directions[n] > 0 ? 'rise' : 'set',
    azimuth: observe_at(i, jd, lat, lon, h).azimuth,
  }));
}

/** Upper and lower culminations (meridian transits) of a body for an observer: the topocentric
 * hour angle crosses 0° (upper) or 180° (lower), with the airless altitude and azimuth there. */
export function findCulminations(body, startJD, endJD, observer) {
  const i = physical(body);
  const [lat, lon, h] = site(observer);
  within(startJD, endJD, body);
  const ev = culminations_at(i, lat, lon, h, startJD, endJD);
  return ev.times.map((jd, n) => {
    const p = observe_at(i, jd, lat, lon, h);
    return {
      jd,
      jdUT: to_ut(jd),
      body,
      type: ev.targets[n] === 0 ? 'upper' : 'lower',
      altitude: p.altitude,
      azimuth: p.azimuth,
    };
  });
}

const SOLAR_TYPES = ['total', 'annular', 'hybrid', 'partial'];
const LUNAR_TYPES = ['total', 'partial', 'penumbral'];
const eclipseEvent = (e, nut) => {
  const jd = e.e_jd;
  const sunLongitude = position_at(index.Sun, jd, false, nut).longitude,
    moonLongitude = position_at(index.Moon, jd, false, nut).longitude;
  const ss = sign(sunLongitude),
    ms = sign(moonLongitude);
  const base = {
    jd,
    jdUT: to_ut(jd),
    gamma: e.e_gamma,
    magnitude: e.e_magnitude,
    sunLongitude,
    moonLongitude,
    sunSign: ss,
    sunSignName: sign_names[ss],
    moonSign: ms,
    moonSignName: sign_names[ms],
  };
  return e.e_solar
    ? { kind: 'solar', type: SOLAR_TYPES[e.e_type], central: e.e_central, ...base }
    : {
        kind: 'lunar',
        type: LUNAR_TYPES[e.e_type],
        umbralMagnitude: e.e_umbral,
        penumbralMagnitude: e.e_penumbral,
        ...base,
      };
};
const kindsOf = (options) => {
  const kinds = options?.kinds ?? ['solar', 'lunar'];
  for (const k of kinds)
    if (k !== 'solar' && k !== 'lunar') throw new RangeError(`unknown eclipse kind: ${k}`);
  return [kinds.includes('solar'), kinds.includes('lunar')];
};

/** Solar and lunar eclipses with greatest eclipse in [startJD, endJD], in the definitions of
 * NASA's Five Millennium Canons: type, gamma (Earth radii, signed north), magnitude (solar: the
 * Canon's; lunar: umbral, or penumbral for penumbral eclipses), and the Sun's and Moon's longitudes. */
export function findEclipses(startJD, endJD, options) {
  within(startJD - 1, endJD + 1, 'Moon', 'Sun');
  const [solar, lunar] = kindsOf(options);
  return Array.from(find_at(startJD, endJD, solar, lunar), (e) =>
    eclipseEvent(e, nutation(options)),
  );
}
const adjacent = (jd, dir, options) => {
  finite(jd, 'jd');
  for (let k = 0; k < 6; k++) {
    const a = jd + dir * 200 * k,
      b = jd + dir * 200 * (k + 1);
    const lo = Math.min(a, b),
      hi = Math.max(a, b);
    const found = findEclipses(lo, hi, options).filter((e) => dir * (e.jd - jd) > 0);
    if (found.length) return dir > 0 ? found[0] : found[found.length - 1];
  }
  throw new RangeError('no eclipse of the requested kinds within 1200 days');
};
/** The first eclipse after a TT Julian Date. */
export const findNextEclipse = (jd, options) => adjacent(jd, 1, options);
/** The last eclipse before a TT Julian Date. */
export const findPreviousEclipse = (jd, options) => adjacent(jd, -1, options);

const greatestOf = (eclipse, kind) => {
  const t = typeof eclipse === 'number' ? eclipse : eclipse?.jd;
  finite(t, 'eclipse');
  if (typeof eclipse === 'object') {
    if (eclipse.kind !== kind) throw new RangeError(`expected a ${kind} eclipse`);
    within(t, t, 'Moon');
    return t; // an event of findEclipses carries its greatest eclipse
  }
  const [e] = findEclipses(t - 0.5, t + 0.5, { kinds: [kind] });
  if (!e) throw new RangeError(`no ${kind} eclipse within half a day of JD ${t}`);
  return e.jd;
};
const contactOf = (jd, i, lat, lon, h, key) =>
  Number.isNaN(jd) ? null : { jd, jdUT: to_ut(jd), [key]: observe_at(i, jd, lat, lon, h).altitude };

/** Local circumstances of a solar eclipse (an event from findEclipses, or a TT Julian Date near
 * greatest eclipse) for an observer: the local type, maximum (deepest point of this pass: magnitude,
 * obscuration of the Sun's disc, the Sun's altitude and azimuth), the contacts with the Sun's
 * airless altitude, the central duration (s), and whether the Sun's centre is above the horizon
 * at any instant of the partial phase. */
export function getSolarEclipseLocal(eclipse, observer) {
  const [lat, lon, h] = site(observer);
  const t = greatestOf(eclipse, 'solar');
  const r = solar_local_at(lat, lon, h, t);
  const sun = index.Sun;
  const p = observe_at(sun, r.l_max, lat, lon, h);
  const c = r.l_contacts;
  return {
    kind: 'solar',
    localType: ['none', 'partial', 'annular', 'total'][r.l_type],
    visible: r.l_visible,
    maximum: {
      jd: r.l_max,
      jdUT: to_ut(r.l_max),
      magnitude: r.l_magnitude,
      obscuration: r.l_obscuration,
      sunAltitude: p.altitude,
      sunAzimuth: p.azimuth,
    },
    partialBegin: contactOf(c[0], sun, lat, lon, h, 'sunAltitude'),
    centralBegin: contactOf(c[1], sun, lat, lon, h, 'sunAltitude'),
    centralEnd: contactOf(c[2], sun, lat, lon, h, 'sunAltitude'),
    partialEnd: contactOf(c[3], sun, lat, lon, h, 'sunAltitude'),
    duration: Number.isNaN(c[1]) ? null : (c[2] - c[1]) * 86400,
  };
}

/** Local circumstances of a lunar eclipse for an observer: the global contacts P1, U1, U2, U3, U4, P4
 * (null for phases that do not occur) with the Moon's airless topocentric altitude, its altitude at
 * maximum, and whether its centre is above the horizon at any instant of each phase; durations in
 * minutes. */
export function getLunarEclipseLocal(eclipse, observer) {
  const [lat, lon, h] = site(observer);
  const t = greatestOf(eclipse, 'lunar');
  const c = lunar_contacts_at(t);
  const moon = index.Moon;
  const alt = observe_at(moon, t, lat, lon, h).altitude;
  const k = (i) => contactOf(c[i], moon, lat, lon, h, 'altitude');
  const span = (a, b) => (Number.isNaN(c[a]) ? 0 : (c[b] - c[a]) * 1440);
  const up = (a, b) => !Number.isNaN(c[a]) && above_at(moon, lat, lon, h, c[a], c[b]);
  return {
    kind: 'lunar',
    maximum: { jd: t, jdUT: to_ut(t) },
    moonAltitude: alt,
    visibleAtMaximum: alt > 0,
    visibleDuringUmbral: up(1, 4),
    visibleDuringEclipse: up(0, 5),
    P1: k(0),
    U1: k(1),
    U2: k(2),
    U3: k(3),
    U4: k(4),
    P4: k(5),
    durations: { penumbral: span(0, 5), partial: span(1, 4), total: span(2, 3) },
  };
}

/** The signs on the ascendant over [startJD, endJD] for an observer below the polar circles
 * (|latitude| < 66°): consecutive intervals covering the window, each starting when the sign's
 * cusp rises (the first starts at startJD). Mean sidereal time and obliquity, or apparent sidereal
 * time and the true obliquity with `includeNutation` (true equinox). */
export function findAscendantSigns(startJD, endJD, observer, options) {
  const [lat, lon] = site(observer);
  if (Math.abs(lat) >= 66)
    throw new RangeError('the ascendant is defined here below the polar circles: |latitude| < 66');
  within(startJD, endJD, 'Sun');
  const [times, signs, first] = ascendant_signs_at(startJD, endJD, lat, lon, nutation(options));
  const out = [];
  let start = startJD,
    s = first;
  const push = (end) =>
    out.push({
      sign: s,
      signName: sign_names[s],
      start,
      startUT: to_ut(start),
      end,
      endUT: to_ut(end),
    });
  times.forEach((t, k) => {
    if (t > start) push(t);
    start = t;
    s = signs[k];
  });
  push(endJD);
  return out;
}

const PLANETS = [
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
];
/** For each body (default Sun … Pluto): its sign at startJD and endJD, and every ingress between. */
export function getSignsDuring(startJD, endJD, options) {
  const nut = nutation(options);
  return (options?.bodies ?? PLANETS).map((body) => {
    const i = bodyIndex(body);
    within(startJD, endJD, body);
    const a = sign(position_at(i, startJD, false, nut).longitude),
      b = sign(position_at(i, endJD, false, nut).longitude);
    const ingresses = findSignIngresses(body, startJD, endJD, options);
    return {
      body,
      startSign: a,
      startSignName: sign_names[a],
      endSign: b,
      endSignName: sign_names[b],
      changesSign: ingresses.length > 0,
      ingresses,
    };
  });
}

/** Orb passes of a body over a fixed ecliptic longitude for one aspect (0–180°): the maximal
 * stretches within `orb` of the exact aspect that contain an exact hit, clipped to the window
 * (`clipped` tells which ends were). Longitudes in the mean equinox of date, or the true one with
 * `includeNutation` (give `longitude` in the same frame). */
export function findTransitPasses(body, longitude, aspectAngle, orb, startJD, endJD, options) {
  const i = bodyIndex(body);
  finite(longitude, 'longitude');
  finite(aspectAngle, 'aspectAngle');
  finite(orb, 'orb');
  if (aspectAngle < 0 || aspectAngle > 180)
    throw new RangeError('aspectAngle must lie in [0, 180]');
  if (!(orb > 0 && orb < 90)) throw new RangeError('orb must lie in (0, 90)');
  within(startJD, endJD, body);
  // the transits module's sweep for one point and one aspect
  const ps = passes_at(
    i,
    [((longitude % 360) + 360) % 360],
    [aspectAngle],
    [orb],
    startJD,
    endJD,
    nutation(options),
  );
  return Array.from(ps, (p) => ({
    enterJD: p.enter,
    enterJDUT: to_ut(p.enter),
    leaveJD: p.leave,
    leaveJDUT: to_ut(p.leave),
    exact: Array.from(p.exact, (jd) => ({ jd, jdUT: to_ut(jd) })),
    durationDays: p.leave - p.enter,
    retrograde: p.exact_retrograde.some((x) => x),
    clipped: { start: p.enter === startJD, end: p.leave === endJD },
  }));
}

/** The bounds of a local calendar day in an IANA time zone (host Intl data), half-open:
 * [start, end) as TT Julian Dates for the searches, with UT, the length in hours and the UTC
 * offsets (minutes east) at both ends. The date is a label of the library's calendar (Julian
 * before 1582-10-15, as `toJulianDate`). A skipped midnight starts the day at its first instant; a
 * date skipped entirely throws. */
export function localDayBounds(date, timeZone) {
  const { year, month, day } = date ?? {};
  if (!isCalendarDate(year, month, day)) throw new RangeError('invalid date');
  const offset = offsetIn(timeZone);
  const DAY = 86400;
  // the first instant whose local time is ≥ the local midnight [target]: walk constant-offset
  // segments (IANA transitions lie hours apart), bisecting each transition to the second
  const boundary = (target) => {
    // fast path: one offset over target ± 14 h (every zone's offset lies in [−12 h, +14 h], and
    // IANA transitions are months apart): local midnight is the instant target − offset
    const o = offset(target - 50400);
    if (offset(target + 50400) === o && offset(target - o) === o) return target - o;
    let left = target - 2 * DAY,
      previous = offset(left);
    while (left < target + 2 * DAY) {
      let right = left + 3600;
      if (offset(right) !== previous) {
        let lo = left,
          hi = right;
        while (hi - lo > 1) {
          const mid = Math.floor((lo + hi) / 2);
          if (offset(mid) === previous) lo = mid;
          else hi = mid;
        }
        right = hi;
      }
      const candidate = Math.max(left, target - previous);
      if (candidate < right) return candidate;
      left = right;
      previous = offset(left);
    }
    throw new RangeError('invalid date');
  };
  const midnight = Math.round((julian_date(year, month, day, 0, 0, 0, 0) - 2440587.5) * DAY);
  const a = boundary(midnight);
  if (a + offset(a) >= midnight + DAY)
    throw new RangeError(`this local date is skipped in ${timeZone}`);
  const b = boundary(midnight + DAY);
  const startUT = a / DAY + 2440587.5,
    endUT = b / DAY + 2440587.5;
  return {
    start: to_tt(startUT),
    end: to_tt(endUT),
    startUT,
    endUT,
    hours: (b - a) / 3600,
    startOffset: offset(a) / 60,
    endOffset: offset(b) / 60,
  };
}
