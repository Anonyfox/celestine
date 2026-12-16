// Module 10 exam on the generated JS: the public surface against main's build (dist/) on large
// seeded sweeps, plus main's own cases. Documented differences from main (ocaml/docs/aspects.md):
// 1. applying/separating is the sign of the instantaneous rate (Spec.Aspects.applying_iff); main
//    compares now with one day later, which is wrong whenever the aspect perfects (or the pair
//    crosses 0°/180°) within that day. Every disagreement is checked against a 1e-6-day step.
// 2. Longitudes are normalised exactly; main's ((x % 360) + 360) % 360 rounds, and its
//    normalizeAngle snaps [360 − 1e-4, 360) to 0, which puts those longitudes in Aries.
// 3. Pattern bodies keep their construction order; main's duplicate checks sort the bodies of
//    already-returned T-squares, yods and mystic rectangles in place.
import assert from 'node:assert/strict';
import { existsSync } from 'node:fs';
import { resolve } from 'node:path';
import { test } from 'node:test';
import * as a from '../dist/aspects.js';

const root = resolve(import.meta.dirname, '../../..');
const main = existsSync(resolve(root, 'node_modules/celestine-main/dist/aspects/index.js'))
  ? await import(resolve(root, 'node_modules/celestine-main/dist/aspects/index.js'))
  : null;
const needMain = { skip: main ? false : 'main build missing (npm ci installs celestine-main)' };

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

const ALL = [
  'conjunction',
  'sextile',
  'square',
  'trine',
  'opposition',
  'semi-sextile',
  'semi-square',
  'quintile',
  'sesquiquadrate',
  'biquintile',
  'quincunx',
  'septile',
  'novile',
  'decile',
];

// main's snap: normalizeAngle maps [360 − 1e-4, 360) (mod 360) to 0
const nearTurn = (x) => {
  const n = ((x % 360) + 360) % 360;
  return 360 - n < 2e-4 || n < 1e-9;
};

const lon = (r) => {
  const k = r();
  return k < 0.6
    ? r() * 360
    : k < 0.8
      ? r() * 2000 - 1000
      : k < 0.9
        ? Math.round(r() * 24) * 15 + (r() - 0.5) * 1e-3
        : Math.round(r() * 12) * 30 + (r() - 0.5) * 1e-9;
};

test('separation helpers equal main on 500,000 seeded pairs', needMain, () => {
  const r = rng(1);
  let snapped = 0;
  for (let i = 0; i < 500_000; i++) {
    const x = lon(r);
    const y = lon(r);
    if (nearTurn(x) || nearTurn(y)) {
      snapped++;
      continue;
    }
    // circular distance; main's normalizeAngle also snaps outputs in [360 − 1e-4, 360) to 0
    const close = (p, q) => {
      const d = Math.abs(p - q) % 360;
      const e = Math.min(d, 360 - d);
      return e < 1e-9 || (e < 1e-4 && (p === 0 || q === 0));
    };
    assert.ok(close(a.normalizeAngle(x), main.normalizeAngle(x)), `norm ${x}`);
    assert.ok(Math.abs(a.angularSeparation(x, y) - main.angularSeparation(x, y)) < 1e-9);
    assert.ok(
      Math.abs(a.signedAngle(x, y) - main.signedAngle(x, y)) < 1e-9 ||
        Math.abs(a.signedAngle(x, y)) === 180,
    );
    assert.ok(
      close(a.midpoint(x, y), main.midpoint(x, y)) ||
        Math.abs(Math.abs(a.signedAngle(x, y)) - 180) < 1e-6,
    );
    // integer outputs may differ only when main's rounded normalisation crosses a boundary
    const sx = a.getSignIndex(x);
    if (Math.abs((((((x % 30) + 30) % 30) + 15) % 30) - 15) > 1e-9) {
      assert.equal(sx, main.getSignIndex(x), `sign ${x}`);
      if (Math.abs((((((y % 30) + 30) % 30) + 15) % 30) - 15) > 1e-9)
        assert.equal(a.signSeparation(x, y), main.signSeparation(x, y));
    }
    for (const e of [1e-4, 0.01, 1])
      if (Math.abs(main.angularSeparation(x, y) - e) > 1e-9)
        assert.equal(a.anglesAreEqual(x, y, e), main.anglesAreEqual(x, y, e));
  }
  assert.ok(snapped < 50_000, `${snapped}`);
  // the snap itself: main puts 359.99995° in Aries
  assert.equal(main.getSignIndex(359.99995), 0);
  assert.equal(a.getSignIndex(359.99995), 11);
  assert.equal(a.normalizeAngle(359.99995), 359.99995);
});

/** The deviation from `angle` after `h` days, from the exact signed difference. */
function devAfter(b1, b2, angle, h) {
  let y = (b2.longitude - b1.longitude) % 360;
  y += (b2.longitudeSpeed - b1.longitudeSpeed) * h;
  y = (((y % 360) + 540) % 360) - 180;
  return Math.abs(Math.abs(y) - angle);
}

function randomChart(r, withSpeeds = true) {
  const n = 2 + Math.floor(r() * 14);
  return Array.from({ length: n }, (_, i) => {
    const b = { name: `B${i}`, longitude: lon(r) };
    if (withSpeeds && r() < 0.85) b.longitudeSpeed = i === 1 ? 11 + r() * 4 : r() * 4 - 1.5;
    return b;
  });
}

function randomConfig(r) {
  const k = Math.floor(r() * 7);
  if (k === 0) return undefined;
  if (k === 1) return { aspectTypes: ALL };
  if (k === 2)
    return { aspectTypes: ['trine', 'square', 'quincunx'], orbs: { trine: 10, quincunx: 4 } };
  if (k === 3) return { outOfSignPenalty: 0.3, minimumStrength: 25 };
  if (k === 4)
    return { includeOutOfSign: false, includeApplying: false, orbs: { conjunction: 12 } };
  if (k === 5) return { aspectTypes: ALL, orbs: { septile: 2, decile: 1.5, opposition: 10 } };
  return {};
}

const KEYS = [
  'body1',
  'body2',
  'type',
  'angle',
  'separation',
  'deviation',
  'orb',
  'strength',
  'isApplying',
  'isOutOfSign',
  'symbol',
];

test('findAllAspects and calculateAspects equal main on 30,000 seeded charts', needMain, () => {
  const r = rng(20261212);
  let aspects = 0;
  let applyingDiff = 0;
  let unresolved = 0;
  let signEdge = 0;
  let skipped = 0;
  for (let c = 0; c < 30_000; c++) {
    const bodies = randomChart(r);
    if (bodies.some((b) => nearTurn(b.longitude))) {
      skipped++;
      continue;
    }
    const config = randomConfig(r);
    let ours = a.findAllAspects(bodies, config);
    let theirs = main.findAllAspects(bodies, config);
    // a body within main's rounding of a sign boundary can flip out-of-sign, and with it the
    // filter or penalty: compare the rest
    const edge = (x) => Math.abs((((((x % 30) + 30) % 30) + 15) % 30) - 15) < 1e-9;
    const edges = new Set(bodies.filter((b) => edge(b.longitude)).map((b) => b.name));
    if (edges.size && (config?.includeOutOfSign === false || config?.outOfSignPenalty)) {
      const keep = (x) => !edges.has(x.body1) && !edges.has(x.body2);
      ours = ours.filter(keep);
      theirs = theirs.filter(keep);
      signEdge++;
    }
    assert.equal(ours.length, theirs.length, `chart ${c}`);
    for (let i = 0; i < ours.length; i++) {
      const p = ours[i];
      const q = theirs[i];
      assert.deepEqual(Object.keys(p), KEYS);
      for (const k of ['body1', 'body2', 'type', 'angle', 'orb', 'strength', 'symbol'])
        assert.equal(p[k], q[k], `chart ${c} #${i} ${k}`);
      assert.ok(Math.abs(p.separation - q.separation) < 1e-9);
      assert.ok(Math.abs(p.deviation - q.deviation) < 1e-9);
      // out of sign may differ only when a body sits within main's rounding of a sign boundary
      if (p.isOutOfSign !== q.isOutOfSign) {
        const b1 = bodies.find((b) => b.name === p.body1);
        const b2 = bodies.find((b) => b.name === p.body2);
        assert.ok(edge(b1.longitude) || edge(b2.longitude), `chart ${c} oos`);
      }
      if (p.isApplying !== q.isApplying) {
        assert.notEqual(q.isApplying, null);
        const b1 = bodies.find((b) => b.name === p.body1);
        const b2 = bodies.find((b) => b.name === p.body2);
        // a step well inside the linear piece (Spec.Aspects.dev_local): below 1e-6 day and a
        // quarter of the distance to the nearest kink (exact aspect, 0° or 180°)
        let y = (b2.longitude - b1.longitude) % 360;
        y = (((y % 360) + 540) % 360) - 180;
        const w = Math.abs(b2.longitudeSpeed - b1.longitudeSpeed);
        const kink = Math.min(Math.abs(Math.abs(y) - p.angle), Math.abs(y), 180 - Math.abs(y));
        const h = Math.min(1e-6, (0.25 * kink) / w);
        applyingDiff++;
        if (kink < 1e-10) {
          // perfected to within binary64 rounding of the longitudes: no step can resolve it
          unresolved++;
        } else {
          const truth = devAfter(b1, b2, p.angle, h) < devAfter(b1, b2, p.angle, 0);
          assert.equal(p.isApplying, truth, `chart ${c} ${p.body1}-${p.body2} applying`);
        }
      }
      aspects++;
    }
    if (c % 10 === 0) {
      const ra = a.calculateAspects(bodies, config);
      const rm = main.calculateAspects(bodies, config);
      assert.deepStrictEqual(ra.config, rm.config);
      assert.deepStrictEqual(ra.bodies, rm.bodies);
      assert.equal(ra.pairsChecked, rm.pairsChecked);
      assert.equal(ra.aspects.length, rm.aspects.length);
      assert.deepEqual(Object.keys(ra), Object.keys(rm));
    }
  }
  assert.ok(aspects > 100_000, `${aspects}`);
  console.log(
    `# aspects sweep: ${aspects} aspects; ${applyingDiff} applying flags differ from main's one-day step, all confirmed by a small step except ${unresolved} within 1e-10° of exact; ${skipped} charts skipped (main snaps a body near 360°), ${signEdge} compared without their sign-edge bodies`,
  );
});

function syntheticAspects(r) {
  const types = ['conjunction', 'sextile', 'square', 'trine', 'opposition', 'quincunx'];
  const pool = 3 + Math.floor(r() * 10);
  const count = Math.floor(r() * pool * pool * 1.5);
  const out = [];
  for (let i = 0; i < count; i++) {
    const x = Math.floor(r() * pool);
    const y = r() < 0.03 ? x : Math.floor(r() * pool);
    const type = r() < 0.9 ? types[Math.floor(r() * types.length)] : 'semi-square';
    out.push({
      body1: `B${x}`,
      body2: `B${y}`,
      type,
      angle: 0,
      separation: 0,
      deviation: r(),
      orb: 8,
      strength: Math.round(r() * 100),
      isApplying: r() < 0.5,
      isOutOfSign: false,
    });
  }
  return out;
}

const SORTED = new Set(['T-Square', 'Yod', 'Mystic Rectangle']);
const observe = (patterns, aspects) =>
  patterns.map((p) => ({
    keys: Object.keys(p),
    type: p.type,
    bodies: SORTED.has(p.type) ? [...p.bodies].sort() : [...p.bodies],
    aspects: p.aspects.map((x) => aspects.indexOf(x)),
    description:
      p.type === 'Mystic Rectangle'
        ? `MR ${p.description.slice(18).split(', ').sort()}`
        : p.description,
  }));

const DETECTORS = [
  'findPatterns',
  'detectGrandCross',
  'detectKite',
  'detectMysticRectangle',
  'detectGrandTrine',
  'detectTSquare',
  'detectYod',
  'detectStellium',
];

test(
  'pattern detectors equal main on 2,000 synthetic aspect lists and 2,000 charts',
  needMain,
  () => {
    const r = rng(377);
    const seen = new Map();
    for (let i = 0; i < 4_000; i++) {
      const aspects =
        i % 2
          ? syntheticAspects(r)
          : main.findAllAspects(randomChart(r, false), {
              aspectTypes: ['conjunction', 'sextile', 'square', 'trine', 'opposition', 'quincunx'],
              orbs: {
                conjunction: 12,
                sextile: 8,
                square: 10,
                trine: 10,
                opposition: 12,
                quincunx: 5,
              },
            });
      const before = JSON.stringify(aspects);
      for (const d of DETECTORS) {
        const ours = observe(a[d](aspects), aspects);
        const theirs = observe(main[d](aspects), aspects);
        assert.deepEqual(ours, theirs, `${d} differs for list ${i}`);
        if (d === 'findPatterns')
          for (const p of ours) seen.set(p.type, (seen.get(p.type) ?? 0) + 1);
      }
      // no detector mutates its input (checked once after all of them)
      assert.equal(JSON.stringify(aspects), before, `a detector mutated list ${i}`);
      const ps = a.findPatterns(aspects);
      assert.deepStrictEqual(a.getPatternSummary(ps), main.getPatternSummary(ps));
      for (const p of ps.slice(0, 3)) assert.equal(a.formatPattern(p), main.formatPattern(p));
    }
    for (const t of Object.values(a.PatternType))
      assert.ok((seen.get(t) ?? 0) > 15, `too few ${t}: ${seen.get(t)}`);
  },
);

test('pattern bodies are exactly the input name strings, in construction order', () => {
  const aspects = a.findAllAspects(
    [
      { name: 'Sun', longitude: 10 },
      { name: 'Moon', longitude: 190 },
      { name: 'Mars', longitude: 100 },
      { name: 'Venus', longitude: 280 },
    ],
    { aspectTypes: ['square', 'opposition'] },
  );
  const ts = a.detectTSquare(aspects);
  assert.equal(ts.length, 4);
  for (const p of ts)
    assert.equal(
      p.description,
      `T-Square with ${p.bodies[2]} as apex, ${p.bodies[0]}-${p.bodies[1]} opposition`,
    );
  const gc = a.detectGrandCross(aspects);
  assert.equal(gc.length, 1);
  assert.deepEqual([...gc[0].bodies].sort(), ['Mars', 'Moon', 'Sun', 'Venus']);
});

test('remaining helpers and constants equal main', needMain, () => {
  const r = rng(99);
  for (const k of [
    'AspectType',
    'PatternType',
    'ALL_ASPECTS',
    'MAJOR_ASPECTS',
    'MINOR_ASPECTS',
    'KEPLER_ASPECTS',
    'ASPECT_DEFINITIONS',
    'ASPECT_SIGN_SEPARATIONS',
    'DEFAULT_ORBS',
  ]) {
    assert.deepStrictEqual(a[k], main[k], k);
    assert.deepEqual(Object.keys(a[k]), Object.keys(main[k]), k);
  }
  for (let i = 0; i < 50_000; i++) {
    const sep = r() * 180;
    const config = randomConfig(r);
    for (const t of ALL) {
      assert.equal(a.getOrb(t, config), main.getOrb(t, config));
      assert.equal(
        a.isWithinOrb(sep, a.ASPECT_DEFINITIONS[t].angle, 3),
        main.isWithinOrb(sep, main.ASPECT_DEFINITIONS[t].angle, 3),
      );
    }
    assert.deepStrictEqual(a.findMatchingAspect(sep, config), main.findMatchingAspect(sep, config));
    assert.deepStrictEqual(
      a.findAllMatchingAspects(sep, config),
      main.findAllMatchingAspects(sep, config),
    );
    const dev = r() * 10;
    const orb = r() < 0.05 ? 0 : r() * 10;
    assert.equal(a.calculateStrength(dev, orb), main.calculateStrength(dev, orb));
    const s = Math.round(r() * 100);
    const pen = r() * 1.5 - 0.2;
    assert.equal(a.applyOutOfSignPenalty(s, true, pen), main.applyOutOfSignPenalty(s, true, pen));
    assert.equal(a.applyOutOfSignPenalty(s, false, pen), main.applyOutOfSignPenalty(s, false, pen));
    const x = lon(r);
    const y = lon(r);
    if (!nearTurn(x) && !nearTurn(y))
      for (const t of ALL)
        if (
          Math.abs((((((x % 30) + 30) % 30) + 15) % 30) - 15) > 1e-9 &&
          Math.abs((((((y % 30) + 30) % 30) + 15) % 30) - 15) > 1e-9
        )
          assert.equal(a.isOutOfSign(x, y, t), main.isOutOfSign(x, y, t));
  }
  for (const p of [undefined, {}, { aspectTypes: ['trine'], minimumStrength: 3 }])
    assert.deepStrictEqual(a.createAspectConfig(p), main.createAspectConfig(p));
  for (let i = 0; i < 2000; i++) {
    const bodies = randomChart(r);
    if (bodies.some((b) => nearTurn(b.longitude))) continue;
    const list = main.findAllAspects(bodies, { aspectTypes: ALL });
    assert.deepStrictEqual(a.getAspectSummary(list), main.getAspectSummary(list));
    assert.deepStrictEqual(
      a.filterAspectsByType(list, 'trine'),
      main.filterAspectsByType(list, 'trine'),
    );
    assert.deepStrictEqual(
      a.filterAspectsByType(list, ['square', 'decile']),
      main.filterAspectsByType(list, ['square', 'decile']),
    );
    assert.deepStrictEqual(a.filterAspectsByBody(list, 'B1'), main.filterAspectsByBody(list, 'B1'));
    assert.equal(a.getStrongestAspect(list, 'B2'), main.getStrongestAspect(list, 'B2'));
    for (const x of list) assert.equal(a.formatAspect(x), main.formatAspect(x));
    if (bodies.length > 1) {
      const p = a.detectAspect(bodies[0], bodies[1], { includeApplying: false });
      const q = main.detectAspect(bodies[0], bodies[1], { includeApplying: false });
      assert.equal(p === null, q === null);
      if (p) {
        assert.ok(Math.abs(p.separation - q.separation) < 1e-9);
        assert.deepStrictEqual(
          { ...p, separation: 0, deviation: 0 },
          { ...q, separation: 0, deviation: 0 },
        );
      }
    }
  }
});

test("main's cases (JPL J2000 positions, filters, orbs)", () => {
  const J2000 = {
    Sun: [280.3689092],
    Moon: [223.323786, 12.021183],
    Mercury: [271.8892699, 1.556254],
    Venus: [241.5657794, 1.24],
    Mars: [327.9632921, 0.52],
    Jupiter: [25.2530685, 0.083],
    Saturn: [40.3956366, 0.033],
    Uranus: [314.809168, 0.012],
    Neptune: [303.1930003, 0.006],
    Pluto: [251.4547644, 0.004],
  };
  const bodies = (names) =>
    names.map((name) => ({ name, longitude: J2000[name][0], longitudeSpeed: J2000[name][1] }));
  assert.equal(a.findAllAspects(bodies(['Sun', 'Mercury'])).length, 0);
  const wide = a.findAllAspects(bodies(['Sun', 'Mercury']), { orbs: { conjunction: 10 } });
  assert.equal(wide.length, 1);
  assert.equal(wide[0].type, 'conjunction');
  assert.ok(Math.abs(wide[0].deviation - 8.48) < 0.01);
  const sm = a.findAllAspects(bodies(['Sun', 'Moon']));
  assert.equal(sm.length, 1);
  assert.equal(sm[0].type, 'sextile');
  const all = a.calculateAspects(bodies(Object.keys(J2000)));
  assert.equal(all.pairsChecked, 45);
  for (const x of all.aspects)
    assert.ok(x.strength >= 0 && x.strength <= 100 && x.deviation <= x.orb);
  for (let i = 1; i < all.aspects.length; i++)
    assert.ok(all.aspects[i - 1].strength >= all.aspects[i].strength);
  const sun = { name: 'Sun', longitude: 0, longitudeSpeed: 1 };
  assert.equal(
    a.detectAspect(sun, { name: 'Mars', longitude: 93, longitudeSpeed: 0.5 }).isApplying,
    true,
  );
  assert.equal(
    a.detectAspect(sun, { name: 'Mars', longitude: 87, longitudeSpeed: 0.5 }).isApplying,
    false,
  );
  assert.equal(
    a.detectAspect({ name: 'Sun', longitude: 0 }, { name: 'Mars', longitude: 90 }).isApplying,
    null,
  );
  assert.equal(
    a.detectAspect({ name: 'Sun', longitude: 0 }, { name: 'Mars', longitude: 45 }),
    null,
  );
  assert.equal(a.findAllAspects([{ name: 'Sun', longitude: 0 }]).length, 0);
  assert.equal(a.AspectType.Conjunction, 'conjunction');
  assert.equal(a.AspectType.Opposition, 'opposition');
  // the Moon 2° before an exact square at 13°/day is applying (main says separating)
  const moon = { name: 'Moon', longitude: 2, longitudeSpeed: 13 };
  const sat = { name: 'Saturn', longitude: 94, longitudeSpeed: 0.03 };
  assert.equal(a.detectAspect(moon, sat).isApplying, true);
  if (main) assert.equal(main.detectAspect(moon, sat).isApplying, false);
  const f = a.formatAspect(
    a.detectAspect({ name: 'Sun', longitude: 0 }, { name: 'Mars', longitude: 121 }),
  );
  assert.ok(f.includes('Sun') && f.includes('△') && f.includes('%'));
});
