// Module 5 on the generated JS: the public surface and its agreement with main's build (dist/).
// Accuracy against JPL Horizons is the OCaml exam (ocaml/test/ephemeris); here: main and the
// rewrite agree within main's own precision plus the frame-of-date difference (≈ 0.3″/century,
// REWRITE.md behaviour changes), retrograde flags agree away from stations, and the API behaves.
import assert from 'node:assert/strict';
import { existsSync } from 'node:fs';
import { resolve } from 'node:path';
import { test } from 'node:test';
import * as e from '../dist/ephemeris.js';

const root = resolve(import.meta.dirname, '../../..');
const main = existsSync(resolve(root, 'dist/ephemeris/index.js'))
  ? await import(resolve(root, 'dist/ephemeris/index.js'))
  : null;
const needMain = { skip: main ? false : 'main build missing (npm run build)' };

function rng(seed) {
  let s = seed >>> 0;
  return () => {
    s = (s + 0x6d2b79f5) >>> 0;
    let t = s;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
const wrap = (x) => x - 360 * Math.round(x / 360);
const PLANETS = ['Sun', 'Mercury', 'Venus', 'Mars', 'Jupiter', 'Saturn', 'Uranus', 'Neptune', 'Pluto'];

test('agrees with main over 1800–2200 (main precision + frame difference)', needMain, () => {
  const r = rng(5);
  // main's budgets (″) plus the precession-rate difference at 2 centuries and margin
  const tol = { Sun: 1, Mercury: 2, Venus: 2, Mars: 2.5, Jupiter: 3, Saturn: 3, Uranus: 5, Neptune: 6, Pluto: 5 };
  for (let k = 0; k < 400; k++) {
    const jd = 2378497 + r() * 146097;
    for (const b of PLANETS) {
      // main's Pluto is Meeus's theory, valid 1885–2099 only
      if (b === 'Pluto' && (jd < 2409543 || jd > 2487070)) continue;
      const m = main.ephemeris ? main.ephemeris.getPosition(b, jd) : main.getPosition(b, jd);
      const w = e.getPosition(b, jd);
      const dl = Math.abs(wrap(w.longitude - m.longitude)) * 3600;
      const db = Math.abs(w.latitude - m.latitude) * 3600;
      assert.ok(dl < tol[b] && db < tol[b], `${b} at ${jd}: Δλ ${dl.toFixed(3)}″ Δβ ${db.toFixed(3)}″`);
      assert.ok(Math.abs(w.distance - m.distance) / m.distance < 1e-5, `${b} distance at ${jd}`);
      if (Math.abs(m.longitudeSpeed) > 1e-3) assert.equal(w.isRetrograde, m.isRetrograde, `${b} retrograde at ${jd}`);
    }
  }
});

test('getAllPositions shares one date and matches per-body calls', () => {
  const jd = 2460000.5;
  const all = e.getAllPositions(jd);
  const obj = e.getAllPositionsObject(jd, ['Mars', 'Sun']);
  assert.deepEqual(Object.keys(obj), ['Mars', 'Sun']);
  for (const b of e.DEFAULT_BODIES) {
    const one = e.getPosition(b, jd);
    assert.deepEqual(all.get(b), one);
  }
  assert.deepEqual(obj.Mars, e.getMarsPosition(jd));
  assert.equal(e.isRetrograde('Mars', jd), e.getMarsPosition(jd).isRetrograde);
});

test('options, spans and errors', () => {
  const jd = 2451545.0;
  const p = e.getMarsPosition(jd, { includeSpeed: false });
  assert.equal(p.longitudeSpeed, 0);
  const n = e.getMarsPosition(jd, { includeNutation: true });
  assert.ok(Math.abs(wrap(n.longitude - e.getMarsPosition(jd).longitude)) < 0.01);
  assert.ok(Number.isNaN(e.getMarsPosition(2086000).longitude), 'before 1000 CE');
  assert.ok(Number.isNaN(e.getCeresPosition(2305000).longitude), 'small bodies before 1600');
  assert.ok(Number.isFinite(e.getCeresPosition(jd).longitude));
  assert.throws(() => e.getPosition('Vulcan', jd), RangeError);
  assert.throws(() => e.getAllPositions(jd, ['Vulcan']), RangeError);
  assert.throws(() => e.getSunPosition(Number.NaN), TypeError);
  assert.equal(e.Planet.Mars, 'Mars');
});
