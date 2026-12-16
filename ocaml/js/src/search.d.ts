// Internal entry (tests and bench only): event-search kernels (Spec.Search).

/** Written by the callable at each evaluation. */
export interface Sample {
  value: number;
  rate: number;
}

/** f(t, s): set s.value (degrees when periodic) and s.rate (per unit of t) at time t. */
export type Callable = (t: number, s: Sample) => void;

export interface Events {
  /** Event times, ascending. */
  times: number[];
  /** +1 upward crossing / rate − → + (minimum, direct station); −1 downward / maximum. */
  directions: number[];
  /** Index into the sorted targets (crossings), −1 otherwise. */
  targets: number[];
  /** The target, 0 (roots), or the value at the extremum (reduced to [0, 360) when periodic). */
  values: number[];
  /** Calls of the callable. */
  evaluations: number;
}

export function crossings(
  f: Callable,
  targets: readonly number[],
  options: {
    t0: number;
    t1: number;
    /** Bound on |f''| over [t0, t1] (> 0). */
    curvature: number;
    /** Bound on |rate − f'| (default 0). */
    rateError?: number;
    /** Time tolerance: every event within tol (default 1e-9). */
    tol?: number;
    /** Levels are angles in [0, 360) repeating every turn (default true). */
    periodic?: boolean;
  },
): Events;

export function extrema(
  f: Callable,
  options: { t0: number; t1: number; step: number; tol?: number; periodic?: boolean },
): Events;

export function roots(
  f: Callable,
  options: { t0: number; t1: number; step: number; tol?: number },
): Events;
