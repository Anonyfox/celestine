import assert from 'node:assert/strict';
import test from 'node:test';
import { createRequire } from 'node:module';
import { calculateChart, transitsAt, transitAspects } from 'celestine/chart';
import { getPosition } from 'celestine/ephemeris';
import { findAspectTimes } from 'celestine/events';
import { housesAtInstant, getHousePosition, houseSystems } from 'celestine/houses';

const birth = {
  year: 2000,
  month: 1,
  day: 1,
  hour: 12,
  minute: 0,
  timezone: 0,
  latitude: 0,
  longitude: 0,
};
test('same-name opposition treats natal Mars as fixed through a retrograde loop', () => {
  const natal = calculateChart(birth);
  const pivot = 2459900;
  const mars = natal.planets.find((p) => p.body === 'Mars');
  const west = getPosition('Mars', pivot);
  assert.ok(west.longitudeSpeed < 0);
  mars.longitude = (west.longitude + 179) % 360;
  mars.longitudeSpeed = -100;
  const config = { aspectTypes: ['opposition'] };
  const lookup = (t) =>
    transitsAt(natal, t, { bodies: ['Mars'], aspects: config }).aspects.find(
      (a) => a.body2 === 'Mars',
    );
  const hit = lookup(pivot);
  assert.equal(hit.body1, 'Mars');
  assert.equal(hit.isApplying, lookup(pivot + 0.01).deviation < hit.deviation);
  const events = findAspectTimes(
    { moving: 'Mars', target: { longitude: mars.longitude }, aspect: 180 },
    { start: pivot - 120, end: pivot + 180 },
  );
  assert.equal(events.length, 3);
  for (const e of events) {
    assert.ok(lookup(e.jd).deviation < 1e-6);
    assert.equal(lookup(e.jd - 0.1).isApplying, true);
    assert.equal(lookup(e.jd + 0.1).isApplying, false);
  }
  assert.deepEqual(
    transitAspects(pivot, ['Mars'], [{ name: 'Mars', longitude: mars.longitude }], config),
    [hit],
  );
});
test('published cusp rings, polar fallback, serialization and CommonJS', () => {
  const cjs = createRequire(import.meta.url)('celestine/chart');
  for (const system of houseSystems) {
    const b = { ...birth, latitude: 78 };
    const c = calculateChart(b, { houseSystem: system });
    const div = housesAtInstant(c.calculated, b, system);
    if (system === 'placidus' || system === 'koch') assert.equal(c.houses.system, 'porphyry');
    const tt = c.calculated.tt;
    const s = transitsAt(JSON.parse(JSON.stringify(c)), tt);
    assert.deepEqual(s, cjs.transitsAt(c, tt));
    for (const m of s.moving) {
      assert.deepEqual(m.position, getPosition(m.body, tt));
      assert.equal(m.house, getHousePosition(div, m.position.longitude));
    }
    const lon = getPosition('Mars', tt).longitude;
    for (const direction of [1, -1]) {
      const fixture = {
        ...c,
        houses: {
          ...c.houses,
          cusps: Array.from({ length: 12 }, (_, i) => ({
            longitude: (lon + i * direction * 30 + 720) % 360,
          })),
        },
      };
      fixture.houses.cusps[0].longitude = lon;
      const placed = () => transitsAt(fixture, tt, { bodies: ['Mars'] }).moving[0].house;
      assert.equal(placed(), 1);
      const bits = new BigUint64Array(new Float64Array([lon]).buffer);
      bits[0] += BigInt(direction);
      fixture.houses.cusps[0].longitude = new Float64Array(bits.buffer)[0];
      assert.equal(placed(), 12);
    }
    assert.deepEqual(transitsAt(c, tt, { bodies: [] }), { tt, moving: [], aspects: [] });
    assert.throws(() => transitsAt(c, NaN));
    assert.throws(() => transitsAt(c, tt, { bodies: ['Mars', 'Mars'] }));
  }
});

import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join } from 'node:path';

test('64 snapshots have the same houses, positions, aspect identities and phases on native and JS', () => {
  const root = fileURLToPath(new URL('../..', import.meta.url));
  const worker = 'ocaml/bench/transit_snapshot_bench.exe';
  execFileSync('dune', ['build', worker], { cwd: root });
  const native = execFileSync(join(root, '_build/default', worker), ['--inspect'], {
    encoding: 'utf8',
  })
    .trim()
    .split('\n');
  const natal = calculateChart({ ...birth, latitude: 48, longitude: 2 });
  let row = 0,
    edges = 0;
  for (let i = 0; i < 64; i++) {
    const s = transitsAt(natal, 2459900 + i);
    for (const { body, position: p, house } of s.moving) {
      const [epoch, kind, b, h, ...values] = native[row++].split('\t');
      assert.deepEqual([+epoch, kind, b, +h], [i, 'P', body, house]);
      for (const [k, v] of [p.longitude, p.latitude, p.distance, p.longitudeSpeed].entries())
        assert.ok(Math.abs(+values[k] - v) < (k === 3 ? 1e-7 : 1e-9));
    }
    for (const a of s.aspects) {
      const [epoch, kind, m, t, type, dev, orb, strength, app, out] = native[row++].split('\t');
      assert.deepEqual(
        [+epoch, kind, m, t, type, +orb, +strength, app, out],
        [
          i,
          'A',
          a.body1,
          a.body2,
          a.type,
          a.orb,
          a.strength,
          String(a.isApplying),
          String(a.isOutOfSign),
        ],
      );
      assert.ok(Math.abs(a.deviation - Number(dev)) < 1e-9);
      edges++;
    }
  }
  assert.equal(row, native.length);
  console.log('native/JS parity:', 64 * 9, 'placements and', edges, 'aspect edges');
});

test('cross-epoch snapshots place independently measured Swiss positions in Swiss natal houses', () => {
  const refs = JSON.parse(readFileSync(new URL('../test/natal/swiss.json', import.meta.url)));
  const keys = [
    'year',
    'month',
    'day',
    'hour',
    'minute',
    'second',
    'timezone',
    'latitude',
    'longitude',
  ];
  const names = [
    'Sun',
    'Moon',
    'Mercury',
    'Venus',
    'Mars',
    'Jupiter',
    'Saturn',
    'Uranus',
    'Neptune',
    'Pluto',
  ];
  const max = [0, 0, 0];
  let count = 0,
    pairs = 0,
    hits = 0,
    separationError = 0;
  const rules = [
    ['conjunction', 0, 3],
    ['sextile', 60, 1.5],
    ['square', 90, 2],
    ['trine', 120, 2],
    ['opposition', 180, 3],
  ];
  for (const birth of refs) {
    const chart = calculateChart(Object.fromEntries(keys.map((k, i) => [k, birth.birth[i]])), {
      deltaT: birth.deltaT,
    });
    for (const sky of refs) {
      const tt = sky.ut + sky.deltaT / 86400;
      const s = transitsAt(chart, tt, { bodies: names });
      for (const [i, p] of s.moving.entries()) {
        const [l, b, , dl] = sky.positions[i];
        const expected = birth.cusps.findIndex(
          (a, k) => (l - a + 360) % 360 < (birth.cusps[(k + 1) % 12] - a + 360) % 360,
        );
        assert.equal(p.house, expected + 1);
        for (const [k, e] of [
          ((p.position.longitude - l + 540) % 360) - 180,
          p.position.latitude - b,
          p.position.longitudeSpeed - dl,
        ].entries())
          max[k] = Math.max(max[k], Math.abs(e) * 3600);
        for (const [j, natalBody] of names.entries()) {
          pairs++;
          const sep = Math.abs(((l - birth.positions[j][0] + 540) % 360) - 180);
          const bonus = (i < 2 ? 1 : i >= 5 ? 0.5 : 0) + (j < 2 ? 1 : 0);
          const rule = rules.find(([, angle, orb]) => Math.abs(sep - angle) <= orb + bonus);
          const actual = s.aspects.find((a) => a.body1 === p.body && a.body2 === natalBody);
          assert.equal(actual?.type, rule?.[0], p.body + ' to ' + natalBody);
          if (actual) {
            hits++;
            separationError = Math.max(separationError, Math.abs(actual.separation - sep) * 3600);
          }
        }
        count++;
      }
    }
  }
  assert.equal(count, 160);
  assert.equal(pairs, 1600);
  assert.equal(hits, 220);
  assert.ok(separationError < 2.9);
  console.log(
    'Swiss planet pairs, aspects, max separation error arcsec:',
    pairs,
    hits,
    separationError,
  );
  for (const [i, limit] of [3.734, 0.536, 2.079].entries()) assert.ok(max[i] <= limit);
  console.log(
    'Swiss placements',
    count,
    'max longitude, latitude, speed (arcsec, arcsec/day)',
    max,
  );
});

test('neutral browser snapshot and chart imports stay within their measured sizes', async () => {
  const { size } = await import('./size-event-timing.mjs');
  for (const [exports, min, gzip] of [
    ['transitsAt', 231734, 168074],
    ['calculateChart, transitsAt', 255177, 178510],
    ['*', 257862, 179469],
  ]) {
    const [bytes, compressed] = await size(exports, 'celestine/chart');
    assert.ok(bytes <= min && compressed <= gzip, exports + ' measured ' + [bytes, compressed]);
  }
});
