// Internal entry (tests and bench only): the event-search kernels of ocaml/lib/search.ml
// (Spec.Search). The callable writes its value and rate into the sample it is handed:
// f(t, s) { s.value = …; s.rate = … }. Validation lives here (the cold path), the kernels assume it.
import * as S from 'celestine-js/search.js';

const finite = (x, name) => {
  if (typeof x !== 'number' || !Number.isFinite(x))
    throw new TypeError(`${name} must be a finite number`);
};
const positive = (x, name) => {
  finite(x, name);
  if (!(x > 0)) throw new RangeError(`${name} must be > 0`);
};
const span = (t0, t1, tol) => {
  finite(t0, 't0');
  finite(t1, 't1');
  if (!(t0 <= t1)) throw new RangeError('expected t0 <= t1');
  positive(tol, 'tol');
};
const callable = (f) => {
  if (typeof f !== 'function') throw new TypeError('f must be a function (t, sample) => void');
};

/**
 * Every crossing of the levels `targets` (+ 360k when periodic) by f on [t0, t1], assuming
 * |f''| <= curvature and |rate − f'| <= rateError there (Spec.Search.safe_step, certify).
 */
export function crossings(
  f,
  targets,
  { t0, t1, curvature, rateError = 0, tol = 1e-9, periodic = true },
) {
  callable(f);
  span(t0, t1, tol);
  positive(curvature, 'curvature');
  finite(rateError, 'rateError');
  if (rateError < 0) throw new RangeError('rateError must be >= 0');
  const levels = Float64Array.from(targets).sort();
  for (let i = 0; i < levels.length; i++) {
    finite(levels[i], 'target');
    if (i > 0 && levels[i] === levels[i - 1]) throw new RangeError('targets must be distinct');
    if (periodic && !(levels[i] >= 0 && levels[i] < 360))
      throw new RangeError('periodic targets must lie in [0, 360)');
  }
  return S.crossings(f, Array.from(levels), periodic, t0, t1, curvature, rateError, tol);
}

/** Stations: sign changes of the rate, assuming they are more than `step` apart (Spec.Search.sign_change). */
export function extrema(f, { t0, t1, step, tol = 1e-9, periodic = true }) {
  callable(f);
  span(t0, t1, tol);
  positive(step, 'step');
  return S.extrema(f, periodic, t0, t1, step, tol);
}

/** Zeros: sign changes of the value, assuming they are more than `step` apart. */
export function roots(f, { t0, t1, step, tol = 1e-9 }) {
  callable(f);
  span(t0, t1, tol);
  positive(step, 'step');
  return S.roots(f, t0, t1, step, tol);
}
