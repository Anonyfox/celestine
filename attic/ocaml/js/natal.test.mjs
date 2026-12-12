import test from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { join } from 'node:path';
import { calculateChart } from 'celestine/chart';
import * as e from 'celestine/ephemeris';
import * as h from 'celestine/houses';
import * as a from 'celestine/aspects';
import { withMainBuild } from './main-build.mjs';
const refs = JSON.parse(readFileSync(new URL('../test/natal/swiss.json', import.meta.url)));
const birth = (xs) =>
  Object.fromEntries(
    ['year', 'month', 'day', 'hour', 'minute', 'second', 'timezone', 'latitude', 'longitude'].map(
      (k, i) => [k, xs[i]],
    ),
  );
const root = fileURLToPath(new URL('../..', import.meta.url));
test('four independent natal charts in mean-of-date coordinates', async () => {
  execFileSync(
    'dune',
    ['build', 'ocaml/test/ephemeris_reader.exe', 'ocaml/bench/natal_bench.exe'],
    { cwd: root },
  );
  const output = execFileSync(join(root, '_build/default/ocaml/bench/natal_bench.exe'), {
    input: refs.map((r) => 'ref ' + [...r.birth, r.deltaT].join(' ')).join('\n') + '\n',
    encoding: 'utf8',
  })
    .trim()
    .split('\n');
  const main = await withMainBuild(
    (dir) => import(pathToFileURL(join(dir, 'dist/chart/index.js'))),
  );
  const maxima = Array.from({ length: 3 }, () => [0, 0, 0, 0]);
  for (const [i, r] of refs.entries()) {
    const b = birth(r.birth),
      o = { deltaT: r.deltaT },
      c = calculateChart(b, o),
      old = main.calculateChart(b, o),
      ns = output[i].trim().split(/\s+/).map(Number);
    assert.equal(ns[0], r.ut);
    assert.equal(c.calculated.isDaytime, r.sunAltitude > 0);
    assert.equal(c.houses.system, r.name === 'Southern polar night' ? 'porphyry' : 'placidus');
    assert.equal(c.calculated.ut, r.ut);
    assert.equal(c.calculated.tt, r.ut + r.deltaT / 86400);
    for (const [k, v] of [old, c, null].entries()) {
      const max = maxima[k];
      for (let j = 0; j < 10; j++) {
        const p = v?.planets[j],
          ref = r.positions[j];
        for (const [z, val] of [
          p?.longitude ?? ns[1 + j * 3],
          p?.latitude ?? ns[2 + j * 3],
          p?.longitudeSpeed ?? ns[3 + j * 3],
        ].entries()) {
          let d = Math.abs(val - ref[[0, 1, 3][z]]);
          if (z === 0) d = Math.min(d, 360 - d);
          max[z] = Math.max(max[z], d * 3600);
        }
      }
      for (let j = 0; j < 12; j++) {
        const d = Math.abs((v?.houses.cusps[j].longitude ?? ns[46 + j]) - r.cusps[j]);
        max[3] = Math.max(max[3], 3600 * Math.min(d, 360 - d));
      }
    }
  }
  console.log(
    'Swiss natal maxima main, rewrite, native [longitude, latitude, longitude speed/day, cusp] arcsec',
    maxima,
  );
  for (const x of maxima.slice(1))
    for (const [k, limit] of [3.734, 0.536, 2.079, 0.426].entries())
      assert.ok(x[k] <= limit, String(x));
});
test('all body and house options, shared placement, solar altitude and aspect identities', () => {
  const b = birth(refs[0].birth);
  for (const system of h.houseSystems) {
    let calls = 0;
    const c = calculateChart(b, {
      houseSystem: system,
      includeNodes: 'both',
      includeLilith: 'both',
      deltaT: () => {
        calls++;
        return 86400;
      },
    });
    assert.equal(calls, 1);
    const t = c.calculated;
    assert.equal(t.tt, t.ut + 1);
    const div = h.housesAtInstant(t, b, system);
    assert.deepEqual(
      div.cusps,
      c.houses.cusps.map((c) => c.longitude),
    );
    assert.equal(t.isDaytime, e.observerAtInstant(t, b)('Sun').altitude > 0);
    assert.equal(c.planets.length, 15);
    assert.equal(c.nodes.length, 4);
    assert.equal(c.lilith.length, 2);
    const asc = c.angles.ascendant.longitude,
      sun = c.planets[0].longitude,
      moon = c.planets[1].longitude;
    const offset = t.isDaytime ? moon - sun : sun - moon;
    assert.ok(a.angularSeparation(c.lots[0].longitude, asc + offset) < 1e-12);
    assert.ok(a.angularSeparation(c.lots[1].longitude, asc - offset) < 1e-12);
    for (const node of c.nodes) {
      const key =
        (node.type === 'True' ? 'True' : '') +
        (node.name.startsWith('North') ? 'NorthNode' : 'SouthNode');
      const p = e.getPosition(key, t.tt);
      assert.equal(node.longitude, p.longitude);
      assert.equal(node.longitudeSpeed, p.longitudeSpeed);
    }
    for (const l of c.lilith)
      assert.equal(
        l.longitude,
        e.getPosition(l.type === 'Mean' ? 'Lilith' : 'TrueLilith', t.tt).longitude,
      );

    for (const p of [...c.planets, ...c.nodes, ...c.lilith, ...c.lots])
      assert.equal(p.house, h.getHousePosition(div, p.longitude));
    for (const p of c.planets) assert.equal(p.longitude, e.getPosition(p.body, t.tt).longitude);
    for (const edge of c.aspects.all) {
      assert.ok(c.aspects.byBody[edge.body1].includes(edge));
      assert.ok(c.aspects.byType[edge.type].includes(edge));
      assert.ok(!edge.body1.includes('South') && !edge.body2.includes('South'));
    }
    assert.deepEqual(c.patterns, a.findPatterns(c.aspects.all));
    assert.equal(Object.values(c.summary.elements).flat().length, 15);
  }
  const cfg = {
    includeChiron: false,
    includeAsteroids: false,
    includeNodes: false,
    includeLilith: false,
    includeLots: false,
    includePatterns: false,
    aspectTypes: ['quintile'],
    aspectOrbs: { quintile: 15 },
  };
  const c = calculateChart(b, cfg);
  assert.equal(c.planets.length, 10);
  assert.deepEqual([c.nodes, c.lilith, c.lots, c.patterns], [[], [], [], []]);
  assert.ok(c.aspects.all.length && c.aspects.all.every((x) => x.type === 'quintile'));
  assert.deepEqual(createRequire(import.meta.url)('celestine/chart').calculateChart(b, cfg), c);
  for (const override of [
    { year: 1.2 },
    { month: 2, day: 30 },
    { latitude: 90 },
    { timezone: 15 },
    { minute: NaN },
  ])
    assert.throws(() => calculateChart({ ...b, ...override }));
});

test('full chart consumer stays inside its measured browser bundle size', async () => {
  const { size } = await import('./size-natal.mjs');
  assert.ok(size[0] <= 252722 && size[1] <= 177625);
});

test('historical Pluto against held-out Horizons body-centre vectors and velocities', () => {
  const { rows } = JSON.parse(
    readFileSync(new URL('../test/natal/pluto-horizons.json', import.meta.url)),
  );
  assert.equal(rows.length, 87);
  const native = execFileSync(join(root, '_build/default/ocaml/test/ephemeris_reader.exe'), {
    input: rows.map(([t]) => 'Pluto ' + t + ' true false').join('\n') + '\n',
    encoding: 'utf8',
  })
    .trim()
    .split('\n');
  const birthTT = refs[0].ut + refs[0].deltaT / 86400;
  assert.ok(rows.some(([t]) => t === birthTT));
  for (const [i, [t, lon, lat, au, speed]] of rows.entries()) {
    const p = e.getPlutoPosition(t);
    for (const [l, b, r, v] of [
      [p.longitude, p.latitude, p.distance, p.longitudeSpeed],
      native[i].split(' ').slice(0, 4).map(Number),
    ]) {
      assert.ok(Math.abs(l - lon) * 3600 < (t === birthTT ? 0.04 : 1.026));
      assert.ok(Math.abs(b - lat) * 3600 < 0.164);
      assert.ok(Math.abs(r - au) < 0.000271);
      assert.ok(Math.abs(v - speed) * 3600 < 0.066);
    }
  }
  // With a smooth taper the reported centred velocity also holds at the joins.
  for (const t of [
    2376674,
    2376674 + 1826.25,
    2409542 - 365.25,
    2409542,
    2488069,
    2488069 + 365.25,
    2526421 - 1826.25,
    2526421,
  ]) {
    const h = 0.1,
      l = e.getPlutoPosition(t - h).longitude,
      r = e.getPlutoPosition(t + h).longitude;
    assert.ok(Math.abs(e.getPlutoPosition(t).longitudeSpeed - (r - l) / (2 * h)) * 3600 < 0.003);
  }
});

test('lunar longitude against DE441 around London and across two centuries', () => {
  const local = JSON.parse(
    readFileSync(new URL('../test/natal/moon-horizons.json', import.meta.url)),
  ).rows;
  const wide = JSON.parse(
    readFileSync(new URL('../../src/ephemeris/__fixtures__/horizons/moon.json', import.meta.url)),
  ).rows;
  assert.equal(local.length, 31);
  assert.equal(wide.length, 123);
  const birthTT = refs[1].ut + refs[1].deltaT / 86400;
  assert.equal(local[15][0], birthTT);
  const arcsec = (x, y) => (((x - y + 540) % 360) - 180) * 3600;
  // Verify the queried geometric-to-apparent shift independently of the model.
  assert.ok(Math.abs(arcsec(local[15][2], local[15][1]) + 0.66384) < 0.0001);
  execFileSync('dune', ['build', 'ocaml/test/ephemeris_reader.exe'], { cwd: root });
  for (const [rows, maxLimit, rmsLimit] of [
    [local, 0.81, 0.4],
    [wide, 1.26, 0.585],
  ]) {
    const native = execFileSync(join(root, '_build/default/ocaml/test/ephemeris_reader.exe'), {
      input: rows.map(([t]) => 'Moon ' + t + ' true false').join('\n') + '\n',
      encoding: 'utf8',
    })
      .trim()
      .split('\n');
    const errors = [[], []];
    rows.forEach(([t, , longitude], i) => {
      const p = e.getMoonPosition(t),
        [l, , , speed] = native[i].split(' ').map(Number);
      assert.ok(Math.abs(arcsec(l, p.longitude)) < 0.00004);
      assert.ok(Math.abs(speed - p.longitudeSpeed) < 3e-7);
      const h = 0.001;
      const rate =
        arcsec(e.getMoonPosition(t + h).longitude, e.getMoonPosition(t - h).longitude) /
        (t + h - (t - h));
      assert.ok(Math.abs(rate - p.longitudeSpeed * 3600) < 0.002);
      errors[0].push(arcsec(p.longitude, longitude));
      errors[1].push(arcsec(l, longitude));
    });
    for (const values of errors) {
      const max = Math.max(...values.map(Math.abs)),
        rms = Math.sqrt(values.reduce((sum, x) => sum + x * x, 0) / values.length);
      assert.ok(max < maxLimit && rms < rmsLimit, JSON.stringify({ max, rms }));
    }
  }
});
import './transit-snapshot.test.mjs';
