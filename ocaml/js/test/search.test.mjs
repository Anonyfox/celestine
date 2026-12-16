// Module 11 search layer on the generated JS (mirrors ocaml/test/search): synthetic functions with
// known events, then the Sun's sign ingresses and Mercury's ingresses and stations with MAIN's own
// position function as the callable, against main's own search (dist/events/search.js, the core of
// findSignIngresses / findStations) and an independent bisection of that same function.
import assert from 'node:assert/strict';
import { existsSync } from 'node:fs';
import { resolve } from 'node:path';
import { test } from 'node:test';
import { pathToFileURL } from 'node:url';
import { crossings, extrema, roots } from '../dist/search.js';

const root = resolve(import.meta.dirname, '../../..');
const mainDir = resolve(root, 'node_modules/celestine-main/dist/events');
const tol = 1e-9;
const norm = (x) => ((x % 360) + 360) % 360;
const signed = (x) => norm(x + 180) - 180;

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

// ---- main's positions as the callable ----

// Curvature bounds on main's apparent geocentric longitude (°/d²), from |λ''| ≤ |a|/ρ + v²/ρ² for
// the ecliptic projection of the geocentric vector (λ' = (xẏ − yẋ)/ρ², so λ'' = (xÿ − yẍ)/ρ² −
// 2λ'ρ'/ρ and |λ'ρ'| ≤ v²/2ρ²). Sun: the Kepler term 2en²(1+e)⁴/(1−e²)^{3/2} = 6.1e-4 plus the
// Earth–Moon barycentre wobble (9.5e-5) and planetary terms: 1e-3. Mercury: ρ ≥ 0.5 AU (Earth
// perihelion 0.983 − Mercury aphelion 0.467), v ≤ 0.0341 + 0.0175 AU/d, |a| ≤ GM☉/0.3075² +
// GM☉/0.983² = 3.44e-3 AU/d²: 0.0175 rad/d² = 1.0°/d², with light-time and aberration margin 1.1.
// These are the runtime's assumptions; the test also measures main's actual |λ''| below them.
// Rate error: main's rate is the centred difference of its longitude at ±0.001 d, its value the
// midpoint: |rate − value'| ≤ h²|λ'''|/2 + rounding (360·2⁻⁵³/0.002) < 1e-7; 1e-6 is used.
const CURVATURE = { Sun: 1e-3, Mercury: 1.1 };
const RATE_ERROR = 1e-6;
// Mercury's stations are at least 19.8 d apart over 1900–2100 (main's src/events/search.ts audit);
// the scan's step stays below that.
const STATION_STEP = 18;
const cusps = Array.from({ length: 12 }, (_, i) => 30 * i);

async function loadMain() {
  const bodies = await import(pathToFileURL(resolve(mainDir, 'bodies.js')).href);
  const search = await import(pathToFileURL(resolve(mainDir, 'search.js')).href);
  return { ...bodies, ...search };
}

// independent oracle on main's own function: bisection of the lifted value or of the rate
const oracleCrossing = (position, body, t, target) => {
  const v0 = position(body, t - 0.05).value;
  const g = (x) => {
    const p = position(body, x);
    return signed(p.value - target) * Math.sign(signed(v0 - target)) * -1;
  };
  return bisect(g, t - 0.05, t + 0.05);
};
// A station of main's function is only defined to within its rate's rounding noise (about 1e-9 °/d
// from the ±0.001 d difference of longitudes): near a slow station the sign of the rate flickers
// over a band of a few 1e-8 d. The oracle returns that band (first and last sign flip on a
// 5e-10 d grid around a bisected zero); a time inside it is exact for this function.
const stationBand = (position, body, t) => {
  const g0 = position(body, t - 0.05).rate;
  const z = bisect((x) => -Math.sign(g0) * position(body, x).rate, t - 0.05, t + 0.05);
  const d = 5e-10;
  const n = 200;
  const sign = (k) => Math.sign(position(body, z + k * d).rate);
  const before = sign(-n);
  const after = sign(n);
  let lo = 0;
  let hi = 0;
  for (let k = -n; k <= n; k++)
    if (sign(k) !== before) {
      lo = k;
      break;
    }
  for (let k = n; k >= -n; k--)
    if (sign(k) !== after) {
      hi = k;
      break;
    }
  return [z + (lo - 1) * d, z + (hi + 1) * d];
};
const outside = (t, [lo, hi]) => Math.max(0, lo - t, t - hi);

for (const [body, years] of [
  ['Sun', 6],
  ['Mercury', 3],
]) {
  test(`${body} sign ingresses over ${years} years from main's longitudes: same events as main, at least as accurate`, async (t) => {
    if (!existsSync(resolve(mainDir, 'search.js')))
      return t.skip('main build missing (npm ci installs celestine-main)');
    const m = await loadMain();
    const a = 2451545;
    const b = a + 365.25 * years;
    let nMain = 0;
    let nOurs = 0;
    const mine = m.crossings(
      (x) => {
        nMain++;
        return m.position(body, x);
      },
      cusps,
      a,
      b,
      m.bodyStep(body),
    );
    const ours = crossings(
      (x, s) => {
        nOurs++;
        const p = m.position(body, x);
        s.value = p.value;
        s.rate = p.rate;
      },
      cusps,
      { t0: a, t1: b, curvature: CURVATURE[body], rateError: RATE_ERROR, tol },
    );
    assert.equal(ours.times.length, mine.length, 'event count');
    let errMain = 0;
    let errOurs = 0;
    mine.forEach((e, j) => {
      assert.equal(cusps[ours.targets[j]], e.target, `target ${j}`);
      assert.equal(ours.directions[j], e.rate < 0 ? -1 : 1, `direction ${j}`);
      const truth = oracleCrossing(m.position, body, e.jd, e.target);
      errMain = Math.max(errMain, Math.abs(e.jd - truth));
      errOurs = Math.max(errOurs, Math.abs(ours.times[j] - truth));
    });
    // main stops at |Δλ| < 1e-8° and |Δλ/rate| < 1e-7 d (src/events/search.ts nearRoot); ours
    // reports within tol of the crossing (Spec.Search.window_mid)
    assert.ok(errOurs <= 2 * tol, `ours ${errOurs} d`);
    assert.ok(errOurs <= Math.max(errMain, 2 * tol), `ours ${errOurs} d vs main ${errMain} d`);
    // the curvature assumption holds for main's function (sampled every 0.05 d)
    let worst = 0;
    for (let x = a; x < b; x += 0.05)
      worst = Math.max(
        worst,
        Math.abs(m.position(body, x + 0.05).rate - m.position(body, x).rate) / 0.05,
      );
    assert.ok(worst < CURVATURE[body], `measured |λ''| ${worst}`);
    t.diagnostic(
      `${mine.length} ingresses; evaluations per event main ${(nMain / mine.length).toFixed(1)}, ours ${(nOurs / mine.length).toFixed(1)}; worst time error main ${(errMain * 86400e3).toFixed(3)} ms, ours ${(errOurs * 86400e3).toFixed(3)} ms; measured |λ''| ≤ ${worst.toExponential(2)}`,
    );
  });
}

test("Mercury stations over 4 years from main's rates: same stations as main, at least as accurate", async (t) => {
  if (!existsSync(resolve(mainDir, 'search.js')))
    return t.skip('main build missing (npm ci installs celestine-main)');
  const m = await loadMain();
  const a = 2451545;
  const b = a + 1461;
  let nMain = 0;
  let nOurs = 0;
  const mine = m.stations(
    (x) => {
      nMain++;
      return m.position('Mercury', x);
    },
    a,
    b,
    m.stationStep('Mercury'),
  );
  const ours = extrema(
    (x, s) => {
      nOurs++;
      const p = m.position('Mercury', x);
      s.value = p.value;
      s.rate = p.rate;
    },
    { t0: a, t1: b, step: STATION_STEP, tol },
  );
  assert.equal(ours.times.length, mine.length, 'station count');
  let errMain = 0;
  let errOurs = 0;
  let width = 0;
  let lonDiff = 0;
  mine.forEach((e, j) => {
    // retrograde station = maximum of longitude = rate + → − = direction −1
    assert.equal(ours.directions[j], e.retrograde ? -1 : 1, `kind ${j}`);
    const band = stationBand(m.position, 'Mercury', e.jd);
    width = Math.max(width, band[1] - band[0]);
    errMain = Math.max(errMain, outside(e.jd, band));
    errOurs = Math.max(errOurs, outside(ours.times[j], band));
    lonDiff = Math.max(lonDiff, Math.abs(signed(ours.values[j] - e.sample.value)));
  });
  // main brackets to 1e-7 d and returns the midpoint (src/events/search.ts stationIn)
  assert.ok(errOurs <= tol, `ours ${errOurs} d outside the noise band`);
  assert.ok(errOurs <= Math.max(errMain, tol), `ours ${errOurs} d vs main ${errMain} d`);
  assert.ok(lonDiff < 1e-9, `station longitude vs main ${lonDiff}°`);
  t.diagnostic(
    `${mine.length} stations; evaluations per station main ${(nMain / mine.length).toFixed(1)}, ours ${(nOurs / mine.length).toFixed(1)}; worst distance from the station (noise band up to ${(width * 86400e3).toFixed(2)} ms wide): main ${(errMain * 86400e3).toFixed(3)} ms, ours ${(errOurs * 86400e3).toFixed(3)} ms`,
  );
});
