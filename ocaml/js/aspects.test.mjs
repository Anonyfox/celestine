import test from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import * as a from 'celestine/aspects';
import { chartSnapshot, chartAspects } from 'celestine/chart';
import { getAllPositions, getSunPosition } from 'celestine/ephemeris';
import { transitAspects } from 'celestine/chart';
import { progressedAspects, getProgressedPositions, symbolicDate } from 'celestine/progressions';
import { toTT } from 'celestine/time';
const rows = (name) =>
  readFileSync(new URL('../test/aspects/' + name + '.tsv', import.meta.url), 'utf8')
    .trim()
    .split('\n')
    .filter((l) => !l.startsWith('#'));
const all = { aspectTypes: Object.values(a.AspectType) };
const body = (longitude, i) => ({ name: 'name:' + i, longitude });
test('all seven geometric patterns in ESM and CJS, original evidence and individual detectors', () => {
  const cjs = createRequire(import.meta.url)('celestine/aspects');
  for (const row of rows('geometry')) {
    const [kind, coords] = row.split('\t'),
      bs = coords.split(' ').map(Number).map(body),
      xs = a.findAllAspects(bs, all);
    const result = a.findPatterns(xs),
      p = result.find((p) => p.type === kind);
    assert.deepEqual(cjs.findPatterns(xs), result);
    assert.deepEqual(new Set(p.bodies), new Set(bs.map((b) => b.name)));
    assert.ok(p.aspects.every((x) => xs.includes(x)));
    const tag = Object.keys(a.PatternType).find((t) => a.PatternType[t] === kind);
    assert.deepEqual(
      a['detect' + tag](xs),
      result.filter((p) => p.type === kind),
    );
  }
});
test('pair reference, orbs, wrap, phase, overlapping rules and invalid inputs', () => {
  for (const r of rows('pairs')) {
    const [l, m, v, w, k, d, s, p] = r.split(' ');
    const x = a.detectAspect(
      { ...body(+l, 1), longitudeSpeed: +v },
      { ...body(+m, 2), longitudeSpeed: +w },
    );
    assert.deepEqual([x.type, x.deviation, x.strength, x.isApplying], [k, +d, +s, p === 'true']);
  }
  for (const def of a.aspectDefinitions) {
    const p = a.detectAspect(body(0, 1), body(def.angle, 2), {
      aspectTypes: [def.type],
      orbs: { [def.type]: 0 },
    });
    assert.equal(p.strength, 100);
    assert.equal(p.isApplying, null);
  }
  assert.equal(a.detectAspect(body(0, 1), body(97.00000000000001, 2)), null);
  const b = [body(29, 1), body(31, 2)];
  assert.equal(a.detectAspect(...b, { includeOutOfSign: false }), null);
  assert.equal(a.detectAspect(...b, { outOfSignPenalty: 0.5 }).strength, 38);
  for (const t of [
    ['square', 'sextile'],
    ['sextile', 'square'],
  ])
    assert.equal(
      a.detectAspect(body(0, 0), body(75, 1), { aspectTypes: t, orbs: { sextile: 20, square: 20 } })
        .type,
      t[0],
    );
  assert.equal(a.findAspectsBetween([body(10, 0)], [body(10, 0)]).length, 1);
  for (const v of [NaN, Infinity, -Infinity]) assert.throws(() => a.findAllAspects([body(v, 1)]));
  assert.throws(() => a.findAllAspects(b, { orbs: { square: -1 } }));
  assert.throws(() => a.findAllAspects(b, { aspectTypes: ['constructor'] }));
});
test('self-edges and repeated reversed edges do not create patterns, every kite tail is examined', () => {
  const bs = [0, 120, 240, 180, 180].map(body),
    xs = a.findAllAspects(bs);
  const trine = xs.find((e) => e.type === 'trine');
  const noisy = [
    ...xs,
    { ...trine, body1: trine.body2, body2: trine.body1 },
    { ...trine, body1: trine.body2 },
  ];
  assert.deepEqual(a.findPatterns(noisy), a.findPatterns(xs));
  assert.equal(a.detectKite(xs).length, 2);
});
test('chart, transit and progression policies compose the same geometry', () => {
  const ut = 2451545,
    tt = toTT(ut),
    chart = chartSnapshot(ut, { latitude: 45, longitude: 10 });
  assert.deepEqual(
    chartAspects(chart),
    a.findAllAspects(chart.planets.map((p) => ({ name: p.body, ...p.position }))),
  );
  const sun = getSunPosition(tt);
  const natal = [{ name: 'ASC', role: 'angle', longitude: sun.longitude + 4.5 }];
  assert.deepEqual(
    transitAspects(tt, ['Sun'], natal),
    a.findAspectsBetween([{ name: 'Sun', ...sun }], [{ ...natal[0], longitudeSpeed: 0 }], {
      orbs: { conjunction: 5 },
    }),
  );
  const bodies = ['Sun', 'Moon', 'Venus', 'Mars', 'Saturn'],
    config = { orbs: { conjunction: 40, sextile: 40, square: 40, trine: 40, opposition: 40 } };
  for (const m of ['SolarArc', 'Secondary', 'Minor', 'Tertiary']) {
    const ps = getProgressedPositions(m, ut, ut + 5000, bodies);
    const moving = ps.map((p) => ({
      name: p.body,
      longitude: p.longitude,
      longitudeSpeed:p.degreesPerTargetDay,
    }));
    const natal = ps.map((p) => ({ name: p.body, longitude: p.natalLongitude, longitudeSpeed: 0 }));
    assert.deepEqual(
      progressedAspects(m, ut, ut + 5000, bodies, 'natal', config),
      a.findAspectsBetween(moving, natal, config).filter((x) => x.body1 !== x.body2),
    );
    assert.deepEqual(
      progressedAspects(m, ut, ut + 5000, bodies, 'progressed', config),
      a.findAllAspects(moving, config),
    );
  }
});
test('subnormal longitude and speed retain their side of the zero cusp', () => {
  const east = { name: 'east', longitude: 0, longitudeSpeed: 0 };
  const west = { name: 'west', longitude: -Number.MIN_VALUE, longitudeSpeed: Number.MIN_VALUE };
  const x = a.detectAspect(west, east);
  assert.equal(x.deviation, Number.MIN_VALUE);
  assert.equal(x.isOutOfSign, true);
  assert.equal(x.isApplying, true);
});
test('root and subpath expose the same functions in ESM and CJS', async () => {
  assert.equal((await import('celestine')).aspects.findPatterns, a.findPatterns);
  const require = createRequire(import.meta.url);
  assert.equal(
    require('celestine').aspects.detectGrandCross,
    require('celestine/aspects').detectGrandCross,
  );
});
test('all seven detectors against exhaustive assignments on 128 seeded small graphs', () => {
  const templates = [
    [
      'T-Square',
      3,
      [
        [0, 1, 'opposition'],
        [0, 2, 'square'],
        [1, 2, 'square'],
      ],
    ],
    [
      'Grand Trine',
      3,
      [
        [0, 1, 'trine'],
        [0, 2, 'trine'],
        [1, 2, 'trine'],
      ],
    ],
    [
      'Yod',
      3,
      [
        [0, 1, 'sextile'],
        [0, 2, 'quincunx'],
        [1, 2, 'quincunx'],
      ],
    ],
    [
      'Grand Cross',
      4,
      [
        [0, 1, 'opposition'],
        [2, 3, 'opposition'],
        [0, 2, 'square'],
        [0, 3, 'square'],
        [1, 2, 'square'],
        [1, 3, 'square'],
      ],
    ],
    [
      'Mystic Rectangle',
      4,
      [
        [0, 1, 'opposition'],
        [2, 3, 'opposition'],
        [0, 2, 'trine'],
        [1, 3, 'trine'],
        [0, 3, 'sextile'],
        [1, 2, 'sextile'],
      ],
    ],
    [
      'Kite',
      4,
      [
        [0, 1, 'trine'],
        [0, 2, 'trine'],
        [1, 2, 'trine'],
        [0, 3, 'opposition'],
        [1, 3, 'sextile'],
        [2, 3, 'sextile'],
      ],
    ],
  ];
  let seed = 7;
  const rand = () => (seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0) / 2 ** 32;
  const key = (kind, vs) => JSON.stringify([kind, ...vs.slice().sort()]);
  for (let k = 0; k < 128; k++) {
    const bs = Array.from({ length: 7 }, (_, i) =>
      body(30 * Math.floor(rand() * 12) + rand() * 3, i),
    );
    const xs = a.findAllAspects(bs, all);
    const names = bs.map((b) => b.name),
      labels = new Map();
    for (const x of xs) {
      labels.set(x.body1 + ' ' + x.body2, x.type);
      labels.set(x.body2 + ' ' + x.body1, x.type);
    }
    const want = new Set();
    for (const [kind, n, rules] of templates) {
      function assign(vs) {
        if (vs.length === n) {
          if (rules.every(([i, j, t]) => labels.get(vs[i] + ' ' + vs[j]) === t))
            want.add(key(kind, vs));
          return;
        }
        for (const name of names) if (!vs.includes(name)) assign([...vs, name]);
      }
      assign([]);
    }
    // Equivalence classes of the transitive closure of conjunctions.
    for (const name of names) {
      const group = new Set([name]);
      for (let i = 0; i < names.length; i++)
        for (const x of xs)
          if (x.type === 'conjunction' && (group.has(x.body1) || group.has(x.body2))) {
            group.add(x.body1);
            group.add(x.body2);
          }
      if (group.size >= 3) want.add(key('Stellium', [...group]));
    }
    const ps = a.findPatterns(xs),
      actual = ps.map((p) => key(p.type, p.bodies));
    assert.deepEqual(actual.sort(), [...want].sort());
  }
});

test('standalone Aspects bundles execute within their size budgets',async()=>{await import('./size-aspects.mjs')});
