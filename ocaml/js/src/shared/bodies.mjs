// Shared by the bindings (not a module of its own): bodies by name, input checks, the modelled
// spans, and the small conversions every event-producing module needs. Errors: TypeError for a
// value of the wrong kind, RangeError for a value out of its domain.

import { to_ut } from 'celestine-js/delta_t.js';
import { body_names, domain_at } from 'celestine-js/ephemeris.js';
import { ecliptic_to_zodiac } from 'celestine-js/zodiac.js';

/** Body name → index into the engine's body table. */
export const index = /* @__PURE__ */ Object.fromEntries(body_names.map((n, i) => [n, i]));
/** The lunar points (not bodies in the sky). */
export const POINTS = /* @__PURE__ */ new Set([
  'NorthNode',
  'SouthNode',
  'TrueNorthNode',
  'TrueSouthNode',
  'Lilith',
  'TrueLilith',
]);
/** Bodies without stations: the luminaries and the lunar points. */
export const STATIONARY = /* @__PURE__ */ new Set([
  'Sun',
  'Moon',
  'NorthNode',
  'SouthNode',
  'TrueNorthNode',
  'TrueSouthNode',
  'Lilith',
  'TrueLilith',
]);

export function finite(x, what) {
  if (typeof x !== 'number' || !Number.isFinite(x))
    throw new TypeError(`${what} must be a finite number`);
  return x;
}

export function bodyIndex(body) {
  const i = index[body];
  if (i === undefined) throw new RangeError(`unknown body: ${body}`);
  return i;
}

/** The modelled span [start, end] (TT Julian Dates) of a body; the Moon and the points follow the Sun. */
export const span = (body) =>
  domain_at(POINTS.has(body) || body === 'Moon' ? index.Sun : index[body]);

/** Checks a window [startJD, endJD] against the spans of the given bodies (positions are NaN outside). */
export function inSpan(startJD, endJD, bodies) {
  finite(startJD, 'startJD');
  finite(endJD, 'endJD');
  if (!(startJD <= endJD)) throw new RangeError('expected startJD <= endJD');
  for (const b of bodies) {
    const [lo, hi] = span(b);
    if (startJD < lo || endJD > hi)
      throw new RangeError(`${b} is modelled for JD ${lo}–${hi} (TT); the window lies outside it`);
  }
}

/** The `includeNutation` option (true equinox of date). */
export const nutation = (o) => o !== undefined && o !== null && o.includeNutation === true;

/** A TT Julian Date with its UT. */
export const at = (jd) => ({ jd, jdUT: to_ut(jd) });

export const norm = (x) => ((x % 360) + 360) % 360;

/** A longitude placed in the zodiac. */
export function placed(lon) {
  const z = ecliptic_to_zodiac(lon);
  return {
    longitude: z.longitude,
    sign: z.sign,
    signName: z.signName,
    degree: z.degree,
    minute: z.minute,
    second: z.second,
    formatted: z.formatted,
  };
}

/** An observer { latitude, longitude, elevation? } as [lat, lon, elevation] (|latitude| ≤ 90). */
export function observerOf(o) {
  if (o === null || typeof o !== 'object')
    throw new TypeError('observer must be { latitude, longitude, elevation? }');
  finite(o.latitude, 'observer.latitude');
  finite(o.longitude, 'observer.longitude');
  if (Math.abs(o.latitude) > 90) throw new RangeError('observer.latitude must lie in [−90, 90]');
  const h = o.elevation ?? 0;
  finite(h, 'observer.elevation');
  return [o.latitude, o.longitude, h];
}

/** The sign entered and left at a crossing of boundary `boundary` (0–11) in direction `dir`. */
export function ingressSigns(boundary, dir) {
  const retro = dir < 0;
  return {
    sign: retro ? (boundary + 11) % 12 : boundary,
    previous: retro ? boundary : (boundary + 11) % 12,
    retrograde: retro,
  };
}
