// Module 11 search layer: the same event searches with MAIN's position function as the callable in
// both participants, so only the search differs. Main: its internal search (celestine-main/dist/events/search.js,
// the core of findSignIngresses and findStations, src/events/search.ts) with its own step sizes.
// Rewrite: ocaml/js/dist/search.js with the curvature, rate-error and separation assumptions of
// ocaml/js/test/search.test.mjs (which also checks both find the same events). Each call searches
// a window starting at a random date in 1900–2100. 64 inputs: a call is a whole search.
import { existsSync } from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const events = resolve(import.meta.dirname, '../../../node_modules/celestine-main/dist/events');
const ready = existsSync(resolve(events, 'search.js'));
const bodies = ready ? await import(pathToFileURL(resolve(events, 'bodies.js')).href) : null;
const mainSearch = ready ? await import(pathToFileURL(resolve(events, 'search.js')).href) : null;

const cusps = Array.from({ length: 12 }, (_, i) => 30 * i);
const CURVATURE = { Sun: 1e-3, Mercury: 1.1 };
const starts = (rand) => Array.from({ length: 64 }, () => 2415020.5 + rand() * 73049);
const callable = (body) => (t, s) => {
  const p = bodies.position(body, t);
  s.value = p.value;
  s.rate = p.rate;
};

const ingresses = (body, days) => ({
  name: `search.${body.toLowerCase()}Ingresses.${days}d`,
  inputs: starts,
  main: () => {
    const f = (t) => bodies.position(body, t);
    const step = bodies.bodyStep(body);
    return (a) => mainSearch.crossings(f, cusps, a, a + days, step).length;
  },
  rewrite: (d) => {
    const f = callable(body);
    const opts = { t0: 0, t1: 0, curvature: CURVATURE[body], rateError: 1e-6, tol: 1e-9 };
    return (a) => {
      opts.t0 = a;
      opts.t1 = a + days;
      return d.search.crossings(f, cusps, opts).times.length;
    };
  },
});

const stations = (days) => ({
  name: `search.mercuryStations.${days}d`,
  inputs: starts,
  main: () => {
    const f = (t) => bodies.position('Mercury', t);
    const step = mainSearch.stationStep('Mercury');
    return (a) => mainSearch.stations(f, a, a + days, step).length;
  },
  rewrite: (d) => {
    const f = callable('Mercury');
    // Mercury's stations are more than 19.8 d apart (main's audit, src/events/search.ts)
    const opts = { t0: 0, t1: 0, step: 18, tol: 1e-9 };
    return (a) => {
      opts.t0 = a;
      opts.t1 = a + days;
      return d.search.extrema(f, opts).times.length;
    };
  },
});

export const workloads = ready
  ? [ingresses('Sun', 365), ingresses('Mercury', 365), stations(180), stations(365)]
  : [];
export const sizes = [];
