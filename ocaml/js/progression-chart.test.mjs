import test from 'node:test';
import assert from 'node:assert/strict';
import * as p from 'celestine/progressions';
import * as e from 'celestine/events';
import * as ep from 'celestine/ephemeris';
import * as t from 'celestine/time';
import * as h from 'celestine/houses';
const birth = 2451545,
  target = birth + 30 * 365.25,
  site = { latitude: 69, longitude: 18 };
const delta = (a, b) => ((a - b + 540) % 360) - 180;
for (const method of ['Secondary', 'Minor', 'Tertiary', 'SolarArc']) {
  test(method + ' chart shares placements, rates, angles and phases', () => {
    const bodies = ['Venus', 'Sun', 'Moon', 'Mars'];
    for (const angleMethod of ['solar-arc', 'symbolic-time']) {
      const opts = { method, bodies, angleMethod };
      const c = p.calculateProgression(birth, target, site, opts);
      assert.deepEqual(
        c.planets.map((p) => p.position),
        p.getProgressedPositions(method, birth, target, bodies),
      );
      assert.equal(c.symbolicUT, p.symbolicDate(method, birth, target));
      assert.equal(c.symbolicTT, t.toTT(c.symbolicUT));
      const base = h.houseAngles(angleMethod === 'solar-arc' ? birth : c.symbolicUT, site);
      for (const k of Object.keys(base))
        assert.ok(
          Math.abs(delta(c.angles[k], base[k] + (angleMethod === 'solar-arc' ? c.solarArc : 0))) <
            1e-10,
        );
      assert.deepEqual(c.natalAspects, p.progressedAspects(method, birth, target, bodies, 'natal'));
      assert.deepEqual(
        c.progressedAspects,
        p.progressedAspects(method, birth, target, bodies, 'progressed'),
      );
      const phase = p.getProgressedMoonPhase(method, birth, target);
      assert.deepEqual(phase, c.moonPhase);
      const nearby = [-0.1, 0.1].map((d) =>
        p.getProgressedPositions(method, birth, target + d, bodies),
      );
      c.planets.forEach(({ position: v }, i) =>
        assert.ok(
          Math.abs(
            delta(nearby[1][i].longitude, nearby[0][i].longitude) / 0.2 - v.degreesPerTargetDay,
          ) < 1e-5,
        ),
      );
      if (method === 'SolarArc') {
        for (const { position: v } of c.planets)
          assert.ok(Math.abs(delta(v.longitude, v.natalLongitude + c.solarArc)) < 1e-10);
        assert.ok(
          Math.abs(
            delta(c.planets[1].position.longitude, ep.getSunPosition(c.symbolicTT).longitude),
          ) < 1e-10,
        );
      }
    }
  });
}
test('progressed exact hits resolve to target UT and retain half-open ownership', () => {
  for (const method of ['Secondary', 'SolarArc', 'Minor', 'Tertiary']) {
    const longitude = p.getProgressedPositions(method, birth, target, ['Venus'])[0].longitude;
    const query = { moving: 'Venus', target: { longitude }, aspect: 0 };
    const f = (start, end) => e.findProgressedAspectTimes(method, birth, query, { start, end });
    const hits = f(target - 1, target + 1);
    assert.equal(hits.length, 1);
    assert.ok(Math.abs(hits[0].targetUT - target) < 0.00001);
    const x = hits[0].targetUT;
    assert.equal(f(target - 1, x).length, 0);
    assert.equal(f(x, target + 1).length, 1);
  }
});
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
test('independent Swiss Moshier positions and angles on native and generated JS', () => {
  const rows = JSON.parse(
    readFileSync(new URL('../test/progressions/swiss.json', import.meta.url)),
  );
  const root = fileURLToPath(new URL('../..', import.meta.url));
  execFileSync('dune', ['build', 'ocaml/bench/progression_bench.exe'], { cwd: root });
  const cases = rows.flatMap((r) =>
    ['symbolic-time', 'solar-arc'].map((angleMethod) => ({ r, angleMethod })),
  );
  const native = execFileSync(root + '/_build/default/ocaml/bench/progression_bench.exe', {
    input:
      cases
        .map(({ r, angleMethod }) =>
          ['fixture', r.method, r.birth, r.target, r.latitude, r.longitude, angleMethod].join(' '),
        )
        .join('\n') + '\n',
    encoding: 'utf8',
  })
    .trim()
    .split('\n');
  let maxPos = 0,
    maxAngle = 0,
    maxParity = 0,
    maxRate = 0;
  for (const [i, { r, angleMethod }] of cases.entries()) {
    const c = p.calculateProgression(r.birth, r.target, r, { method: r.method, angleMethod });
    const js = [
      c.symbolicUT,
      c.angles.ascendant,
      c.angles.midheaven,
      ...c.planets.map((x) => x.position.longitude),
      ...c.planets.map((x) => x.position.degreesPerSymbolicDay),
    ];
    const n = native[i].split(' ').map(Number);
    assert.equal(n.length, js.length);
    for (const a of [js, n]) {
      assert.equal(a[0], r.symbolic);
      const refs = angleMethod === 'solar-arc' ? r.rotated : r.angles;
      for (let j = 0; j < 2; j++)
        maxAngle = Math.max(maxAngle, Math.abs(delta(a[1 + j], refs[j])) * 3600);
      for (let j = 0; j < 10; j++)
        maxPos = Math.max(maxPos, Math.abs(delta(a[j + 3], r.positions[j])) * 3600);
      for (let j = 0; j < 10; j++)
        maxRate = Math.max(maxRate, Math.abs(a[j + 13] - r.rates[j]) * 3600);
    }
    for (let j = 1; j < n.length; j++)
      maxParity = Math.max(maxParity, Math.abs(delta(n[j], js[j])) * 3600);
  }
  console.log(
    'Swiss maxima: longitude and angles (arcsec), speed (arcsec/day), native/JS',
    maxPos,
    maxAngle,
    maxRate,
    maxParity,
  );
  assert.ok(maxPos < 2.253 && maxAngle < 0.393 && maxParity < 0.000001 && maxRate < 0.757);
});
test('prepared charts snapshot inputs and keep returned data independent', () => {
  const bodies = ['Moon', 'Sun'],
    opts = { method: 'SolarArc', bodies };
  const f = p.prepareProgression(birth, site, opts);
  const first = f(target);
  bodies[0] = 'Venus';
  first.natalHouses.cusps[0] = NaN;
  first.natalHouses.angles.ascendant = NaN;
  first.moonPhase.elongation = NaN;
  assert.deepEqual(
    f(target),
    p.calculateProgression(birth, target, site, { ...opts, bodies: ['Moon', 'Sun'] }),
  );
  assert.throws(() => p.calculateProgression(birth, Infinity, site));
  assert.throws(() => p.prepareProgression(birth, site, { angleMethod: 'unknown' }));
  assert.deepEqual(
    e.findProgressedAspectTimes(
      'SolarArc',
      birth,
      { moving: 'Moon', target: 'Sun', aspect: 90 },
      { start: target, end: target + 36525 },
    ),
    [],
  );
});
test('all three Mercury retrograde passes survive the symbolic-to-target time mapping', () => {
  const rows = JSON.parse(
    readFileSync(new URL('../../src/events/__fixtures__/horizons-events.json', import.meta.url)),
  );
  for (const key of ['triplePass', 'triplePassMoving']) {
    const refs = rows.filter((r) => r[key]),
      q = refs[0];
    const b = t.toUT(refs[0].jd) - 10;
    for (const [method, rate] of [
      ['Secondary', 1],
      ['Minor', 27.321582],
      ['Tertiary', 12],
    ]) {
      const times = refs.map((r) => t.toUT(r.fixed === undefined ? r.jd : r.jdMean));
      const age = (u) => b + ((u - b) * 365.25) / rate;
      const hits = e.findProgressedAspectTimes(
        method,
        b,
        { moving: q.body, target: q.targetBody ?? { longitude: q.fixed }, aspect: q.angle },
        { start: age(times[0] - 1), end: age(times[2] + 1) },
      );
      assert.equal(hits.length, 3);
      hits.forEach((v, i) => {
        const seconds = Math.abs(((v.targetUT - age(times[i])) * rate) / 365.25) * 86400;
        assert.ok(seconds < (key === 'triplePass' ? 5.72 : 4.71));
        assert.ok(Math.abs(p.symbolicDate(method, b, v.targetUT) - t.toUT(v.symbolicTT)) < 1e-8);
      });
    }
  }
});
test('placements use the shared polar house convention and Zodiac formatter', async () => {
  const zodiac = await import('celestine/zodiac');
  for (const houseSystem of h.houseSystems) {
    const c = p.calculateProgression(birth, target, site, { houseSystem });
    assert.deepEqual(c.natalHouses, h.calculateHouses(birth, site, houseSystem));
    for (const x of c.planets) {
      assert.deepEqual(x.zodiac, zodiac.eclipticToZodiac(x.position.longitude));
      assert.equal(x.natalHouse, h.getHousePosition(c.natalHouses, x.position.longitude));
    }
  }
});
test('CommonJS returns the same progression chart and timed aspects', async () => {
  const { createRequire } = await import('node:module'),
    require = createRequire(import.meta.url);
  assert.deepEqual(
    require('celestine/progressions').calculateProgression(birth, target, site),
    p.calculateProgression(birth, target, site),
  );
  const args = [
    'Tertiary',
    birth,
    { moving: 'Moon', target: 'Sun', aspect: 90 },
    { start: birth, end: target },
  ];
  assert.deepEqual(
    require('celestine/events').findProgressedAspectTimes(...args),
    e.findProgressedAspectTimes(...args),
  );
});

import { size } from './size-event-timing.mjs';
test('progressions and progressed event imports stay within their browser budgets', async () => {
  for (const [module, name, min, gzip] of [
    ['progressions', '*', 241277, 172472],
    ['progressions', 'calculateProgression', 239770, 171870],
    ['events', 'findProgressedAspectTimes', 237139, 170741],
  ]) {
    const [bytes, compressed] = await size(name, 'celestine/' + module);
    assert.ok(bytes <= min && compressed <= gzip, name + ' measured ' + [bytes, compressed]);
  }
});

import { sextiles } from './audit-mercury-sextiles.mjs';
test('Mercury–Saturn sextiles against the raw Horizons samples in both time scales', () => {
  // Secondary target seconds for the April 5, May 12 and May 19 passes.
  const ceilings = [1280, 1714, 694];
  const passes = sextiles().sort((a, b) => a.jd - b.jd);
  assert.equal(passes.length, ceilings.length);
  for (const [i, r] of passes.entries()) {
    const {mercury, saturn} = r.secondaryMinutesByBody;
    assert.ok(Math.abs((mercury + saturn) * 60 - r.targetSeconds.Secondary) < 0.1);
    assert.ok(Math.abs(r.targetSeconds.Secondary) < ceilings[i], `pass ${i+1}`);
    assert.ok(Math.abs(r.fixtureSeconds) < 0.02);
    assert.ok(Math.abs(r.solverSeconds) < 0.00005);
    assert.ok(r.mappingSeconds < 0.02);
    assert.ok(Math.abs(r.symbolicSeconds) < 4.7);
    for (const [method, limit] of [['Secondary', 1714], ['Minor', 63], ['Tertiary', 143]]) {
      assert.ok(Math.abs(r.targetSeconds[method]) < limit, method);
    }
  }
});

test('forward and inverse progression maps round-trip and reject unrepresentable dates', async () => {
  const {symbolicDate,targetDate} = await import('celestine/progressions');
  const birth=2451545;
  for (const m of ['Secondary','Tertiary','Minor','SolarArc']) {
    for (const t of [birth-36525,birth,birth+20246.5])
      assert.ok(Math.abs(targetDate(m,birth,symbolicDate(m,birth,t))-t)*86400 < 0.008);
    assert.throws(()=>symbolicDate(m,-Number.MAX_VALUE,Number.MAX_VALUE));
    assert.throws(()=>targetDate(m,birth,Number.MAX_VALUE));
    assert.throws(()=>targetDate(m,NaN,birth));
  }
});
