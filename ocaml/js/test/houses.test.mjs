// Module 9 exam on the generated JS (mirrors ocaml/test/houses/houses_test.ml): ERFA angles and
// independent oracles.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { test } from 'node:test';
import * as R from '../dist/houses.js';

const root = resolve(import.meta.dirname, '../../..');
const d2r = Math.PI / 180;
const diff = (a, b) => Math.abs(((((a - b) % 360) + 540) % 360) - 180);

// ---- independent vector oracles (no formula from the engine) ----
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const cross = (a, b) => [
  a[1] * b[2] - a[2] * b[1],
  a[2] * b[0] - a[0] * b[2],
  a[0] * b[1] - a[1] * b[0],
];
const lin = (p, a, q, b) => [p * a[0] + q * b[0], p * a[1] + q * b[1], p * a[2] + q * b[2]];
const frame = (theta, phi, eps) => {
  const t = theta * d2r;
  const f = phi * d2r;
  const e = eps * d2r;
  return {
    e: [-Math.sin(t), Math.cos(t), 0],
    z: [Math.cos(f) * Math.cos(t), Math.cos(f) * Math.sin(t), Math.sin(f)],
    n: [-Math.sin(f) * Math.cos(t), -Math.sin(f) * Math.sin(t), Math.cos(f)],
    up: [Math.cos(t), Math.sin(t), 0],
    pole: [0, -Math.sin(e), Math.cos(e)],
    ey: [0, Math.cos(e), Math.sin(e)],
  };
};
const eclLon = (fr, d) => {
  const l = Math.atan2(dot(d, fr.ey), d[0]) / d2r;
  return l < 0 ? l + 360 : l;
};
const cut = (fr, p, w) => {
  const d = cross(fr.pole, p);
  return eclLon(fr, dot(d, w) > 0 ? d : lin(-1, d, 0, d));
};
const oAsc = (fr) => cut(fr, fr.z, fr.e);
const oHouse = (fr, anchor) => cut(fr, cross(fr.n, anchor), lin(dot(fr.z, anchor), fr.z, 0, fr.z));
const oRegio = (fr, a) => oHouse(fr, lin(Math.cos(a * d2r), fr.e, Math.sin(a * d2r), fr.up));
const oCampanus = (fr, a) => oHouse(fr, lin(Math.cos(a * d2r), fr.e, Math.sin(a * d2r), fr.z));
const atRa = (fr, alpha) => {
  const a = alpha * d2r;
  const d = cross(fr.pole, [-Math.sin(a), Math.cos(a), 0]);
  return dot(d, [Math.cos(a), Math.sin(a), 0]) > 0 ? d : lin(-1, d, 0, d);
};
const decl = (d) => Math.asin(d[2] / Math.sqrt(dot(d, d)));
const semiArc = (phi, delta) =>
  Math.acos(Math.max(-1, Math.min(1, -Math.tan(phi * d2r) * Math.tan(delta))));
const oPlacidus = (theta, phi, eps, cusp) => {
  const fr = frame(theta, phi, eps);
  const target = (sa) =>
    cusp === 11
      ? sa / 3
      : cusp === 12
        ? (2 * sa) / 3
        : cusp === 2
          ? Math.PI - (2 * (Math.PI - sa)) / 3
          : Math.PI - (Math.PI - sa) / 3;
  let lo = 0;
  let hi = Math.PI;
  for (let i = 0; i < 64; i++) {
    const mid = 0.5 * (lo + hi);
    if (mid - target(semiArc(phi, decl(atRa(fr, theta + mid / d2r)))) < 0) lo = mid;
    else hi = mid;
  }
  return eclLon(fr, atRa(fr, theta + (0.5 * (lo + hi)) / d2r));
};
const oKoch = (theta, phi, eps, j) => {
  const sa = semiArc(phi, decl(atRa(frame(theta, phi, eps), theta)));
  return oAsc(frame(theta + (j * sa) / 3 / d2r, phi, eps));
};
// cusp index → (Regiomontanus/Campanus anchor angle, Koch thirds, Placidus cusp)
const quads = [
  [10, 60, -2, 11],
  [11, 30, -1, 12],
  [1, -30, 1, 2],
  [2, -60, 2, 3],
];
const oracle = (system, theta, phi, eps, idx) => {
  const opp = idx >= 4 && idx <= 8;
  const q = quads.find(([i]) => i === (opp ? idx + 6 : idx) % 12);
  const fr = frame(theta, phi, eps);
  const v =
    system === 'regiomontanus'
      ? oRegio(fr, q[1])
      : system === 'campanus'
        ? oCampanus(fr, q[1])
        : system === 'koch'
          ? oKoch(theta, phi, eps, q[2])
          : oPlacidus(theta, phi, eps, q[3]);
  return opp ? v + 180 : v;
};

// ---- ERFA ----
const gmst82 = (jd) => {
  const d1 = 2400000.5;
  const d2 = jd - 2400000.5;
  const t = (d1 + (d2 - 2451545)) / 36525;
  const f = 86400 * ((d1 % 1) + (d2 % 1));
  const g =
    (7.27220521664304e-5 *
      (24110.54841 - 43200 + (8640184.812866 + (0.093104 + -6.2e-6 * t) * t) * t + f)) %
    (2 * Math.PI);
  return g < 0 ? g + 2 * Math.PI : g;
};
const obl80 = (jd) => {
  const t = (2400000.5 - 2451545 + (jd - 2400000.5)) / 36525;
  return 4.84813681109536e-6 * (84381.448 + (-46.815 + (-0.00059 + 0.001813 * t) * t) * t);
};

test('ERFA: 208 chart angles from gmst82 + obl80 (Spec.Houses.asc, mc)', () => {
  const rows = JSON.parse(
    readFileSync(resolve(root, 'ocaml/test/fixtures/houses/erfa-angles.json'), 'utf8'),
  ).rows;
  assert.equal(rows.length, 208);
  let wa = 0;
  let wm = 0;
  for (const r of rows) {
    const lst = (gmst82(r.jd) + r.longitude * (Math.PI / 180)) / d2r;
    const eps = obl80(r.jd) / d2r;
    const g = R.calculateAngles(lst, eps, r.latitude);
    assert.equal(g.ascendant, R.calculateAscendant(lst, eps, r.latitude));
    assert.equal(g.midheaven, R.calculateMidheaven(lst, eps));
    assert.ok(
      diff(g.descendant, g.ascendant + 180) < 1e-12 && diff(g.imumCoeli, g.midheaven + 180) < 1e-12,
    );
    wa = Math.max(wa, diff(g.ascendant, r.ascendant));
    wm = Math.max(wm, diff(g.midheaven, r.midheaven));
  }
  assert.ok(wa < 1e-9 && wm < 1e-9, `${wa} ${wm}`);
});

test('oracles: all quadrant systems over RAMC × latitude, to 1e-9° inside the polar circle', () => {
  const eps = 23.4392911;
  for (const phi of [0, 33.9, -51.5, 66, -(90 - eps - 1e-9)]) {
    for (let theta = 0.37; theta < 360; theta += 7) {
      const a = R.calculateAscendant(theta, eps, phi);
      const m = R.calculateMidheaven(theta, eps);
      assert.ok(diff(a, oAsc(frame(theta, phi, eps))) < 1e-10);
      for (const [name, f] of [
        ['placidus', R.placidusHouses],
        ['koch', R.kochHouses],
        ['regiomontanus', R.regiomontanusHouses],
        ['campanus', R.campanusHouses],
      ]) {
        const c = f(a, m, phi, eps).cusps;
        for (const [idx] of quads) {
          const e = diff(c[idx], oracle(name, theta, phi, eps, idx));
          assert.ok(e < 1e-9, `${name} φ=${phi} θ=${theta} cusp ${idx + 1}: ${e}`);
        }
      }
    }
  }
});

test("0.9.0's cases: structure, wraps, polar fallback, pole error", () => {
  const e = 23.44;
  const c = R.placidusHouses(15, 285, 40, e).cusps;
  assert.deepEqual([c[0], c[3], c[6], c[9]], [15, 105, 195, 285]);
  const p = R.placidusHouses(0, 270, 40, e).cusps;
  assert.ok(p[1] > 0 && p[1] < 90 && p[2] > p[1] && p[2] < 90);
  assert.deepEqual(R.placidusHouses(15, 285, 70, e), R.porphyryHouses(15, 285));
  assert.deepEqual(R.kochHouses(0, 270, -70, e), R.porphyryHouses(0, 270));
  assert.deepEqual(R.wholeSignHouses(359.9).cusps.slice(0, 2), [330, 0]);
  assert.deepEqual(R.equalHouses(350).cusps.slice(0, 2), [350, 20]);
  assert.deepEqual(R.porphyryHouses(0, 270).cusps.slice(9), [270, 300, 330]);
  assert.equal(R.calculateMidheaven(0, e), 0);
  assert.ok(diff(R.calculateAscendant(0, e, 0), 90) < 1e-12);
  assert.throws(() => R.calculateAscendant(0, e, 90), /undefined at the exact poles/);
  assert.throws(() => R.calculateAngles(0, e, -90), /undefined at the exact poles/);
});
