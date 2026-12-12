import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import * as h from 'celestine/houses';
import { chartSnapshot } from 'celestine/chart';
import { houseChange, getBodyHouse } from 'celestine/chart';
import { getPosition } from 'celestine/ephemeris';
const { rows, obliquity: e } = JSON.parse(
  readFileSync(new URL('../test/houses/cusps.json', import.meta.url)),
);
const root = fileURLToPath(new URL('../..', import.meta.url));
function nativeCusps(frames) {
  return execFileSync(root + '/_build/default/ocaml/test/houses_reader.exe', {
    input: frames.map((frame) => frame.join(' ')).join('\n') + '\n',
    encoding: 'utf8',
  })
    .trim()
    .split('\n')
    .map((line) => line.trim().split(/\s+/).map(Number));
}
function angularError(value, reference) {
  const d = Math.abs(value - reference);
  return Math.min(d, 360 - d);
}
test('Swiss mean-frame cusp grid, native and both JS package formats', () => {
  const native = nativeCusps(rows.map(([t, l, s]) => [t, l, e, s]));
  const cjs = createRequire(import.meta.url)('celestine/houses');
  let worst = 0;
  for (const [j, [t, l, s, reference, angles]] of rows.entries()) {
    const d = h.housesFromSidereal(t, l, e, s);
    assert.ok(Math.abs(((d.angles.ascendant - angles[0] + 540) % 360) - 180) < 1e-8);
    assert.ok(Math.abs(((d.angles.midheaven - angles[1] + 540) % 360) - 180) < 1e-8);
    assert.deepEqual(d, cjs.housesFromSidereal(t, l, e, s));
    assert.equal(d.requested, s);
    assert.equal(
      d.system,
      Math.abs(l) >= 90 - e && ['koch', 'placidus'].includes(s) ? 'porphyry' : s,
    );
    const nums = native[j];
    for (let i = 0; i < 12; i++) {
      const x = d.cusps[i],
        dir = d.decreasing ? -1 : 1;
      for (const v of [x, nums[i]])
        worst = Math.max(worst, Math.abs(((v - reference[i] + 540) % 360) - 180) * 3600);
      assert.equal(h.getHousePosition(d, x), i + 1);
      assert.equal(h.getHousePosition(d, x + dir * 1e-7), i + 1);
      assert.equal(h.getHousePosition(d, x - dir * 1e-7), ((i + 11) % 12) + 1);
    }
  }
  assert.ok(worst < 0.002);
  console.log('Swiss cusp comparisons', rows.length * 12, 'maximum arcseconds', worst);
});
test('polar boundary, singularities and real chart/transit placement', () => {
  for (const lat of [90, -90, NaN]) assert.throws(() => h.housesFromSidereal(100, lat, e));
  for (const k of [-1, 1])
    for (const s of ['koch', 'placidus']) {
      for (const [delta, want] of [
        [-1e-8, s],
        [0, 'porphyry'],
        [1e-8, 'porphyry'],
      ])
        assert.equal(h.housesFromSidereal(38, k * (90 - e + delta), e, s).system, want);
    }
  assert.throws(() => h.housesFromSidereal(270, 90 - e, e));
  for (const s of h.houseSystems) {
    const jd = 2451545,
      loc = { latitude: 71, longitude: 10 },
      chart = chartSnapshot(jd, loc, s);
    assert.deepEqual(chart.houses, h.calculateHouses(jd, loc, s));
    for (const p of chart.planets) {
      assert.equal(p.house, getBodyHouse(chart.houses, p.body, chart.tt));
      assert.equal(p.house, h.getHousePosition(chart.houses, p.position.longitude));
      const tt = chart.tt + 20;
      assert.equal(
        getBodyHouse(chart.houses, p.body, tt),
        h.getHousePosition(chart.houses, getPosition(p.body, tt).longitude),
      );
    }
    assert.deepEqual(
      houseChange(chart.houses, chart.houses.cusps[11], chart.houses.cusps[0]),
      [12, 1],
    );
  }
});
test('adjacent representable values either side of wrapped interior cusps', () => {
  const bits = new DataView(new ArrayBuffer(8));
  const adjacent = (x, d) => {
    bits.setFloat64(0, x);
    bits.setBigUint64(0, bits.getBigUint64(0) + BigInt(d));
    return bits.getFloat64(0);
  };
  for (const [t, l, s] of rows) {
    const d = h.housesFromSidereal(t, l, e, s),
      dir = d.decreasing ? -1 : 1;
    for (const [i, x] of d.cusps.entries()) {
      if (x <= 0 || x >= 360) continue;
      assert.equal(h.getHousePosition(d, adjacent(x, dir)), i + 1);
      assert.equal(h.getHousePosition(d, adjacent(x, -dir)), ((i + 11) % 12) + 1);
    }
  }
});

test('standalone browser bundles stay within Houses budgets', async () => {
  await import('./size-houses.mjs');
});

test('resolvable polar ascendants against 90-decimal plane intersections', () => {
  const cases = JSON.parse(
    readFileSync(new URL('../test/houses/polar-ascendants.json', import.meta.url)),
  );
  const native = nativeCusps(cases.map(([a, l]) => [a, l, 23.5, 'equal']));
  for (const [i, [ra, lat, want]] of cases.entries()) {
    const d = h.housesFromSidereal(ra, lat, 23.5, 'equal');
    for (const got of [d.angles.ascendant, native[i][0]]) {
      assert.ok(angularError(got, want) < 1e-11);
    }
  }
  for (const [a, lat] of [
    [90, -66.5],
    [270, 66.5],
  ])
    assert.throws(() => h.housesFromSidereal(a, lat, 23.5));
});

test('zero cusp distinguishes an exact turn from the nearest negative longitude', () => {
  const d = h.housesFromSidereal(270, 0, 23.5, 'whole-sign');
  assert.equal(d.cusps[0], 0);
  for (const x of [0, -0, 360, -360]) assert.equal(h.getHousePosition(d, x), 1);
  assert.equal(h.getHousePosition(d, -Number.MIN_VALUE), 12);
  for (const x of [NaN, Infinity, -Infinity]) assert.throws(() => h.getHousePosition(d, x));
});

test('Placidus near grazing matches independent high-precision semi-arc bisection', () => {
  const cases = JSON.parse(
    readFileSync(new URL('../test/houses/polar-placidus.json', import.meta.url)),
  );
  const native = nativeCusps(cases.map(([a, l]) => [a, l, 23.5, 'placidus']));
  let worst = 0;
  for (const [i, [ra, lat, want]] of cases.entries()) {
    const d = h.housesFromSidereal(ra, lat, 23.5, 'placidus');
    assert.equal(d.system, 'placidus');
    for (const [k, j] of [10, 11, 1, 2].entries()) {
      for (const v of [native[i][j], d.cusps[j]]) worst = Math.max(worst, angularError(v, want[k]));
    }
  }
  assert.ok(worst < 1e-12, `maximum polar cusp error ${worst} degrees`);
});

test('Placidus intermediate cusps trisect independently computed transit times on the Swiss grid', () => {
  const oracle = JSON.parse(
    readFileSync(new URL('../test/houses/placidus-transits.json', import.meta.url)),
  );
  const frames = rows.filter(([, l, s]) => s === 'placidus' && Math.abs(l) < 90 - e);
  assert.equal(oracle.obliquity, e);
  assert.deepEqual(
    oracle.rows.map(([t, l]) => [t, l]),
    frames.map(([t, l]) => [t, l]),
  );
  const native = nativeCusps(frames.map(([t, l]) => [t, l, e, 'placidus']));
  let worst = 0;
  for (const [i, [t, l, values]] of oracle.rows.entries()) {
    const js = h.housesFromSidereal(t, l, e, 'placidus').cusps;
    for (const [k, house] of oracle.houses.entries()) {
      for (const opposite of [false, true]) {
        const j = (house - 1 + (opposite ? 6 : 0)) % 12;
        const expected = opposite ? (values[k] + 180) % 360 : values[k];
        for (const got of [js[j], native[i][j]]) {
          const err = angularError(got, expected);
          assert.ok(err < 5e-13, `ARMC ${t}, latitude ${l}, cusp ${j + 1}: ${err} degrees`);
          worst = Math.max(worst, err);
        }
      }
    }
  }
  console.log(
    'Placidus intermediate and opposite cusps, max arcseconds against transit reference',
    worst * 3600,
  );
});
