// Module 11 search layer on the generated JS (mirrors ocaml/test/search): synthetic functions with
// known events, checked against an independent dense scan and bisection.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { crossings, extrema, roots } from '../dist/search.js';

const tol = 1e-9;
const norm = (x) => ((x % 360) + 360) % 360;

// closure from exact value and rate; `wrap` reduces the value like an ephemeris
const mk =
  (lam, dlam, wrap = false) =>
  (t, s) => {
    const v = lam(t);
    s.value = wrap ? norm(v) : v;
    s.rate = dlam(t);
  };

const bisect = (g, a, b) => {
  const ga = g(a) < 0;
  for (let i = 0; i < 200; i++) {
    const m = 0.5 * (a + b);
    if (g(m) < 0 === ga) a = m;
    else b = m;
  }
  return 0.5 * (a + b);
};

// oracle: dense scan of the unwrapped function; levels in (min, max] of each step
function oracleCrossings(lam, targets, t0, t1, dt, periodic = true) {
  const out = [];
  let prev = lam(t0);
  let tp = t0;
  const n = Math.ceil((t1 - t0) / dt);
  for (let j = 1; j <= n; j++) {
    const t = j === n ? t1 : t0 + j * dt;
    const v = lam(t);
    const lo = Math.min(prev, v);
    const hi = Math.max(prev, v);
    targets.forEach((a, i) => {
      const k0 = periodic ? Math.ceil((lo - a) / 360) : 0;
      const k1 = periodic ? Math.floor((hi - a) / 360) : 0;
      for (let k = k0; k <= k1; k++) {
        const lv = a + 360 * k;
        if ((v > prev && lo < lv && lv <= hi) || (v < prev && lo <= lv && lv < hi))
          out.push([bisect((x) => lam(x) - lv, tp, t), v > prev ? 1 : -1, i]);
      }
    });
    prev = v;
    tp = t;
  }
  return out.sort((x, y) => x[0] - y[0]);
}

function sameEvents(ev, expected, slack, name) {
  assert.equal(ev.times.length, expected.length, `${name}: count`);
  expected.forEach(([t, d, i], j) => {
    assert.ok(Math.abs(ev.times[j] - t) <= slack, `${name}: event ${j} at ${ev.times[j]} vs ${t}`);
    assert.equal(ev.directions[j], d, `${name}: direction ${j}`);
    if (i !== undefined) assert.equal(ev.targets[j], i, `${name}: target ${j}`);
  });
}

test('cubic: levels, near-tangency pair, extrema, roots (Spec.Search.certify, sign_change)', () => {
  const lam = (t) => t * t * t - 3 * t;
  const dlam = (t) => 3 * t * t - 3;
  const targets = [-2.5, -1, 0, 0.5, 1, 1.999999, 2.5];
  const ev = crossings(mk(lam, dlam), targets, {
    t0: -3,
    t1: 3,
    curvature: 18,
    tol,
    periodic: false,
  });
  sameEvents(ev, oracleCrossings(lam, targets, -3, 3, 1e-5, false), 2e-9, 'cubic');
  const st = extrema(mk(lam, dlam), { t0: -3, t1: 3, step: 1.5, tol, periodic: false });
  sameEvents(
    st,
    [
      [-1, -1],
      [1, 1],
    ],
    2e-9,
    'cubic extrema',
  );
  assert.ok(Math.abs(st.values[0] - 2) < 1e-12 && Math.abs(st.values[1] + 2) < 1e-12);
  const r = roots(mk(lam, dlam), { t0: -3, t1: 3, step: 1, tol });
  sameEvents(
    r,
    [
      [-Math.sqrt(3), 1],
      [0, -1],
      [Math.sqrt(3), 1],
    ],
    2e-9,
    'cubic roots',
  );
});

test('ends and the 360° wrap', () => {
  const lin = (t) => t - 1;
  const one = () => 1;
  const c = (t0, t1) =>
    crossings(mk(lin, one), [0], { t0, t1, curvature: 1e-9, tol, periodic: false });
  assert.deepEqual(c(1, 3).times, [1]);
  assert.ok(Math.abs(c(-1, 1).times[0] - 1) <= 1e-9);
  assert.equal(c(1.5, 3).times.length, 0);
  const up = (t) => 350 + 2 * t;
  sameEvents(
    crossings(
      mk(up, () => 2, true),
      [0, 5],
      { t0: 0, t1: 200, curvature: 1e-9, tol },
    ),
    oracleCrossings(up, [0, 5], 0, 200, 0.01),
    1e-9,
    'wrap up',
  );
  const down = (t) => 10 - 3 * t;
  sameEvents(
    crossings(
      mk(down, () => -3, true),
      [5, 355],
      { t0: 0, t1: 250, curvature: 1e-9, tol },
    ),
    oracleCrossings(down, [5, 355], 0, 250, 0.01),
    1e-9,
    'wrap down',
  );
});

test('sums of sines: every cusp crossing and station', () => {
  let s = 0x5eed;
  const rand = () => {
    s = (Math.imul(s, 1103515245) + 12345) & 0x3fffffff;
    return s / 0x40000000;
  };
  let events = 0;
  let evals = 0;
  for (let seed = 1; seed <= 12; seed++) {
    const v = 0.3 + 1.5 * rand();
    const c0 = 360 * rand();
    const terms = Array.from({ length: 3 }, () => {
      const w = 0.02 + 0.3 * rand();
      return [((0.2 + 1.2 * rand()) * v) / w, w, 6.3 * rand()];
    });
    const lam = (t) => terms.reduce((acc, [a, w, p]) => acc + a * Math.sin(w * t + p), c0 + v * t);
    const dlam = (t) => terms.reduce((acc, [a, w, p]) => acc + a * w * Math.cos(w * t + p), v);
    const m = terms.reduce((acc, [a, w]) => acc + a * w * w, 0);
    const t0 = 1000 * rand();
    const t1 = t0 + 400;
    const targets = Array.from({ length: 12 }, (_, i) => 30 * i);
    const ev = crossings(mk(lam, dlam, true), targets, { t0, t1, curvature: m, tol });
    const expected = oracleCrossings(lam, targets, t0, t1, 2e-3);
    sameEvents(ev, expected, 2e-9, `sines ${seed}`);
    events += expected.length;
    evals += ev.evaluations;
    const zs = oracleCrossings(dlam, [0], t0, t1, 1e-3, false).map(([t, d]) => [t, d]);
    const gap = zs.slice(1).reduce((g, z, i) => Math.min(g, z[0] - zs[i][0]), Infinity);
    if (gap > 0.5) {
      const st = extrema(mk(lam, dlam, true), { t0, t1, step: Math.min(40, 0.9 * gap), tol });
      sameEvents(st, zs, 2e-9, `stations ${seed}`);
    }
  }
  assert.ok(evals / events < 10, `evaluations per crossing ${evals / events}`);
});
